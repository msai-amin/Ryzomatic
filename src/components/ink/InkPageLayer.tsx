/**
 * Handwriting layer for one PDF page.
 *
 * The SVGs never receive pointer events. Input is read in the capture phase on
 * the page element instead, so whatever the ink layer doesn't claim (finger
 * scrolling, text selection, links) keeps working exactly as before.
 */
import React, { memo, useEffect, useLayoutEffect, useMemo, useRef } from 'react'
import type { Plugin } from '@react-pdf-viewer/core'
import { strokeWidth, useInkStore } from '../../store/inkStore'
import {
  eraserHits,
  inkViewport,
  strokePath,
  toPageUnits,
  type InkPoint,
  type InkStroke,
  type PageBox,
} from '../../utils/inkGeometry'

const NO_STROKES: InkStroke[] = []
const ERASER_RADIUS = 8
const PEN_ERASER_BUTTON = 32
const HIGHLIGHTER_OPACITY = 0.4

interface Gesture {
  pointerId: number
  erasing: boolean
  stroke: InkStroke
  erased: InkStroke[]
}

interface InkPageLayerProps extends PageBox {
  pageIndex: number
}

const StrokePath = memo(({ stroke }: { stroke: InkStroke }) => {
  const d = useMemo(() => strokePath(stroke), [stroke])
  return (
    <path
      d={d}
      fill={stroke.color}
      fillOpacity={stroke.tool === 'highlighter' ? HIGHLIGHTER_OPACITY : 1}
      data-ink-stroke={stroke.id}
    />
  )
})
StrokePath.displayName = 'StrokePath'

export const InkPageLayer: React.FC<InkPageLayerProps> = ({ pageIndex, width, height, rotation }) => {
  const strokes = useInkStore(s => s.pages[pageIndex] ?? NO_STROKES)
  const rootRef = useRef<HTMLDivElement>(null)
  const livePenRef = useRef<SVGPathElement>(null)
  const liveHighlighterRef = useRef<SVGPathElement>(null)
  const { viewBox, transform } = inkViewport({ width, height, rotation })

  const clearLive = () => {
    livePenRef.current?.setAttribute('d', '')
    liveHighlighterRef.current?.setAttribute('d', '')
  }

  // The finished stroke replaces the live one in the same frame.
  useLayoutEffect(clearLive, [strokes])

  useEffect(() => {
    const page = rootRef.current?.parentElement
    if (!page) return
    const ink = useInkStore
    let gesture: Gesture | null = null
    let frame = 0

    const drawLive = () => {
      frame = 0
      if (!gesture || gesture.erasing) return
      const { stroke } = gesture
      const path = stroke.tool === 'pen' ? livePenRef.current : liveHighlighterRef.current
      path?.setAttribute('fill', stroke.color)
      path?.setAttribute('d', strokePath(stroke, false))
    }

    const readPoint = (e: PointerEvent, rect: DOMRect): InkPoint => {
      const [x, y] = toPageUnits(e.clientX - rect.left, e.clientY - rect.top, {
        width: rect.width,
        height: rect.height,
        rotation,
      })
      // A mouse always reports 0.5; some styluses report 0 on contact.
      return [x, y, Math.round((e.pressure || 0.5) * 100) / 100]
    }

    const extend = (e: PointerEvent) => {
      if (!gesture) return
      const rect = page.getBoundingClientRect()
      const coalesced = e.getCoalescedEvents?.() ?? []
      for (const sample of coalesced.length ? coalesced : [e]) {
        const point = readPoint(sample, rect)
        const { points } = gesture.stroke
        const last = points[points.length - 1]
        if (last && last[0] === point[0] && last[1] === point[1]) continue
        points.push(point)
        if (gesture.erasing) erase(last ?? point, point)
      }
      if (!gesture.erasing && !frame) frame = requestAnimationFrame(drawLive)
    }

    const erase = (from: InkPoint, to: InkPoint) => {
      const hits = (ink.getState().pages[pageIndex] ?? NO_STROKES).filter(s =>
        eraserHits(s, [from[0], from[1]], [to[0], to[1]], ERASER_RADIUS))
      if (!hits.length) return
      gesture?.erased.push(...hits)
      ink.getState().eraseLive(hits)
    }

    const claim = (e: Event) => {
      if (e.cancelable) e.preventDefault()
      e.stopPropagation()
    }

    const onDown = (e: PointerEvent) => {
      if (gesture) {
        // A palm or second finger while writing must not scroll or select.
        if (e.pointerId !== gesture.pointerId) claim(e)
        return
      }
      const { mode, tool, colors, size, setMode } = ink.getState()
      const isPen = e.pointerType === 'pen'
      const draws = isPen ? mode !== 'off' : e.pointerType === 'mouse' && mode === 'on' && e.button === 0
      if (!draws) return
      // Controls that sit on the page, such as the highlight popover, stay usable.
      if ((e.target as Element).closest?.('button, input, textarea, select')) return

      claim(e)
      if (isPen && mode === 'auto') setMode('on')
      window.getSelection()?.removeAllRanges()
      const inkTool = tool === 'eraser' ? 'pen' : tool
      gesture = {
        pointerId: e.pointerId,
        erasing: tool === 'eraser' || (e.buttons & PEN_ERASER_BUTTON) !== 0,
        erased: [],
        stroke: {
          id: crypto.randomUUID(),
          pageIndex,
          tool: inkTool,
          color: colors[inkTool],
          size: strokeWidth(inkTool, size),
          points: [],
          createdAt: Date.now(),
        },
      }
      try {
        page.setPointerCapture(e.pointerId)
      } catch {
        // The pointer is already gone; the stroke ends with its next event.
      }
      extend(e)
    }

    const onMove = (e: PointerEvent) => {
      if (e.pointerId !== gesture?.pointerId) return
      claim(e)
      extend(e)
    }

    const finish = () => {
      if (!gesture) return
      const { erasing, erased, stroke } = gesture
      gesture = null
      if (frame) cancelAnimationFrame(frame)
      frame = 0
      if (erasing) ink.getState().commitErase(erased)
      else if (stroke.points.length) ink.getState().addStroke(stroke)
    }

    const onEnd = (e: PointerEvent) => {
      if (e.pointerId !== gesture?.pointerId) return
      claim(e)
      finish()
    }

    // Safari decides on scrolling, text selection and Scribble from touch events,
    // not pointer events. Without cancelling touchmove as well, Scribble swallows
    // quick strokes (https://bugs.webkit.org/show_bug.cgi?id=217430).
    const onTouch = (e: TouchEvent) => {
      if (gesture) claim(e)
    }
    const whileDrawing = (e: Event) => {
      if (gesture) claim(e)
    }

    const capture = { capture: true }
    const blocking = { capture: true, passive: false }
    page.addEventListener('pointerdown', onDown, capture)
    page.addEventListener('pointermove', onMove, capture)
    page.addEventListener('pointerup', onEnd, capture)
    page.addEventListener('pointercancel', onEnd, capture)
    page.addEventListener('touchstart', onTouch, blocking)
    page.addEventListener('touchmove', onTouch, blocking)
    page.addEventListener('mousedown', whileDrawing, capture)
    page.addEventListener('selectstart', whileDrawing, capture)
    page.addEventListener('contextmenu', whileDrawing, capture)
    return () => {
      finish()
      page.removeEventListener('pointerdown', onDown, capture)
      page.removeEventListener('pointermove', onMove, capture)
      page.removeEventListener('pointerup', onEnd, capture)
      page.removeEventListener('pointercancel', onEnd, capture)
      page.removeEventListener('touchstart', onTouch, blocking)
      page.removeEventListener('touchmove', onTouch, blocking)
      page.removeEventListener('mousedown', whileDrawing, capture)
      page.removeEventListener('selectstart', whileDrawing, capture)
      page.removeEventListener('contextmenu', whileDrawing, capture)
    }
  }, [pageIndex, rotation])

  const svg = { viewBox, width, height, 'aria-hidden': true }
  return (
    <div ref={rootRef} className="ink-layer" data-testid={`ink-layer-${pageIndex}`}>
      <svg {...svg} className="ink-layer__highlighter">
        <g transform={transform}>
          {strokes.filter(s => s.tool === 'highlighter').map(s => <StrokePath key={s.id} stroke={s} />)}
          <path ref={liveHighlighterRef} fillOpacity={HIGHLIGHTER_OPACITY} />
        </g>
      </svg>
      <svg {...svg} className="ink-layer__pen">
        <g transform={transform}>
          {strokes.filter(s => s.tool === 'pen').map(s => <StrokePath key={s.id} stroke={s} />)}
          <path ref={livePenRef} />
        </g>
      </svg>
    </div>
  )
}

/** Adds the ink layer to every page. Stateless, so one instance serves the app. */
export const inkPlugin: Plugin = {
  renderPageLayer: ({ pageIndex, width, height, rotation }) => (
    <InkPageLayer pageIndex={pageIndex} width={width} height={height} rotation={rotation} />
  ),
}
