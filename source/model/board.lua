-- Kakuro puzzle decoding and player board state.
-- Grids are flat and row-major, 1-indexed: index = c + (r - 1) * cols
-- (the KranKross convention -- deliberately not CranKen's nested grid[x][y]).
-- Defines the global `Board`.

local B = {}
Board = B

-- Decode a puzzle definition from puzzles.lua into a runtime puzzle.
--
-- Returns:
--   rows, cols
--   white     -- array of cell indexes in row-major order
--   isWhite   -- [idx] = true
--   solution  -- [idx] = digit
--   runs      -- array in export order; each { id (exported, 0-based), o = "a"|"d",
--                sum, cells = {idx...}, clue = idx }
--   runIndex  -- [idx] = { across = run, down = run } (run tables, not ids)
function B.load(def)
    local cols = def.cols
    local function at(r, c)
        return c + (r - 1) * cols
    end

    local p = {
        id = def.id,
        size = def.size,
        difficulty = def.difficulty,
        rows = def.rows,
        cols = cols,
        white = {},
        isWhite = {},
        solution = {},
        runs = {},
        runIndex = {},
    }

    for r = 1, def.rows do
        for c = 1, cols do
            local ch = def.grid:sub(at(r, c), at(r, c))
            if ch ~= "#" then
                local idx = at(r, c)
                p.white[#p.white + 1] = idx
                p.isWhite[idx] = true
                p.solution[idx] = tonumber(ch)
            end
        end
    end

    -- Derive runs from the grid: across runs row-major, then down runs
    -- column-major, maximal strips of >= 2 white cells, clue = the cell
    -- before the strip. This mirrors KakuroBuilder.swift exactly, and
    -- convert_puzzles.py asserts the match against the Swift export for
    -- every shipped puzzle -- run ids here are the ids the traces use.
    local function addRun(o, cells, clue)
        if #cells < 2 then
            return
        end
        local sum = 0
        for _, idx in ipairs(cells) do
            sum = sum + p.solution[idx]
        end
        local run = { id = #p.runs, o = o, sum = sum, cells = cells, clue = clue }
        p.runs[#p.runs + 1] = run
        for _, idx in ipairs(cells) do
            local pair = p.runIndex[idx] or {}
            if o == "a" then
                pair.across = run
            else
                pair.down = run
            end
            p.runIndex[idx] = pair
        end
    end

    for r = 1, def.rows do
        local c = 1
        while c <= cols do
            if p.isWhite[at(r, c)] then
                local start = c
                local cells = {}
                while c <= cols and p.isWhite[at(r, c)] do
                    cells[#cells + 1] = at(r, c)
                    c = c + 1
                end
                addRun("a", cells, at(r, start - 1))
            else
                c = c + 1
            end
        end
    end
    for c = 1, cols do
        local r = 1
        while r <= def.rows do
            if p.isWhite[at(r, c)] then
                local start = r
                local cells = {}
                while r <= def.rows and p.isWhite[at(r, c)] do
                    cells[#cells + 1] = at(r, c)
                    r = r + 1
                end
                addRun("d", cells, at(start - 1, c))
            else
                r = r + 1
            end
        end
    end

    return p
end

function B.rowcol(puzzle, idx)
    local r = (idx - 1) // puzzle.cols + 1
    local c = (idx - 1) % puzzle.cols + 1
    return r, c
end

-- Fresh player state: entries and notes keyed by cell index.
-- Notes are digit-set masks (0 / nil = none).
function B.newState(puzzle)
    return { puzzle = puzzle, entries = {}, notes = {} }
end

-- True when every white cell is filled, every run hits its sum with no
-- repeated digit. Notes are ignored. Constraint-based rather than
-- solution-compare, but shipped puzzles are proved unique so they agree.
function B.isSolved(state)
    local puzzle = state.puzzle
    for _, idx in ipairs(puzzle.white) do
        if not state.entries[idx] then
            return false
        end
    end
    for _, run in ipairs(puzzle.runs) do
        local sum, seen = 0, 0
        for _, idx in ipairs(run.cells) do
            local d = state.entries[idx]
            local m = 1 << d
            if seen & m ~= 0 then
                return false
            end
            seen = seen | m
            sum = sum + d
        end
        if sum ~= run.sum then
            return false
        end
    end
    return true
end

-- Digits already used in a run's filled cells, as a mask.
function B.usedDigits(state, run)
    local used = 0
    for _, idx in ipairs(run.cells) do
        local d = state.entries[idx]
        if d then
            used = used | (1 << d)
        end
    end
    return used
end
