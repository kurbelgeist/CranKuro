-- Game feel: every sound in the game, plus the solve wipe. Feedback scales
-- with rarity -- crank tick < digit placed < run complete < lesson done <
-- puzzle solved -- and only the controller fires events (single owner).
-- Playdate has no haptics: channels are screen motion and audio only.
-- Defines the global `Feel`. Headless tests load this with no pd.sound;
-- everything degrades to a no-op.

local pd <const> = playdate

Feel = {}

if not pd.sound or not pd.sound.synth then
    local noop = function() end
    Feel.tick = noop
    Feel.page = noop
    Feel.place = noop
    Feel.clear = noop
    Feel.stamp = noop
    Feel.runDone = noop
    Feel.error = noop
    Feel.fanfare = noop
    Feel.solvedFanfare = noop
    return
end

local snd = pd.sound

local click = snd.synth.new(snd.kWaveSquare)
local thock = snd.synth.new(snd.kWaveTriangle)
local chime = snd.synth.new(snd.kWaveSine)
local buzz = snd.synth.new(snd.kWaveSawtooth)

-- Envelopes keep note onsets from clicking (attack, decay, sustain, release).
click:setADSR(0.001, 0.03, 0, 0.01)
thock:setADSR(0.002, 0.08, 0, 0.03)
chime:setADSR(0.005, 0.15, 0.2, 0.08)
buzz:setADSR(0.005, 0.12, 0, 0.05)

local function later(ms, fn)
    pd.timer.performAfterDelay(ms, fn)
end

-- Crank detent while cycling a digit: dry, quiet.
function Feel.tick()
    click:playNote(1800, 0.12, 0.02)
end

-- Combination book page flip: papery, slightly lower.
function Feel.page()
    click:playNote(950, 0.2, 0.03)
end

-- Digit committed to a cell: a stamp settling into newsprint.
function Feel.place()
    thock:playNote(220, 0.4, 0.06)
end

function Feel.clear()
    thock:playNote(150, 0.25, 0.05)
end

-- A combination stamped as notes: two quick ticks.
function Feel.stamp()
    click:playNote(1200, 0.25, 0.03)
    later(60, function() click:playNote(1500, 0.25, 0.03) end)
end

-- A run just satisfied: small two-note chime (the clue gets its strike).
function Feel.runDone()
    chime:playNote(660, 0.3, 0.09)
    later(90, function() chime:playNote(880, 0.3, 0.12) end)
end

-- Wrong-entry hint: low, short, unambiguous.
function Feel.error()
    buzz:playNote(110, 0.3, 0.15)
end

-- Lesson or drill complete: three rising notes.
function Feel.fanfare()
    chime:playNote(523, 0.35, 0.1)
    later(110, function() chime:playNote(659, 0.35, 0.1) end)
    later(220, function() chime:playNote(784, 0.4, 0.18) end)
end

-- Puzzle solved -- the rarest event gets the biggest sound.
function Feel.solvedFanfare()
    chime:playNote(523, 0.4, 0.1)
    later(100, function() chime:playNote(659, 0.4, 0.1) end)
    later(200, function() chime:playNote(784, 0.4, 0.1) end)
    later(300, function() chime:playNote(1047, 0.45, 0.3) end)
end
