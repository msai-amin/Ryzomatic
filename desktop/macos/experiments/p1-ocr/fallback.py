"""Admit missing tables only. No labels, mutation of native cells or gap filling."""


def extent(grid):
    boxes = [cell["box"] for row in grid for cell in row if cell]
    if not boxes:
        return None
    return (min(b[0] for b in boxes), min(b[1] for b in boxes),
            max(b[2] for b in boxes), max(b[3] for b in boxes))


def intersects(a, b):
    return a[0] < b[2] and a[2] > b[0] and a[1] < b[3] and a[3] > b[1]


def additions(native, proposed, detections):
    occupied = [extent(grid) for grid in native]
    if None in occupied:
        return []
    candidates = []
    for grid, detection in zip(proposed, detections, strict=True):
        cells = extent(grid)
        if not cells:
            continue
        bounds = (min(cells[0], detection[0]), min(cells[1], detection[1]),
                  max(cells[2], detection[2]), max(cells[3], detection[3]))
        if any(intersects(bounds, b) for b in occupied):
            continue
        # Require two rows supported by at least two of the same columns.
        rows = [{i for i, cell in enumerate(row) if cell} for row in grid]
        if not any(len(a & b) >= 2 for i, a in enumerate(rows) for b in rows[:i]):
            continue
        candidates.append((grid, bounds))
    # Refuse both sides of a conflict instead of choosing by detection order.
    return [grid for i, (grid, box) in enumerate(candidates)
            if not any(i != j and intersects(box, other) for j, (_, other) in enumerate(candidates))]
