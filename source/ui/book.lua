-- The right-hand panel: puzzle label, timer, the current cell's two clue
-- summaries, and the Combination Book -- the game's signature object. The
-- book is a flip-index card stack; each crank detent flips a card with a
-- brief page-turn squeeze (the one animated thing on the page).

local pd <const> = playdate
local gfx <const> = pd.graphics

class("PanelView").extends()

local PANEL_X <const> = 244
local PANEL_W <const> = 400 - 244 - 4

function PanelView:init()
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.bold = gfx.getSystemFont(gfx.font.kVariantBold)
    self.flip_frames = 0
end

function PanelView:pageFlipped()
    self.flip_frames = 3
end

local function runLabel(run)
    local arrow = run.o == "a" and "ACROSS" or "DOWN"
    return string.format("%s  %d in %d", arrow, run.sum, #run.cells)
end

-- Draw a combination's digits centered at (cx, y); digits already placed in
-- the run are struck through, so the card reads as a complete set being
-- crossed off as the run fills.
local function drawCombo(font, mask, used, cx, y)
    local digits = {}
    for d = 1, 9 do
        if mask & (1 << d) ~= 0 then
            digits[#digits + 1] = d
        end
    end
    local dw = font:getTextWidth("8")
    local gap = 10
    local total = #digits * dw + (#digits - 1) * gap
    local x = cx - total // 2
    gfx.setFont(font)
    for _, d in ipairs(digits) do
        gfx.drawText(tostring(d), x, y)
        if used & (1 << d) ~= 0 then
            gfx.setColor(gfx.kColorBlack)
            gfx.fillRect(x - 2, y + font:getHeight() // 2, dw + 4, 2)
        end
        x = x + dw + gap
    end
end

function PanelView:draw(game)
    local x = PANEL_X
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(x - 2, 0, 400 - x + 2, 240)

    -- Masthead: puzzle label + rule, newsprint style
    gfx.setFont(self.mini)
    if game.lesson then
        -- "LESSON" eyebrow, then the full title wrapped below the rule (the
        -- timer is hidden during lessons, which frees that space).
        gfx.drawText("LESSON", x, 8)
        gfx.setColor(gfx.kColorBlack)
        gfx.drawLine(x, 20, 396, 20)
        gfx.drawTextInRect(game.lesson.title:upper(), x, 25, 396 - x, 26)
    else
        local label
        if game.mode == "drill" then
            label = Solver.DISPLAY_NAMES[game.drill_technique]:upper()
        else
            label = string.format("%s  /  %s",
                game.puzzle.size == "small" and "7 x 7" or "9 x 9",
                game.puzzle.difficulty:upper())
        end
        gfx.drawText(label, x, 8)
        gfx.setColor(gfx.kColorBlack)
        gfx.drawLine(x, 20, 396, 20)
        gfx.setFont(self.bold)
        gfx.drawText(BestTimes.format(game.elapsed_ms), x, 26)
        local best = game.best_times:get(game.puzzle.id)
        if best then
            gfx.setFont(self.mini)
            gfx.drawText("BEST " .. BestTimes.format(best), x + 70, 30)
        end
    end

    -- Current cell's runs
    local pair = game.puzzle.runIndex[game.cursor]
    local y = 52
    gfx.setFont(self.mini)
    for _, o in ipairs({ "a", "d" }) do
        local run = o == "a" and pair.across or pair.down
        if run then
            local marker = (game.book.open and game.book.orientation == o) and "> " or "  "
            gfx.drawText(marker .. runLabel(run), x, y)
            y = y + 13
        end
    end

    if game.book.open then
        self:drawBook(game, x, y + 6)
    else
        -- Controls footer
        gfx.setFont(self.mini)
        gfx.drawText("CRANK  digit", x, 200)
        gfx.drawText("B  combination book", x, 213)
        gfx.drawText("A  clear cell", x, 226)
    end
end

function PanelView:drawBook(game, x, y)
    local book = game.book
    local w, h = PANEL_W, 96

    -- Stacked card edges behind the top card
    gfx.setColor(gfx.kColorBlack)
    gfx.drawRect(x + 6, y + 6, w - 8, h)
    gfx.drawRect(x + 3, y + 3, w - 8, h)

    -- Top card, squeezed horizontally for a beat after a flip
    local cw = w - 8
    if self.flip_frames > 0 then
        cw = cw - self.flip_frames * ((w - 8) // 5)
        self.flip_frames = self.flip_frames - 1
    end
    local cx = x + (w - 8 - cw) // 2
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(cx, y, cw, h)
    gfx.setColor(gfx.kColorBlack)
    gfx.setLineWidth(2)
    gfx.drawRect(cx, y, cw, h)
    gfx.setLineWidth(1)

    if self.flip_frames > 0 then
        return -- mid-flip: card face hidden
    end

    local combos = book.combos
    if #combos == 0 then
        gfx.setFont(self.mini)
        gfx.drawTextAligned("NO COMBINATION", x + (w - 8) // 2, y + h // 2 - 6,
            kTextAlignment.center)
        gfx.drawTextAligned("CHECK ENTRIES", x + (w - 8) // 2, y + h // 2 + 7,
            kTextAlignment.center)
        return
    end

    local run = book.run
    -- Orientation tab on the card's top edge.
    local tabText = book.orientation == "a" and "ACROSS" or "DOWN"
    gfx.setFont(self.mini)
    local tabW = self.mini:getTextWidth(tabText) + 10
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(cx + 6, y - 6, tabW, 13)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    gfx.drawText(tabText, cx + 11, y - 4)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)

    gfx.drawTextAligned(string.format("%d IN %d", run.sum, #run.cells),
        x + (w - 8) // 2, y + 12, kTextAlignment.center)

    drawCombo(self.bold, combos[book.page],
        Board.usedDigits(game.board, run), x + (w - 8) // 2, y + h // 2 - 10)

    gfx.setFont(self.mini)
    gfx.drawTextAligned(string.format("%d / %d", book.page, #combos),
        x + w - 14, y + h - 16, kTextAlignment.right)

    -- Book controls footer
    gfx.drawText("CRANK  flip pages", x, y + h + 14)
    gfx.drawText("A  stamp as notes", x, y + h + 27)
    gfx.drawText("B  " .. (book.orientation == "a" and "down run" or "close book"), x, y + h + 40)
end
