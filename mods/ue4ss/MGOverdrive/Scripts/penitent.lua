-- THE PENITENT (Unit 84744) — Grounded 3-Legged Boss Rig, Pareidolia Expression Engine,
-- Spinning 12 m Salvage Saw & Radio Comms Hookup.
--
-- Completely standalone module (zero edits to colossus*.lua / main.lua / hud.lua).
-- Pure-Lua math & state machine can be unit-tested offline via tools/tests/run_penitent_tests.py.

local Penitent = {}
Penitent.__index = Penitent

Penitent.ASSET_ROOT = "/Game/MGOverdrive/Penitent/"

-- Exact 20 hero Blueprint paths cooked into MGOverdrivePenitent_P
Penitent.PARTS = {
    "TorsoHull", "CoreCage", "InterlockClamp", "HeadArray",
    "BrowBaffle", "JawBaffle",
    "Pelvis", "Thigh", "ShinFoot",
    "UpperArm", "ForearmCrusher", "ThermalCutterArm", "SawBlade",
    "DampenerPylon", "PreservationTurret", "RepairDrone",
    "RadioBeacon", "ScrapDebris", "FootCrater", "TetherAnchor",
}

-- Master 3-legged tripod socket geometry (cm, matching BOSS_SPEC.md v2/v4)
Penitent.RIG = {
    pelvisZ      = 3900.0,
    torsoOffset  = { X = 750.0, Y = 0.0, Z = 2050.0 }, -- relative to pelvis (world Z = 5950)
    coreOffset   = { X = 180.0, Y = 0.0, Z = -40.0 },
    headOffset   = { X = 1020.0, Y = 0.0, Z = 980.0 },
    browOffset   = { X = 560.0, Y = 0.0, Z = 640.0 },  -- relative to HeadArray (updated if Agent 1 reports exact)
    jawOffset    = { X = 490.0, Y = 0.0, Z = -40.0 },  -- relative to HeadArray
    shoulderL    = { X = 240.0, Y = -1920.0, Z = 420.0 },
    shoulderR    = { X = -60.0, Y = 1880.0, Z = 980.0 },
    elbowLocal   = { X = 150.0, Y = 0.0, Z = -2400.0 },
    sawAxleLocal = { X = 0.0,   Y = 0.0, Z = -2550.0 },
    kneeLocal    = { X = 820.0, Y = 0.0, Z = -1950.0 },
    footLocal    = { X = 220.0, Y = 0.0, Z = -1730.0 },
    legs = {
        { id = "FL",   hip = { X = 720.0,   Y = -1080.0, Z = -220.0 }, yaw = -52.0 },
        { id = "FR",   hip = { X = 720.0,   Y =  1080.0, Z = -220.0 }, yaw =  52.0 },
        { id = "Rear", hip = { X = -1220.0, Y =     0.0, Z = -180.0 }, yaw = 180.0 },
    },
    clamps = {
        { id = "top",   pos = { X = 1080.0, Y =    0.0, Z =  460.0 }, rot = { Pitch = -18.0, Yaw =   0.0, Roll =   0.0 } },
        { id = "left",  pos = { X = 1020.0, Y = -500.0, Z = -280.0 }, rot = { Pitch =   0.0, Yaw = -24.0, Roll =  26.0 } },
        { id = "right", pos = { X = 1020.0, Y =  500.0, Z = -280.0 }, rot = { Pitch =   0.0, Yaw =  24.0, Roll = -26.0 } },
    },
}

-- Pareidolia mechanical expression presets (exact tested non-colliding UE pitch/roll bounds!):
-- Brow pitch [-42..+18], Brow roll [-4..+4], Jaw pitch [-90..0] (0 = muzzled shut, -78 = wide scream).
Penitent.EXPRESSIONS = {
    dormant     = { browPitch =  10.0, browRoll = 2.0, jawPitch = -18.0, tremor = 0.0, speed = 3.0 },
    dread       = { browPitch =  18.0, browRoll = 0.0, jawPitch = -58.0, tremor = 0.6, speed = 4.5 },
    agony       = { browPitch = -24.0, browRoll = 0.0, jawPitch = -28.0, tremor = 2.2, speed = 7.0 },
    scream_loop = { browPitch =  18.0, browRoll = 0.0, jawPitch = -78.0, tremor = 3.0, speed = 9.0 },
    muzzled     = { browPitch =   0.0, browRoll = 0.0, jawPitch =   0.0, tremor = 1.0, speed = 14.0 },
    peace       = { browPitch =  10.0, browRoll = 4.0, jawPitch = -56.0, tremor = 0.0, speed = 1.4 },
}

-- Native Metal Garden fallback material slots (for coastal haze parity if custom M_Penitent_* missing)
Penitent.STOCK_FALLBACK_MATS = {
    Concrete        = "/Game/CustomContent/Assets/Materials/Concrete/MI_Cement_06",
    CementWeathered = "/Game/CustomContent/Assets/Materials/Concrete/MI_Cement_71",
    CementDark      = "/Game/CustomContent/Assets/Materials/Concrete/MI_Cement_127",
    CementRust      = "/Game/CustomContent/Assets/Materials/Concrete/MI_Cement_143",
    DarkIron        = "/Game/CustomContent/Assets/Materials/Metal/MI_Metal_18",
    RustedIron      = "/Game/CustomContent/Assets/Materials/Metal/MI_MetalRusted_01",
    DeckSteel       = "/Game/CustomContent/Assets/Materials/Metal/MI_Metal_Floor_01",
    SupportSteel    = "/Game/CustomContent/Assets/Materials/Metal/MI_Metal_29",
    OxideTrim       = "/Game/CustomContent/Assets/Materials/Metal/MI_RustedMetal_05",
    FurnaceEmber    = "/Game/CustomContent/Assets/Materials/Emissive/MI_Emissive_Orange",
    CoreCrimson     = "/Game/CustomContent/Assets/Materials/Emissive/MI_Emissive_Orange",
    SafetyAmber     = "/Game/CustomContent/Assets/Materials/Emissive/MI_Emissive_Orange",
}

local function v(x, y, z) return { X = x, Y = y, Z = z } end
local function vadd(a, b) return v(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end

local function rotYaw(vec, yawDeg)
    local r = math.rad(yawDeg)
    local c, s = math.cos(r), math.sin(r)
    return v(vec.X * c - vec.Y * s, vec.X * s + vec.Y * c, vec.Z)
end

local function lerp(a, b, t)
    return a + (b - a) * math.max(0.0, math.min(1.0, t))
end

--- Compute exact grounded 3-legged tripod foot & crater world coordinates using an optional
--- `groundProbeFn(x, y, zStart)` raycaster (defaults to origin.Z flat ground in offline tests).
function Penitent.solveTripodGrounding(origin, yawDeg, groundProbeFn)
    local rig = Penitent.RIG
    local pelvisWorld = v(origin.X, origin.Y, origin.Z + rig.pelvisZ)
    local result = { pelvis = pelvisWorld, legs = {} }

    for _, leg in ipairs(rig.legs) do
        local worldYaw = (yawDeg or 0.0) + leg.yaw
        local hipWorld = vadd(pelvisWorld, rotYaw(leg.hip, yawDeg or 0.0))
        local kneeWorld = vadd(hipWorld, rotYaw(rig.kneeLocal, worldYaw))
        local nomFoot = vadd(kneeWorld, rotYaw(rig.footLocal, worldYaw))

        local groundZ = origin.Z
        if groundProbeFn then
            local hitZ = groundProbeFn(nomFoot.X, nomFoot.Y, nomFoot.Z + 1200.0)
            if hitZ then groundZ = hitZ end
        end

        -- Shift shin vertically so sole + FootCrater plant flush into terrain with 0.0 cm floating
        local zDelta = groundZ - nomFoot.Z
        result.legs[leg.id] = {
            id       = leg.id,
            yaw      = worldYaw,
            hipPos   = hipWorld,
            kneePos  = kneeWorld,
            shinPos  = v(kneeWorld.X, kneeWorld.Y, kneeWorld.Z + zDelta),
            footPos  = v(nomFoot.X, nomFoot.Y, groundZ),
            craterPos = v(nomFoot.X, nomFoot.Y, groundZ),
            groundZ  = groundZ,
        }
    end
    return result
end

function Penitent.new(origin, yawDeg, opts)
    opts = opts or {}
    return setmetatable({
        origin       = origin or v(0, 0, 0),
        yaw          = yawDeg or 0.0,
        time         = 0.0,
        attemptCount = opts.startAttempt or 84744,
        integrity    = 1.0,
        clampsAlive  = { top = true, left = true, right = true },
        expression   = "dormant",
        browPitch    = 10.0,
        browRoll     = 2.0,
        jawPitch     = -18.0,
        sawAngle     = 0.0,
        sawRpm       = 35.0,       -- idles grinding slowly; spikes to 220+ RPM during self-saw attempts
        targetSawRpm = 35.0,
        grounding    = nil,
        actors       = {},
        radio        = opts.radio,
        triggers     = opts.triggers,
        signalOnly   = opts.signalOnly == true, -- play slots that have no lines yet
        dead         = false,
    }, Penitent)
end

function Penitent.setExpression(self, name)
    if Penitent.EXPRESSIONS[name] then
        self.expression = name
        return true
    end
    return false
end

function Penitent.setSawRpm(self, rpm)
    self.targetSawRpm = math.max(0.0, rpm or 0.0)
end

function Penitent.breakClamp(self, clampId, player)
    if not self.clampsAlive[clampId] then return false end
    self.clampsAlive[clampId] = false
    self.integrity = math.max(0.0, self.integrity - 0.24)
    self:setExpression("agony")
    self:setSawRpm(190.0)
    -- Fire boss radio hijack slot (writer fills dialogue later)
    if self.radio then
        self.radio:transmit("penitent_new_minimum", {
            tokens = { attempt = self.attemptCount, integrity = math.floor(self.integrity * 100) },
            allowEmpty = self.signalOnly,
        }, player)
    end
    return true
end

function Penitent.clampsRemaining(self)
    local n = 0
    for _, alive in pairs(self.clampsAlive) do
        if alive then n = n + 1 end
    end
    return n
end

function Penitent.triggerTerminationAttempt(self, player)
    if self.dead then return false end
    self.attemptCount = self.attemptCount + 1
    self:setExpression("scream_loop")
    self:setSawRpm(260.0)
    if self.triggers then
        self.triggers:pulseSignalBleed(player, 4000, { attempt = self.attemptCount })
    end
    return true
end

function Penitent.kill(self, player)
    if self.dead then return end
    self.dead = true
    self.integrity = 0.0
    self:setExpression("peace")
    self:setSawRpm(0.0)
    if self.radio then
        self.radio:transmit("penitent_final_complete", {
            tokens = { attempt = self.attemptCount },
            allowEmpty = self.signalOnly,
        }, player)
    end
end

--- Advance pareidolia expression actuators, 12 m saw spin, and live actor transforms.
function Penitent.tick(self, dt)
    dt = math.max(0.0, math.min(0.25, dt or 0.0))
    self.time = self.time + dt

    -- 1. Smoothly actuate BrowBaffle & JawBaffle within tested zero-clip mechanical bounds
    local ex = Penitent.EXPRESSIONS[self.expression] or Penitent.EXPRESSIONS.dormant
    local k = math.min(1.0, dt * ex.speed)
    local tremorB = ex.tremor > 0 and math.sin(self.time * 34.0) * ex.tremor * 0.5 or 0.0
    local tremorJ = ex.tremor > 0 and math.cos(self.time * 27.0) * ex.tremor or 0.0
    self.browPitch = math.max(-42.0, math.min(18.0, lerp(self.browPitch, ex.browPitch, k) + tremorB * dt * 6.0))
    self.browRoll  = math.max(-4.0,  math.min(4.0,  lerp(self.browRoll,  ex.browRoll or 0.0, k)))
    self.jawPitch  = math.max(-90.0, math.min(0.0,  lerp(self.jawPitch,  ex.jawPitch,  k) + tremorJ * dt * 6.0))

    -- 2. Spin the giant 12.0 m salvage saw smoothly
    self.sawRpm = lerp(self.sawRpm, self.targetSawRpm, math.min(1.0, dt * 2.5))
    self.sawAngle = (self.sawAngle + self.sawRpm * 6.0 * dt) % 360.0

    -- 3. Push live transforms to UE4SS actors when spawned in-game
    local okW, W = pcall(require, "world")
    if okW and W and W.pose and next(self.actors) ~= nil then
        if self.actors.BrowBaffle then
            W.pose(self.actors.BrowBaffle, nil, { Pitch = self.browPitch, Yaw = 0, Roll = self.browRoll })
        end
        if self.actors.JawBaffle then
            W.pose(self.actors.JawBaffle, nil, { Pitch = self.jawPitch, Yaw = 0, Roll = 0 })
        end
        if self.actors.SawBlade then
            W.pose(self.actors.SawBlade, nil, { Pitch = self.sawAngle, Yaw = 0, Roll = 0 })
        end
    end
end

--- Preload all 20 BP_Penitent_* assets on the game thread (safe no-op offline).
function Penitent.prepare()
    if not StaticFindObject then return 0 end
    local count = 0
    for _, part in ipairs(Penitent.PARTS) do
        local path = Penitent.ASSET_ROOT .. "BP_Penitent_" .. part .. ".BP_Penitent_" .. part .. "_C"
        local cls = StaticFindObject(path)
        if not (cls and cls.IsValid and cls:IsValid()) and LoadAsset then
            local ok, loaded = pcall(LoadAsset, path)
            if ok then cls = loaded end
        end
        if cls and cls.IsValid and cls:IsValid() then count = count + 1 end
    end
    return count
end

return Penitent
