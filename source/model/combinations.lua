-- Digit-set bitmasks and the Kakuro sum-combination table.
-- Port of the Just Kakuro engine's DigitSet + SumCombinations (Combinatorics.swift).
-- A digit set is an integer mask: bit n set means digit n is present (bits 1..9).
-- Defines the global `Combinations` (Playdate import has no module returns).

local C = {}
Combinations = C

C.ALL = 0x3FE -- digits 1..9

local popcount = {}
local masksum = {}
for mask = 0, 0x3FF do
    local n, s = 0, 0
    for d = 1, 9 do
        if mask & (1 << d) ~= 0 then
            n = n + 1
            s = s + d
        end
    end
    popcount[mask] = n
    masksum[mask] = s
end

function C.mask(digit)
    return 1 << digit
end

function C.contains(mask, digit)
    return mask & (1 << digit) ~= 0
end

-- Digits in ascending order (matches Swift's DigitSet.digits).
function C.digits(mask)
    local out = {}
    for d = 1, 9 do
        if mask & (1 << d) ~= 0 then
            out[#out + 1] = d
        end
    end
    return out
end

function C.count(mask)
    return popcount[mask]
end

function C.sum(mask)
    return masksum[mask]
end

-- table[length][sum] = masks in ascending mask order (matches the Swift
-- table built by iterating masks 0..<1024).
local table_by_len = {}
for len = 1, 9 do
    table_by_len[len] = {}
    for sum = 1, 45 do
        table_by_len[len][sum] = {}
    end
end
for mask = 1, 0x3FF do
    if mask & ~C.ALL == 0 then
        local bucket = table_by_len[popcount[mask]][masksum[mask]]
        bucket[#bucket + 1] = mask
    end
end

local EMPTY = {}

-- All combinations for a run of `length` cells summing to `sum`.
-- Returns a shared table: never mutate the result.
function C.combinations(sum, length)
    if length < 2 or length > 9 or sum < 1 or sum > 45 then
        return EMPTY
    end
    return table_by_len[length][sum]
end

-- Combinations still possible given digits already placed in the run.
function C.combinationsFiltered(sum, length, used)
    local out = {}
    for _, m in ipairs(C.combinations(sum, length)) do
        if m & used == used then
            out[#out + 1] = m
        end
    end
    return out
end

-- Union of digits usable in the remaining cells of a partially filled run.
function C.remainingUnion(sum, length, used)
    local union = 0
    for _, m in ipairs(C.combinations(sum, length)) do
        if m & used == used then
            union = union | (m & ~used)
        end
    end
    return union
end

return C
