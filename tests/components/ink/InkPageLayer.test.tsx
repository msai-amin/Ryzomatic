import { beforeEach, describe, it, expect, vi } from 'vitest'
import { act, render, screen } from '@testing-library/react'

vi.mock('../../../src/services/inkService', () => ({
  inkService: {
    loadLocal: vi.fn().mockResolvedValue([]),
    add: vi.fn().mockResolvedValue(undefined),
    remove: vi.fn().mockResolvedValue(undefined),
    sync: vi.fn().mockResolvedValue({ added: [], removedIds: [] }),
  },
}))

import { InkPageLayer } from '../../../src/components/ink/InkPageLayer'
import { InkPalette } from '../../../src/components/ink/InkPalette'
import { useInkStore } from '../../../src/store/inkStore'

/** jsdom has no PointerEvent, so build one from a MouseEvent. */
async function pointer(target: Element, type: string, x: number, y: number, pointerType = 'pen') {
  const event = new MouseEvent(type, { bubbles: true, cancelable: true, clientX: x, clientY: y })
  Object.assign(event, { pointerId: 1, pointerType, pressure: 0.6 })
  await act(async () => { target.dispatchEvent(event) })
  return event
}

async function drag(target: Element, pointerType = 'pen') {
  const down = await pointer(target, 'pointerdown', 10, 10, pointerType)
  await pointer(target, 'pointermove', 60, 60, pointerType)
  await pointer(target, 'pointerup', 60, 60, pointerType)
  return down
}

const strokes = () => useInkStore.getState().pages[0] ?? []

describe('InkPageLayer', () => {
  let page: HTMLElement
  beforeEach(() => {
    localStorage.clear()
    useInkStore.setState({
      bookId: 'book', userId: null, pages: {}, mode: 'auto', tool: 'pen', undoStack: [], redoStack: [],
    })
    render(
      <>
        <div data-testid="page"><span>text</span><InkPageLayer pageIndex={0} width={600} height={800} rotation={0} /></div>
        <InkPalette />
      </>
    )
    page = screen.getByTestId('page')
    page.getBoundingClientRect = () => ({ left: 0, top: 0, width: 600, height: 800 }) as DOMRect
  })

  it('draws with the pen straight away and shows the palette', async () => {
    expect((await drag(page)).defaultPrevented).toBe(true)
    expect(strokes()).toHaveLength(1)
    expect(document.querySelectorAll('[data-ink-stroke]')).toHaveLength(1)
    expect(screen.getByTestId('ink-palette')).toBeInTheDocument()
  })

  it('leaves fingers alone so they can scroll', async () => {
    await act(async () => useInkStore.getState().setMode('on'))
    expect((await drag(page, 'touch')).defaultPrevented).toBe(false)
    expect(strokes()).toHaveLength(0)
  })

  it('lets the mouse select text until pen mode is turned on', async () => {
    expect((await drag(page, 'mouse')).defaultPrevented).toBe(false)
    await act(async () => useInkStore.getState().setMode('on'))
    await drag(page, 'mouse')
    expect(strokes()).toHaveLength(1)
  })

  it('gives the pen back to text selection when pen mode is off, and remembers it', async () => {
    await act(async () => useInkStore.getState().setMode('off'))
    expect((await drag(page)).defaultPrevented).toBe(false)
    expect(strokes()).toHaveLength(0)
    expect(localStorage.getItem('ink_mode')).toBe('off')
  })

  it('erases a stroke, and undo and redo cover both edits', async () => {
    await drag(page)
    await act(async () => useInkStore.getState().setTool('eraser'))
    await drag(page)
    expect(strokes()).toHaveLength(0)
    await act(async () => useInkStore.getState().undo())
    expect(strokes()).toHaveLength(1)
    await act(async () => useInkStore.getState().undo())
    expect(strokes()).toHaveLength(0)
    await act(async () => useInkStore.getState().redo())
    expect(strokes()).toHaveLength(1)
  })
})
