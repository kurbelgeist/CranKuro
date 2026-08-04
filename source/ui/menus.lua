-- Menu screens: a generic scrolling list plus builders for the main menu,
-- lesson list, practice list, and the freeplay puzzle list. Newsprint
-- styling throughout: masthead, hairline rules, inverted selection bar.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("ListView").extends()

local ROW_H <const> = 18
local TOP <const> = 34
local VISIBLE <const> = (240 - TOP) // ROW_H

-- rows: array of { header = text } or
--       { text, right?, data?, locked? } -- locked rows are skipped over.
function ListView:init(title, subtitle)
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.bold = gfx.getSystemFont(gfx.font.kVariantBold)
    self.title = title
    self.subtitle = subtitle
    self.rows = {}
    self.selected = 1
    self.scroll = 0
end

function ListView:setRows(rows)
    self.rows = rows
    self.selected = 0
    self:move(1)
    self.scroll = 0
    self:_clampScroll()
end

function ListView:_selectable(i)
    local row = self.rows[i]
    return row and not row.header and not row.locked
end

function ListView:move(delta)
    local i = self.selected
    repeat
        i = i + delta
    until i < 1 or i > #self.rows or self:_selectable(i)
    if i >= 1 and i <= #self.rows then
        self.selected = i
        self:_clampScroll()
        return true
    end
    return false
end

function ListView:_clampScroll()
    if self.selected - self.scroll > VISIBLE then
        self.scroll = self.selected - VISIBLE
    elseif self.selected - self.scroll < 1 then
        self.scroll = math.max(0, self.selected - 1)
    end
end

function ListView:current()
    local row = self.rows[self.selected]
    return row and row.data
end

function ListView:draw()
    gfx.clear(gfx.kColorWhite)

    gfx.setFont(self.bold)
    gfx.drawText(self.title, 8, 6)
    if self.subtitle then
        gfx.setFont(self.mini)
        gfx.drawTextAligned(self.subtitle, 392, 11, kTextAlignment.right)
    end
    gfx.setColor(gfx.kColorBlack)
    gfx.drawLine(8, 28, 392, 28)

    for row = 1, VISIBLE do
        local i = row + self.scroll
        local item = self.rows[i]
        if not item then
            break
        end
        local y = TOP + (row - 1) * ROW_H
        gfx.setFont(self.mini)
        if item.header then
            gfx.drawText(item.header, 12, y + 4)
            gfx.drawLine(12, y + ROW_H - 2, 200, y + ROW_H - 2)
        else
            if i == self.selected then
                gfx.setColor(gfx.kColorBlack)
                gfx.fillRoundRect(8, y, 384, ROW_H - 2, 3)
                gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
            end
            gfx.drawText(item.text, 24, y + 3)
            if item.right then
                gfx.drawTextAligned(item.right, 380, y + 3, kTextAlignment.right)
            end
            gfx.setImageDrawMode(gfx.kDrawModeCopy)
        end
    end
end

-- ------------------------------------------------- main menu (masthead)

-- The front page: a newspaper nameplate over three sections with deck copy.
-- Only this screen gets the full masthead treatment.
class("MainMenuView").extends()

function MainMenuView:init(mastery, best_times)
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.bold = gfx.getSystemFont(gfx.font.kVariantBold)

    local lessonsDone = 0
    for _, lesson in ipairs(Lessons) do
        if mastery.lessons[lesson.id] then
            lessonsDone = lessonsDone + 1
        end
    end
    local solved = 0
    for _, def in ipairs(Puzzles.freeplay) do
        if best_times:solved(def.id) then
            solved = solved + 1
        end
    end
    local learned = 0
    for _, t in ipairs(Solver.TECHNIQUES) do
        if mastery:stateOf(t) == "learned" then
            learned = learned + 1
        end
    end

    self.rows = {
        { text = "LEARN", deck = "THE RULES TO SUM ARITHMETIC",
          right = string.format("%d / %d", lessonsDone, #Lessons), data = "learn" },
        { text = "PUZZLES", deck = "PROVED UNIQUE - NO GUESSING",
          right = string.format("%d / %d", solved, #Puzzles.freeplay), data = "puzzles" },
        { text = "PRACTICE", deck = "DRILL THE EIGHT TECHNIQUES",
          right = string.format("%d / %d LEARNED", learned, #Solver.TECHNIQUES),
          data = "practice" },
    }
    self.selected = 1
end

function MainMenuView:move(delta)
    local target = self.selected + delta
    if target < 1 or target > #self.rows then
        return false
    end
    self.selected = target
    return true
end

function MainMenuView:current()
    return self.rows[self.selected].data
end

function MainMenuView:draw()
    gfx.clear(gfx.kColorWhite)
    gfx.setColor(gfx.kColorBlack)

    -- Nameplate between double rules.
    gfx.fillRect(8, 8, 384, 2)
    gfx.fillRect(8, 12, 384, 1)
    gfx.setFont(self.bold)
    gfx.drawTextAligned("CranKuro", 200, 22, kTextAlignment.center)
    gfx.setFont(self.mini)
    gfx.fillRect(8, 44, 384, 1)
    gfx.drawTextAligned(
        string.format("A CROSSWORD WITH SUMS  -  %d PUZZLES  -  9 LESSONS",
            #Puzzles.freeplay),
        200, 50, kTextAlignment.center)
    gfx.fillRect(8, 64, 384, 2)

    -- Sections
    local y = 84
    for i, row in ipairs(self.rows) do
        if i == self.selected then
            gfx.setColor(gfx.kColorBlack)
            gfx.fillRoundRect(8, y - 6, 384, 42, 3)
            gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
        end
        gfx.setFont(self.bold)
        gfx.drawText(row.text, 24, y)
        gfx.setFont(self.mini)
        gfx.drawTextAligned(row.right, 376, y + 4, kTextAlignment.right)
        gfx.drawText(row.deck, 24, y + 19)
        gfx.setImageDrawMode(gfx.kDrawModeCopy)
        if i < #self.rows and i ~= self.selected and i + 1 ~= self.selected then
            gfx.setColor(gfx.kColorBlack)
            gfx.drawLine(24, y + 40, 376, y + 40)
        end
        y = y + 50
    end
end

-- ---------------------------------------------------------------- builders

Menus = {}

function Menus.main(mastery, best_times)
    return MainMenuView(mastery, best_times)
end

-- Global "No. N" for a freeplay puzzle (position in the shipped order).
function Menus.puzzleNumber(def)
    for i, d in ipairs(Puzzles.freeplay) do
        if d.id == def.id then
            return i
        end
    end
    return nil
end

function Menus.lessons(mastery)
    local view = ListView("Learn", "LESSONS IN ORDER")
    local rows = {}
    for i, lesson in ipairs(Lessons) do
        local locked = not mastery:lessonUnlocked(i)
        rows[#rows + 1] = {
            text = string.format("%d  %s", i, lesson.title),
            right = mastery.lessons[lesson.id] and "DONE"
                or (locked and "LOCKED" or "NEXT"),
            data = lesson,
            locked = locked,
        }
    end
    view:setRows(rows)
    -- Start the cursor on the next unplayed lesson, not the top.
    for i, row in ipairs(rows) do
        if row.right == "NEXT" then
            view.selected = i
            view:_clampScroll()
            break
        end
    end
    return view
end

local function pipString(n)
    local s = ""
    for i = 1, 3 do
        s = s .. (i <= n and "#" or "-")
    end
    return s
end

function Menus.practice(mastery)
    local view = ListView("Practice", "DRILL ONE TECHNIQUE")
    local rows = {}
    for _, t in ipairs(Solver.TECHNIQUES) do
        local state = mastery:stateOf(t)
        rows[#rows + 1] = {
            text = Solver.DISPLAY_NAMES[t],
            right = state == "locked" and "" or pipString(mastery:pips(t)),
            data = t,
            locked = state == "locked",
        }
    end
    view:setRows(rows)
    return view
end

-- The freeplay pool grouped into packs (size x difficulty, in file order),
-- with global puzzle numbering carried on each pack.
function Menus.buildPacks()
    local packs = {}
    local byLabel = {}
    local no = 1
    for _, def in ipairs(Puzzles.freeplay) do
        local label = (def.size == "small" and "7 x 7" or "9 x 9")
            .. "  /  " .. def.difficulty:upper()
        local pack = byLabel[label]
        if not pack then
            pack = { label = label, puzzles = {}, first_no = no }
            byLabel[label] = pack
            packs[#packs + 1] = pack
        end
        pack.puzzles[#pack.puzzles + 1] = def
        no = no + 1
    end
    return packs
end

function Menus.puzzles(best_times)
    local view = ListView("Puzzles", "PROVED UNIQUE, NO GUESSING")
    local rows = {}
    for _, pack in ipairs(Menus.buildPacks()) do
        local solved = 0
        for _, def in ipairs(pack.puzzles) do
            if best_times:solved(def.id) then
                solved = solved + 1
            end
        end
        rows[#rows + 1] = {
            text = pack.label,
            right = string.format("%d / %d", solved, #pack.puzzles),
            data = pack,
        }
    end
    view:setRows(rows)
    return view
end
