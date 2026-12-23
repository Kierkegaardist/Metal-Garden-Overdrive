-- Reactive, Non-Nagging Tiered Mechanic Nudge & Proximity Intercept Controller.
-- Design rules:
--   * Tier 0 (silent window): let the player read the arena and experiment freely.
--   * Tier 1 (observation): triggers only after real struggle (immune hits, failed attempts, or stall).
--   * Tier 2 (direct nudge): triggers after deeper struggle OR immediately on manual Ping Operator key.
--   * Boss signal bleed: periodic counter-driven intercepts synced to distant boss impacts (e.g. Unit 84744).

local Triggers = {}
Triggers.__index = Triggers

function Triggers.new(radio)
    return setmetatable({
        radio = radio,
        time = 0,
        paused = {},             -- objectives something else cut in on, with their progress kept
        activeObjective = nil,   -- { id, tier1Slot, tier2Slot, startedAt, immuneHits, attempts, tier1Sent, tier2Sent, t1Time, t2Time, t1Immune, t2Immune, t2Attempts }
        bleed = nil,             -- { slotId, interval, nextAt, counter, minDist, maxDist, lastDist }
    }, Triggers)
end

function Triggers.reset(self)
    self.time = 0
    self.activeObjective = nil
    self.paused = {}
    self.bleed = nil
    if self.radio then self.radio.pingAvailable = false end
end

--- Begin tracking a boss mechanic/objective for non-nagging tiered nudges.
function Triggers.beginObjective(self, cfg)
    assert(type(cfg) == "table" and cfg.id, "objective cfg with id required")
    local was = self.activeObjective
    if was and was.id == cfg.id then return end
    if was then was.pausedAt = self.time self.paused[was.id] = was end
    local back = self.paused[cfg.id]
    self.paused[cfg.id] = nil
    if back then back.startedAt = back.startedAt + self.time - back.pausedAt end
    self.activeObjective = back or {
        id          = cfg.id,
        tier1Slot   = cfg.tier1Slot,
        tier2Slot   = cfg.tier2Slot,
        startedAt   = self.time,
        immuneHits  = 0,
        attempts    = 0,
        tier1Sent   = false,
        tier2Sent   = false,
        -- Tunable non-nagging thresholds
        t1Delay     = cfg.t1Delay or 28.0,
        t2Delay     = cfg.t2Delay or 62.0,
        t1Immune    = cfg.t1Immune or 4,
        t2Immune    = cfg.t2Immune or 9,
        t2Attempts  = cfg.t2Attempts or 3,
        allowEmpty  = cfg.allowEmpty == true,
    }
    if self.radio then
        self.radio.pingAvailable = (cfg.tier1Slot ~= nil or cfg.tier2Slot ~= nil)
    end
end

function Triggers.completeObjective(self, id)
    local done = self.activeObjective
    if id and not (done and done.id == id) then done = self.paused[id] end
    if id then self.paused[id] = nil else self.paused = {} end
    -- A hint still waiting its turn is no use once the thing is done.
    if done and self.radio and self.radio.queue then
        local now = self.radio.active       -- one being said may finish, but does not come back if cut off
        if now and now.id and (now.id == done.tier1Slot or now.id == done.tier2Slot) then now.stale = true end
        for i = #self.radio.queue, 1, -1 do
            local q = self.radio.queue[i].id
            if q and (q == done.tier1Slot or q == done.tier2Slot) then table.remove(self.radio.queue, i) end
        end
    end
    if self.activeObjective and (not id or self.activeObjective.id == id) then
        self.activeObjective = nil
        if self.radio then self.radio.pingAvailable = false end
    end
end

--- Record when the player shoots armored/immune geometry (accelerates Tier 1/2 recognition).
function Triggers.noteImmuneHit(self, count)
    local o = self.activeObjective
    if not o then return end
    o.immuneHits = o.immuneHits + (count or 1)
end

--- Record a failed cycle/attempt (e.g., missed bait window or boss slam absorbed by unbroken dampener).
function Triggers.noteFailedAttempt(self, count)
    local o = self.activeObjective
    if not o then return end
    o.attempts = o.attempts + (count or 1)
end

--- Player pressed the manual "Ping Operator / Request Intel" key:
--- delivers the next available nudge tier immediately (never forces spoilers on players who don't press it).
function Triggers.pingOperator(self, player, fallbackSlot)
    local o = self.activeObjective
    if o then
        -- Already saying it, or about to: asking again does not stack up copies.
        local function hint(tx) return tx and tx.id and (tx.id == o.tier1Slot or tx.id == o.tier2Slot) end
        if hint(self.radio.active) then return false, "already_playing" end
        for _, tx in ipairs(self.radio.queue) do if hint(tx) then return false, "already_queued" end end
        if not o.tier1Sent and o.tier1Slot then
            o.tier1Sent = true
            return self.radio:transmit(o.tier1Slot, { force = true, allowEmpty = o.allowEmpty }, player)
        elseif o.tier2Slot then
            o.tier1Sent = true
            o.tier2Sent = true
            return self.radio:transmit(o.tier2Slot, { force = true, allowEmpty = o.allowEmpty }, player)
        end
    end
    if fallbackSlot then
        return self.radio:transmit(fallbackSlot, { force = true }, player)
    end
    return false, "no_nudge"
end

--- Configure periodic corrupted signal bleed (e.g., Unit 84744 ticking attempt #84,741 -> #84,742 -> ...).
function Triggers.startSignalBleed(self, cfg)
    self.bleed = {
        slotId     = cfg.slotId or "penitent_bleed_loop",
        interval   = cfg.interval or 15.0,
        nextAt     = self.time + (cfg.initialDelay or 4.0),
        counter    = cfg.startCounter or 84740,
        minDist    = cfg.minDist or 3500,
        maxDist    = cfg.maxDist or 38000,
        allowEmpty = cfg.allowEmpty == true,
        onPulse    = cfg.onPulse,
    }
end

function Triggers.stopSignalBleed(self)
    self.bleed = nil
end

--- Manually sync a bleed pulse to an actual boss impact/boom event.
function Triggers.pulseSignalBleed(self, player, distCm, extraTokens)
    local b = self.bleed
    if not b then return false end
    b.counter = b.counter + 1
    b.nextAt = self.time + b.interval
    local d = distCm or b.minDist
    local prox = 1.0 - math.max(0.0, math.min(1.0, (d - b.minDist) / math.max(1.0, b.maxDist - b.minDist)))
    -- Stronger proximity creates heavier RF interference on the Operator's channel
    if self.radio then
        self.radio:setSignal(math.max(0.22, 1.0 - prox * 0.65), prox * 0.75)
    end
    local tokens = { attempt = b.counter }
    if type(extraTokens) == "table" then
        for k, v in pairs(extraTokens) do tokens[k] = v end
    end
    if b.onPulse then pcall(b.onPulse, b.counter, prox) end
    return self.radio:transmit(b.slotId, {
        tokens = tokens,
        allowEmpty = b.allowEmpty,
    }, player)
end

function Triggers.tick(self, dt, player, bossDistCm)
    self.time = self.time + math.max(0, dt or 0)

    -- 1. Reactive tiered mechanic nudges
    local o = self.activeObjective
    if o and self.radio then
        local elapsed = self.time - o.startedAt
        if not o.tier1Sent and o.tier1Slot then
            if elapsed >= o.t1Delay or o.immuneHits >= o.t1Immune then
                o.tier1Sent = true
                self.radio:transmit(o.tier1Slot, { allowEmpty = o.allowEmpty }, player)
            end
        elseif not o.tier2Sent and o.tier2Slot then
            if elapsed >= o.t2Delay or o.immuneHits >= o.t2Immune or o.attempts >= o.t2Attempts then
                o.tier2Sent = true
                self.radio:transmit(o.tier2Slot, { allowEmpty = o.allowEmpty }, player)
            end
        end
    end

    -- 2. Periodic proximity signal bleed (if timer-driven rather than impact-driven)
    local b = self.bleed
    if b and self.time >= b.nextAt then
        if not bossDistCm or bossDistCm <= b.maxDist then
            Triggers.pulseSignalBleed(self, player, bossDistCm)
        else
            b.nextAt = self.time + b.interval
        end
    end
end

return Triggers
