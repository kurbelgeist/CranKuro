-- Escalating hint ladder over Solver.nextStepForBoard (port of HintEngine):
-- nudge -> technique -> highlight -> resolution (applies the step). The
-- ladder resets whenever the board changes. Wrong entries take priority:
-- pointing at a contradiction beats teaching a technique on a broken board.

class("Hints").extends()

function Hints:init(mastery)
    self.mastery = mastery
    self:reset()
end

function Hints:reset()
    self.level = 0
    self.step = nil
    self.used = false -- any hint taken this puzzle (drills withhold credit)
end

function Hints:boardChanged()
    self.level = 0
    self.step = nil
end

-- Advance the ladder. Returns { text, highlights?, applied? } or nil.
function Hints:request(puzzle, board)
    self.used = true

    -- Wrong entry check first.
    for _, idx in ipairs(puzzle.white) do
        local d = board.entries[idx]
        if d and d ~= puzzle.solution[idx] then
            return { text = "Something on the board is wrong: the highlighted cell can't satisfy both of its clues. Clear it with A.",
                     highlights = { idx } }
        end
        -- The solver trusts the notes, so notes without the right digit would
        -- lead it to place a wrong one.
        local n = board.notes[idx]
        if not d and n and n ~= 0 and n & (1 << puzzle.solution[idx]) == 0 then
            return { text = "The notes in the highlighted cell are wrong: the digit that belongs there is missing. Clear them with A.",
                     highlights = { idx } }
        end
    end

    if self.level == 0 or not self.step then
        self.step = Solver.nextStepForBoard(puzzle, board.entries, board.notes)
        self.level = 1
    else
        self.level = math.min(self.level + 1, 4)
    end

    local step = self.step
    if not step then
        return { text = "Nothing more to deduce from the notes as written. Try clearing stale notes, or open the book (B) on a short run." }
    end

    if self.level == 1 then
        return { text = Content.nudge(puzzle, step) }
    elseif self.level == 2 then
        return { text = Solver.DISPLAY_NAMES[step.t] .. ": " .. Content.rule[step.t] }
    elseif self.level == 3 then
        return { text = Content.detail(puzzle, step), highlights = step.f }
    end

    -- Level 4: apply the step to the player's board. Eliminations update
    -- notes (seeding untouched cells from all digits); placements enter.
    for _, e in ipairs(step.e) do
        local idx, mask = e[1], e[2]
        if not board.entries[idx] then
            local base = board.notes[idx]
            if not base or base == 0 then
                base = Constants.ALL_DIGITS
            end
            local left = base & ~mask
            board.notes[idx] = left ~= 0 and left or nil
        end
    end
    for _, p in ipairs(step.p) do
        board.entries[p[1]] = p[2]
        board.notes[p[1]] = nil
    end
    self.mastery:hintUsed(step.t)
    local text
    if step.p[1] then
        text = Content.detail(puzzle, step) .. " Placed."
    else
        text = Content.detail(puzzle, step) .. " Notes updated."
    end
    local result = { text = text, highlights = step.f, applied = true }
    self:boardChanged()
    return result
end
