-- Number-grid puzzle picker for one pack: pages of numbered slots, stars on
-- solved puzzles, best time for the hovered puzzle in the footer. A 500-row
-- list is unusable; this reads like a crossword volume's index page.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("PackView").extends()

local COLS <const> = 10
local ROWS <const> = 8
local PER_PAGE <const> = COLS * ROWS
local CELL_W <const> = 38
local CELL_H <const> = 21
local TOP <const> = 34
local X0 <const> = 10

-- pack: { label, puzzles = {defs}, first_no } (built by Menus.packs)
function PackView:init(pack, best_times)
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.bold = gfx.getSystemFont(gfx.font.kVariantBold)
    self.pack = pack
    self.best_times = best_times
    self.kept = best_times:keptBoards()
    self.selected = 1
end

function PackView:count()
    return #self.pack.puzzles
end

function PackView:current()
    return self.pack.puzzles[self.selected]
end

function PackView:move(dr, dc)
    local i = self.selected - 1
    local r, c = i // COLS, i % COLS
    r = r + dr
    c = c + dc
    if c < 0 or c >= COLS then
        return false
    end
    local target = r * COLS + c + 1
    if target < 1 or target > self:count() then
        return false
    end
    self.selected = target
    return true
end

function PackView:draw()
    gfx.clear(gfx.kColorWhite)

    gfx.setFont(self.bold)
    gfx.drawText(self.pack.label, 8, 6)
    local solved = 0
    for _, def in ipairs(self.pack.puzzles) do
        if self.best_times:solved(def.id) then
            solved = solved + 1
        end
    end
    gfx.setFont(self.mini)
    gfx.drawTextAligned(string.format("%d / %d SOLVED", solved, self:count()),
        392, 11, kTextAlignment.right)
    gfx.setColor(gfx.kColorBlack)
    gfx.drawLine(8, 28, 392, 28)

    local page = (self.selected - 1) // PER_PAGE
    local first = page * PER_PAGE + 1
    for slot = 0, PER_PAGE - 1 do
        local i = first + slot
        if i > self:count() then
            break
        end
        local def = self.pack.puzzles[i]
        local x = X0 + (slot % COLS) * CELL_W
        local y = TOP + (slot // COLS) * CELL_H
        local label = tostring(self.pack.first_no + i - 1)
        if i == self.selected then
            gfx.setColor(gfx.kColorBlack)
            gfx.fillRoundRect(x, y, CELL_W - 4, CELL_H - 3, 3)
            gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
        end
        gfx.setFont(self.mini)
        gfx.drawTextAligned(label, x + (CELL_W - 4) // 2 - 3, y + 4,
            kTextAlignment.center)
        gfx.setImageDrawMode(gfx.kDrawModeCopy)
        if self.best_times:solved(def.id) then
            gfx.setColor(i == self.selected and gfx.kColorWhite or gfx.kColorBlack)
            gfx.fillCircleAtPoint(x + CELL_W - 10, y + 9, 2)
            gfx.setColor(gfx.kColorBlack)
        end
    end

    -- Footer: hovered puzzle + paging
    gfx.setColor(gfx.kColorBlack)
    gfx.drawLine(8, 214, 392, 214)
    gfx.setFont(self.mini)
    local def = self:current()
    local best = self.best_times:get(def.id)
    local no = self.pack.first_no + self.selected - 1
    gfx.drawText(string.format("No. %d   %s", no,
        self.kept[def.id] and "IN PROGRESS"
            or best and ("BEST " .. BestTimes.format(best)) or "UNSOLVED"), 10, 222)
    local pages = (self:count() - 1) // PER_PAGE + 1
    if pages > 1 then
        gfx.drawTextAligned(string.format("PAGE %d / %d", page + 1, pages),
            392, 222, kTextAlignment.right)
    end
end
