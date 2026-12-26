/**
 * Ink storage and sync against a real (in-memory) IndexedDB and a fake server
 * that several "devices" share.
 */
import 'fake-indexeddb/auto'
import { beforeEach, describe, it, expect, vi } from 'vitest'

const server = vi.hoisted(() => ({
  rows: [] as any[],
  down: false,
  /** Runs once, while the next write request is in flight. */
  during: null as null | (() => Promise<void>),
}))

vi.mock('../../lib/supabase', () => {
  const inFlight = async () => {
    const hook = server.during
    server.during = null
    await hook?.()
    return server.down ? { error: new Error('offline') } : null
  }
  return {
    supabase: {
      from: () => ({
        upsert: async (rows: any[]) => {
          const failed = await inFlight()
          if (failed) return failed
          rows.forEach(r => { if (!server.rows.some(x => x.id === r.id)) server.rows.push(r) })
          return { error: null }
        },
        delete: () => ({
          in: async (_: string, ids: string[]) => {
            const failed = await inFlight()
            if (failed) return failed
            server.rows = server.rows.filter(r => !ids.includes(r.id))
            return { error: null }
          },
        }),
        select: () => {
          const filters: Array<[string, string]> = []
          const query = {
            eq: (key: string, value: string) => { filters.push([key, value]); return query },
            order: () => query,
            range: async (from: number, to: number) => server.down
              ? { data: null, error: new Error('offline') }
              : {
                  data: server.rows.filter(r => filters.every(([k, v]) => r[k] === v)).slice(from, to + 1),
                  error: null,
                },
          }
          return query
        },
      }),
    },
  }
})

import { inkService } from '../../src/services/inkService'
import { useInkStore } from '../../src/store/inkStore'
import type { InkStroke } from '../../src/utils/inkGeometry'

let n = 0
const stroke = (extra: Partial<InkStroke> = {}): InkStroke => ({
  id: `s${++n}`, pageIndex: 2, tool: 'pen', color: '#000', size: 4, points: [[1, 2, 0.5]], createdAt: n, ...extra,
})
const row = (id: string, book: string, createdAt = 0) => ({
  id, user_id: 'u', book_id: book, page_number: 3, tool: 'pen', color: '#000', size: 4,
  points: [[1, 2, 0.5]], created_at: new Date(createdAt).toISOString(),
})
const localIds = async (book: string, user: string | null = 'u') =>
  (await inkService.loadLocal(user, book)).map(s => s.id).sort()

let book = ''
beforeEach(() => {
  server.rows = []
  server.down = false
  server.during = null
  book = `book${++n}`
  vi.spyOn(console, 'warn').mockImplementation(() => undefined)
})

describe('inkService', () => {
  it('stores a stroke unchanged and keeps it private to the user', async () => {
    const s = stroke()
    await inkService.add('u', book, [s])
    expect(await inkService.loadLocal('u', book)).toEqual([s])
    expect(await localIds(book, 'someone-else')).toEqual([])
  })

  it('uploads ink written offline once the server is back', async () => {
    const s = stroke()
    server.down = true
    await inkService.add('u', book, [s])
    await expect(inkService.sync('u', book)).rejects.toThrow('offline')
    expect(await localIds(book)).toEqual([s.id])

    server.down = false
    await inkService.sync('u', book)
    expect(server.rows).toMatchObject([{ id: s.id, page_number: 3, user_id: 'u', book_id: book }])
  })

  it('erases on the server, even when the erase happened offline', async () => {
    const s = stroke()
    await inkService.add('u', book, [s])
    await inkService.sync('u', book)
    server.down = true
    await inkService.remove('u', book, [s])
    await expect(inkService.sync('u', book)).rejects.toThrow()
    server.down = false
    expect(await inkService.sync('u', book)).toEqual({ added: [], removedIds: [] })
    expect(server.rows).toEqual([])
    expect(await localIds(book)).toEqual([])
  })

  it('still erases a stroke that was erased while its upload was in flight', async () => {
    const s = stroke()
    await inkService.add('u', book, [s])
    server.during = () => inkService.remove('u', book, [s])
    await inkService.sync('u', book)
    expect(await localIds(book)).toEqual([])
    await inkService.sync('u', book)
    expect(server.rows).toEqual([])
  })

  it('picks up strokes added and erased on another device', async () => {
    const mine = stroke()
    await inkService.add('u', book, [mine])
    await inkService.sync('u', book)
    server.rows = [row('theirs', book)]
    const result = await inkService.sync('u', book)
    expect(result.added).toMatchObject([{ id: 'theirs', pageIndex: 2 }])
    expect(result.removedIds).toEqual([mine.id])
    expect(await localIds(book)).toEqual(['theirs'])
  })

  it('loads every stroke of a heavily annotated book', async () => {
    server.rows = Array.from({ length: 1203 }, (_, i) => row(`${book}-${i}`, book))
    expect((await inkService.sync('u', book)).added).toHaveLength(1203)
  })
})

describe('inkStore with storage', () => {
  const page = () => (useInkStore.getState().pages[2] ?? []).map(s => s.id)

  it('restores ink when a book is reopened, with later strokes on top', async () => {
    const first = stroke({ id: `z-${book}` })
    const second = stroke({ id: `a-${book}` })
    await inkService.add('u', book, [second, first])
    await useInkStore.getState().open(book, 'u')
    expect(page()).toEqual([first.id, second.id])
    expect(useInkStore.getState().saveState).toBe('saved')
  })

  it('saves new ink to the server shortly after it is written', async () => {
    await useInkStore.getState().open(book, 'u')
    useInkStore.getState().addStroke(stroke())
    expect(useInkStore.getState().saveState).toBe('saving')
    await vi.waitFor(() => expect(useInkStore.getState().saveState).toBe('saved'), { timeout: 4000 })
    expect(server.rows).toHaveLength(1)
  })

  it('says so when ink is only on this device', async () => {
    server.down = true
    await useInkStore.getState().open(book, 'u')
    expect(useInkStore.getState().saveState).toBe('device-only')
    await useInkStore.getState().open(book, null)
    expect(useInkStore.getState().saveState).toBe('device-only')
  })

  it('does not carry ink or undo history into another book', async () => {
    await useInkStore.getState().open(book, 'u')
    useInkStore.getState().addStroke(stroke())
    await useInkStore.getState().open(`${book}-other`, 'u')
    expect(page()).toEqual([])
    expect(useInkStore.getState().undoStack).toEqual([])
    // The first book's pending upload is flushed rather than dropped.
    await vi.waitFor(() => expect(server.rows).toHaveLength(1))
  })
})
