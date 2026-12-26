/**
 * Geometry for handwritten ink on PDF pages.
 *
 * Ink is stored in "page units": the page is always INK_UNITS wide in its
 * unrotated orientation and y uses the same scale. Strokes therefore survive
 * zoom, rotation and different screen sizes without being rewritten.
 */
import { getStroke } from 'perfect-freehand'

export const INK_UNITS = 1000

export type InkTool = 'pen' | 'highlighter'

/** [x, y, pressure 0..1], x and y in page units. */
export type InkPoint = [number, number, number]

export interface InkStroke {
  id: string
  pageIndex: number
  tool: InkTool
  color: string
  /** Nominal width in page units. */
  size: number
  points: InkPoint[]
  /** Epoch ms. Later strokes are drawn on top, on every device. */
  createdAt: number
}

export interface PageBox {
  /** Displayed size in px, i.e. after rotation. */
  width: number
  height: number
  rotation: number
}

const quarterTurns = (rotation: number) => (((Math.round(rotation / 90) % 4) + 4) % 4)

/** Unrotated page size in page units. */
export function pageUnits({ width, height, rotation }: PageBox): { width: number; height: number } {
  const [w, h] = quarterTurns(rotation) % 2 ? [height, width] : [width, height]
  return { width: INK_UNITS, height: w > 0 ? (h / w) * INK_UNITS : INK_UNITS }
}

/** Convert a position in the displayed page (px from its top left) to page units. */
export function toPageUnits(px: number, py: number, box: PageBox): [number, number] {
  const { width: w, height: h } = box
  const turns = quarterTurns(box.rotation)
  const x = Math.min(Math.max(px, 0), w)
  const y = Math.min(Math.max(py, 0), h)
  const unrotated: [number, number] =
    turns === 1 ? [y, w - x] : turns === 2 ? [w - x, h - y] : turns === 3 ? [h - y, x] : [x, y]
  const k = INK_UNITS / (turns % 2 ? h : w)
  return [round(unrotated[0] * k), round(unrotated[1] * k)]
}

/** SVG viewBox and group transform that draw page units onto the displayed page. */
export function inkViewport(box: PageBox): { viewBox: string; transform: string } {
  const { width: W, height: H } = pageUnits(box)
  switch (quarterTurns(box.rotation)) {
    case 1:
      return { viewBox: `0 0 ${H} ${W}`, transform: `matrix(0 1 -1 0 ${H} 0)` }
    case 2:
      return { viewBox: `0 0 ${W} ${H}`, transform: `matrix(-1 0 0 -1 ${W} ${H})` }
    case 3:
      return { viewBox: `0 0 ${H} ${W}`, transform: `matrix(0 -1 1 0 0 ${W})` }
    default:
      return { viewBox: `0 0 ${W} ${H}`, transform: 'matrix(1 0 0 1 0 0)' }
  }
}

/** Filled SVG outline for a stroke; pen strokes get wider with pressure. */
export function strokePath(
  stroke: Pick<InkStroke, 'tool' | 'size' | 'points'>,
  complete = true
): string {
  const outline = getStroke(stroke.points, {
    size: stroke.size,
    thinning: stroke.tool === 'pen' ? 0.6 : 0,
    smoothing: 0.5,
    streamline: 0.35,
    simulatePressure: false,
    last: complete,
  })
  if (outline.length === 0) return ''

  let d = `M${round(outline[0][0])} ${round(outline[0][1])}Q`
  for (let i = 0; i < outline.length; i++) {
    const [x0, y0] = outline[i]
    const [x1, y1] = outline[(i + 1) % outline.length]
    d += `${round(x0)} ${round(y0)} ${round((x0 + x1) / 2)} ${round((y0 + y1) / 2)} `
  }
  return `${d}Z`
}

/** Does moving the eraser from `a` to `b` touch the stroke? */
export function eraserHits(
  stroke: InkStroke,
  a: [number, number],
  b: [number, number],
  radius: number
): boolean {
  const reach = radius + stroke.size / 2
  const { points } = stroke
  if (points.length === 1) return pointToSegment(points[0], a, b) <= reach
  for (let i = 1; i < points.length; i++) {
    if (segmentDistance(points[i - 1], points[i], a, b) <= reach) return true
  }
  return false
}

type XY = readonly [number, number, ...number[]]

function segmentDistance(p1: XY, p2: XY, q1: XY, q2: XY): number {
  if (segmentsCross(p1, p2, q1, q2)) return 0
  return Math.min(
    pointToSegment(p1, q1, q2),
    pointToSegment(p2, q1, q2),
    pointToSegment(q1, p1, p2),
    pointToSegment(q2, p1, p2)
  )
}

function segmentsCross(p1: XY, p2: XY, q1: XY, q2: XY): boolean {
  const side = (a: XY, b: XY, c: XY) =>
    (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
  return (
    side(p1, p2, q1) * side(p1, p2, q2) < 0 &&
    side(q1, q2, p1) * side(q1, q2, p2) < 0
  )
}

function pointToSegment(p: XY, a: XY, b: XY): number {
  const dx = b[0] - a[0]
  const dy = b[1] - a[1]
  const len2 = dx * dx + dy * dy
  const t = len2 === 0 ? 0 : Math.min(1, Math.max(0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / len2))
  return Math.hypot(p[0] - (a[0] + t * dx), p[1] - (a[1] + t * dy))
}

function round(n: number): number {
  return Math.round(n * 10) / 10
}
