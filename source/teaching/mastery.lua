-- Per-technique mastery, Good Sudoku-style (port of MasteryTracker.swift):
-- unaided drill completions advance mastery, hints delay it. States progress
-- locked -> introduced (lesson available) -> practicing -> learned.
-- Lessons unlock strictly in curriculum order. Persisted in the datastore.

local pd <const> = playdate

class("Mastery").extends()

local DATASTORE_KEY <const> = "crankuro_mastery"
local LEARNED_THRESHOLD <const> = 5

function Mastery:init()
    local saved = pd.datastore.read(DATASTORE_KEY)
    self.records = saved and saved.records or {}
    self.lessons = saved and saved.lessons or {} -- [lesson id] = true when completed
    for _, t in ipairs(Solver.TECHNIQUES) do
        self.records[t] = self.records[t] or
            { state = "locked", unaided = 0, hinted = 0, drills = 0 }
    end
end

function Mastery:_save()
    pd.datastore.write({ records = self.records, lessons = self.lessons }, DATASTORE_KEY)
end

function Mastery:stateOf(technique)
    return self.records[technique].state
end

-- A lesson is playable when every earlier lesson is completed.
function Mastery:lessonUnlocked(index)
    for i = 1, index - 1 do
        if not self.lessons[Lessons[i].id] then
            return false
        end
    end
    return true
end

function Mastery:lessonCompleted(lesson)
    self.lessons[lesson.id] = true
    if lesson.technique then
        local rec = self.records[lesson.technique]
        if rec.state == "locked" or rec.state == "introduced" then
            rec.state = "practicing"
        end
    end
    -- Completing a lesson introduces the next technique in the curriculum.
    for i, l in ipairs(Lessons) do
        if l.id == lesson.id and Lessons[i + 1] and Lessons[i + 1].technique then
            local nextRec = self.records[Lessons[i + 1].technique]
            if nextRec.state == "locked" then
                nextRec.state = "introduced"
            end
        end
    end
    self:_save()
end

-- A drill solved without hints counts as one unaided use; with hints it
-- records the hint instead -- withheld progress, never silent damage.
function Mastery:drillCompleted(technique, usedHint)
    local rec = self.records[technique]
    rec.drills = rec.drills + 1
    if usedHint then
        rec.hinted = rec.hinted + 1
    else
        rec.unaided = rec.unaided + 1
    end
    if rec.state == "locked" or rec.state == "introduced" then
        rec.state = "practicing"
    end
    if rec.unaided >= LEARNED_THRESHOLD then
        rec.state = "learned"
    end
    self:_save()
end

function Mastery:hintUsed(technique)
    if technique and self.records[technique] then
        self.records[technique].hinted = self.records[technique].hinted + 1
        self:_save()
    end
end

-- Mastery pips for menus: 0-3 filled.
function Mastery:pips(technique)
    local state = self.records[technique].state
    if state == "learned" then
        return 3
    elseif state == "practicing" then
        return math.min(2, 1 + self.records[technique].unaided // 2)
    elseif state == "introduced" then
        return 0
    end
    return 0
end
