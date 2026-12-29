/**
 * Persistence for handwritten ink.
 *
 * Every change is written to IndexedDB first, so ink survives a reload with no
 * network, then sent to the `user_ink_strokes` table. Strokes never change once
 * drawn (they are only added or removed), so merging two devices is a set union
 * with no conflicts to resolve. Removed strokes stay as tombstones until the
 * server has confirmed the delete.
 */
import { supabase } from '../../lib/supabase'
import type { InkStroke } from '../utils/inkGeometry'

const DB_NAME = 'RyzomaticInk'
const STORE = 'strokes'
const TABLE = 'user_ink_strokes'
const PAGE_SIZE = 500
const BATCH = 100

export interface InkRecord extends InkStroke {
  /** `${userId}:${bookId}`: one user's ink never shows up for another. */
  docKey: string
  synced: boolean
  deleted: boolean
}

interface InkRow {
  id: string
  page_number: number
  tool: InkStroke['tool']
  color: string
  size: number
  points: InkStroke['points']
  created_at: string
}

export const inkDocKey = (userId: string | null, bookId: string) => `${userId ?? 'local'}:${bookId}`

export interface MergePlan {
  add: InkRow[]
  removeIds: string[]
}

/**
 * What the local copy must change to match the server.
 * `before` is the local state from before the fetch: only strokes that were
 * already synced by then can be called "deleted elsewhere" when missing.
 */
export function planMerge(before: InkRecord[], current: InkRecord[], remote: InkRow[]): MergePlan {
  const remoteIds = new Set(remote.map(r => r.id))
  const currentById = new Map(current.map(r => [r.id, r]))
  const beforeIds = new Set(before.map(r => r.id))
  return {
    // Known before but gone now: deleted here and already confirmed mid-fetch.
    add: remote.filter(r => !currentById.has(r.id) && !beforeIds.has(r.id)),
    removeIds: before
      .filter(r => r.synced && !r.deleted && !remoteIds.has(r.id))
      .map(r => r.id)
      .filter(id => {
        const now = currentById.get(id)
        return !!now && now.synced && !now.deleted
      }),
  }
}

let dbPromise: Promise<IDBDatabase> | null = null

function openDb(): Promise<IDBDatabase> {
  dbPromise ??= new Promise<IDBDatabase>((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, 1)
    request.onupgradeneeded = () => {
      const store = request.result.createObjectStore(STORE, { keyPath: 'id' })
      store.createIndex('docKey', 'docKey')
    }
    request.onsuccess = () => {
      // iOS drops idle connections while the app is in the background.
      request.result.onclose = () => { dbPromise = null }
      resolve(request.result)
    }
    request.onerror = () => reject(request.error)
  }).catch(error => {
    dbPromise = null
    throw error
  })
  return dbPromise
}

async function readAll(docKey: string): Promise<InkRecord[]> {
  const db = await openDb()
  return new Promise((resolve, reject) => {
    const request = db.transaction(STORE).objectStore(STORE).index('docKey').getAll(docKey)
    request.onsuccess = () => resolve(request.result as InkRecord[])
    request.onerror = () => reject(request.error)
  })
}

async function write(work: (store: IDBObjectStore) => void): Promise<void> {
  const db = await openDb()
  return new Promise((resolve, reject) => {
    const tx = db.transaction(STORE, 'readwrite')
    work(tx.objectStore(STORE))
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(tx.error)
    tx.onabort = () => reject(tx.error)
  })
}

const toStroke = ({ id, pageIndex, tool, color, size, points, createdAt }: InkStroke): InkStroke =>
  ({ id, pageIndex, tool, color, size, points, createdAt })

const rowToStroke = (row: InkRow): InkStroke => ({
  id: row.id,
  pageIndex: row.page_number - 1,
  tool: row.tool,
  color: row.color,
  size: row.size,
  points: row.points,
  createdAt: Date.parse(row.created_at),
})

class InkService {
  private queue: Promise<unknown> = Promise.resolve()

  /** Strokes stored on this device. */
  async loadLocal(userId: string | null, bookId: string): Promise<InkStroke[]> {
    const records = await readAll(inkDocKey(userId, bookId))
    return records.filter(r => !r.deleted).map(toStroke)
  }

  async add(userId: string | null, bookId: string, strokes: InkStroke[]): Promise<void> {
    const docKey = inkDocKey(userId, bookId)
    await write(store => {
      strokes.forEach(s => store.put({ ...toStroke(s), docKey, synced: false, deleted: false }))
    })
  }

  async remove(userId: string | null, bookId: string, strokes: InkStroke[]): Promise<void> {
    const docKey = inkDocKey(userId, bookId)
    await write(store => {
      strokes.forEach(s => store.put({ ...toStroke(s), docKey, synced: false, deleted: true }))
    })
  }

  /**
   * Push local changes, then pull what other devices did. Runs one at a time.
   * Throws when the server can't be reached; unsent changes stay queued locally.
   */
  sync(userId: string, bookId: string): Promise<MergePlanResult> {
    const run = this.queue.then(() => this.syncNow(userId, bookId))
    this.queue = run.catch(() => undefined)
    return run
  }

  private async syncNow(userId: string, bookId: string): Promise<MergePlanResult> {
    if (!supabase) throw new Error('Supabase is not configured')
    const docKey = inkDocKey(userId, bookId)
    await this.push(userId, bookId, docKey)

    const before = await readAll(docKey)
    const remote = await this.fetchRemote(userId, bookId)
    const plan = planMerge(before, await readAll(docKey), remote)
    if (plan.add.length || plan.removeIds.length) {
      await write(store => {
        plan.add.forEach(row =>
          store.put({ ...rowToStroke(row), docKey, synced: true, deleted: false }))
        plan.removeIds.forEach(id => store.delete(id))
      })
    }
    return { added: plan.add.map(rowToStroke), removedIds: plan.removeIds }
  }

  private async push(userId: string, bookId: string, docKey: string): Promise<void> {
    const pending = (await readAll(docKey)).filter(r => !r.synced)

    const added = pending.filter(r => !r.deleted)
    for (let i = 0; i < added.length; i += BATCH) {
      const batch = added.slice(i, i + BATCH)
      const { error } = await supabase.from(TABLE).upsert(
        batch.map(s => ({
          id: s.id,
          user_id: userId,
          book_id: bookId,
          page_number: s.pageIndex + 1,
          tool: s.tool,
          color: s.color,
          size: s.size,
          points: s.points,
          created_at: new Date(s.createdAt).toISOString(),
        })),
        { onConflict: 'id', ignoreDuplicates: true }
      )
      if (error) throw error
      await this.confirm(batch, false)
    }

    const removed = pending.filter(r => r.deleted)
    for (let i = 0; i < removed.length; i += BATCH) {
      const batch = removed.slice(i, i + BATCH)
      const { error } = await supabase.from(TABLE).delete().in('id', batch.map(s => s.id))
      if (error) throw error
      await this.confirm(batch, true)
    }
  }

  /** Mark a pushed batch as done, unless the user changed it while it was in flight. */
  private async confirm(batch: InkRecord[], wasDelete: boolean): Promise<void> {
    await write(store => {
      batch.forEach(({ id }) => {
        const request = store.get(id)
        request.onsuccess = () => {
          const now = request.result as InkRecord | undefined
          if (!now || now.deleted !== wasDelete) return
          if (wasDelete) store.delete(id)
          else store.put({ ...now, synced: true })
        }
      })
    })
  }

  private async fetchRemote(userId: string, bookId: string): Promise<InkRow[]> {
    // The API caps a response at 1000 rows, which a well-annotated book exceeds.
    const rows: InkRow[] = []
    for (;;) {
      const { data, error } = await supabase
        .from(TABLE)
        .select('id, page_number, tool, color, size, points, created_at')
        .eq('book_id', bookId)
        .eq('user_id', userId)
        .order('created_at')
        .order('id')
        .range(rows.length, rows.length + PAGE_SIZE - 1)
      if (error) throw error
      rows.push(...((data ?? []) as InkRow[]))
      if (!data || data.length < PAGE_SIZE) return rows
    }
  }
}

export interface MergePlanResult {
  added: InkStroke[]
  removedIds: string[]
}

export const inkService = new InkService()
