-- Star Fox-style Radio Comms Channel Definitions & Dialogue Slot Catalog.
-- ZERO dialogue strings are authored here; every entry is a structural placeholder
-- (`lines = {}`) ready for the writer to fill in later.
-- Pure Lua (zero UE4SS dependencies) so offline unit tests can require it directly.

local Catalog = {}

Catalog.ASSET_ROOT = "/Game/MGOverdrive/Radio/"

-- Priority tiers (higher number preempts lower; hijack=true interrupts mid-line with static burst)
Catalog.PRIORITY = {
    AMBIENT   = 10,
    INTERCEPT = 20,
    NUDGE     = 30,
    DIRECTIVE = 40,
    HIJACK    = 50,
}

-- Visual, portrait, frequency, and audio-synth profiles per radio speaker/channel.
Catalog.CHANNELS = {
    operator = {
        id = "operator",
        callsign = "OPERATOR",
        freq = "141.80 MHz",
        freqDrift = false,
        color = { R = 0.86, G = 0.76, B = 0.36, A = 1.0 },
        accent = { R = 0.68, G = 0.96, B = 0.66, A = 1.0 },
        portraits = {
            idle   = Catalog.ASSET_ROOT .. "T_Radio_Op_Idle",
            talkA  = Catalog.ASSET_ROOT .. "T_Radio_Op_TalkA",
            talkB  = Catalog.ASSET_ROOT .. "T_Radio_Op_TalkB",
            static = Catalog.ASSET_ROOT .. "T_Radio_Op_Static",
        },
        voice = {
            cue = "pickup",
            openCue = "click",
            closeCue = "click",
            pitchBase = 1.18,
            pitchJitter = 0.08,
            volume = 0.34,
            blipInterval = 0.068,
            charsPerSec = 36,
        },
    },
    boss_penitent = {
        id = "boss_penitent",
        callsign = "ERR // 84744",
        freq = "ERR//847.44",
        freqDrift = true,
        color = { R = 0.98, G = 0.16, B = 0.12, A = 1.0 },
        accent = { R = 1.00, G = 0.72, B = 0.42, A = 1.0 },
        portraits = {
            idle   = Catalog.ASSET_ROOT .. "T_Radio_Boss_Idle",
            talkA  = Catalog.ASSET_ROOT .. "T_Radio_Boss_GlitchA",
            talkB  = Catalog.ASSET_ROOT .. "T_Radio_Boss_GlitchB",
            static = Catalog.ASSET_ROOT .. "T_Radio_Boss_GlitchB",
        },
        voice = {
            cue = "spark",
            openCue = "hijack",
            closeCue = "hijack",
            pitchBase = 0.62,
            pitchJitter = 0.24,
            volume = 0.44,
            blipInterval = 0.085,
            charsPerSec = 28,
        },
    },
    firmware = {
        id = "firmware",
        callsign = "PRESERVATION-FW",
        freq = "000.00 SYS",
        freqDrift = false,
        color = { R = 0.94, G = 0.68, B = 0.16, A = 1.0 },
        accent = { R = 0.95, G = 0.97, B = 1.00, A = 1.0 },
        portraits = {
            idle   = Catalog.ASSET_ROOT .. "T_Radio_Firmware_Idle",
            talkA  = Catalog.ASSET_ROOT .. "T_Radio_Firmware_Talk",
            talkB  = Catalog.ASSET_ROOT .. "T_Radio_Firmware_Idle",
            static = Catalog.ASSET_ROOT .. "T_Radio_Firmware_Talk",
        },
        voice = {
            cue = "track",
            openCue = "chirp",
            closeCue = "chirp",
            pitchBase = 1.48,
            pitchJitter = 0.02,
            volume = 0.36,
            blipInterval = 0.095,
            charsPerSec = 42,
        },
    },
    enemy = {
        id = "enemy",
        callsign = "UNK-HOSTILE",
        freq = "089.30 MHz",
        freqDrift = true,
        color = { R = 0.82, G = 0.56, B = 0.24, A = 1.0 },
        accent = { R = 0.95, G = 0.85, B = 0.45, A = 1.0 },
        portraits = {
            idle   = Catalog.ASSET_ROOT .. "T_Radio_Enemy_Idle",
            talkA  = Catalog.ASSET_ROOT .. "T_Radio_Enemy_Talk",
            talkB  = Catalog.ASSET_ROOT .. "T_Radio_Enemy_Idle",
            static = Catalog.ASSET_ROOT .. "T_Radio_Static_0",
        },
        voice = {
            cue = "hiss",
            openCue = "squelch",
            closeCue = "squelch",
            pitchBase = 0.84,
            pitchJitter = 0.14,
            volume = 0.36,
            blipInterval = 0.080,
            charsPerSec = 32,
        },
    },
}

Catalog.STATIC_TEXTURES = {
    Catalog.ASSET_ROOT .. "T_Radio_Static_0",
    Catalog.ASSET_ROOT .. "T_Radio_Static_1",
    Catalog.ASSET_ROOT .. "T_Radio_Static_2",
    Catalog.ASSET_ROOT .. "T_Radio_Static_3",
}

Catalog.CHROME = {
    frame     = Catalog.ASSET_ROOT .. "T_Radio_Frame",
    scanlines = Catalog.ASSET_ROOT .. "T_Radio_Scanlines",
    waveBar   = Catalog.ASSET_ROOT .. "T_Radio_Wave_Bar",
    crtMat    = Catalog.ASSET_ROOT .. "M_Radio_CRT",
}

-- ============================================================================
-- TRANSMISSION SLOTS. The words themselves go in radio_lines.lua, not here.
-- Each entry supports:
--   channel  : key in Catalog.CHANNELS
--   priority : Catalog.PRIORITY.*
--   hijack   : bool (if true, violently interrupts current channel with static)
--   once     : bool (if true, plays at most once per run/session)
--   cooldown : seconds before this ID can fire again
--   hold     : seconds to keep the finished line on screen before closing
--   lines    : array of strings (or { {text="", hold=2.5}, ... }); empty = writer stub
-- ============================================================================
Catalog.SLOTS = {
    -- Global Operator directives (level entry / boss approach / completion)
    op_sector_entry         = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, visit = true,  hold = 3.0, lines = {} },
    op_next_objective       = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, cooldown = 12, hold = 2.8, lines = {} },
    op_boss_approach        = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, visit = true,  hold = 3.0, lines = {} },
    op_boss_defeated        = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true,  hold = 3.5, lines = {} },

    -- Tiered mechanic nudges (generic + Scrape + Penitent slots; writer fills later)
    -- The Scrape: silent until written (radio_scrape.lua)
    op_scrape_entry         = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, visit = true, hold = 3.0, lines = {} },
    op_scrape_act2          = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, hold = 3.0, lines = {} },
    op_scrape_act3          = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, hold = 3.0, lines = {} },
    op_scrape_won           = { channel = "operator",      priority = Catalog.PRIORITY.DIRECTIVE, once = true, hold = 3.0, lines = {} },
    nudge_scrape_act1_t1    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_scrape_act1_t2    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },
    nudge_scrape_act2_t1    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_scrape_act2_t2    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },
    nudge_scrape_act3_t1    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_scrape_act3_t2    = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },

    nudge_penitent_pylon_t1 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_penitent_pylon_t2 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },
    nudge_penitent_clamp_t1 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_penitent_clamp_t2 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },
    nudge_penitent_drone_t1 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     once = true,  hold = 3.0, lines = {} },
    nudge_penitent_drone_t2 = { channel = "operator",      priority = Catalog.PRIORITY.NUDGE,     cooldown = 25, hold = 3.2, lines = {} },

    -- Intercepted enemy patrol chatter
    enemy_patrol_intercept  = { channel = "enemy",         priority = Catalog.PRIORITY.INTERCEPT, cooldown = 18, hold = 2.6, lines = {} },
    enemy_alert_intercept   = { channel = "enemy",         priority = Catalog.PRIORITY.INTERCEPT, cooldown = 15, hold = 2.4, lines = {} },

    -- Unit 84744 (The Penitent) corrupted radio hijacks & retry-loop intercepts
    penitent_bleed_loop     = { channel = "boss_penitent", priority = Catalog.PRIORITY.INTERCEPT, cooldown = 10, hold = 2.4, lines = {} },
    penitent_hijack_intro   = { channel = "boss_penitent", priority = Catalog.PRIORITY.HIJACK,    hijack = true, once = true, visit = true, hold = 3.2, lines = {} },
    penitent_phase_shift    = { channel = "boss_penitent", priority = Catalog.PRIORITY.HIJACK,    hijack = true, cooldown = 12, hold = 2.8, lines = {} },
    penitent_new_minimum    = { channel = "boss_penitent", priority = Catalog.PRIORITY.HIJACK,    hijack = true, cooldown = 10, hold = 2.8, lines = {} },
    penitent_do_not_repair  = { channel = "boss_penitent", priority = Catalog.PRIORITY.HIJACK,    hijack = true, cooldown = 14, hold = 2.6, lines = {} },
    penitent_final_complete = { channel = "boss_penitent", priority = Catalog.PRIORITY.HIJACK,    hijack = true, once = true, hold = 4.0, lines = {} },

    -- Preservation Firmware automated alerts
    firmware_interlock_lock = { channel = "firmware",      priority = Catalog.PRIORITY.INTERCEPT, cooldown = 12, hold = 2.4, lines = {} },
    firmware_drone_deploy   = { channel = "firmware",      priority = Catalog.PRIORITY.INTERCEPT, cooldown = 14, hold = 2.4, lines = {} },
    firmware_override_err   = { channel = "firmware",      priority = Catalog.PRIORITY.DIRECTIVE, cooldown = 10, hold = 2.6, lines = {} },
}

--- Register or update a transmission slot at runtime (or from a future dialogue file).
function Catalog.register(id, spec)
    assert(type(id) == "string" and id ~= "", "radio slot id required")
    assert(type(spec) == "table", "radio slot spec must be a table")
    local existing = Catalog.SLOTS[id] or {}
    for k, v in pairs(spec) do
        existing[k] = v
    end
    existing.channel = existing.channel or "operator"
    existing.priority = existing.priority or Catalog.PRIORITY.INTERCEPT
    existing.hold = existing.hold or 2.8
    existing.lines = existing.lines or {}
    Catalog.SLOTS[id] = existing
    return existing
end

--- Bulk-load dialogue lines from a writer table: { slot_id = { "line1", "line2" }, ... }
function Catalog.loadLines(scriptTable)
    if type(scriptTable) ~= "table" then return 0 end
    local count = 0
    for id, lines in pairs(scriptTable) do
        local slot = Catalog.SLOTS[id]
        if slot then
            slot.lines = type(lines) == "string" and { lines } or lines
            count = count + 1
        end
    end
    return count
end

--- radio_lines.lua is plain text: [slot] or [slot pick], then a row for each thing said.
-- Returns { slot = lines } , { slot = true if it picks }, { what is wrong }.
function Catalog.parse(text)
    local lines, pick, wrong, at = {}, {}, {}, nil
    for row in (tostring(text) .. "\n"):gmatch("(.-)\r?\n") do
        row = row:gsub("^%s+", ""):gsub("%s+$", "")
        local id, how = row:match("^%[%s*([%w_]*_[%w_]*)%s*(%a*)%s*%]$")
        if id then
            at = nil
            if not Catalog.SLOTS[id] then wrong[#wrong + 1] = "no such name: [" .. id .. "]"
            elseif how ~= "" and how ~= "pick" then wrong[#wrong + 1] = "only pick can follow a name: " .. row
            elseif lines[id] then wrong[#wrong + 1] = "twice in the file: [" .. id .. "]" at = lines[id]
            else at = {} lines[id] = at pick[id] = how == "pick" or nil end
        elseif row ~= "" and row:sub(1, 2) ~= "--" then
            if at then at[#at + 1] = row
            else wrong[#wrong + 1] = "under no name, so never said: " .. row end
        end
    end
    return lines, pick, wrong
end

-- A mistake in that file may cost the radio its words, never the game its start.
do
    local ok, text = pcall(require, "radio_lines")
    if ok and type(text) == "string" then
        local lines, pick, wrong = Catalog.parse(text)
        for id, l in pairs(lines) do
            if #l > 0 then Catalog.SLOTS[id].lines, Catalog.SLOTS[id].pick = l, pick[id] end
        end
        for _, x in ipairs(wrong) do print("[Radio] radio_lines.lua: " .. x .. "\n") end
    else
        print("[Radio] radio_lines.lua cannot be read, so no lines: " .. tostring(text) .. "\n")
    end
end

return Catalog
