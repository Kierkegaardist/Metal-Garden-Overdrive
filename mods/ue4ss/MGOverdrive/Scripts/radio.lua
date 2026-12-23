-- Core Star Fox-style Radio Comms State Machine.
-- Features:
--   * Priority queue (AMBIENT < INTERCEPT < NUDGE < DIRECTIVE < HIJACK)
--   * Boss channel hijacking (static burst + frequency drift + violent preempt)
--   * Typewriter reveal with punctuation cadence & audio blip callbacks
--   * Speech-synced portrait frame switching (idle / talkA / talkB / static)
--   * Live 8-band oscilloscope energy bars driven by syllable cadence & static
--   * Signal strength / RF interference simulation & dynamic template tokens (e.g. {attempt})
--   * Zero dialogue authored here — consumes slots from radio_catalog.lua or runtime payloads.

local Catalog = require("radio_catalog")
local RadioAudio = require("radio_audio")

local Radio = {}
Radio.__index = Radio

local NUM_WAVE_BARS = 8
local OPEN_STATIC_DUR = 0.22
local HIJACK_STATIC_DUR = 0.38
local CLOSE_STATIC_DUR = 0.18

local function copyList(src)
    local out = {}
    for i = 1, #(src or {}) do out[i] = src[i] end
    return out
end

--- Substitute safe telemetry tokens like {attempt} or {integrity} into writer-supplied strings.
local function interpolate(str, tokens)
    if type(str) ~= "string" then return "" end
    if type(tokens) ~= "table" then return str end
    return (str:gsub("{([%w_]+)}", function(key)
        local val = tokens[key]
        return val ~= nil and tostring(val) or ("{" .. key .. "}")
    end))
end

-- Where each written character ends. Text is cut only there: a dash, a curly quote or an accent is
-- more than one byte, and half of one is rubbish on the screen.
local function charEnds(text)
    local ends = {}
    if utf8 and utf8.len(text) then
        for at in utf8.codes(text) do if at > 1 then ends[#ends + 1] = at - 1 end end
        if #text > 0 then ends[#ends + 1] = #text end
    else
        for i = 1, #text do ends[i] = i end
    end
    return ends
end

-- The box holds four lines of the HUD face. Breaking them here, rather than leaving it to the text
-- block, also keeps a word from starting on one line and jumping to the next while it is typed.
local BOX_WIDTH, BOX_LINES, PAGE_HOLD = 336, 4, 1.3
local function charWidth(c)
    if #c == 1 then
        if c:find("[iljI%.,'!:;|]") then return 4.2 end
        if c:find("[tfr %(%)%[%]\"%-/]") then return 5.4 end
        if c:find("[mwMW%%@]") then return 13.2 end
        if c:find("%u") then return 11.5 end
        if c:find("%d") then return 9.5 end
        return 9
    end
    if c == "\u{2018}" or c == "\u{2019}" then return 4.2 end
    if c == "\u{201C}" or c == "\u{201D}" then return 5.4 end
    return (c == "\u{2014}" or c == "\u{2026}") and 13.2 or 11
end
local function width(text)
    local w, from = 0, 1
    for _, to in ipairs(charEnds(text)) do w = w + charWidth(text:sub(from, to)) from = to + 1 end
    return w
end
local function paginate(text)
    local rows = {}
    for para in (text .. "\n"):gmatch("(.-)\r?\n") do
        local row = ""
        for word in para:gmatch("%S+") do
            -- One word wider than the box is cut where it has to be.
            while width(word) > BOX_WIDTH do
                if row ~= "" then rows[#rows + 1] = row row = "" end
                local cut
                for _, to in ipairs(charEnds(word)) do if width(word:sub(1, to)) > BOX_WIDTH then break end cut = to end
                rows[#rows + 1] = word:sub(1, cut)
                word = word:sub(cut + 1)
            end
            local try = row == "" and word or (row .. " " .. word)
            if width(try) > BOX_WIDTH then rows[#rows + 1] = row row = word else row = try end
        end
        rows[#rows + 1] = row
    end
    while #rows > 1 and rows[#rows] == "" do rows[#rows] = nil end
    local pages = {}
    -- Shared out evenly, so the last page is never one stray word.
    local count, from = math.ceil(#rows / BOX_LINES), 1
    for i = 1, count do
        local to = math.floor(#rows * i / count + 0.5)
        pages[i] = table.concat(rows, "\n", from, to)
        from = to + 1
    end
    return pages
end

local function normalizeLines(rawLines, defaultHold, tokens)
    local out = {}
    if type(rawLines) == "string" then
        rawLines = { rawLines }
    end
    for _, item in ipairs(rawLines or {}) do
        if type(item) == "string" then
            item = { text = item }
        end
        if type(item) == "table" then
            local pages = paginate(interpolate(item.text or "", tokens))
            local hold = item.hold or defaultHold
            for i, page in ipairs(pages) do
                out[#out + 1] = {
                    text = page,
                    ends = charEnds(page),
                    hold = i == #pages and hold or math.min(hold or PAGE_HOLD, PAGE_HOLD),
                    charsPerSec = item.charsPerSec,
                    portrait = item.portrait,
                }
            end
        end
    end
    return out
end

function Radio.new()
    local wave = {}
    for i = 1, NUM_WAVE_BARS do wave[i] = 0.08 end
    return setmetatable({
        time = 0,
        state = "idle",        -- "idle" | "opening" | "talking" | "holding" | "closing"
        stateTimer = 0,
        active = nil,          -- active transmission record
        queue = {},            -- pending transmissions ordered by priority
        seenOnce = {},         -- slot ids played with once=true
        cooldownUntil = {},    -- slot id -> time
        signal = 1.0,          -- 0.0..1.0 ambient signal quality
        interference = 0.0,    -- 0.0..1.0 transient static spike
        muted = false,
        pingAvailable = false, -- true when radio_triggers has a ready nudge
        -- Visual output snapshot consumed by radio_ui.lua every tick
        view = {
            visible = false,
            channelId = "operator",
            callsign = "",
            freq = "",
            color = Catalog.CHANNELS.operator.color,
            accent = Catalog.CHANNELS.operator.accent,
            portraitKey = "idle",
            portraitPath = Catalog.CHANNELS.operator.portraits.idle,
            staticFrame = 1,
            staticBlend = 0.0,
            hijacked = false,
            glitchJitter = 0.0,
            signal = 1.0,
            revealedText = "",
            fullText = "",
            wave = wave,
            opacity = 0.0,
            pingPrompt = false,
        },
    }, Radio)
end

function Radio.reset(self)
    self.time = 0
    self.state = "idle"
    self.stateTimer = 0
    self.active = nil
    self.queue = {}
    -- Introductions are said once a visit, not again after every death.
    for id in pairs(self.seenOnce) do
        if not (Catalog.SLOTS[id] and Catalog.SLOTS[id].visit) then self.seenOnce[id] = nil end
    end
    self.cooldownUntil = {}
    self.signal = 1.0
    self.interference = 0.0
    self.pingAvailable = false
    self.view.visible = false
    self.view.revealedText = ""
    self.view.fullText = ""
    self.view.opacity = 0.0
    self.view.staticBlend = 0.0
    self.view.hijacked = false
    self.view.pingPrompt = false
    for i = 1, NUM_WAVE_BARS do self.view.wave[i] = 0.08 end
end

function Radio.setSignal(self, quality, transientInterference)
    self.signal = math.max(0.0, math.min(1.0, quality or 1.0))
    if transientInterference then
        self.interference = math.max(self.interference, math.min(1.0, transientInterference))
    end
end

function Radio.setMuted(self, muted)
    self.muted = muted == true
    if self.muted then
        self.active = nil
        self.queue = {}
        self.state = "idle"
        self.view.visible = false
        self.view.opacity = 0.0
    end
end

function Radio.dismiss(self, player)
    if self.state == "idle" or self.state == "closing" then return false end
    self.state = "closing"
    self.stateTimer = CLOSE_STATIC_DUR
    if self.active and not self.muted then
        RadioAudio.playClose(player, Catalog.CHANNELS[self.active.channel])
    end
    return true
end

function Radio.canPlay(self, id, opts)
    opts = opts or {}
    local slot = Catalog.SLOTS[id]
    if not slot and not opts.channel then return false, "unknown_slot" end
    local once = opts.once
    if once == nil and slot then once = slot.once end
    if once and self.seenOnce[id] and not opts.force then return false, "already_seen" end
    local cdUntil = self.cooldownUntil[id]
    if cdUntil and self.time < cdUntil and not opts.force then return false, "cooldown" end
    return true
end

local function startTransmission(self, tx, player)
    self.active = tx
    self.active.lineIdx = 1
    self.active.charIdx = 0
    self.active.charAccum = 0
    self.active.pauseLeft = 0
    self.active.blipAccum = 0
    self.active.blipCount = 0
    self.active.talkToggle = false
    self.active.talkTimer = 0
    self.state = "opening"
    self.stateTimer = tx.hijack and HIJACK_STATIC_DUR or OPEN_STATIC_DUR
    if tx.hijack then
        self.interference = 1.0
    end
    if tx.pick then self.turn[tx.id] = (self.turn[tx.id] or 0) + 1 end
    if tx.once and tx.id then
        self.seenOnce[tx.id] = true
    end
    if (tx.cooldown or 0) > 0 and tx.id then
        self.cooldownUntil[tx.id] = self.time + tx.cooldown
    end
    if not self.muted then
        RadioAudio.playOpen(player, Catalog.CHANNELS[tx.channel], tx.hijack)
    end
end

--- Queue or immediately start a transmission by catalog ID or ad-hoc spec.
--- Note: If a catalog slot has empty `lines = {}` (writer hasn't filled dialogue yet),
--- it can still trigger visual/audio signal-only mode when `allowEmpty = true`, or
--- skip silently by default so stubbed slots never display blank boxes in play.
function Radio.transmit(self, id, opts, player)
    if self.muted then return false, "muted" end
    opts = opts or {}
    local ok, reason = Radio.canPlay(self, id, opts)
    if not ok then return false, reason end

    local slot = Catalog.SLOTS[id] or {}
    local channelId = opts.channel or slot.channel or "operator"
    local channelSpec = Catalog.CHANNELS[channelId] or Catalog.CHANNELS.operator
    local priority = opts.priority or slot.priority or Catalog.PRIORITY.INTERCEPT
    local hijack = opts.hijack
    if hijack == nil then hijack = slot.hijack == true end
    local hold = opts.hold or slot.hold or 2.8
    local rawLines = opts.lines or opts.text or slot.lines
    -- pick = true: one line a time, in turn, instead of all of them one after the other.
    local pick = slot.pick and rawLines == slot.lines and type(rawLines) == "table" and #rawLines > 1
    if pick then
        self.turn = self.turn or {}
        rawLines = { rawLines[(self.turn[id] or 0) % #rawLines + 1] }
    end
    local lines = normalizeLines(rawLines, hold, opts.tokens)

    if #lines == 0 then
        if opts.allowEmpty then
            -- Signal-only mode (portraits + waveform + audio, zero text)
            lines = { { text = "", hold = hold } }
        else
            return false, "empty_lines"
        end
    end

    local tx = {
        id = id,
        pick = pick,
        channel = channelSpec.id,
        callsign = opts.callsign or channelSpec.callsign,
        freq = opts.freq or channelSpec.freq,
        priority = priority,
        hijack = hijack,
        once = (opts.once ~= nil) and opts.once or (slot.once == true),
        cooldown = opts.cooldown or slot.cooldown or 0,
        lines = lines,
        tokens = opts.tokens,
        onComplete = opts.onComplete,
    }

    -- Immediate start if idle
    if self.state == "idle" or not self.active then
        startTransmission(self, tx, player)
        return true, "started"
    end

    -- Hijack or strictly higher priority preempts current transmission
    if tx.hijack or tx.priority > self.active.priority then
        if tx.hijack and self.active.priority >= Catalog.PRIORITY.DIRECTIVE and opts.resumePrevious then
            table.insert(self.queue, 1, self.active)
        end
        -- A hint cut off before it was read comes back afterwards. Nothing else does.
        local cut = self.active
        if cut.priority == Catalog.PRIORITY.NUDGE and not cut.stale and (self.state == "opening" or self.state == "talking" or cut.lineIdx < #cut.lines) then
            local at = #self.queue + 1
            for i, q in ipairs(self.queue) do if q.priority <= cut.priority then at = i break end end
            table.insert(self.queue, at, cut)
        end
        startTransmission(self, tx, player)
        return true, "preempted"
    end

    -- Avoid duplicate queued copies of the same slot ID
    for _, q in ipairs(self.queue) do
        if q.id == tx.id then return false, "already_queued" end
    end

    -- Insert sorted by descending priority
    local inserted = false
    for i, q in ipairs(self.queue) do
        if tx.priority > q.priority then
            table.insert(self.queue, i, tx)
            inserted = true
            break
        end
    end
    if not inserted then self.queue[#self.queue + 1] = tx end
    return true, "queued"
end

local function updateWave(wave, t, speaking, energy, noise)
    for i = 1, NUM_WAVE_BARS do
        local phase = t * (speaking and 19.0 or 4.5) + i * 1.17
        local base = speaking and (0.28 + 0.56 * math.abs(math.sin(phase) * math.cos(phase * 0.43 + i))) or 0.10
        local jitter = noise * 0.45 * math.abs(math.sin(t * 47.0 + i * 3.7))
        local target = math.max(0.06, math.min(1.0, base * energy + jitter))
        wave[i] = wave[i] + (target - wave[i]) * 0.45
    end
end

local function formatFreq(baseFreq, drift, t)
    if not drift then return baseFreq end
    local wobble = math.floor(math.sin(t * 23.0) * 4.0)
    if math.sin(t * 17.3) > 0.72 then
        return "ERR // ---.--"
    end
    return string.format("%s [%+d]", baseFreq, wobble)
end

function Radio.tick(self, dt, player)
    dt = math.max(0, math.min(0.25, dt or 0))
    self.time = self.time + dt
    self.interference = math.max(0.0, self.interference - dt * 1.8)

    local v = self.view
    v.pingPrompt = self.pingAvailable == true
    v.signal = self.signal

    if self.muted or self.state == "idle" or not self.active then
        if self.state == "idle" and #self.queue > 0 and not self.muted then
            local nextTx = table.remove(self.queue, 1)
            startTransmission(self, nextTx, player)
        else
            v.visible = false
            v.opacity = math.max(0.0, v.opacity - dt * 6.0)
            updateWave(v.wave, self.time, false, 0.2, 0.0)
            return v
        end
    end

    local tx = self.active
    local ch = Catalog.CHANNELS[tx.channel] or Catalog.CHANNELS.operator
    local line = tx.lines[tx.lineIdx] or { text = "", hold = 2.0 }
    local fullText = line.text or ""
    local speaking = false

    if self.state == "opening" then
        self.stateTimer = self.stateTimer - dt
        v.opacity = math.min(1.0, v.opacity + dt * 7.5)
        if self.stateTimer <= 0 then
            self.state = (#fullText > 0) and "talking" or "holding"
            self.stateTimer = line.hold or 2.5
        end
    elseif self.state == "talking" then
        v.opacity = 1.0
        if tx.pauseLeft > 0 then
            tx.pauseLeft = tx.pauseLeft - dt
        else
            speaking = true
            local cps = line.charsPerSec or (ch.voice and ch.voice.charsPerSec) or 34
            tx.charAccum = tx.charAccum + dt * cps
            local step = math.floor(tx.charAccum)
            if step > 0 then
                tx.charAccum = tx.charAccum - step
                local prevIdx = tx.charIdx
                local ends = line.ends or charEnds(fullText)
                line.ends = ends
                tx.shown = math.min(#ends, (prevIdx == 0 and 0 or tx.shown or 0) + step)
                tx.charIdx = ends[tx.shown] or #fullText
                local newestChar = fullText:sub(tx.charIdx, tx.charIdx)
                -- Natural punctuation pause
                if newestChar == "." or newestChar == "!" or newestChar == "?" then
                    tx.pauseLeft = 0.24
                elseif newestChar == "," or newestChar == ";" or newestChar == ":" then
                    tx.pauseLeft = 0.12
                end
                -- Audio speech blip cadence (ignore whitespace)
                tx.blipAccum = tx.blipAccum + dt
                local blipGap = (ch.voice and ch.voice.blipInterval) or 0.07
                if tx.charIdx > prevIdx and newestChar:match("%S") and tx.blipAccum >= blipGap * 0.5 then
                    tx.blipAccum = 0
                    tx.blipCount = tx.blipCount + 1
                    RadioAudio.playBlip(player, ch, string.byte(newestChar) or 65, tx.blipCount, self.signal)
                end
            end
            tx.talkTimer = tx.talkTimer + dt
            if tx.talkTimer >= 0.11 then
                tx.talkTimer = 0
                tx.talkToggle = not tx.talkToggle
            end
            if tx.charIdx >= #fullText then
                self.state = "holding"
                self.stateTimer = line.hold or 2.5
            end
        end
    elseif self.state == "holding" then
        v.opacity = 1.0
        self.stateTimer = self.stateTimer - dt
        if self.stateTimer <= 0 then
            if tx.lineIdx < #tx.lines then
                tx.lineIdx = tx.lineIdx + 1
                tx.charIdx = 0
                tx.charAccum = 0
                tx.pauseLeft = 0
                local nxt = tx.lines[tx.lineIdx]
                self.state = (nxt and #(nxt.text or "") > 0) and "talking" or "holding"
                self.stateTimer = (nxt and nxt.hold) or 2.5
            else
                self.state = "closing"
                self.stateTimer = CLOSE_STATIC_DUR
                RadioAudio.playClose(player, ch)
            end
        end
    elseif self.state == "closing" then
        self.stateTimer = self.stateTimer - dt
        v.opacity = math.max(0.0, self.stateTimer / CLOSE_STATIC_DUR)
        if self.stateTimer <= 0 then
            local finished = self.active
            self.active = nil
            self.state = "idle"
            if finished and finished.onComplete then
                pcall(finished.onComplete, finished)
            end
            if #self.queue > 0 then
                local nextTx = table.remove(self.queue, 1)
                startTransmission(self, nextTx, player)
            else
                v.visible = false
                v.opacity = 0.0
                return v
            end
        end
    end

    -- Refresh render view snapshot
    tx = self.active
    if not tx then
        v.visible = false
        return v
    end
    ch = Catalog.CHANNELS[tx.channel] or Catalog.CHANNELS.operator
    line = tx.lines[tx.lineIdx] or { text = "" }
    fullText = line.text or ""

    local lowSignalDrop = (self.signal < 0.4) and (math.sin(self.time * 31.0) > (0.3 + self.signal))
    local staticBlend = 0.0
    if self.state == "opening" or self.state == "closing" then
        staticBlend = tx.hijack and 0.92 or 0.72
    elseif lowSignalDrop then
        staticBlend = 0.65
    else
        staticBlend = math.max(self.interference * 0.85, (1.0 - self.signal) * 0.45)
    end

    local portraitKey = "idle"
    if line.portrait and ch.portraits[line.portrait] then
        portraitKey = line.portrait
    elseif staticBlend > 0.55 then
        portraitKey = "static"
    elseif speaking or (self.state == "holding" and #fullText == 0) then
        portraitKey = tx.talkToggle and "talkA" or "talkB"
    end

    v.visible = true
    v.channelId = ch.id
    v.callsign = tx.callsign
    v.freq = formatFreq(tx.freq, ch.freqDrift or tx.hijack, self.time)
    v.color = ch.color
    v.accent = ch.accent
    v.portraitKey = portraitKey
    v.portraitPath = ch.portraits[portraitKey] or ch.portraits.idle
    v.staticFrame = (math.floor(self.time * 18.0) % #Catalog.STATIC_TEXTURES) + 1
    v.staticBlend = math.max(0.0, math.min(1.0, staticBlend))
    v.hijacked = tx.hijack == true
    v.glitchJitter = (tx.hijack and 1.0 or 0.0) * (0.35 + 0.65 * staticBlend) + (1.0 - self.signal) * 0.5
    v.fullText = fullText
    v.revealedText = (#fullText > 0) and fullText:sub(1, tx.charIdx) or ""

    local waveEnergy = speaking and 1.0 or ((self.state == "opening" or tx.hijack) and 0.75 or 0.25)
    updateWave(v.wave, self.time, speaking or tx.hijack, waveEnergy, staticBlend)
    return v
end

return Radio
