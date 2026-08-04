# CranKuro

A Kakuro game for the Playdate console. Every run of white cells adds up to
its clue, and a digit appears only once per run. The crank drives the
combination book: flip cards showing every digit set that still fits a run,
and stamp one into your notes. Nine lessons teach the eight solving
techniques, drills track mastery, and hints explain before they answer.

All 500 puzzles are generated offline and machine-checked to have exactly
one solution, reachable with the taught techniques alone.

## Building

```
cd CranKuro && pdc source CranKuro.pdx
open CranKuro.pdx
```

Needs the Playdate SDK (`pdc` on PATH or at /usr/local/bin/pdc).

## Puzzle pipeline

Puzzles ship as solution grids only; runs are derived at load. The pipeline
proves the derivation is lossless and every puzzle solvable without guessing:

```
swiftc -O -o tools/kakuro-export <engine>/Engine/*.swift \
    <engine>/Teaching/PracticeDrills.swift tools/export.swift
tools/kakuro-export export/
python3 tools/convert_puzzles.py   # writes source/puzzles.lua + tests/traces.lua
```

## Tests

```
lua tests/test_solver.lua   # replays every shipped puzzle's solver trace
lua tests/test_game.lua     # drives the controller headlessly
```

The solver test is the important one: the Lua solver is a port of the Swift
engine's technique solver, and the trace replay proves the two agree step for
step on every shipped board. If it fails, hints have diverged from the
difficulty grading the puzzles were shipped with.

## License

MIT. See LICENSE.
