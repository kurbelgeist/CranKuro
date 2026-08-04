import Foundation

// Exports Free Play puzzles and practice drills from the Just Kakuro engine
// (compiled unmodified from ../ios/kakuro) as JSON for convert_puzzles.py.
// Every puzzle carries its full LogicalSolver trace so the Lua solver port can
// be verified step-for-step.
//
// Build & run (from CranKuro/CranKuro):
//   swiftc -O -o tools/kakuro-export \
//     ~/work/areas/ios/kakuro/Kakuro/Engine/*.swift \
//     ~/work/areas/ios/kakuro/Kakuro/Teaching/PracticeDrills.swift \
//     tools/export.swift
//   tools/kakuro-export export/

struct RunExport: Codable {
    let id: Int
    let orientation: String
    let sum: Int
    let cells: [[Int]]   // [row, col], 0-indexed
    let clue: [Int]      // clue cell [row, col]
}

struct TraceStep: Codable {
    let technique: String
    let placements: [[Int]]    // [row, col, digit]
    let eliminations: [[Int]]  // [row, col, digitsMask]
    let focus: [[Int]]         // [row, col]
    let runs: [Int]
}

struct PuzzleExport: Codable {
    let id: String
    let size: String
    let requested: String
    let difficulty: String
    let score: Int
    let seed: UInt64
    let rows: Int
    let cols: Int
    let grid: [[String]]       // "#" non-white, "1".."9" white solution
    let runs: [RunExport]
    let trace: [TraceStep]
    let solved: Bool
    let profile: [String: Int]
}

func techniqueName(_ t: Technique) -> String { String(describing: t) }

func exportPuzzle(id: String, size: BoardSize, requested: Difficulty,
                  seed: UInt64, generated: GeneratedPuzzle) -> PuzzleExport {
    let puzzle = generated.puzzle
    let solve = LogicalSolver.solve(puzzle)
    let score = DifficultyRater.score(profile: solve.histogram, solved: solve.solved)

    var grid: [[String]] = []
    for r in 0..<puzzle.rows {
        var row: [String] = []
        for c in 0..<puzzle.cols {
            if case .white(let digit) = puzzle.cells[r][c] {
                row.append(String(digit))
            } else {
                row.append("#")
            }
        }
        grid.append(row)
    }

    let runs = puzzle.runs.map { run in
        RunExport(id: run.id,
                  orientation: run.orientation.rawValue,
                  sum: run.sum,
                  cells: run.cells.map { [$0.row, $0.col] },
                  clue: [run.clueCell.row, run.clueCell.col])
    }

    let trace = solve.trace.map { step in
        TraceStep(technique: techniqueName(step.technique),
                  placements: step.placements.map { [$0.position.row, $0.position.col, $0.digit] },
                  eliminations: step.eliminations.map { [$0.position.row, $0.position.col, Int($0.digits)] },
                  focus: step.focusCells.map { [$0.row, $0.col] },
                  runs: step.involvedRuns)
    }

    var profile: [String: Int] = [:]
    for (technique, count) in solve.histogram {
        profile[techniqueName(technique)] = count
    }

    return PuzzleExport(id: id, size: size.rawValue, requested: requested.rawValue,
                        difficulty: generated.difficulty.rawValue, score: score,
                        seed: seed, rows: puzzle.rows, cols: puzzle.cols,
                        grid: grid, runs: runs, trace: trace,
                        solved: solve.solved, profile: profile)
}

@main
struct Export {
    static func main() throws {
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "export"
        try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]

        // MARK: Free Play packs. Fixed seeds keep the output reproducible.
        let spec: [(BoardSize, Difficulty, Int)] = [
            (.small, .easy, 80), (.small, .medium, 80), (.small, .hard, 40),
            (.medium, .easy, 100), (.medium, .medium, 120), (.medium, .hard, 80),
        ]
        var puzzles: [PuzzleExport] = []
        var index = 0
        for (size, difficulty, count) in spec {
            for _ in 0..<count {
                let seed = 0xCA4C_0000 &+ UInt64(index) &* 7919
                let generated = KakuroGenerator.generate(
                    .init(size: size, difficulty: difficulty, seed: seed))
                let id = String(format: "fp-%03d", index)
                let export = exportPuzzle(id: id, size: size, requested: difficulty,
                                          seed: seed, generated: generated)
                puzzles.append(export)
                FileHandle.standardError.write(Data(
                    "\(id) \(size.rawValue)/\(difficulty.rawValue) -> \(export.difficulty) score \(export.score) solved \(export.solved)\n".utf8))
                index += 1
            }
        }
        try encoder.encode(puzzles).write(to: URL(fileURLWithPath: "\(outDir)/puzzles.json"))

        // MARK: Practice drills, three variants per technique.
        var drills: [PuzzleExport] = []
        for technique in Technique.allCases {
            for variant in 0..<UInt64(3) {
                let generated = PracticeDrills.drillPuzzle(for: technique, variant: variant)
                let id = "drill-\(techniqueName(technique))-\(variant)"
                let export = exportPuzzle(id: id, size: .small, requested: generated.difficulty.rawValue == "easy" ? .easy : generated.difficulty,
                                          seed: variant, generated: generated)
                drills.append(export)
                FileHandle.standardError.write(Data(
                    "\(id) -> \(export.difficulty) profile \(export.profile)\n".utf8))
            }
        }
        try encoder.encode(drills).write(to: URL(fileURLWithPath: "\(outDir)/drills.json"))

        // MARK: Tutorial fixture boards (TutorialPuzzles.swift grids, verbatim).
        let fixtures: [(String, [[Int?]])] = [
            ("rules", [[nil, nil, nil],
                       [nil, 1, 2],
                       [nil, 3, 5]]),
            ("norepeat", [[nil, nil, nil, nil],
                          [nil, 1, 2, 3],
                          [nil, 3, 9, 7]]),
            ("magic", [[nil, nil, nil, nil],
                       [nil, 9, 8, nil],
                       [nil, 7, 9, 8],
                       [nil, nil, 6, 9]]),
            ("cross", [[nil, nil, nil],
                       [nil, 3, 9],
                       [nil, 5, 1]]),
        ]
        var tutorials: [PuzzleExport] = []
        for (id, grid) in fixtures {
            let puzzle = KakuroBuilder.puzzle(fromSolutionGrid: grid)
            let solve = LogicalSolver.solve(puzzle)
            let score = DifficultyRater.score(profile: solve.histogram, solved: solve.solved)
            let generated = GeneratedPuzzle(
                puzzle: puzzle,
                difficulty: DifficultyRater.band(forScore: score, size: .small),
                techniqueProfile: solve.histogram)
            tutorials.append(exportPuzzle(id: "tut-\(id)", size: .small, requested: .easy,
                                          seed: 0, generated: generated))
        }
        try encoder.encode(tutorials).write(to: URL(fileURLWithPath: "\(outDir)/tutorials.json"))

        FileHandle.standardError.write(Data(
            "wrote \(puzzles.count) puzzles, \(drills.count) drills, \(tutorials.count) tutorial boards to \(outDir)/\n".utf8))
    }
}
