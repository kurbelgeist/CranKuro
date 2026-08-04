-- Verifies the Lua solver port against the Swift engine's exported traces.
--
--   cd CranKuro/CranKuro && lua tests/test_solver.lua
--
-- Replays every shipped puzzle (Free Play + drills) through Solver.solve and
-- asserts step-for-step agreement with the Just Kakuro engine: technique,
-- placements, eliminations, focus cells, and involved runs. Any divergence
-- means hints would disagree with the difficulty grading the puzzles shipped
-- with -- fix the port, never the expectation.
--
-- Also unit-checks the combination table against first principles.

package.path = "source/?.lua;" .. package.path

dofile("source/model/combinations.lua")
dofile("source/model/board.lua")
dofile("source/model/solver.lua")

local traces = dofile("tests/traces.lua")

local failures = 0
local checked = 0

local function fail(msg)
    failures = failures + 1
    io.stderr:write("FAIL: " .. msg .. "\n")
end

-- ---------------------------------------------------- combinations unit test
-- Cross-check the whole table against a brute-force enumeration.
do
    local total = 0
    for len = 2, 9 do
        for sum = 1, 45 do
            local expected = {}
            for mask = 1, 0x3FF do
                if mask & ~Combinations.ALL == 0
                    and Combinations.count(mask) == len
                    and Combinations.sum(mask) == sum then
                    expected[#expected + 1] = mask
                end
            end
            local got = Combinations.combinations(sum, len)
            if #got ~= #expected then
                fail(("combinations(%d,%d): %d masks, want %d")
                    :format(sum, len, #got, #expected))
            else
                for i = 1, #got do
                    if got[i] ~= expected[i] then
                        fail(("combinations(%d,%d)[%d]: %d, want %d")
                            :format(sum, len, i, got[i], expected[i]))
                    end
                end
            end
            total = total + #got
        end
    end
    assert(total == 502, "expected 502 combinations, got " .. total)
    checked = checked + 1
end

-- --------------------------------------------------------- trace replay
local function sortPairs(list)
    table.sort(list, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return (a[2] or 0) < (b[2] or 0)
    end)
    return list
end

local function eq(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        for j = 1, #a[i] do
            if a[i][j] ~= b[i][j] then return false end
        end
    end
    return true
end

local function fmt(list)
    local parts = {}
    for _, item in ipairs(list) do
        parts[#parts + 1] = "{" .. table.concat(item, ",") .. "}"
    end
    return "[" .. table.concat(parts, " ") .. "]"
end

for _, def in ipairs(traces) do
    local puzzle = Board.load(def)
    local at = function(rc) return rc[2] + (rc[1] - 1) * puzzle.cols end

    local result = Solver.solve(puzzle)
    if not result.solved then
        fail(def.id .. ": Lua solver did not finish (Swift did)")
    end
    if #result.trace ~= #def.trace then
        fail(("%s: %d steps, Swift had %d")
            :format(def.id, #result.trace, #def.trace))
    end

    local n = math.min(#result.trace, #def.trace)
    for i = 1, n do
        local got, want = result.trace[i], def.trace[i]
        if got.t ~= want.t then
            fail(("%s step %d: technique %s, want %s"):format(def.id, i, got.t, want.t))
            break
        end
        -- Convert expected [r,c,v] triples / [r,c] pairs to flat indexes.
        local wantP, wantE, wantF = {}, {}, {}
        for _, t in ipairs(want.p) do wantP[#wantP + 1] = { at(t), t[3] } end
        for _, t in ipairs(want.e) do wantE[#wantE + 1] = { at(t), t[3] } end
        for _, t in ipairs(want.f) do wantF[#wantF + 1] = { at(t) } end
        local gotF = {}
        for _, idx in ipairs(got.f) do gotF[#gotF + 1] = { idx } end

        if not eq(sortPairs(got.p), sortPairs(wantP)) then
            fail(("%s step %d (%s): placements %s, want %s")
                :format(def.id, i, got.t, fmt(got.p), fmt(wantP)))
            break
        end
        if not eq(sortPairs(got.e), sortPairs(wantE)) then
            fail(("%s step %d (%s): eliminations %s, want %s")
                :format(def.id, i, got.t, fmt(got.e), fmt(wantE)))
            break
        end
        if not eq(sortPairs(gotF), sortPairs(wantF)) then
            fail(("%s step %d (%s): focus %s, want %s")
                :format(def.id, i, got.t, fmt(gotF), fmt(wantF)))
            break
        end
        local gotR, wantR = {}, {}
        for _, id in ipairs(got.ri) do gotR[#gotR + 1] = { id } end
        for _, id in ipairs(want.ri) do wantR[#wantR + 1] = { id } end
        if not eq(sortPairs(gotR), sortPairs(wantR)) then
            fail(("%s step %d (%s): runs, want different set"):format(def.id, i, got.t))
            break
        end
    end
    checked = checked + 1
end

-- --------------------------------------------------------- win check sanity
do
    local def = traces[1]
    local puzzle = Board.load(def)
    local state = Board.newState(puzzle)
    assert(not Board.isSolved(state), "empty board must not count as solved")
    for _, idx in ipairs(puzzle.white) do
        state.entries[idx] = puzzle.solution[idx]
    end
    assert(Board.isSolved(state), "solution grid must solve " .. def.id)
    local first = puzzle.white[1]
    state.entries[first] = state.entries[first] % 9 + 1
    assert(not Board.isSolved(state), "perturbed grid must not solve")
    checked = checked + 1
end

if failures > 0 then
    io.stderr:write(("%d failure(s) across %d checks\n"):format(failures, checked))
    os.exit(1)
end
print(("OK: %d checks (%d traced puzzles replayed step-for-step)")
    :format(checked, #traces))
