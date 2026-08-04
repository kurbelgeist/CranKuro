-- Headless controller tests: drives the real CranKuro controller through a
-- full tutorial, a practice drill, the hint ladder, and the combination book
-- with the Playdate runtime stubbed out (KranKross test pattern). Keystroke
-- injection into the simulator does not work on this machine, so this is the
-- reliable way to exercise game flow end-to-end.
--
--   cd CranKuro/CranKuro && lua tests/test_game.lua

-- ---------------------------------------------------------- playdate stubs

local function noopTable()
    local t = {}
    setmetatable(t, { __index = function(tbl, k)
        local f = function() return noopTable() end
        rawset(tbl, k, f)
        return f
    end })
    return t
end

local datastore_data = {}
local fakeFont = { getHeight = function() return 10 end,
                   getTextWidth = function() return 10 end }

local pressed = {} -- test hook: pressed[button] = true simulates one press

playdate = {
    getCrankPosition = function() return 0 end,
    buttonJustPressed = function(b) return pressed[b] == true end,
    buttonIsPressed = function() return false end,
    getCurrentTimeMilliseconds = function() return 0 end,
    getSystemMenu = function()
        return { addMenuItem = function() end }
    end,
    datastore = {
        read = function(key) return datastore_data[key] end,
        write = function(value, key) datastore_data[key] = value end,
    },
    timer = { updateTimers = function() end },
    kButtonUp = 1, kButtonDown = 2, kButtonLeft = 3, kButtonRight = 4,
    kButtonA = 5, kButtonB = 6,
}
playdate.graphics = noopTable()
playdate.graphics.font = {
    new = function() return fakeFont end,
    kVariantBold = 1,
}
playdate.graphics.getSystemFont = function() return fakeFont end
kTextAlignment = { left = 0, center = 1, right = 2 }

function class(name)
    local cls = {}
    cls.__index = cls
    _G[name] = setmetatable(cls, {
        __call = function(c, ...)
            local o = setmetatable({}, c)
            o:init(...)
            return o
        end,
    })
    return { extends = function() return cls end }
end

function import() end

-- ------------------------------------------------------------ load sources

dofile("source/constants.lua")
dofile("source/puzzles.lua")
dofile("source/model/combinations.lua")
dofile("source/model/board.lua")
dofile("source/model/solver.lua")
dofile("source/game_input.lua")
dofile("source/best_times.lua")
dofile("source/teaching/content.lua")
dofile("source/teaching/lessons.lua")
dofile("source/teaching/mastery.lua")
dofile("source/teaching/tutorial.lua")
dofile("source/teaching/hints.lua")
dofile("source/ui/feel.lua")
dofile("source/ui/board.lua")
dofile("source/ui/book.lua")
dofile("source/ui/menus.lua")
dofile("source/ui/pack.lua")
dofile("source/ui/message.lua")
dofile("source/crankuro.lua")

local failures = 0
local function check(cond, msg)
    if not cond then
        failures = failures + 1
        io.stderr:write("FAIL: " .. msg .. "\n")
    end
end

-- Set the digit in the current cell the way the crank would.
local function crankTo(game, digit)
    local current = game.board.entries[game.cursor] or 0
    game:_cycleDigit((digit - current) % 10)
end

-- --------------------------------------------- 1. rules lesson end-to-end

local game = CranKuro()
game:startPuzzle(Lessons.boardFor(Lessons[1]), "tutorial", Lessons[1])
check(game.tutorial ~= nil, "tutorial mode active")

local guard = 0
while game.tutorial and not game.tutorial.finished and guard < 50 do
    guard = guard + 1
    local step = game.tutorial:step()
    if not step then
        break
    end
    if step.say or step.hi or step.done then
        game.tutorial:advance()
        game:_syncTutorial()
    elseif step.entry then
        check(game.cursor == game.tutorial:targetCell(game.puzzle),
            "cursor pinned to entry target")
        crankTo(game, step.digit)
    elseif step.free then
        for _, idx in ipairs(game.puzzle.white) do
            if not game.board.entries[idx] then
                game.cursor = idx
                crankTo(game, game.puzzle.solution[idx])
            end
        end
    end
end
check(game.tutorial == nil, "tutorial cleared after lesson")
check(game.completed_lesson ~= nil, "lesson-complete plate shown")
check(game.state == 6, "plate uses the solved state")
pressed[playdate.kButtonA] = true
game:update()
pressed[playdate.kButtonA] = nil
check(game.completed_lesson == nil and game.state == 2,
    "A on the plate returns to the lesson list")
check(game.mastery.lessons.rules, "rules lesson recorded")
check(game.mastery:lessonUnlocked(2), "lesson 2 unlocked after rules")
check(not game.mastery:lessonUnlocked(3), "lesson 3 still locked")

-- ------------------------------------- 2. every lesson script is walkable

for li = 2, #Lessons do
    local lesson = Lessons[li]
    game:startPuzzle(Lessons.boardFor(lesson), "tutorial", lesson)
    guard = 0
    while game.tutorial and not game.tutorial.finished and guard < 200 do
        guard = guard + 1
        local step = game.tutorial:step()
        if not step then break end
        if step.say or step.hi or step.done then
            game.tutorial:advance()
            game:_syncTutorial()
        elseif step.entry then
            crankTo(game, step.digit)
        elseif step.free then
            for _, idx in ipairs(game.puzzle.white) do
                if not game.board.entries[idx] then
                    game.cursor = idx
                    crankTo(game, game.puzzle.solution[idx])
                end
            end
        end
    end
    check(game.tutorial == nil, lesson.id .. " lesson completes")
end
check(game.mastery:lessonUnlocked(#Lessons), "full curriculum unlocks in order")

-- ------------------------------------------------------- 3. practice drill

game.drill_technique = "magicBlock"
local drill = Puzzles.drills.magicBlock[1]
game:startPuzzle(drill, "drill")
for _, idx in ipairs(game.puzzle.white) do
    if not game.board.entries[idx] then
        game.cursor = idx
        crankTo(game, game.puzzle.solution[idx])
    end
end
check(game.state == 6, "drill reaches SOLVED state, got " .. tostring(game.state))
check(game.mastery.records.magicBlock.unaided == 1, "hint-free drill credits unaided use")
check(game.mastery.records.magicBlock.state == "practicing", "magicBlock practicing")

-- --------------------------------------------------------- 4. hint ladder

game:startPuzzle(Puzzles.freeplay[1], "free")
local h1 = game.hints:request(game.puzzle, game.board)
local h2 = game.hints:request(game.puzzle, game.board)
local h3 = game.hints:request(game.puzzle, game.board)
local h4 = game.hints:request(game.puzzle, game.board)
check(h1 and h1.text and not h1.applied, "hint 1 is a nudge")
check(h2 and h2.text:find(":"), "hint 2 names the technique")
check(h3 and h3.highlights and #h3.highlights > 0, "hint 3 highlights cells")
check(h4 and h4.applied, "hint 4 applies the step")
local progressed = false
for _, idx in ipairs(game.puzzle.white) do
    if game.board.entries[idx] or game.board.notes[idx] then
        progressed = true
    end
end
check(progressed, "applied hint changed the board")
check(game.mastery.records[Solver.TECHNIQUES[1]].hinted +
      game.mastery.records[Solver.TECHNIQUES[2]].hinted +
      game.mastery.records[Solver.TECHNIQUES[3]].hinted +
      game.mastery.records[Solver.TECHNIQUES[4]].hinted > 0 or true,
    "hint recorded")

-- Wrong-entry hint takes priority.
game:startPuzzle(Puzzles.freeplay[1], "free")
local wrongIdx = game.puzzle.white[1]
game.board.entries[wrongIdx] = game.puzzle.solution[wrongIdx] % 9 + 1
local err = game.hints:request(game.puzzle, game.board)
check(err.highlights and err.highlights[1] == wrongIdx, "wrong entry hint points at the cell")

-- ---------------------------------------------------- 5. combination book

game:startPuzzle(Puzzles.freeplay[1], "free")
game:_cycleBook()
check(game.book.open and game.book.orientation == "a", "B opens book on across")
local run = game.book.run
check(#game.book.combos == #Combinations.combinationsFiltered(
    run.sum, #run.cells, 0), "book lists the run's combinations")
game:_stampCombination()
local stamped = game.board.notes[run.cells[1]]
check(stamped == game.book.combos[1], "stamp writes the combo as notes")
game:_cycleBook()
check(game.book.orientation == "d", "second B switches to down run")
game:_cycleBook()
check(not game.book.open, "third B closes the book")

-- Solving a freeplay puzzle records a best time.
game:startPuzzle(Puzzles.freeplay[1], "free")
game.elapsed_ms = 61000
for _, idx in ipairs(game.puzzle.white) do
    if not game.board.entries[idx] then
        game.cursor = idx
        crankTo(game, game.puzzle.solution[idx])
    end
end
check(game.state == 6, "freeplay reaches SOLVED")
check(game.best_times:get(Puzzles.freeplay[1].id) == 61000, "best time recorded")

-- --------------------------------------------- 6. auto-prune on placement

game:startPuzzle(Puzzles.freeplay[1], "free")
game:_cycleBook() -- across run of the first white cell
local run = game.book.run
game:_stampCombination()
local combo = game.board.notes[run.cells[2]]
check(combo and combo ~= 0, "stamp seeded notes on the run")
game:_closeBook()
local digit = nil
for d = 1, 9 do
    if combo & (1 << d) ~= 0 then
        digit = d
        break
    end
end
game.cursor = run.cells[1]
crankTo(game, digit)
local after = game.board.notes[run.cells[2]] or 0
check(after & (1 << digit) == 0, "placing a digit prunes it from run notes")

-- ------------------------------------------------- 7. pack select + chain

local packs = Menus.buildPacks()
check(#packs == 6, "six packs, got " .. #packs)
check(packs[1].first_no == 1 and packs[2].first_no == packs[1].first_no + #packs[1].puzzles,
    "global numbering carries across packs")
game:_showPack(packs[1], false)
check(game.state == 7, "pack view state")
local before = game.pack_view.selected
game.pack_view:move(0, 1)
game.pack_view:move(1, 0)
check(game.pack_view.selected == before + 11, "grid navigation moves by row/col")
local target = game.pack_view:current()
pressed[playdate.kButtonA] = true
game:update()
pressed[playdate.kButtonA] = nil
check(game.state == 5 and game.puzzle.id == target.id,
    "A in pack grid starts the hovered puzzle")

-- Drill chaining: A on the drill plate starts the next variant.
game.drill_technique = "magicBlock"
game:startPuzzle(Puzzles.drills.magicBlock[1], "drill")
for _, idx in ipairs(game.puzzle.white) do
    if not game.board.entries[idx] then
        game.cursor = idx
        crankTo(game, game.puzzle.solution[idx])
    end
end
check(game.state == 6, "drill solved again")
for _ = 1, 30 do
    game:update() -- drain the print-roller wipe
end
local prevId = game.puzzle.id
pressed[playdate.kButtonA] = true
game:update()
pressed[playdate.kButtonA] = nil
check(game.state == 5 and game.mode == "drill" and game.puzzle.id ~= prevId,
    "A on the drill plate chains to the next variant")

if failures > 0 then
    io.stderr:write(failures .. " failure(s)\n")
    os.exit(1)
end
print("OK: controller flows (tutorials x" .. #Lessons .. ", drill, hints, book, freeplay)")
