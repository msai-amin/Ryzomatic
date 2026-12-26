/**
 * State for handwriting on PDF pages: the open document's strokes, the chosen
 * tool, undo history, and background saving.
 */
import { create } from 'zustand'
import { inkService } from '../services/inkService'
import type { InkStroke, InkTool } from '../utils/inkGeometry'

/**
 * - auto: a stylus draws as soon as it touches a page; mouse and fingers are
 *   untouched. Becomes `on` at the first stylus contact.
 * - on: the palette is showing; stylus and mouse draw, fingers scroll.
 * - off: the stylus behaves like a finger, e.g. to select text.
 */
export type InkMode = 'auto' | 'on' | 'off'
export type InkSaveState = 'saved' | 'saving' | 'device-only' | 'failed'

export const INK_COLORS = ['#1f2937', '#dc2626', '#2563eb', '#16a34a', '#f59e0b', '#facc15']
export const INK_SIZES = [2, 4, 7]
const HIGHLIGHTER_SCALE = 6

type Edit = { type: 'add' | 'remove'; strokes: InkStroke[] }

interface InkState {
  bookId: string | null
  userId: string | null
  pages: Record<number, InkStroke[]>
  mode: InkMode
  tool: InkTool | 'eraser'
  colors: Record<InkTool, string>
  size: number
  undoStack: Edit[]
  redoStack: Edit[]
  saveState: InkSaveState

  open(bookId: string, userId: string | null): Promise<void>
  setMode(mode: InkMode): void
  setTool(tool: InkTool | 'eraser'): void
  setColor(color: string): void
  setSize(size: number): void
  addStroke(stroke: InkStroke): void
  /** Hide strokes while the eraser is still down; `commitErase` makes it one edit. */
  eraseLive(strokes: InkStroke[]): void
  commitErase(strokes: InkStroke[]): void
  undo(): void
  redo(): void
}

const MODE_KEY = 'ink_mode'
const SYNC_DELAY = 1500
let syncTimer: ReturnType<typeof setTimeout> | undefined

function initialMode(): InkMode {
  try {
    return localStorage.getItem(MODE_KEY) === 'off' ? 'off' : 'auto'
  } catch {
    return 'auto'
  }
}

export function strokeWidth(tool: InkTool, size: number): number {
  return tool === 'highlighter' ? size * HIGHLIGHTER_SCALE : size
}

function withStrokes(pages: InkState['pages'], strokes: InkStroke[]): InkState['pages'] {
  const next = { ...pages }
  for (const s of strokes) {
    const page = next[s.pageIndex] ?? []
    if (!page.some(p => p.id === s.id)) {
      next[s.pageIndex] = [...page, s].sort((a, b) => a.createdAt - b.createdAt)
    }
  }
  return next
}

function withoutStrokes(pages: InkState['pages'], ids: Set<string>): InkState['pages'] {
  const next = { ...pages }
  for (const key of Object.keys(next)) {
    const page = next[Number(key)]
    // Keep the array identity of untouched pages so they don't re-render.
    if (page.some(s => ids.has(s.id))) next[Number(key)] = page.filter(s => !ids.has(s.id))
  }
  return next
}

const idsOf = (strokes: InkStroke[]) => new Set(strokes.map(s => s.id))

export const useInkStore = create<InkState>((set, get) => {
  const isOpen = (bookId: string, userId: string | null) =>
    get().bookId === bookId && get().userId === userId

  const sync = async (bookId: string, userId: string) => {
    try {
      const { added, removedIds } = await inkService.sync(userId, bookId)
      if (!isOpen(bookId, userId)) return
      set(s => ({
        pages: added.length || removedIds.length
          ? withStrokes(withoutStrokes(s.pages, new Set(removedIds)), added)
          : s.pages,
        // An edit made during the sync has its own sync scheduled.
        saveState: syncTimer ? 'saving' : 'saved',
      }))
    } catch (error) {
      console.warn('Ink is stored on this device but not synced yet:', error)
      if (isOpen(bookId, userId)) set({ saveState: 'device-only' })
    }
  }

  const persist = async (edit: Edit) => {
    const { bookId, userId } = get()
    if (!bookId) return
    set({ saveState: 'saving' })
    try {
      await inkService[edit.type](userId, bookId, edit.strokes)
    } catch (error) {
      console.error('Could not store ink on this device:', error)
      if (isOpen(bookId, userId)) set({ saveState: 'failed' })
      return
    }
    if (!isOpen(bookId, userId)) {
      if (userId) void sync(bookId, userId)
      return
    }
    if (!userId) {
      set({ saveState: 'device-only' })
      return
    }
    clearTimeout(syncTimer)
    syncTimer = setTimeout(() => {
      syncTimer = undefined
      void sync(bookId, userId)
    }, SYNC_DELAY)
  }

  const apply = (edit: Edit) => {
    set(s => ({
      pages: edit.type === 'add'
        ? withStrokes(s.pages, edit.strokes)
        : withoutStrokes(s.pages, idsOf(edit.strokes)),
    }))
    void persist(edit)
  }

  const record = (edit: Edit) => {
    set(s => ({ undoStack: [...s.undoStack, edit], redoStack: [] }))
    apply(edit)
  }

  const invert = (edit: Edit): Edit => ({ ...edit, type: edit.type === 'add' ? 'remove' : 'add' })

  if (typeof window !== 'undefined') {
    window.addEventListener('online', () => {
      const { bookId, userId } = get()
      if (bookId && userId) void sync(bookId, userId)
    })
  }

  return {
    bookId: null,
    userId: null,
    pages: {},
    mode: initialMode(),
    tool: 'pen',
    colors: { pen: INK_COLORS[0], highlighter: '#facc15' },
    size: INK_SIZES[1],
    undoStack: [],
    redoStack: [],
    saveState: 'saved',

    async open(bookId, userId) {
      const previous = get()
      if (previous.bookId === bookId && previous.userId === userId) {
        // Reopened: pick up what another device may have written meanwhile.
        if (userId) await sync(bookId, userId)
        return
      }
      if (syncTimer) {
        clearTimeout(syncTimer)
        syncTimer = undefined
        if (previous.bookId && previous.userId) void sync(previous.bookId, previous.userId)
      }
      set({ bookId, userId, pages: {}, undoStack: [], redoStack: [], saveState: userId ? 'saved' : 'device-only' })
      try {
        const strokes = await inkService.loadLocal(userId, bookId)
        if (!isOpen(bookId, userId)) return
        // The user may already be drawing; merge rather than replace.
        set(s => ({ pages: withStrokes(s.pages, strokes) }))
      } catch (error) {
        console.warn('Could not read ink stored on this device:', error)
      }
      if (userId && isOpen(bookId, userId)) await sync(bookId, userId)
    },

    setMode(mode) {
      set({ mode })
      try {
        if (mode === 'off') localStorage.setItem(MODE_KEY, 'off')
        else localStorage.removeItem(MODE_KEY)
      } catch {
        // Private browsing: the choice just isn't remembered.
      }
    },
    setTool: tool => set({ tool }),
    setColor: color => set(s => (
      s.tool === 'eraser'
        ? { tool: 'pen', colors: { ...s.colors, pen: color } }
        : { colors: { ...s.colors, [s.tool]: color } }
    )),
    setSize: size => set({ size }),

    addStroke: stroke => record({ type: 'add', strokes: [stroke] }),
    eraseLive: strokes => set(s => ({ pages: withoutStrokes(s.pages, idsOf(strokes)) })),
    commitErase: strokes => {
      if (strokes.length) record({ type: 'remove', strokes })
    },

    undo() {
      const edit = get().undoStack.slice(-1)[0] as Edit | undefined
      if (!edit) return
      set(s => ({ undoStack: s.undoStack.slice(0, -1), redoStack: [...s.redoStack, edit] }))
      apply(invert(edit))
    },
    redo() {
      const edit = get().redoStack.slice(-1)[0] as Edit | undefined
      if (!edit) return
      set(s => ({ redoStack: s.redoStack.slice(0, -1), undoStack: [...s.undoStack, edit] }))
      apply(edit)
    },
  }
})
