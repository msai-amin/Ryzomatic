import { describe, it, expect, vi } from 'vitest'

vi.mock('../../lib/supabase', () => ({ supabase: null }))

import { planMerge, type InkRecord } from '../../src/services/inkService'

const base = { tool: 'pen' as const, color: '#000', size: 4, points: [[1, 1, 0.5]] as [number, number, number][] }
const local = (id: string, extra: Partial<InkRecord> = {}): InkRecord => ({
  id, pageIndex: 0, docKey: 'u:b', synced: true, deleted: false, createdAt: 0, ...base, ...extra,
})
const remote = (id: string) => ({ id, page_number: 1, created_at: '2026-01-01T00:00:00Z', ...base })

describe('planMerge', () => {
  it('adds strokes drawn on another device', () => {
    const plan = planMerge([], [], [remote('a')])
    expect(plan.add.map(r => r.id)).toEqual(['a'])
  })

  it('removes synced strokes that were erased on another device', () => {
    expect(planMerge([local('a')], [local('a')], []).removeIds).toEqual(['a'])
  })

  it('never removes ink that has not reached the server', () => {
    const unsynced = local('a', { synced: false })
    expect(planMerge([unsynced], [unsynced], []).removeIds).toEqual([])
  })

  it('does not bring back a stroke erased here but not yet on the server', () => {
    const tombstone = local('a', { synced: false, deleted: true })
    expect(planMerge([tombstone], [tombstone], [remote('a')]).add).toEqual([])
  })

  it('keeps a stroke drawn while the fetch was running', () => {
    expect(planMerge([], [local('new', { synced: false })], []).removeIds).toEqual([])
  })
})
