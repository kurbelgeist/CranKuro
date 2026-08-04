-- All teaching copy, transcribed from Just Kakuro's TechniqueContent.swift
-- (same author). One voice everywhere: direct, concrete, never mystical
-- about "logic". Defines the global `Content`.

local C = {}
Content = C

C.rule = {
    duplicateInRun = "A digit can appear only once in a run. Anything already placed is off the table for the rest of its row and column runs.",
    magicBlock = "Some sums have exactly one set of digits. That's a magic block: a 2-cell 17 can only be 8+9, and a 3-cell 6 can only be 1+2+3.",
    crossReference = "Every cell belongs to two runs. Only digits possible in both the across run and the down run can go there.",
    minMaxBounds = "Check what the rest of the run can still add up to. If a digit would push the sum too high or leave it unreachable, it's out.",
    nakedSingle = "When only one candidate is left in a cell, that's the answer. Place it.",
    hiddenSingle = "If a digit the run needs fits in only one of its cells, it must go there, whatever else that cell could be.",
    combinationReduction = "Play the remaining combinations against each other: a digit that appears in no workable arrangement can be crossed off.",
    surplusDeficit = "Add up what's certain and subtract from the clue. When one cell is left, arithmetic hands you its digit.",
}

C.lesson = {
    duplicateInRun = "Kakuro's one hard rule inside a run: no digit repeats. Every placement you make immediately narrows its row run and its column run. Make that your reflex: place a digit, then sweep both runs.",
    magicBlock = "The fastest wins in Kakuro come from sums with a single possible digit set. Learn the short list (3, 4, 16, 17 in two cells; 6, 7, 23, 24 in three) and scan for them first. They anchor everything else.",
    crossReference = "A cell answers to two clues at once. Work out the digits its across run allows, then its down run, and keep only the overlap. Where a magic block crosses another run, this often pins a cell exactly.",
    minMaxBounds = "Every partial run leaves a remainder. If two cells must make 6, no cell can hold 7. If they must make 16, nothing below 7 works. High and low bounds quietly rule out most digits.",
    nakedSingle = "Keep notes as you go. The moment eliminations leave one candidate in a cell, it's decided. Enter it and let the new digit ripple through both runs.",
    hiddenSingle = "Sometimes a cell has options, but the run doesn't. If every remaining combination needs a 9 and only one cell can still take it, the 9 is placed for you.",
    combinationReduction = "When simple checks stall, line up the run's surviving combinations and try to arrange them against the crossing constraints. Digits that appear in no arrangement are gone, and runs often collapse entirely.",
    surplusDeficit = "Totals are information. Sum the certain cells, subtract from the clue, and the remainder belongs to whatever is left. On tangled boards this arithmetic cracks cells no elimination can reach.",
}

local function list(digits)
    if #digits == 0 then
        return "nothing"
    elseif #digits == 1 then
        return tostring(digits[1])
    end
    local parts = {}
    for i = 1, #digits - 1 do
        parts[#parts + 1] = tostring(digits[i])
    end
    return table.concat(parts, ", ") .. " and " .. tostring(digits[#digits])
end

local function regionPhrase(puzzle, step)
    local cell = step.f[1] or (step.p[1] and step.p[1][1])
    if not cell then
        return "on the board"
    end
    local r, c = Board.rowcol(puzzle, cell)
    local third = puzzle.rows // 3
    local vertical = r <= third and "top" or (r > puzzle.rows - third and "bottom" or "middle")
    local horizontal = c <= third and "left" or (c > puzzle.cols - third and "right" or "center")
    if vertical == "middle" and horizontal == "center" then
        return "in the middle of the board"
    end
    return "in the " .. vertical .. " " .. horizontal
end

C.nudgeTemplates = {
    duplicateInRun = "A digit already on the board is doing more work than you've used %s.",
    magicBlock = "There's a magic block %s, a sum with only one possible digit set.",
    crossReference = "Two clues overlap %s; their crossing narrows a cell nicely.",
    minMaxBounds = "The remaining sum %s is tighter than it looks.",
    nakedSingle = "A cell %s is down to its last candidate.",
    hiddenSingle = "A run %s needs a digit that has only one home.",
    combinationReduction = "Compare the surviving combinations %s. They agree on more than you'd think.",
    surplusDeficit = "Try the arithmetic %s: the certain cells nearly settle the run.",
}

function C.nudge(puzzle, step)
    return string.format(C.nudgeTemplates[step.t], regionPhrase(puzzle, step))
end

function C.detail(puzzle, step)
    local t = step.t
    if t == "duplicateInRun" then
        local d = step.digits or {}
        return "The highlighted run already contains " .. list(d) ..
            ". Cross " .. (#d == 1 and "it" or "them") .. " out of the empty cells."
    elseif t == "magicBlock" then
        local run = step.ri[1] and puzzle.runs[step.ri[1] + 1]
        if run and step.combos and step.combos[1] then
            return string.format("%d in %d cells works only as %s. Note those digits. Nothing else can enter this run.",
                run.sum, #run.cells, list(Combinations.digits(step.combos[1])))
        end
    elseif t == "crossReference" then
        return "Where these two runs cross, only " .. list(step.digits or {}) .. " satisfy both clues."
    elseif t == "minMaxBounds" then
        return "Given what the rest of the run can still hold, " .. list(step.digits or {}) ..
            " can't fit in the highlighted cell."
    elseif t == "nakedSingle" then
        if step.p[1] then
            return "Only " .. step.p[1][2] .. " is left for the highlighted cell."
        end
    elseif t == "hiddenSingle" then
        if step.p[1] then
            return "Every combination for this run includes " .. step.p[1][2] ..
                ", and only the highlighted cell can take it."
        end
    elseif t == "combinationReduction" then
        return "Arranging the run's remaining combinations against the crossing runs rules out the crossed digits."
    elseif t == "surplusDeficit" then
        if step.p[1] then
            return "Subtract the settled cells from the clue: the highlighted cell must be " ..
                step.p[1][2] .. "."
        end
    end
    return C.rule[t]
end
