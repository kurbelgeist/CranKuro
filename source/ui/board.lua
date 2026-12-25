-- Board rendering: the newsprint puzzle page. White play cells with hairline
-- grid, block cells in a fine checker dither, clue cells solid black with
-- white sums split by a diagonal. Nothing here animates; motion lives in
-- ui/feel.lua so the page reads as printed.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("BoardView").extends()

function BoardView:init()
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.bold = gfx.getSystemFont(gfx.font.kVariantBold)
end

-- Compute layout for a puzzle. Call when a puzzle starts. `reserveBottom`
-- keeps the board clear of the message strip (tutorial mode shows it
-- persistently); cells shrink if the default size wouldn't fit above it.
function BoardView:setPuzzle(puzzle, reserveBottom)
    self.puzzle = puzzle
    local dim = math.max(puzzle.rows, puzzle.cols)
    local available = Constants.SCREEN_H - (reserveBottom or 0)
    self.cell = math.min(Constants.CELL_SIZE[dim] or 26,
        (available - 4) // puzzle.rows)
    self.x0 = Constants.BOARD_MARGIN
    self.y0 = math.max(2, (available - self.cell * puzzle.rows) // 2)
end

function BoardView:cellRect(idx)
    local r, c = Board.rowcol(self.puzzle, idx)
    return self.x0 + (c - 1) * self.cell, self.y0 + (r - 1) * self.cell, self.cell
end

-- Light staggered-dot pattern for plain block cells: reads as newsprint
-- shading, so the solid-black clue cells pop.
local BLOCK_PATTERN <const> = { 0x77, 0xFF, 0xDD, 0xFF, 0x77, 0xFF, 0xDD, 0xFF }

-- Which runs a clue cell heads: returns acrossRun, downRun (either nil).
local function headedRuns(puzzle, idx)
    local a, d = nil, nil
    for _, run in ipairs(puzzle.runs) do
        if run.clue == idx then
            if run.o == "a" then
                a = run
            else
                d = run
            end
        end
    end
    return a, d
end

function BoardView:draw(state, cursor, activeRun, highlights, satisfied)
    local puzzle = self.puzzle
    local s = self.cell

    -- Cells
    for idx = 1, puzzle.rows * puzzle.cols do
        local x, y = self:cellRect(idx)
        if puzzle.isWhite[idx] then
            gfx.setColor(gfx.kColorWhite)
            gfx.fillRect(x, y, s, s)
            gfx.setColor(gfx.kColorBlack)
            gfx.drawRect(x, y, s, s)

            local entry = state.entries[idx]
            if entry then
                gfx.setFont(self.bold)
                gfx.drawTextAligned(tostring(entry), x + s // 2,
                    y + (s - self.bold:getHeight()) // 2, kTextAlignment.center)
            else
                local notes = state.notes[idx]
                if notes and notes ~= 0 then
                    gfx.setFont(self.mini)
                    local third = (s - 2) // 3
                    for d = 1, 9 do
                        if notes & (1 << d) ~= 0 then
                            local nx = x + 2 + ((d - 1) % 3) * third
                            local ny = y + 1 + ((d - 1) // 3) * third
                            -- Mini Sans digits are 6 px wide; centring them as
                            -- 4 px put the right column on the cell border.
                            gfx.drawText(tostring(d), nx + (third - 6) // 2, ny)
                        end
                    end
                end
            end
        else
            local a, d = headedRuns(puzzle, idx)
            if a or d then
                gfx.setColor(gfx.kColorBlack)
                gfx.fillRect(x, y, s, s)
                gfx.setColor(gfx.kColorWhite)
                gfx.drawLine(x, y, x + s - 1, y + s - 1)
                gfx.setFont(self.mini)
                gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
                if a then
                    gfx.drawTextAligned(tostring(a.sum), x + s - 2,
                        y + 2, kTextAlignment.right)
                end
                if d then
                    gfx.drawText(tostring(d.sum), x + 2, y + s - 11)
                end
                gfx.setImageDrawMode(gfx.kDrawModeCopy)
                -- Satisfied runs get their clue struck through, print-style.
                if satisfied then
                    gfx.setColor(gfx.kColorWhite)
                    if a and satisfied[a.id] then
                        local tw = self.mini:getTextWidth(tostring(a.sum))
                        gfx.fillRect(x + s - 3 - tw, y + 7, tw + 2, 1)
                    end
                    if d and satisfied[d.id] then
                        local tw = self.mini:getTextWidth(tostring(d.sum))
                        gfx.fillRect(x + 1, y + s - 6, tw + 2, 1)
                    end
                end
            else
                gfx.setPattern(BLOCK_PATTERN)
                gfx.fillRect(x, y, s, s)
                gfx.setColor(gfx.kColorBlack)
                gfx.drawRect(x, y, s, s)
            end
        end
    end

    -- Active run marker (while the combination book is open): each cell of
    -- the run gets an underline, like a looked-up entry underlined in print.
    -- Drawn inside the cells -- an outer outline vanishes against black
    -- clue-cell neighbors.
    if activeRun then
        gfx.setColor(gfx.kColorBlack)
        for _, idx in ipairs(activeRun.cells) do
            local x, y = self:cellRect(idx)
            gfx.fillRect(x + 4, y + s - 5, s - 8, 2)
        end
    end

    -- Teaching highlights: 2px inner frames (tutorial steps, hint focus).
    if highlights then
        gfx.setColor(gfx.kColorBlack)
        gfx.setLineWidth(2)
        for _, idx in ipairs(highlights) do
            local x, y = self:cellRect(idx)
            gfx.drawRect(x + 3, y + 3, s - 6, s - 6)
        end
        gfx.setLineWidth(1)
    end

    -- Cursor: heavy frame with a white separation ring, unmissable at 26px.
    if cursor then
        local x, y = self:cellRect(cursor)
        gfx.setColor(gfx.kColorWhite)
        gfx.fillRect(x - 2, y - 2, s + 4, 2)
        gfx.fillRect(x - 2, y + s, s + 4, 2)
        gfx.fillRect(x - 2, y, 2, s)
        gfx.fillRect(x + s, y, 2, s)
        gfx.setColor(gfx.kColorBlack)
        gfx.setLineWidth(3)
        gfx.drawRect(x + 2, y + 2, s - 4, s - 4)
        gfx.setLineWidth(1)
    end
end
