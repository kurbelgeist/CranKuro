-- The lesson curriculum, transcribed from Just Kakuro's TutorialPuzzles.swift
-- and adapted to Playdate controls (crank instead of tap, B for the book).
-- Order matters: it is the technique curriculum order, the source of truth.
--
-- Step shapes:
--   { say = text }                          -- message, A advances
--   { hi = text, cells = {{r,c}, ...} }     -- message + highlighted cells
--   { entry = text, cell = {r,c}, digit = n } -- locked until digit placed
--   { free = text }                         -- solve the rest normally
--   { done = text }                         -- completion beat
-- Cell coordinates are 1-indexed on the full grid (clue border included).
--
-- Defines the global `Lessons`.

Lessons = {
    {
        id = "rules",
        technique = nil,
        title = "How Kakuro works",
        summary = "Runs, clues, and the no-repeat rule",
        board = "rules",
        steps = {
            { say = "Kakuro is a crossword with sums instead of words. Each white cell takes a digit from 1 to 9." },
            { hi = "A row or column of white cells is a run. The clue in the split cell is the run's total: top-right for across, bottom-left for down.",
              cells = { { 2, 2 }, { 2, 3 }, { 3, 2 }, { 3, 3 } } },
            { hi = "This across run must add to 3. Two different digits that sum to 3: only 1 and 2. A digit never repeats inside a run.",
              cells = { { 2, 2 }, { 2, 3 } } },
            { hi = "Which order? The down clue decides. This column adds to 4, so its two digits are 1 and 3. The shared cell must work for both.",
              cells = { { 2, 2 }, { 3, 2 } } },
            { entry = "The shared cell appears in both {1,2} and {1,3}, so it must be 1. Crank it in.",
              cell = { 2, 2 }, digit = 1 },
            { entry = "With 1 placed, the across run needs 2 more. Crank in the 2.",
              cell = { 2, 3 }, digit = 2 },
            { entry = "The down run needs 3 more. Crank in the 3.",
              cell = { 3, 2 }, digit = 3 },
            { entry = "Last cell: the bottom row must total 8, and 8 - 3 = 5.",
              cell = { 3, 3 }, digit = 5 },
            { done = "That's Kakuro: every run adds to its clue, no digit repeats in a run, and crossings decide the order. You just solved your first board." },
        },
    },
    {
        id = "norepeat",
        technique = "duplicateInRun",
        board = "norepeat",
        steps = {
            { say = Content.lesson.duplicateInRun },
            { hi = "Six across, three cells. 2+2+2 makes six, but a digit never repeats inside a run, so the only set left is 1, 2 and 3.",
              cells = { { 2, 2 }, { 2, 3 }, { 2, 4 } } },
            { hi = "Four down has the same trap: not 2+2. It has to be 1 and 3.",
              cells = { { 2, 2 }, { 3, 2 } } },
            { entry = "So this cell is 1 or 3. If it were 1, the 19 across would need 18 from two cells, and that's 9+9, a repeat. Crank in the 3.",
              cell = { 3, 2 }, digit = 3 },
            { entry = "Four down is settled now: its other cell takes the 1.",
              cell = { 2, 2 }, digit = 1 },
            { hi = "Place a digit, then sweep both of its runs. The 1 is spent, so the rest of the six across is 2 and 3.",
              cells = { { 2, 3 }, { 2, 4 } } },
            { entry = "19 across already has its 3, so the last two cells make 16. Since 8+8 is out, that leaves 7 and 9. That forces 11 down to be 2+9, not 3+8. Crank in the 9.",
              cell = { 3, 3 }, digit = 9 },
            { free = "Three cells left. Each run tells you exactly what's missing, and nothing repeats." },
            { done = "No Repeats does the quiet work: every digit you place is crossed off two runs at once, and every tidy even split (2+2, 8+8, 2+2+2) is illegal." },
        },
    },
    {
        id = "magic",
        technique = "magicBlock",
        board = "magic",
        steps = {
            { say = Content.lesson.magicBlock },
            { hi = "17 across in two cells: the only pair is 8+9. That's a magic block: before knowing the order, you know the digits.",
              cells = { { 2, 2 }, { 2, 3 } } },
            { hi = "The crossing 16 down is also magic: {7,9}. The shared corner must be in both {8,9} and {7,9}, so only 9 fits.",
              cells = { { 2, 2 } } },
            { entry = "Crank the 9 in where the two magic blocks cross.",
              cell = { 2, 2 }, digit = 9 },
            { entry = "The 17 run's other cell takes the remaining 8.",
              cell = { 2, 3 }, digit = 8 },
            { free = "The rest of the board is magic blocks crossing magic blocks. Finish it. Press B any time to open the combination book on a run." },
            { done = "Magic blocks first, always. Low sums (3, 4, 6, 7) and high sums (16, 17, 23, 24) are where every Kakuro cracks open." },
        },
    },
    {
        id = "cross",
        technique = "crossReference",
        board = "cross",
        steps = {
            { say = Content.lesson.crossReference },
            { hi = "No magic blocks here. 12 across can be 3+9, 4+8 or 5+7. But the down run's options overlap it in only a few digits.",
              cells = { { 2, 2 } } },
            { hi = "Work the corner: 12 across allows 3, 4, 5, 7, 8 and 9. 8 down allows 1, 2, 3, 5, 6 and 7. The overlap: 3, 5 and 7. The book (B) shows each run's sets.",
              cells = { { 2, 2 } } },
            { free = "Keep crossing clues until digits are forced. Solve the board, and lean on the book." },
            { done = "Cross-referencing turns two vague clues into one sharp fact. With magic blocks, it carries you through most easy puzzles." },
        },
    },
    -- Techniques without a scripted board teach with the lesson text and a
    -- free-solve exam on a drill board known to require them (iOS pattern).
    { id = "t3", technique = "minMaxBounds", board = nil },
    { id = "t4", technique = "nakedSingle", board = nil },
    { id = "t5", technique = "hiddenSingle", board = nil },
    { id = "t6", technique = "combinationReduction", board = nil },
    { id = "t7", technique = "surplusDeficit", board = nil },
}

-- Fill in titles and generic scripts for the drill-board lessons.
for _, lesson in ipairs(Lessons) do
    if lesson.technique then
        lesson.title = lesson.title or Solver.DISPLAY_NAMES[lesson.technique]
        lesson.summary = lesson.summary or Content.rule[lesson.technique]
    end
    if not lesson.steps then
        local name = Solver.DISPLAY_NAMES[lesson.technique]
        lesson.steps = {
            { say = Content.lesson[lesson.technique] },
            { say = Content.rule[lesson.technique] },
            { free = "Solve this board. It needs " .. name ..
                " at least once. Press B on any cell to see which digit sets still fit its runs." },
            { done = name .. " added to your toolkit. Drill it in Practice to make it automatic." },
        }
    end
end

-- The board for a lesson: a tutorial fixture or the technique's first drill.
function Lessons.boardFor(lesson)
    if lesson.board then
        return Puzzles.tutorials[lesson.board]
    end
    return Puzzles.drills[lesson.technique][1]
end
