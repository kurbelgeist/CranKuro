-- Persistent per-puzzle best times and solved flags (Playdate datastore).
-- Keyed by puzzle id ("fp-000"), value = best completion time in ms.

local pd <const> = playdate

class("BestTimes").extends()

local DATASTORE_KEY <const> = "crankuro_times"
local BOARDS_KEY <const> = "crankuro_boards"
local MAX_BOARDS <const> = 24

function BestTimes:init()
    self.times = pd.datastore.read(DATASTORE_KEY) or {}
end

-- Unfinished boards, by puzzle id, so a long 9x9 can wait for another day.
-- JSON turns integer keys into strings, so cells are stored as strings.
function BestTimes:keepBoard(id, board, ms)
    local out, any = { ms = ms, entries = {}, notes = {} }, false
    for _, part in ipairs({ "entries", "notes" }) do
        for idx, v in pairs(board[part]) do
            out[part][tostring(idx)] = v
            any = true
        end
    end
    local all = pd.datastore.read(BOARDS_KEY) or {}
    all[id] = nil
    if any then
        local newest, oldest, n = 0, nil, 0
        for k, b in pairs(all) do
            n = n + 1
            newest = math.max(newest, b.seq or 0)
            if not oldest or (b.seq or 0) < (all[oldest].seq or 0) then oldest = k end
        end
        if n >= MAX_BOARDS then all[oldest] = nil end
        out.seq = newest + 1
        all[id] = out
    end
    pd.datastore.write(all, BOARDS_KEY)
end

-- The unfinished boards, for the picker: { [id] = anything }
function BestTimes:keptBoards()
    return pd.datastore.read(BOARDS_KEY) or {}
end

function BestTimes:dropBoard(id)
    local all = pd.datastore.read(BOARDS_KEY)
    if all and all[id] then
        all[id] = nil
        pd.datastore.write(all, BOARDS_KEY)
    end
end

-- Fills `board` from the save; returns the time already played, or nil.
function BestTimes:loadBoard(id, board, isWhite)
    local saved = (pd.datastore.read(BOARDS_KEY) or {})[id]
    if not saved then
        return nil
    end
    for _, part in ipairs({ "entries", "notes" }) do
        for key, v in pairs(saved[part] or {}) do
            local idx = math.tointeger(tonumber(key))
            if idx and isWhite[idx] then
                board[part][idx] = math.floor(v)
            end
        end
    end
    return math.floor(saved.ms or 0)
end

function BestTimes:get(id)
    return self.times[id]
end

function BestTimes:solved(id)
    return self.times[id] ~= nil
end

-- Returns true if this set a new record.
function BestTimes:update(id, ms)
    if not self.times[id] or ms < self.times[id] then
        self.times[id] = ms
        pd.datastore.write(self.times, DATASTORE_KEY)
        return true
    end
    return false
end

function BestTimes.format(ms)
    if not ms then
        return "--:--"
    end
    local seconds = math.floor(ms / 1000)
    return string.format("%02d:%02d", seconds // 60, seconds % 60)
end
