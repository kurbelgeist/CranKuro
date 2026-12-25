-- Central controller. States: MENU, LESSONS, PRACTICE, SELECT (puzzle list),
-- PLAYING, SOLVED. While PLAYING, `mode` is "free", "drill" or "tutorial".
-- The combination book is a sub-mode of PLAYING: the crank either cycles the
-- digit in the current cell or flips book pages, never both.
-- All feedback fires from here -- single owner per event.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("CranKuro").extends()

local STATE_MENU <const> = 1
local STATE_LESSONS <const> = 2
local STATE_PRACTICE <const> = 3
local STATE_SELECT <const> = 4
local STATE_PLAYING <const> = 5
local STATE_SOLVED <const> = 6
local STATE_PACK <const> = 7

local ALL <const> = 0x3FE

function CranKuro:init()
    self.input = GameInput()
    self.best_times = BestTimes()
    self.mastery = Mastery()
    self.hints = Hints(self.mastery)
    self.board_view = BoardView()
    self.panel = PanelView()
    self.message = MessageBar()

    self:showMenu()

    local menu = pd.getSystemMenu()
    menu:addMenuItem("hint", function()
        self:requestHint()
    end)
    menu:addMenuItem("main menu", function()
        self:showMenu()
    end)
    menu:addMenuItem("restart", function()
        self:restart()
    end)
end

-- System-menu restart. A finished lesson has cleared self.lesson, so replay
-- the one on the completion plate; with no lesson at all, go to the menu.
function CranKuro:restart()
    if self.state ~= STATE_PLAYING and self.state ~= STATE_SOLVED then
        return
    end
    if self.mode == "tutorial" then
        local lesson = self.lesson or self.completed_lesson
        if not lesson then
            self:showMenu()
            return
        end
        self:startPuzzle(self.puzzle_def, "tutorial", lesson)
        return
    end
    if self.mode == "free" then
        self.best_times:dropBoard(self.puzzle.id)
    end
    self:startPuzzle(self.puzzle_def, self.mode, self.lesson)
end

-- System menu opened: bank the time played so far.
function CranKuro:gameWillPause()
    if self.state == STATE_PLAYING and self.last_ms then
        local now = pd.getCurrentTimeMilliseconds()
        self.elapsed_ms = self.elapsed_ms + (now - self.last_ms)
        self.last_ms = now
    end
end

-- System menu closed: menu time does not count, and crank turned inside the
-- menu must not type a digit.
function CranKuro:gameWillResume()
    self.last_ms = pd.getCurrentTimeMilliseconds()
    self.input:clear_crank()
end

-- ------------------------------------------------------------- navigation

function CranKuro:_showList(state, view)
    self.state = state
    self.list = view
    self.completed_lesson = nil
    self.input:reset()
    self.message:clear()
    self.dirty = true
end

-- Leaving a puzzle from the list keeps what is on the board.
function CranKuro:keepBoard()
    if self.state == STATE_PLAYING and self.mode == "free" then
        self:gameWillPause()
        self.best_times:keepBoard(self.puzzle.id, self.board, self.elapsed_ms)
    end
end

function CranKuro:showMenu()
    self:keepBoard()
    self:_showList(STATE_MENU, Menus.main(self.mastery, self.best_times))
end

function CranKuro:startPuzzle(def, mode, lesson)
    self.notes_cell = nil
    self.puzzle_def = def
    self.completed_lesson = nil
    self.wipe = nil
    self.mode = mode or "free"
    self.puzzle = Board.load(def)
    self.board = Board.newState(self.puzzle)
    self.board_view:setPuzzle(self.puzzle,
        (mode == "tutorial") and Constants.MESSAGE_H or 0)
    self.cursor = self.puzzle.white[1]
    self.book = { open = false }
    self.elapsed_ms = (self.mode == "free"
        and self.best_times:loadBoard(self.puzzle.id, self.board, self.puzzle.isWhite)) or 0
    self.last_ms = pd.getCurrentTimeMilliseconds()
    self.input:reset()
    self.hints:reset()
    self.highlights = nil
    self.message:clear()

    if self.mode == "tutorial" then
        self.lesson = lesson
        self.tutorial = Tutorial(lesson)
        self:_syncTutorial()
    else
        self.lesson = nil
        self.tutorial = nil
    end

    self.satisfied = {}
    self:_recomputeSatisfied(false)
    self.state = STATE_PLAYING
    self.dirty = true
end

-- A run is satisfied when fully entered at the right sum with no repeat.
-- Newly satisfied runs get the strike + chime (announced at most once per
-- change, even if one digit finishes two runs).
function CranKuro:_recomputeSatisfied(announce)
    local now = {}
    local newlyDone = false
    for _, run in ipairs(self.puzzle.runs) do
        local sum, seen, complete = 0, 0, true
        for _, idx in ipairs(run.cells) do
            local d = self.board.entries[idx]
            if not d or seen & (1 << d) ~= 0 then
                complete = false
                break
            end
            seen = seen | (1 << d)
            sum = sum + d
        end
        if complete and sum == run.sum then
            now[run.id] = true
            if not self.satisfied[run.id] then
                newlyDone = true
            end
        end
    end
    self.satisfied = now
    if announce and newlyDone then
        Feel.runDone()
    end
end

function CranKuro:update()
    if self.state == STATE_PLAYING then
        self:_updatePlaying()
    elseif self.state == STATE_SOLVED then
        self:_updateSolved()
    elseif self.state == STATE_PACK then
        self:_updatePack()
    else
        self:_updateList()
    end
end

function CranKuro:_showPack(pack, keepSelection)
    local selected = keepSelection and self.pack_view and self.pack_view.selected
    self.current_pack = pack
    self.pack_view = PackView(pack, self.best_times)
    if selected then
        self.pack_view.selected = math.min(selected, self.pack_view:count())
    end
    self.state = STATE_PACK
    self.input:reset()
    self.message:clear()
    self.dirty = true
end

function CranKuro:_updatePack()
    local view = self.pack_view
    if self.input:repeats(pd.kButtonUp) then
        self.dirty = view:move(-1, 0) or self.dirty
    elseif self.input:repeats(pd.kButtonDown) then
        self.dirty = view:move(1, 0) or self.dirty
    elseif self.input:repeats(pd.kButtonLeft) then
        self.dirty = view:move(0, -1) or self.dirty
    elseif self.input:repeats(pd.kButtonRight) then
        self.dirty = view:move(0, 1) or self.dirty
    elseif pd.buttonJustPressed(pd.kButtonA) then
        self:startPuzzle(view:current(), "free")
        return
    elseif pd.buttonJustPressed(pd.kButtonB) then
        self:_showList(STATE_SELECT, Menus.puzzles(self.best_times))
        return
    end
    if self.dirty then
        view:draw()
        self.dirty = false
    end
end

-- ------------------------------------------------------------------ lists

function CranKuro:_updateList()
    if self.input:repeats(pd.kButtonDown) then
        self.dirty = self.list:move(1) or self.dirty
    elseif self.input:repeats(pd.kButtonUp) then
        self.dirty = self.list:move(-1) or self.dirty
    elseif pd.buttonJustPressed(pd.kButtonB) then
        if self.state ~= STATE_MENU then
            self:showMenu()
        end
    elseif pd.buttonJustPressed(pd.kButtonA) then
        local data = self.list:current()
        if self.state == STATE_MENU then
            if data == "learn" then
                self:_showList(STATE_LESSONS, Menus.lessons(self.mastery))
            elseif data == "puzzles" then
                self:_showList(STATE_SELECT, Menus.puzzles(self.best_times))
            elseif data == "practice" then
                self:_showList(STATE_PRACTICE, Menus.practice(self.mastery))
            end
        elseif self.state == STATE_LESSONS and data then
            self:startPuzzle(Lessons.boardFor(data), "tutorial", data)
        elseif self.state == STATE_PRACTICE and data then
            local variants = Puzzles.drills[data]
            local n = self.mastery.records[data].drills % #variants + 1
            self.drill_technique = data
            self:startPuzzle(variants[n], "drill")
        elseif self.state == STATE_SELECT and data then
            self:_showPack(data, false)
        end
        return
    end
    if self.dirty then
        self.list:draw()
        self.dirty = false
    end
end

-- ----------------------------------------------------------------- playing

function CranKuro:_seek(dr, dc)
    local r, c = Board.rowcol(self.puzzle, self.cursor)
    while true do
        r, c = r + dr, c + dc
        if r < 1 or r > self.puzzle.rows or c < 1 or c > self.puzzle.cols then
            return nil
        end
        local idx = c + (r - 1) * self.puzzle.cols
        if self.puzzle.isWhite[idx] then
            return idx
        end
    end
end

function CranKuro:_move(dr, dc)
    self.notes_cell = nil
    if self.book.open then
        self:_closeBook()
    end
    local idx = self:_seek(dr, dc)
    if idx and idx ~= self.cursor then
        self.cursor = idx
        -- Partial crank travel belongs to the old cell (CranKpipe lesson).
        self.input:clear_crank()
        self.dirty = true
    end
end

function CranKuro:_activeRun()
    local pair = self.puzzle.runIndex[self.cursor]
    if self.book.orientation == "a" then
        return pair.across
    end
    return pair.down
end

function CranKuro:_openBook(orientation)
    self.notes_cell = nil
    self.book.open = true
    self.book.orientation = orientation
    local run = self:_activeRun()
    self.book.run = run
    self.book.combos = Combinations.combinationsFiltered(
        run.sum, #run.cells, Board.usedDigits(self.board, run))
    self.book.page = 1
    self.input:clear_crank()
    self.dirty = true
end

function CranKuro:_closeBook()
    self.book.open = false
    self.input:clear_crank()
    self.dirty = true
end

function CranKuro:_cycleBook()
    if not self.book.open then
        self:_openBook("a")
    elseif self.book.orientation == "a" then
        self:_openBook("d")
    else
        self:_closeBook()
    end
end

function CranKuro:_stampCombination()
    local combo = self.book.combos[self.book.page]
    if not combo then
        return
    end
    local run = self.book.run
    local used = Board.usedDigits(self.board, run)
    local free = combo & ~used
    for _, idx in ipairs(run.cells) do
        if not self.board.entries[idx] then
            local base = self.board.notes[idx]
            if not base or base == 0 then
                base = ALL
            end
            self.board.notes[idx] = base & free
        end
    end
    Feel.stamp()
    self:_boardChanged()
end

function CranKuro:_boardChanged()
    self.hints:boardChanged()
    self:_recomputeSatisfied(true)
    -- The open book lists combinations filtered by placed digits; refresh it
    -- so a hint-applied placement can't leave it stale.
    if self.book.open then
        local run = self.book.run
        self.book.combos = Combinations.combinationsFiltered(
            run.sum, #run.cells, Board.usedDigits(self.board, run))
        self.book.page = math.min(self.book.page, math.max(1, #self.book.combos))
    end
    self.highlights = nil
    self.message:clear()
    self.dirty = true
end

function CranKuro:_cycleDigit(steps)
    if self.notes_cell ~= self.cursor then
        self.notes_cell, self.notes_base = self.cursor, {}
        for k, v in pairs(self.board.notes) do self.notes_base[k] = v end
    end
    for k, v in pairs(self.notes_base) do
        if not self.board.entries[k] then self.board.notes[k] = v end
    end
    local entry = ((self.board.entries[self.cursor] or 0) + steps) % 10
    if entry < 0 then
        entry = entry + 10
    end
    if entry == 0 then
        self.board.entries[self.cursor] = nil
        Feel.clear()
    else
        self.board.entries[self.cursor] = entry
        self.board.notes[self.cursor] = nil
        Feel.tick()
        -- Busywork reduction (iOS auto-notes rule): a placed digit can't
        -- appear elsewhere in its runs, so prune it from their notes.
        local pair = self.puzzle.runIndex[self.cursor]
        for _, run in ipairs({ pair.across, pair.down }) do
            for _, idx in ipairs(run.cells) do
                local notes = self.board.notes[idx]
                if notes and not self.board.entries[idx] then
                    local left = notes & ~(1 << entry)
                    self.board.notes[idx] = left ~= 0 and left or nil
                end
            end
        end
    end
    self:_boardChanged()

    if self.tutorial and entry ~= 0 then
        self.tutorial:onEntry(self.puzzle, self.cursor, entry)
        self:_syncTutorial()
    end

    if Board.isSolved(self.board) then
        if self.tutorial then
            self.tutorial:onSolved()
            self:_syncTutorial()
        else
            self:_solved()
        end
    end
end

function CranKuro:_clearCell()
    self.notes_cell = nil
    if self.board.entries[self.cursor] or self.board.notes[self.cursor] then
        self.board.entries[self.cursor] = nil
        self.board.notes[self.cursor] = nil
        self:_boardChanged()
    end
end

function CranKuro:_solved()
    self.solve_ms = self.elapsed_ms
    if self.mode == "free" then
        self.new_best = self.best_times:update(self.puzzle.id, self.solve_ms)
        self.best_times:dropBoard(self.puzzle.id)
    else
        self.new_best = false
    end
    if self.mode == "drill" then
        self.mastery:drillCompleted(self.drill_technique, self.hints.used)
    end
    self.state = STATE_SOLVED
    self.wipe = 26 -- "goes to print" roller sweep before the popup
    self.dirty = true
end

-- Pin cursor / show step text after any tutorial state change.
function CranKuro:_syncTutorial()
    local tut = self.tutorial
    if tut.finished then
        self.tutorial = nil
        self.mastery:lessonCompleted(tut.lesson)
        Feel.fanfare()
        -- Completion beat: a plate before returning to the lesson list.
        self.completed_lesson = tut.lesson
        self.lesson = nil
        self.message:clear()
        self.state = STATE_SOLVED
        self.dirty = true
        return
    end
    local target = tut:targetCell(self.puzzle)
    if target then
        self.cursor = target
    end
    self.highlights = tut:highlights(self.puzzle)
    self.message:show(tut:messageText(), tut:isMessage() and "A: next" or nil)
    self.dirty = true
end

function CranKuro:requestHint()
    self.notes_cell = nil
    if self.state ~= STATE_PLAYING or self.tutorial then
        return
    end
    local result = self.hints:request(self.puzzle, self.board)
    if result then
        if result.applied then
            Feel.place()
            -- Before the message and highlights are set, as it clears both:
            -- this also refreshes an open combination book.
            self:_boardChanged()
        end
        self.message:show(result.text, "B: dismiss")
        self.highlights = result.highlights
        if result.applied then
            -- the hint may have placed the last digit
            if Board.isSolved(self.board) then
                self:_solved()
                return
            end
        elseif result.text:find("wrong") then
            Feel.error()
        end
        self.dirty = true
    end
end

function CranKuro:_updatePlaying()
    local now = pd.getCurrentTimeMilliseconds()
    local last_second = self.elapsed_ms // 1000
    self.elapsed_ms = self.elapsed_ms + (now - self.last_ms)
    self.last_ms = now
    if self.elapsed_ms // 1000 ~= last_second then
        self.dirty = true
    end

    local tut = self.tutorial
    local allowMove = not tut or tut:allowsMovement()
    local allowEntry = not tut or tut:allowsEntry()

    if allowMove then
        if self.input:repeats(pd.kButtonUp) then
            self:_move(-1, 0)
        elseif self.input:repeats(pd.kButtonDown) then
            self:_move(1, 0)
        elseif self.input:repeats(pd.kButtonLeft) then
            self:_move(0, -1)
        elseif self.input:repeats(pd.kButtonRight) then
            self:_move(0, 1)
        end
    end

    if pd.buttonJustPressed(pd.kButtonA) then
        if tut and tut:isMessage() then
            tut:advance()
            self:_syncTutorial()
            if self.state ~= STATE_PLAYING then
                return
            end
        elseif self.book.open then
            self:_stampCombination()
        elseif allowEntry then
            self:_clearCell()
        end
    elseif pd.buttonJustPressed(pd.kButtonB) then
        if self.message.text and not (tut and tut:messageText()) then
            self.message:clear()
            self.highlights = nil
            self.dirty = true
        else
            self:_cycleBook()
        end
    end

    if self.book.open then
        local steps = self.input:crank_steps(Constants.CRANK_PAGE_DEGREES)
        if steps ~= 0 and #self.book.combos > 0 then
            local n = #self.book.combos
            self.book.page = (self.book.page - 1 + steps) % n + 1
            self.panel:pageFlipped()
            Feel.page()
            self.dirty = true
        end
    elseif allowEntry then
        local steps = self.input:crank_steps(Constants.CRANK_DIGIT_DEGREES)
        if steps ~= 0 then
            self:_cycleDigit(steps)
        end
    else
        -- Read-only step (tutorial message): keep the crank reference fresh
        -- so turning it while reading does not type on the next entry step.
        self.input:clear_crank()
    end
    if self.state ~= STATE_PLAYING then
        return
    end

    if self.dirty or self.panel.flip_frames > 0 then
        gfx.clear(gfx.kColorWhite)
        self.board_view:draw(self.board, self.cursor,
            self.book.open and self.book.run or nil, self.highlights,
            self.satisfied)
        self.panel:draw(self)
        local h = not self.tutorial and self.highlights and self.highlights[1]
        local _, hy, hs = self.board_view:cellRect(h or 1)
        self.message:draw(h and hy + hs > 240 - Constants.MESSAGE_H)
        self.dirty = false
    end
end

-- ------------------------------------------------------------------ solved

function CranKuro:_updateSolved()
    -- "Goes to print": a solid roller sweeps the page once, then the popup.
    if self.wipe and self.wipe > 0 then
        self.wipe = self.wipe - 1
        gfx.clear(gfx.kColorWhite)
        self.board_view:draw(self.board, nil, nil, nil, self.satisfied)
        local total = 26
        local progress = (total - self.wipe) / total
        local rx = math.floor(progress * 460) - 60
        gfx.setColor(gfx.kColorBlack)
        gfx.fillRect(rx, 0, 60, 240)
        gfx.setPattern({ 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55, 0xAA, 0x55 })
        gfx.fillRect(rx - 8, 0, 8, 240)
        gfx.fillRect(rx + 60, 0, 8, 240)
        gfx.setColor(gfx.kColorBlack)
        if self.wipe == 0 then
            if self.mode == "free" then
                Feel.solvedFanfare()
            else
                Feel.fanfare()
            end
            self.dirty = true
        end
        return
    end

    if pd.buttonJustPressed(pd.kButtonA) then
        if self.completed_lesson then
            self.completed_lesson = nil
            self:_showList(STATE_LESSONS, Menus.lessons(self.mastery))
        elseif self.mode == "drill" then
            -- Chain straight into the next variant; B (below) exits to the list.
            local variants = Puzzles.drills[self.drill_technique]
            local n = self.mastery.records[self.drill_technique].drills % #variants + 1
            self:startPuzzle(variants[n], "drill")
        elseif self.mode == "free" and self.current_pack then
            self:_showPack(self.current_pack, true)
        elseif self.mode == "free" then
            self:_showList(STATE_SELECT, Menus.puzzles(self.best_times))
        else
            self:showMenu()
        end
        return
    elseif pd.buttonJustPressed(pd.kButtonB) then
        if self.completed_lesson then
            self.completed_lesson = nil
            self:_showList(STATE_LESSONS, Menus.lessons(self.mastery))
        elseif self.mode == "drill" then
            self:_showList(STATE_PRACTICE, Menus.practice(self.mastery))
        elseif self.mode == "free" and self.current_pack then
            self:_showPack(self.current_pack, true)
        else
            self:showMenu()
        end
        return
    end
    if self.dirty then
        gfx.clear(gfx.kColorWhite)
        self.board_view:draw(self.board, nil, nil, nil, self.satisfied)
        self:_drawPlate()
        self.dirty = false
    end
end

-- The completion plate, styled as a print stamp: double-rule border, an
-- eyebrow line naming what was finished, the big verdict, and a footer.
function CranKuro:_drawPlate()
    local w, h = 230, 96
    local x, y = (400 - w) // 2, (240 - h) // 2
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(x, y, w, h)
    gfx.setColor(gfx.kColorBlack)
    gfx.setLineWidth(2)
    gfx.drawRect(x, y, w, h)
    gfx.setLineWidth(1)
    gfx.drawRect(x + 4, y + 4, w - 8, h - 8)

    local mini = gfx.font.new("fonts/Mini Sans")
    local bold = gfx.getSystemFont(gfx.font.kVariantBold)

    local eyebrow, verdict, timeline, footer
    if self.completed_lesson then
        eyebrow = "LESSON " .. self.completed_lesson.title:upper():sub(1, 24)
        verdict = "COMPLETE"
        timeline = nil
        footer = "A: BACK TO LESSONS"
    elseif self.mode == "drill" then
        eyebrow = "DRILL - " .. Solver.DISPLAY_NAMES[self.drill_technique]:upper()
        verdict = "SOLVED"
        timeline = BestTimes.format(self.solve_ms)
        footer = self.hints.used and "HINT USED - A: NEXT DRILL  B: LIST"
            or "+1 UNAIDED - A: NEXT DRILL  B: LIST"
    else
        local no = Menus.puzzleNumber(self.puzzle_def)
        eyebrow = no and ("PUZZLE No. " .. no) or "PUZZLE"
        verdict = "SOLVED"
        timeline = BestTimes.format(self.solve_ms)
        footer = self.new_best and "NEW BEST"
            or ("BEST " .. BestTimes.format(self.best_times:get(self.puzzle.id)))
    end

    gfx.setFont(mini)
    gfx.drawTextAligned(eyebrow, 200, y + 12, kTextAlignment.center)
    gfx.setFont(bold)
    gfx.drawTextAligned(verdict, 200, y + 28, kTextAlignment.center)
    if timeline then
        gfx.drawTextAligned(timeline, 200, y + 50, kTextAlignment.center)
    end
    gfx.setFont(mini)
    gfx.drawTextAligned(footer, 200, y + h - 20, kTextAlignment.center)
end
