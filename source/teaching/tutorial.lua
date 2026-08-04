-- Scripted-lesson runner (port of TutorialEngine). Steps through a lesson's
-- script, filters what the player may do, and advances when the step's
-- condition is met. The controller consults it every frame while a lesson
-- is running.

class("Tutorial").extends()

function Tutorial:init(lesson)
    self.lesson = lesson
    self.index = 1
    self.finished = false
end

function Tutorial:step()
    return self.lesson.steps[self.index]
end

-- Message-type steps advance with A.
function Tutorial:isMessage()
    local s = self:step()
    return s and (s.say or s.hi or s.done) ~= nil
end

-- The single cell the current step wants filled, as a flat index (or nil).
function Tutorial:targetCell(puzzle)
    local s = self:step()
    if s and s.entry then
        return s.cell[2] + (s.cell[1] - 1) * puzzle.cols
    end
    return nil
end

-- Cells to highlight for the current step.
function Tutorial:highlights(puzzle)
    local s = self:step()
    if not s or not s.cells then
        return nil
    end
    local out = {}
    for _, rc in ipairs(s.cells) do
        out[#out + 1] = rc[2] + (rc[1] - 1) * puzzle.cols
    end
    return out
end

function Tutorial:messageText()
    local s = self:step()
    if not s then
        return nil
    end
    return s.say or s.hi or s.entry or s.free or s.done
end

function Tutorial:advance()
    if self.index < #self.lesson.steps then
        self.index = self.index + 1
    else
        self.finished = true
    end
end

-- Notify of a placed digit; advances a matching entry step.
function Tutorial:onEntry(puzzle, idx, digit)
    local s = self:step()
    if s and s.entry and idx == self:targetCell(puzzle) and digit == s.digit then
        self:advance()
    end
end

-- Notify that the board is solved; finishes a free-solve step.
function Tutorial:onSolved()
    local s = self:step()
    if s and s.free then
        self:advance()
    end
end

-- During entry steps the cursor is pinned and only the crank acts; during
-- message steps the board is read-only.
function Tutorial:allowsMovement()
    local s = self:step()
    return s ~= nil and s.free ~= nil
end

function Tutorial:allowsEntry()
    local s = self:step()
    return s ~= nil and (s.entry ~= nil or s.free ~= nil)
end
