-- Persistent per-puzzle best times and solved flags (Playdate datastore).
-- Keyed by puzzle id ("fp-000"), value = best completion time in ms.

local pd <const> = playdate

class("BestTimes").extends()

local DATASTORE_KEY <const> = "crankuro_times"

function BestTimes:init()
    self.times = pd.datastore.read(DATASTORE_KEY) or {}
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
