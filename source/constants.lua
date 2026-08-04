-- Layout metrics and shared constants. The look is "1-bit newsprint puzzle
-- page": white play cells with hairline grid, solid black clue cells with
-- white sums, everything still except the combination book.

Constants = {
    SCREEN_W = 400,
    SCREEN_H = 240,

    -- Board cell size by grid dimension (incl. the clue border row/col).
    -- 7x7 small boards get 32px cells, 9x9 medium boards 26px; tiny tutorial
    -- boards get big cells so they don't look lost on the page.
    CELL_SIZE = { [3] = 52, [4] = 48, [5] = 40, [6] = 36, [7] = 32, [8] = 28, [9] = 26 },

    BOARD_MARGIN = 4, -- outer margin around the board

    -- Right-hand panel (timer, run info, combination book) starts here.
    PANEL_X = 244,

    -- Input feel
    REPEAT_DELAY = 14, -- frames before a held d-pad button repeats
    REPEAT_RATE = 5, -- frames between repeats once repeating
    CRANK_DIGIT_DEGREES = 120, -- crank per digit step in a cell
    CRANK_PAGE_DEGREES = 60, -- crank per combination-book page flip

    ALL_DIGITS = 0x3FE,

    MESSAGE_H = 62, -- bottom message strip height (tutorials, hints)
}
