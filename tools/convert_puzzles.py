#!/usr/bin/env python3
"""Convert kakuro-export JSON into source/puzzles.lua and tests/traces.lua.

Validates every puzzle before emitting:
  - the technique solver finished it (solved == true, complete trace)
  - run sums match the solution digits, with no repeats in a run
  - run cells are contiguous so the compact Lua encoding is lossless
  - every white cell belongs to exactly one across and one down run

Exits non-zero on any failure. Both outputs are GENERATED - never hand-edit.
Coordinates convert from the exporter's 0-indexed [row, col] to 1-indexed.
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXPORT = ROOT / "export"

TECHNIQUES = [
    "duplicateInRun", "magicBlock", "crossReference", "minMaxBounds",
    "nakedSingle", "hiddenSingle", "combinationReduction", "surplusDeficit",
]


def fail(msg):
    print(f"convert_puzzles: FAIL: {msg}", file=sys.stderr)
    sys.exit(1)


def digits_of(mask):
    return [d for d in range(1, 10) if mask & (1 << d)]


def derive_runs(grid):
    """Reproduce KakuroBuilder.swift's run derivation from a solution grid:
    across runs row-major, then down runs column-major; maximal strips of >= 2
    white cells; id = insertion order; clue cell = the cell before the strip.
    Board.load performs the same scan in Lua; the assert in validate() is the
    proof both match the Swift engine's run ids that all traces refer to."""
    rows, cols = len(grid), len(grid[0])
    runs = []

    def white(r, c):
        return grid[r][c] != "#"

    for r in range(rows):
        c = 0
        while c < cols:
            if white(r, c):
                start = c
                cells = []
                while c < cols and white(r, c):
                    cells.append([r, c])
                    c += 1
                if len(cells) >= 2:
                    runs.append({
                        "id": len(runs), "orientation": "across",
                        "sum": sum(int(grid[rr][cc]) for rr, cc in cells),
                        "cells": cells, "clue": [r, start - 1],
                    })
            else:
                c += 1
    for c in range(cols):
        r = 0
        while r < rows:
            if white(r, c):
                start = r
                cells = []
                while r < rows and white(r, c):
                    cells.append([r, c])
                    r += 1
                if len(cells) >= 2:
                    runs.append({
                        "id": len(runs), "orientation": "down",
                        "sum": sum(int(grid[rr][cc]) for rr, cc in cells),
                        "cells": cells, "clue": [start - 1, c],
                    })
            else:
                r += 1
    return runs


def validate(p):
    pid, rows, cols, grid = p["id"], p["rows"], p["cols"], p["grid"]
    if not p["solved"]:
        fail(f"{pid}: not solved by LogicalSolver - incomplete trace")
    if len(grid) != rows or any(len(row) != cols for row in grid):
        fail(f"{pid}: grid shape mismatch")
    for row in grid:
        for ch in row:
            if ch != "#" and ch not in "123456789":
                fail(f"{pid}: bad grid char {ch!r}")

    covered = {}  # (r, c) -> set of orientations
    for run in p["runs"]:
        cells = run["cells"]
        r0, c0 = cells[0]
        for i, (r, c) in enumerate(cells):
            expect = (r0, c0 + i) if run["orientation"] == "across" else (r0 + i, c0)
            if (r, c) != expect:
                fail(f"{pid}: run {run['id']} cells not contiguous")
            covered.setdefault((r, c), set()).add(run["orientation"])
        solution = [int(grid[r][c]) for r, c in cells]
        if any(grid[r][c] == "#" for r, c in cells):
            fail(f"{pid}: run {run['id']} crosses a non-white cell")
        if sum(solution) != run["sum"]:
            fail(f"{pid}: run {run['id']} sum {run['sum']} != solution {sum(solution)}")
        if len(set(solution)) != len(solution):
            fail(f"{pid}: run {run['id']} repeats a digit")

    for r in range(rows):
        for c in range(cols):
            if grid[r][c] != "#" and covered.get((r, c)) != {"across", "down"}:
                fail(f"{pid}: white cell ({r},{c}) not in exactly one across + one down run")

    for step in p["trace"]:
        if step["technique"] not in TECHNIQUES:
            fail(f"{pid}: unknown technique {step['technique']}")

    # The Lua game derives runs from the grid alone; prove that derivation
    # reproduces the Swift engine's runs exactly (ids, order, cells, sums,
    # clue cells) so the grid-only encoding is lossless.
    derived = derive_runs(grid)
    exported = [{"id": r["id"], "orientation": r["orientation"], "sum": r["sum"],
                 "cells": [list(cell) for cell in r["cells"]], "clue": list(r["clue"])}
                for r in p["runs"]]
    if derived != exported:
        fail(f"{pid}: derived runs differ from Swift export - "
             f"grid-only encoding would be lossy")


def lua_puzzle(p, indent="    "):
    # Grid-only: runs are derived at load by Board.load (proved lossless by
    # the derive_runs assert in validate()).
    grid = "".join(p["grid"][r][c] for r in range(p["rows"]) for c in range(p["cols"]))
    return (f'{indent}{{ id = "{p["id"]}", size = "{p["size"]}", '
            f'difficulty = "{p["difficulty"]}", rows = {p["rows"]}, cols = {p["cols"]},\n'
            f'{indent}  grid = "{grid}" }}')


def lua_trace_step(step):
    def triples(items):
        return ",".join(f"{{{r + 1},{c + 1},{v}}}" for r, c, v in items)

    def pairs(items):
        return ",".join(f"{{{r + 1},{c + 1}}}" for r, c in items)

    runs = ",".join(str(i) for i in step["runs"])
    return (f'{{t="{step["technique"]}",'
            f'p={{{triples(step["placements"])}}},'
            f'e={{{triples(step["eliminations"])}}},'
            f'f={{{pairs(step["focus"])}}},'
            f'ri={{{runs}}}}}')


def main():
    puzzles = json.loads((EXPORT / "puzzles.json").read_text())
    drills = json.loads((EXPORT / "drills.json").read_text())
    tutorials = json.loads((EXPORT / "tutorials.json").read_text())

    for p in puzzles + drills + tutorials:
        validate(p)

    # Baked drill boards repeat across variants (the exporter wraps); dedupe.
    unique_drills, seen = [], set()
    for p in drills:
        key = "".join("".join(row) for row in p["grid"])
        if key not in seen:
            seen.add(key)
            unique_drills.append(p)

    # source/puzzles.lua - game data, ordered by size then actual difficulty.
    band_order = {"easy": 0, "medium": 1, "hard": 2}
    size_order = {"small": 0, "medium": 1, "large": 2}
    ordered = sorted(puzzles, key=lambda p: (size_order[p["size"]],
                                             band_order[p["difficulty"]], p["id"]))
    out = ["-- GENERATED by tools/convert_puzzles.py - do not edit.",
           "-- Source of truth: tools/export.swift over the Just Kakuro engine.",
           "Puzzles = {", "  freeplay = {"]
    out.extend(lua_puzzle(p) + "," for p in ordered)
    out.append("  },")
    out.append("  drills = {")
    for technique in TECHNIQUES:
        mine = [p for p in unique_drills if p["id"].startswith(f"drill-{technique}-")]
        out.append(f"    {technique} = {{")
        out.extend(lua_puzzle(p, "      ") + "," for p in mine)
        out.append("    },")
    out.append("  },")
    out.append("  tutorials = {")
    for p in tutorials:
        short = p["id"].removeprefix("tut-")
        out.append(f"    {short} =")
        out.append(lua_puzzle(p, "    ") + ",")
    out.append("  },")
    out.append("}")
    (ROOT / "source" / "puzzles.lua").write_text("\n".join(out) + "\n")

    # tests/traces.lua - full solver traces for the Lua port verification.
    out = ["-- GENERATED by tools/convert_puzzles.py - do not edit.", "return {"]
    for p in puzzles + unique_drills + tutorials:
        grid = "".join(p["grid"][r][c] for r in range(p["rows"]) for c in range(p["cols"]))
        steps = ",\n      ".join(lua_trace_step(s) for s in p["trace"])
        out.append(
            f'  {{ id = "{p["id"]}", size = "{p["size"]}", '
            f'difficulty = "{p["difficulty"]}", rows = {p["rows"]}, cols = {p["cols"]},\n'
            f'    grid = "{grid}",\n'
            f'    trace = {{\n      {steps},\n    }},\n  }},')
    out.append("}")
    (ROOT / "tests" / "traces.lua").write_text("\n".join(out) + "\n")

    counts = {}
    for p in ordered:
        key = f'{p["size"]}/{p["difficulty"]}'
        counts[key] = counts.get(key, 0) + 1
    print(f"puzzles.lua: {len(ordered)} freeplay {counts}, "
          f"{len(unique_drills)} unique drills, {len(tutorials)} tutorial boards; "
          f"traces.lua: {len(puzzles) + len(unique_drills) + len(tutorials)} traced")


if __name__ == "__main__":
    main()
