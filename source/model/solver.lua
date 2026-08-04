-- Human-technique solver: Lua port of the Just Kakuro engine's LogicalSolver.
-- Applies the cheapest applicable technique (curriculum order) until solved or
-- stuck. Powers hints and drill checking. Verified step-for-step against the
-- Swift engine's exported traces by tests/test_solver.lua -- any change here
-- must keep that test green, otherwise hint behavior silently diverges from
-- the difficulty grading the puzzles shipped with.
--
-- Iteration order is load-bearing everywhere: runs in export order, cells in
-- run order, candidate cells in row-major order, digits ascending. That is
-- exactly the Swift engine's order; do not "clean up" loops into pairs().
--
-- Depends on globals: Combinations (model/combinations), Board (model/board).

local S = {}
Solver = S

S.TECHNIQUES = {
    "duplicateInRun", "magicBlock", "crossReference", "minMaxBounds",
    "nakedSingle", "hiddenSingle", "combinationReduction", "surplusDeficit",
}

S.DISPLAY_NAMES = {
    duplicateInRun = "No Repeats",
    magicBlock = "Magic Blocks",
    crossReference = "Cross Reference",
    minMaxBounds = "High & Low",
    nakedSingle = "Last Candidate",
    hiddenSingle = "Only Place",
    combinationReduction = "Combination Logic",
    surplusDeficit = "Sum Arithmetic",
}

local ALL = 0x3FE

-- Solve state: entries plus per-cell candidate masks for open cells.
-- `entries`/`notes` seed from a player board when given: notes are the
-- player's visible knowledge, so hints never re-teach them.
function S.newState(puzzle, entries, notes)
    local st = { entries = {}, candidates = {}, openCount = 0 }
    if entries then
        for idx, d in pairs(entries) do
            st.entries[idx] = d
        end
    end
    for _, idx in ipairs(puzzle.white) do
        if not st.entries[idx] then
            local mask = ALL
            if notes and notes[idx] and notes[idx] ~= 0 then
                mask = notes[idx]
            end
            st.candidates[idx] = mask
            st.openCount = st.openCount + 1
        end
    end
    return st
end

local function usedDigits(state, run)
    local used = 0
    for _, idx in ipairs(run.cells) do
        local d = state.entries[idx]
        if d then
            used = used | (1 << d)
        end
    end
    return used
end

local function openCells(state, run)
    local open = {}
    for _, idx in ipairs(run.cells) do
        if not state.entries[idx] then
            open[#open + 1] = idx
        end
    end
    return open
end

-- ---------------------------------------------------------------- detectors
-- Each returns the first useful application found, or nil. Step shape:
-- { t = name, p = {{idx, digit}...}, e = {{idx, mask}...}, f = {idx...},
--   ri = {run ids}, digits = {...}, combos = {masks...} } -- the last two feed
-- hint explanations (ExplanationData in Swift).

local function detectDuplicateInRun(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local used = usedDigits(state, run)
        if used ~= 0 then
            local elims = {}
            for _, idx in ipairs(openCells(state, run)) do
                local cands = state.candidates[idx] or ALL
                local removable = cands & used
                if removable ~= 0 then
                    elims[#elims + 1] = { idx, removable }
                end
            end
            if #elims > 0 then
                return { t = "duplicateInRun", p = {}, e = elims,
                         f = run.cells, ri = { run.id },
                         digits = Combinations.digits(used) }
            end
        end
    end
    return nil
end

local function detectMagicBlock(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local used = usedDigits(state, run)
        local combos = Combinations.combinationsFiltered(run.sum, #run.cells, used)
        if #combos == 1 then
            local allowed = combos[1] & ~used
            local elims = {}
            for _, idx in ipairs(openCells(state, run)) do
                local cands = state.candidates[idx] or ALL
                local removable = cands & ~allowed
                if removable ~= 0 then
                    elims[#elims + 1] = { idx, removable }
                end
            end
            if #elims > 0 then
                return { t = "magicBlock", p = {}, e = elims,
                         f = run.cells, ri = { run.id },
                         digits = Combinations.digits(allowed),
                         combos = { combos[1] } }
            end
        end
    end
    return nil
end

local function detectCrossReference(puzzle, state)
    for _, idx in ipairs(puzzle.white) do
        local cands = state.candidates[idx]
        if cands then
            local pair = puzzle.runIndex[idx]
            local across, down = pair.across, pair.down
            if across and down then
                local acrossUnion = Combinations.remainingUnion(
                    across.sum, #across.cells, usedDigits(state, across))
                local downUnion = Combinations.remainingUnion(
                    down.sum, #down.cells, usedDigits(state, down))
                local allowed = acrossUnion & downUnion
                local removable = cands & ~allowed
                if removable ~= 0 then
                    return { t = "crossReference", p = {},
                             e = { { idx, removable } }, f = { idx },
                             ri = { across.id, down.id },
                             digits = Combinations.digits(allowed) }
                end
            end
        end
    end
    return nil
end

-- Exact min/max sum of a system of distinct representatives (small
-- backtracking; run lengths are <= 9 so this is cheap).
local function achievableSum(sets, minimize)
    local order = {}
    for i = 1, #sets do
        order[i] = i
    end
    table.sort(order, function(a, b)
        return Combinations.count(sets[a]) < Combinations.count(sets[b])
    end)
    local best = nil
    local function recurse(step, used, current)
        if step > #order then
            if best == nil then
                best = current
            elseif minimize then
                best = math.min(best, current)
            else
                best = math.max(best, current)
            end
            return
        end
        local set = sets[order[step]] & ~used
        for d = 1, 9 do
            if set & (1 << d) ~= 0 then
                recurse(step + 1, used | (1 << d), current + d)
            end
        end
    end
    recurse(1, 0, 0)
    return best
end

-- Loose bounds: k smallest / k largest distinct digits from the union.
local function looseSumBounds(sets, excluding)
    local union = 0
    for _, set in ipairs(sets) do
        union = union | (set & ~excluding)
    end
    local digits = Combinations.digits(union)
    local k = #sets
    if #digits < k then
        return nil, nil
    end
    local minSum, maxSum = 0, 0
    for i = 1, k do
        minSum = minSum + digits[i]
        maxSum = maxSum + digits[#digits - k + i]
    end
    return minSum, maxSum
end

local function detectMinMaxBounds(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local open = openCells(state, run)
        if #open > 0 then
            local used = usedDigits(state, run)
            local rest = run.sum - Combinations.sum(used)
            for _, idx in ipairs(open) do
                local cands = state.candidates[idx] or ALL
                local allowed = 0
                local others = {}
                for _, o in ipairs(open) do
                    if o ~= idx then
                        others[#others + 1] = o
                    end
                end
                for d = 1, 9 do
                    if cands & (1 << d) ~= 0 and used & (1 << d) == 0 then
                        local need = rest - d
                        if #others == 0 then
                            if need == 0 then
                                allowed = allowed | (1 << d)
                            end
                        else
                            local excluding = (1 << d) | used
                            local minSum, maxSum
                            if #others <= 4 then
                                local sets = {}
                                for i, o in ipairs(others) do
                                    sets[i] = (state.candidates[o] or ALL) & ~excluding
                                end
                                minSum = achievableSum(sets, true)
                                maxSum = achievableSum(sets, false)
                            else
                                local sets = {}
                                for i, o in ipairs(others) do
                                    sets[i] = state.candidates[o] or ALL
                                end
                                minSum, maxSum = looseSumBounds(sets, excluding)
                            end
                            if minSum and maxSum and need >= minSum and need <= maxSum then
                                allowed = allowed | (1 << d)
                            end
                        end
                    end
                end
                local removable = cands & ~allowed
                if removable ~= 0 then
                    return { t = "minMaxBounds", p = {},
                             e = { { idx, removable } }, f = run.cells,
                             ri = { run.id },
                             digits = Combinations.digits(removable) }
                end
            end
        end
    end
    return nil
end

local function detectNakedSingle(puzzle, state)
    for _, idx in ipairs(puzzle.white) do
        local cands = state.candidates[idx]
        if cands and Combinations.count(cands) == 1 then
            local digit = Combinations.digits(cands)[1]
            local ri = {}
            local pair = puzzle.runIndex[idx]
            -- Swift order: runs(containing:) returns across first, then down.
            if pair.across then
                ri[#ri + 1] = pair.across.id
            end
            if pair.down then
                ri[#ri + 1] = pair.down.id
            end
            return { t = "nakedSingle", p = { { idx, digit } }, e = {},
                     f = { idx }, ri = ri, digits = { digit } }
        end
    end
    return nil
end

local function detectHiddenSingle(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local open = openCells(state, run)
        if #open > 1 then
            local used = usedDigits(state, run)
            local combos = Combinations.combinationsFiltered(run.sum, #run.cells, used)
            if #combos > 0 then
                local required = ALL
                for _, m in ipairs(combos) do
                    required = required & m
                end
                required = required & ~used
                for d = 1, 9 do
                    if required & (1 << d) ~= 0 then
                        local fit = nil
                        local fits = 0
                        for _, idx in ipairs(open) do
                            if (state.candidates[idx] or 0) & (1 << d) ~= 0 then
                                fits = fits + 1
                                fit = idx
                            end
                        end
                        if fits == 1 then
                            return { t = "hiddenSingle", p = { { fit, d } },
                                     e = {}, f = run.cells, ri = { run.id },
                                     digits = { d } }
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- Backtracking over cells x digits: records which digits each cell can take
-- in at least one complete assignment of `digits` onto `cells`.
local function accumulateAssignments(cells, digits, state, achievable)
    if Combinations.count(digits) ~= #cells then
        return
    end
    local assignment = {}
    local function walk(index, remaining)
        if index > #cells then
            for i, idx in ipairs(cells) do
                achievable[idx] = (achievable[idx] or 0) | (1 << assignment[i])
            end
            return
        end
        local cands = state.candidates[cells[index]] or ALL
        local avail = remaining & cands
        for d = 1, 9 do
            if avail & (1 << d) ~= 0 then
                assignment[index] = d
                walk(index + 1, remaining & ~(1 << d))
            end
        end
        assignment[index] = nil
    end
    walk(1, digits)
end

local function detectCombinationReduction(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local open = openCells(state, run)
        if #open >= 2 and #open <= 6 then
            local used = usedDigits(state, run)
            local combos = Combinations.combinationsFiltered(run.sum, #run.cells, used)
            if #combos > 0 then
                local achievable = {}
                for _, combo in ipairs(combos) do
                    accumulateAssignments(open, combo & ~used, state, achievable)
                end
                local elims = {}
                for _, idx in ipairs(open) do
                    local cands = state.candidates[idx] or ALL
                    local removable = cands & ~(achievable[idx] or 0)
                    if removable ~= 0 then
                        elims[#elims + 1] = { idx, removable }
                    end
                end
                if #elims > 0 then
                    return { t = "combinationReduction", p = {}, e = elims,
                             f = run.cells, ri = { run.id }, combos = combos }
                end
            end
        end
    end
    return nil
end

local function detectSurplusDeficit(puzzle, state)
    for _, run in ipairs(puzzle.runs) do
        local open = openCells(state, run)
        if #open >= 2 then
            local used = usedDigits(state, run)
            local rest = run.sum - Combinations.sum(used)
            local determinedSum = 0
            local undetermined = {}
            for _, idx in ipairs(open) do
                local cands = state.candidates[idx] or ALL
                if Combinations.count(cands) == 1 then
                    determinedSum = determinedSum + Combinations.digits(cands)[1]
                else
                    undetermined[#undetermined + 1] = idx
                end
            end
            if #undetermined == 1 then
                local idx = undetermined[1]
                local digit = rest - determinedSum
                local cands = state.candidates[idx] or ALL
                if digit >= 1 and digit <= 9
                    and used & (1 << digit) == 0
                    and cands & (1 << digit) ~= 0
                    and Combinations.count(cands) > 1 then
                    return { t = "surplusDeficit", p = { { idx, digit } },
                             e = {}, f = run.cells, ri = { run.id },
                             digits = { digit } }
                end
            end
        end
    end
    return nil
end

local DETECTORS = {
    detectDuplicateInRun, detectMagicBlock, detectCrossReference,
    detectMinMaxBounds, detectNakedSingle, detectHiddenSingle,
    detectCombinationReduction, detectSurplusDeficit,
}

-- -------------------------------------------------------------------- API

function S.applyStep(state, step)
    for _, e in ipairs(step.e) do
        local idx, mask = e[1], e[2]
        local cands = state.candidates[idx]
        if cands then
            state.candidates[idx] = cands & ~mask
        end
    end
    for _, pl in ipairs(step.p) do
        local idx, digit = pl[1], pl[2]
        state.entries[idx] = digit
        if state.candidates[idx] then
            state.candidates[idx] = nil
            state.openCount = state.openCount - 1
        end
    end
end

-- First technique (curriculum order) that makes progress, or nil.
-- Detectors only read the state; `apply` mutates it with the found step.
function S.nextStep(puzzle, state, apply)
    for _, detector in ipairs(DETECTORS) do
        local step = detector(puzzle, state)
        if step then
            if apply then
                S.applyStep(state, step)
            end
            return step
        end
    end
    return nil
end

-- Next hint for a player's board without mutating it.
function S.nextStepForBoard(puzzle, entries, notes)
    local state = S.newState(puzzle, entries, notes)
    return S.nextStep(puzzle, state, false)
end

-- Full solve from empty, for verification and drills.
-- Returns { solved = bool, trace = {steps}, histogram = {[name] = count} }.
function S.solve(puzzle)
    local state = S.newState(puzzle)
    local trace = {}
    local histogram = {}
    while true do
        local step = S.nextStep(puzzle, state, true)
        if not step then
            break
        end
        trace[#trace + 1] = step
        histogram[step.t] = (histogram[step.t] or 0) + 1
        if state.openCount == 0 then
            break
        end
    end
    local solved = true
    for _, idx in ipairs(puzzle.white) do
        if not state.entries[idx] then
            solved = false
            break
        end
    end
    return { solved = solved, trace = trace, histogram = histogram }
end
