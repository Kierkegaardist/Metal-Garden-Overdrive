-- Synthesized Star Fox-style Radio Audio Engine.
-- Uses Metal Garden's existing GC-pinned native SoundCues (via world.lua W.fx)
-- with pitch modulation and throttling — zero external audio assets required.
-- Pure-Lua testable via injectable `playFn(player, cueKey, pitch, volume, channel, cooldown)`.

local RadioAudio = {}

-- Maps logical radio sound intents onto verified Metal Garden audio keys in world.lua
RadioAudio.CUE_MAP = {
    pickup  = "reward",       -- crisp clean operator synth blip
    click   = "steamValve",   -- tactile mechanical radio squelch click
    spark   = "spark",        -- corrupted harsh glitch blip (Penitent boss)
    hijack  = "blast",        -- heavy static tear / channel override burst
    track   = "mechTrack",    -- sterile clinical firmware chirp
    chirp   = "alarm",        -- firmware lock chime
    hiss    = "hiss",         -- distant RF static voice burst (enemy intercept)
    squelch = "air",          -- short RF carrier open/close hiss
}

local customPlayFn = nil

function RadioAudio.setPlayFn(fn)
    customPlayFn = fn
end

local function emit(player, logicalCue, pitch, volume, channel, cooldown)
    local worldKey = RadioAudio.CUE_MAP[logicalCue] or logicalCue
    if customPlayFn then
        customPlayFn(player, worldKey, pitch, volume, channel, cooldown)
        return true
    end
    local ok, W = pcall(require, "world")
    if ok and W and W.fx and player then
        W.fx(player, worldKey, pitch, volume, channel, cooldown)
        return true
    end
    return false
end

--- Deterministic lightweight hash jitter so blips sound rhythmic and organic.
local function pitchJitter(seed, base, span)
    local h = math.sin(seed * 12.9898 + 78.233) * 43758.5453
    local frac = (h - math.floor(h)) * 2.0 - 1.0
    return math.max(0.35, math.min(2.4, base + frac * span))
end

function RadioAudio.playOpen(player, channelSpec, isHijack)
    if not channelSpec then return false end
    local v = channelSpec.voice or {}
    if isHijack then
        return emit(player, "hijack", 0.72, 0.52, "radio_hijack", 0.08)
    end
    local cue = v.openCue or "click"
    local pitch = (v.pitchBase or 1.0) * 1.15
    return emit(player, cue, pitch, (v.volume or 0.35) * 0.9, "radio_open", 0.06)
end

function RadioAudio.playClose(player, channelSpec)
    if not channelSpec then return false end
    local v = channelSpec.voice or {}
    local cue = v.closeCue or "click"
    local pitch = (v.pitchBase or 1.0) * 0.82
    return emit(player, cue, pitch, (v.volume or 0.35) * 0.72, "radio_close", 0.06)
end

function RadioAudio.playBlip(player, channelSpec, charCode, stepIndex, signalQuality)
    if not channelSpec then return false end
    local v = channelSpec.voice or {}
    local sig = signalQuality or 1.0
    -- Low signal mixes static hiss on occasional syllables
    local cue = v.cue or "pickup"
    if sig < 0.35 and (stepIndex % 3 == 0) then
        cue = "hiss"
    end
    local seed = (charCode or 65) * 0.37 + (stepIndex or 1) * 1.13
    local pitch = pitchJitter(seed, v.pitchBase or 1.0, v.pitchJitter or 0.08)
    local vol = (v.volume or 0.35) * (0.65 + 0.35 * sig)
    local cd = (v.blipInterval or 0.07) * 0.75
    return emit(player, cue, pitch, vol, "radio_blip", cd)
end

function RadioAudio.playStaticBurst(player, intensity)
    local amp = math.max(0.15, math.min(1.0, intensity or 0.6))
    return emit(player, "hiss", 0.92 + amp * 0.35, 0.30 + amp * 0.25, "radio_static", 0.08)
end

return RadioAudio
