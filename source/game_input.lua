-- Crank and button input. The crank never navigates (house rule): it cycles
-- the digit in the current cell, or flips combination-book pages while the
-- book is open. D-pad navigation gets held-button auto-repeat.

local pd <const> = playdate

class("GameInput").extends()

local FULL <const> = 360
local HALF <const> = 180

function GameInput:init()
    self.last_crank = pd.getCrankPosition()
    self.accumulator = 0
    self.held = {}
end

function GameInput:reset()
    self.last_crank = pd.getCrankPosition()
    self.accumulator = 0
    self.held = {}
end

-- Crank delta since last call, wraparound-corrected.
function GameInput:_crank_delta()
    local pos = pd.getCrankPosition()
    local delta = pos - self.last_crank
    if delta > HALF then
        delta = delta - FULL
    elseif delta < -HALF then
        delta = delta + FULL
    end
    self.last_crank = pos
    return delta
end

-- Number of whole steps of `degrees` the crank moved (signed), consuming
-- them from the accumulator.
function GameInput:crank_steps(degrees)
    self.accumulator = self.accumulator + self:_crank_delta()
    local steps = 0
    while self.accumulator >= degrees do
        self.accumulator = self.accumulator - degrees
        steps = steps + 1
    end
    while self.accumulator <= -degrees do
        self.accumulator = self.accumulator + degrees
        steps = steps - 1
    end
    return steps
end

-- Drop any partial crank progress (on mode switches, so half a digit turn
-- does not leak into the book).
function GameInput:clear_crank()
    self:_crank_delta()
    self.accumulator = 0
end

-- True on the initial press, then again at a steady rate while held.
function GameInput:repeats(button)
    if pd.buttonJustPressed(button) then
        self.held[button] = 0
        return true
    end
    if not pd.buttonIsPressed(button) then
        self.held[button] = nil
        return false
    end
    local frames = (self.held[button] or 0) + 1
    self.held[button] = frames
    return frames >= Constants.REPEAT_DELAY
        and (frames - Constants.REPEAT_DELAY) % Constants.REPEAT_RATE == 0
end
