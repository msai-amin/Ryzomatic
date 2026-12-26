import { describe, it, expect } from 'vitest'
import {
  eraserHits, inkViewport, pageUnits, strokePath, toPageUnits, type InkStroke,
} from '../../src/utils/inkGeometry'

const stroke = (points: InkStroke['points'], extra: Partial<InkStroke> = {}): InkStroke => ({
  id: 's', pageIndex: 0, tool: 'pen', color: '#000', size: 4, points, createdAt: 0, ...extra,
})

/** Apply the SVG transform, then scale from viewBox units back to px. */
function toScreen([x, y]: [number, number], box: { width: number; height: number; rotation: number }) {
  const { viewBox, transform } = inkViewport(box)
  const [a, b, c, d, e, f] = transform.match(/-?[\d.]+/g)!.map(Number)
  const k = box.width / Number(viewBox.split(' ')[2])
  return [(a * x + c * y + e) * k, (b * x + d * y + f) * k]
}

describe('page units', () => {
  it.each([0, 90, 180, 270, -90, 360])('draws ink back where it was written at %i degrees', rotation => {
    const sideways = Math.abs(rotation) % 180 === 90
    const box = { width: sideways ? 800 : 600, height: sideways ? 600 : 800, rotation }
    const [px, py] = toScreen(toPageUnits(120, 340, box), box)
    expect(px).toBeCloseTo(120, 0)
    expect(py).toBeCloseTo(340, 0)
  })

  it('gives the same spot the same coordinates at any zoom', () => {
    expect(toPageUnits(60, 80, { width: 600, height: 800, rotation: 0 }))
      .toEqual(toPageUnits(150, 200, { width: 1500, height: 2000, rotation: 0 }))
  })

  it('maps the same paper position to the same coordinates when rotated', () => {
    // Paper position (60, 80) on a 600x800 page appears at (800 - 80, 60) after 90 degrees clockwise.
    expect(toPageUnits(720, 60, { width: 800, height: 600, rotation: 90 }))
      .toEqual(toPageUnits(60, 80, { width: 600, height: 800, rotation: 0 }))
  })

  it('keeps strokes that run off the page on its edge', () => {
    expect(toPageUnits(-50, 9999, { width: 600, height: 800, rotation: 0 }))
      .toEqual([0, Math.round(pageUnits({ width: 600, height: 800, rotation: 0 }).height * 10) / 10])
  })
})

describe('strokePath', () => {
  const height = (pressure: number, tool: InkStroke['tool']) => {
    const points = Array.from({ length: 20 }, (_, i) => [i * 10, 100, pressure] as [number, number, number])
    const ys = strokePath(stroke(points, { tool, size: 20 })).match(/-?[\d.]+/g)!.map(Number).filter((_, i) => i % 2)
    return Math.max(...ys) - Math.min(...ys)
  }

  it('makes the pen wider when pressed harder, but not the highlighter', () => {
    expect(height(0.9, 'pen')).toBeGreaterThan(height(0.2, 'pen') * 1.5)
    expect(height(0.9, 'highlighter')).toBeCloseTo(height(0.2, 'highlighter'), 1)
  })

  it('draws a dot for a single tap', () => {
    expect(strokePath(stroke([[10, 10, 0.5]]))).toMatch(/^M.*Z$/)
  })
})

describe('eraserHits', () => {
  const line = stroke([[0, 0, 0.5], [100, 0, 0.5]])
  it('hits when a fast sweep jumps across the line between samples', () => {
    expect(eraserHits(line, [50, -40], [50, 40], 5)).toBe(true)
  })
  it('misses nearby ink outside its radius', () => {
    expect(eraserHits(line, [50, 20], [60, 20], 5)).toBe(false)
  })
  it('hits a dot', () => {
    expect(eraserHits(stroke([[10, 10, 0.5]]), [12, 10], [12, 10], 5)).toBe(true)
  })
})
