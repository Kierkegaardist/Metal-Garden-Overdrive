-- Isolated left arm on the New rig. The game retains the right arm and all weapon attachments.
local A = {}

-- Tunables. Parent frame of the arms mesh (camera / spring arm): X forward, Y right, Z up, cm.
-- Rotations in degrees: P pitch (+ up), Y yaw (+ right), R roll (+ right side down).
A.HAND_BONE = "hand_l"
A.PALM = 5                       -- cm from the wrist bone out to the palm, along view forward
A.SWAY = 0.035                   -- deg of lag per deg/s of camera turn
A.SWAY_MAX = 7
A.MAX_OFS = 30                   -- hard safety clamp on position offsets (cm)
A.MAX_ROT = 35                   -- and on rotation offsets (deg)

-- Key poses: { x, y, z, P, Y, R, roll, curl }
-- roll: extra palm roll around the finger axis (deg, - turns the palm down).
-- curl: finger curl relative to the default grip (deg, + closes the fist).
local N = 8
local POSE = {
    rest    = { 0,   0,   0,   0,  0,   0,   0,   0 },
    cock    = { -11, -7, -6,   15, 11, -17, -32,   4 },  -- left hand drawn back past the cheek, shoulder loaded
    reach   = { 15, -1,  4,   -5, -7,   8,  24,  -6 },  -- full extension after the snap
    hold    = { 8,  -2,  1,   -3, -3,   2,   0,   0 },  -- arm out, tracking the line in flight
    caught  = { -6, -4, -6,    9,  4, -11, -24,  12 },  -- yanked back by the bite
    strain  = { 5,  -2, -3,   -2, -2,   3,   0,   0 },  -- braced, elbow locked, body hauled
    letgo   = { -6, -6, -5,   11,  8, -13, -38, -17 },  -- flick open, recoil before settling
    -- Movement. Low trailing brace: fingertips skim the floor at the lower left edge of view.
    slide   = { 5, -9, -4, -14, -12,  9, -58, -26 },
    -- Dash: elbow tucked, fist closed, arm thrown against the direction of travel (see CURVE.dash).
    tuck    = { -9,  -5,  -7,  14,  12, -16,  -8,  10 },
    -- Lip vault: reach to the edge palm down, then press the body up and over it.
    plant   = { 16,  -4, -17, -32,  -8,   6, -52, -32 },
    press   = { -3,  -8, -27, -14,   6,   2, -62, -26 },
    -- Wall kick: open palm flat on the wall, then shove off it.
    wall    = { 13,  -4,  -6,  28,  -8,  22,   0, -24 },
    shoved  = { -9,  -7, -13,  30,  12,  14,   0, -14 },
    -- Midair tuck keeps the hand close until the palm opens on landing.
    carve   = { -4, -7, -6, 8, 6, -12, -32, 6 },
    -- The knife hand, raised beside the gun. Low and to the left: the sight stays clear.
    ready   = { 9, -9, -5, 6, 4, 2, 6, 24 },
    -- The cut: drawn back over the left shoulder, then flat across the view.
    drawn   = { 2, -16, 8, 14, -12, -10, -12, 26 },
    across  = { 16, 18, -5, -4, 30, 12, 78, 28 },
    -- Landing: hand thrown down by the impact.
    impact  = { 4,   -6, -21, -20,  -4,   6, -40, -10 },
}

-- Spring per phase: k stiffness (1/s^2), z damping ratio.
local SPRING = {
    leap = { k = 1160, z = 0.69 },
    fall = { k = 480, z = 0.81 },
    brace   = { k = 1350, z = 0.78 },
    dash    = { k = 1350, z = 0.62 },
    shove   = { k = 1700, z = 0.74 },
    kick    = { k = 1700, z = 0.66 },
    vault   = { k = 1500, z = 0.72 },
    slide   = { k = 900,  z = 0.58 },
    carve   = { k = 980, z = 0.68 },
    ready   = { k = 700, z = 0.74 },
    slash   = { k = 3600, z = 0.80 },
    land    = { k = 2100, z = 0.55 },
    recover = { k = 260,  z = 0.85 },
    windup  = { k = 9500, z = 0.80 },
    throw   = { k = 5200, z = 0.76 },
    flight  = { k = 670, z = 0.74 },
    catch   = { k = 920, z = 0.73 },
    pull    = { k = 590, z = 0.69 },
    release = { k = 690, z = 0.72 },
    restore = { k = 120, z = 0.90 },
}

-- Suggested lengths (s) of one-shot movement gestures; t = age / length.
-- Sustained phases (slide, carve) take t = entry ramp, e.g. min(1, age / 0.18),
-- and leave through "recover" (about 0.2 s) or straight into another phase.
A.LENGTH = { leap = 0.39, brace = 0.32, dash = 0.34, shove = 0.32, kick = 0.32, vault = 0.44, land = 0.3, recover = 0.2 }
A.SUSTAINED = { fall = true, slide = true, carve = true, ready = true }
-- Phases that belong to the grapple; everything else is a movement gesture and yields to ADS.
local GRAPPLE = { windup = true, throw = true, flight = true, catch = true, pull = true, release = true, restore = true }
-- Weight envelope of one-shot gestures: fade in over [0,a], out over [b,1].
local ENVELOPE = { leap = {0.14,0.61}, brace = { 0.12, 0.5 }, dash = { 0.12, 0.5 }, shove = { 0.17, 0.55 }, kick = { 0.12, 0.55 },
    vault = { 0.1, 0.64 }, land = { 0.05, 0.42 } }
-- ---------------------------------------------------------------- math
local rad, deg, sin, cos, atan2 = math.rad, math.deg, math.sin, math.cos, math.atan
local function clamp(x, a, b) return x < a and a or (x > b and b or x) end
local function lerp(a, b, k) return a + (b - a) * k end
local function smooth(t) t = clamp(t, 0, 1) return t * t * (3 - 2 * t) end
local function easeIn(t) t = clamp(t, 0, 1) return t * t * t end
local function easeOut(t) t = clamp(t, 0, 1) local u = 1 - t return 1 - u * u * u end
local function easeOutBack(t, s)
    t = clamp(t, 0, 1) s = s or 1.6 local u = t - 1
    return 1 + (s + 1) * u * u * u + s * u * u
end
local function mix(a, b, k)
    local r = {} for i = 1, N do r[i] = lerp(a[i] or 0, b[i] or 0, k) end return r
end
local function normDeg(a) a = (a + 180) % 360 if a < 0 then a = a + 360 end return a - 180 end
if not math.atan(1, 1) or math.abs(math.atan(1, -1) - 2.35619) > 1e-3 then
    atan2 = math.atan2 -- Lua 5.1/5.2 fallback
end

-- Quaternions use Unreal's FRotator conventions.
local function quatFromRot(p, y, r)
    local sp, cp = sin(rad(p) / 2), cos(rad(p) / 2)
    local sy, cy = sin(rad(y) / 2), cos(rad(y) / 2)
    local sr, cr = sin(rad(r) / 2), cos(rad(r) / 2)
    return {
        x = cr * sp * sy - sr * cp * cy,
        y = -cr * sp * cy - sr * cp * sy,
        z = cr * cp * sy - sr * sp * cy,
        w = cr * cp * cy + sr * sp * sy,
    }
end
local function rotFromQuat(q)
    local test = q.z * q.x - q.w * q.y
    local yy, yx = 2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z)
    local yaw = deg(atan2(yy, yx))
    if test < -0.4999995 then
        return -90, yaw, normDeg(-yaw - 2 * deg(atan2(q.x, q.w)))
    elseif test > 0.4999995 then
        return 90, yaw, normDeg(yaw - 2 * deg(atan2(q.x, q.w)))
    end
    return deg(math.asin(2 * test)), yaw,
        deg(atan2(-2 * (q.w * q.x + q.y * q.z), 1 - 2 * (q.x * q.x + q.y * q.y)))
end
local function qmul(a, b)
    return {
        w = a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
        x = a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        y = a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
        z = a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
    }
end
local function qrot(q, x, y, z)
    local tx = 2 * (q.y * z - q.z * y)
    local ty = 2 * (q.z * x - q.x * z)
    local tz = 2 * (q.x * y - q.y * x)
    return x + q.w * tx + (q.y * tz - q.z * ty),
           y + q.w * ty + (q.z * tx - q.x * tz),
           z + q.w * tz + (q.x * ty - q.y * tx)
end
local function qinv(q) return { w = q.w, x = -q.x, y = -q.y, z = -q.z } end

-- Exposed for tests.
A._math = { quatFromRot = quatFromRot, rotFromQuat = rotFromQuat, qmul = qmul, qrot = qrot }

-- Cheap smooth noise: sum of incommensurate sines, roughly -1..1.
local function noise(t, seed)
    return (sin(t * 7.3 + seed) * 0.5 + sin(t * 13.1 + seed * 2.7) * 0.3 + sin(t * 23.7 + seed * 5.1) * 0.2)
end

-- ---------------------------------------------------------------- target curves
-- Each returns the 6-channel target and an optional extra (tremor amplitude).
local CURVE = {}
local function info_(info, key, lo, hi)
    return clamp(info and tonumber(info[key]) or 0, lo, hi)
end
-- Push down on takeoff, then drive the elbow forward past the ribs.
function CURVE.leap(t,_,_,info)
    local side=info_(info,"side",-1,1)
    local drive={-7,-6,-12,-12,6,-14,-44,-16}
    local lift={9,-5-4*side,3,14,-5,9,-14+22*side,9}
    if t<0.24 then return mix(POSE.rest,drive,easeOut(t/0.24)),0 end
    if t<0.62 then return mix(drive,lift,easeOutBack((t-0.24)/0.38,0.7)),0 end
    return mix(lift,POSE.rest,smooth((t-0.62)/0.38)),0
end
function CURVE.fall(t,_,_,info)
    local side=info_(info,"steer",-1,1)
    local drop=info_(info,"drop",0,1)
    return mix(POSE.rest,{3+6*drop,-10-4*side,1+3*drop,-6-12*drop,
        -8-6*side,10*side,-42-22*drop,-21-13*drop},smooth(t)),0.24*drop
end
-- Dash: thrown against the burst. info.side (+ right), info.fwd (+ forward), info.up (0..1).
function CURVE.dash(t, _, _, info)
    local side, fwd = info_(info, "side", -1, 1), info_(info, "fwd", -1, 1)
    local up = info_(info, "up", 0, 1)
    local u = POSE.tuck
    local tuck = { u[1] - 4 * fwd, u[2] - 7 * side, u[3] + 3 * up - 2 * math.abs(side), u[4] + 6 * up,
        u[5] - 10 * side, u[6] + 9 * side, u[7], u[8] }
    if t < 0.2 then return mix(POSE.rest, tuck, easeOut(t / 0.2)), 0.1 end
    local sweep={6*fwd,-6+5*side,-10+4*up,-10,5*side,12*side,-49,-22}
    if t<0.56 then return mix(tuck,sweep,easeIn((t-0.2)/0.36)),0.18 end
    return mix(sweep,POSE.rest,smooth((t-0.56)/0.44)),0
end
CURVE.brace = CURVE.dash
-- Wall kick: palm slaps the wall, loads, then shoves off.
function CURVE.kick(t,_,_,info)
    local side=info_(info,"side",-1,1)
    local wall={table.unpack(POSE.wall)}
    wall[2],wall[5],wall[7]=-6+10*side,18*side,-22+31*side
    local shove={table.unpack(POSE.shoved)}
    shove[2],shove[5],shove[7]=-7-4*side,-9*side,-36
    if t<0.18 then return mix(POSE.rest,wall,easeOut(t/0.18)),0.2 end
    if t<0.45 then return mix(wall,shove,easeIn((t-0.18)/0.27)),0 end
    return mix(shove,POSE.rest,smooth((t-0.45)/0.55)),0
end
CURVE.shove = CURVE.kick
-- Lip vault: reach, plant (beat), press under the body, flick free.
function CURVE.vault(t, _, _, info)
    local lift = info_(info, "height", 0, 1)
    local plant = { POSE.plant[1], POSE.plant[2], POSE.plant[3] + 6 * lift, POSE.plant[4] + 8 * lift,
        POSE.plant[5], POSE.plant[6], POSE.plant[7], POSE.plant[8] }
    if t < 0.26 then return mix(POSE.rest, plant, easeOutBack(t / 0.26, 1.2)), 0 end
    if t < 0.66 then return mix(plant, POSE.press, smooth((t - 0.26) / 0.4)), 0.45 end
    local flick={-9,-10,-6,16,11,-11,-16,-30}
    if t<0.8 then return mix(POSE.press,flick,easeOut((t-0.66)/0.14)),0 end
    return mix(flick,POSE.rest,smooth((t-0.8)/0.2)),0
end
-- Slide: drops to a low trailing brace. info.speed (cm/s) trails it further back
-- and adds floor chatter, info.steer (-1..1) leans the hand into the turn.
function CURVE.slide(t, _, _, info)
    local fast = clamp(((info and tonumber(info.speed)) or 900) - 450, 0, 1500) / 1500
    local steer = info_(info, "steer", -1, 1)
    local s = POSE.slide
    local brace = { s[1] - 6 * fast, s[2] + 3 * steer, s[3] - 2 * fast, s[4] - 4 * fast,
        s[5] - 6 * fast + 7 * steer, s[6] + 6 * steer, s[7], s[8] - 6 * fast }
    local skim=sin(info_(info,"distance",0,1e6)*0.024)*fast
    brace[1]=brace[1]+9*(1-smooth(t))+1.6*skim
    brace[3]=brace[3]-4*sin(math.pi*t)+0.8*skim
    brace[7]=brace[7]+14*steer+5*skim
    return mix(POSE.rest, brace, easeOut(t)), 0.15 + 0.75 * fast
end
function CURVE.carve(t, _, _, info)
    local hand=mix(POSE.rest,POSE.carve,easeOut(t))
    local steer=info_(info,"steer",-1,1)
    hand[2]=hand[2]-4*steer
    local dive=info_(info,"drop",0,1)
    hand[1],hand[3]=hand[1]+9*dive,hand[3]+7*dive
    hand[7],hand[8]=hand[7]+24*steer-21*dive,hand[8]-35*dive
    return hand,0.12
end
-- An open heart ahead: the knife hand comes up, higher the closer it is. info.near 0..1.
function CURVE.ready(t, _, _, info)
    local near = info_(info, "near", 0, 1)
    return mix(POSE.rest, POSE.ready, smooth(t) * (0.45 + 0.55 * near)), 0.1 + 0.25 * near
end
function CURVE.slash(t)
    if t < 0.12 then return mix(POSE.ready, POSE.drawn, easeOut(t / 0.12)), 0 end
    if t < 0.36 then return mix(POSE.drawn, POSE.across, smooth((t - 0.12) / 0.24)), 0 end
    if t < 0.55 then return mix(POSE.across, POSE.across, 0), 0.2 end
    return mix(POSE.across, POSE.ready, smooth((t - 0.55) / 0.45)), 0
end
-- Landing: the impact throws the hand down, it bounces back up. info.power 0..1.
function CURVE.land(t, _, _, info)
    local power = info and tonumber(info.power) and clamp(info.power, 0, 1) or 0.6
    local hit = mix(POSE.rest, POSE.impact, 0.45 + 0.55 * power)
    if t < 0.16 then return mix(POSE.rest, hit, easeOut(t / 0.16)), 0.3 * power end
    local rebound={-5,-7,2*power,10,7,-4,-15,6}
    if t<0.57 then return mix(hit,rebound,smooth((t-0.16)/0.41)),0 end
    return mix(rebound,POSE.rest,smooth((t-0.57)/0.43)),0
end
-- Glide home from wherever the arm was (end of a sustained phase).
function CURVE.recover(t, _, from)
    return mix(from or POSE.rest, POSE.rest, smooth(t)), 0
end
-- Sample the entire cast clock inside the spring integrator. A slow frame
-- can span the windup, launch and follow-through without losing a beat.
A.wind, A.launch, A.releaseTime = 0.026, 0.062, 0.30
function A.grapplePhase(age, flight, released)
    if released then return "release", clamp(released/A.releaseTime,0,1) end
    if age<A.wind then return "windup",clamp(age/A.wind,0,1) end
    if age<A.launch then return "throw",(age-A.wind)/(A.launch-A.wind) end
    local bite=age-A.launch-flight
    if bite<0 then return "flight",(age-A.launch)/flight end
    if bite<0.16 then return "catch",bite/0.16 end
    return "pull",math.min(1,(bite-0.16)/0.38)
end

function CURVE.windup(t,_,from)
    local o=mix(from or POSE.rest,POSE.cock,easeOut(t))
    o[2]=o[2]-2*sin(math.pi*t)
    o[8]=lerp((from or POSE.rest)[8],19,smooth(t))
    return o,0
end
function CURVE.throw(t)
    -- Shoulder leads, wrist rolls over last. Sweep outside the weapon.
    local o=mix(POSE.cock,POSE.reach,smooth(t/0.84))
    o[2]=o[2]-5*sin(math.pi*t)
    o[3]=o[3]+3*sin(math.pi*t)
    o[7]=lerp(-32,24,smooth((t-0.2)/0.8))
    o[8]=lerp(19,-21,smooth((t-0.38)/0.62))
    return o,0
end
function CURVE.flight(t)
    local o=mix(POSE.reach,POSE.hold,smooth(t))
    o[8]=lerp(-21,13,smooth(t))
    return o,0.08
end
function CURVE.catch(t,tension)
    -- The hook sets, stretches the arm forward, then the elbow folds.
    local brace=mix(POSE.hold,POSE.caught,0.38+0.62*tension)
    local o=mix(brace,POSE.strain,smooth((t-0.23)/0.77))
    o[8]=15+13*tension
    return o,0.32*tension
end
function CURVE.pull(t, tension, _, info)
    local swing=info and info.swing
    local reel=info and info.reel or 0
    if reel==true then reel=1 end
    local bank=info_(info,"bank",-1,1)
    local side=info_(info,"side",-1,1)
    local cycle=((info and info.stroke) or 0)%1
    -- Close the fingers on the fast haul, turn the wrist and reach back out
    -- more slowly. A free swing only loads the shoulder, without reeling.
    local haul=cycle<0.37 and smooth(cycle/0.37) or 1-smooth((cycle-0.37)/0.63)
    local pull=haul*(swing and reel or 0.68+0.32*reel)*smooth(t*2.6)
    local hang=swing and tension or 0
    local twist=side*0.65-bank*0.75
    local scoop=sin(2*math.pi*cycle)*(swing and reel or 1)*smooth(t*3)
    local drag=info and info.enemy and pull or 0
    return { 6+3*tension-12*pull-2*hang-4*drag,
        -3+3*twist-3*pull-3*scoop,
        -4+7*hang-3*pull+2*scoop+1.6*tension,
        -4+9*hang+7*pull,
        -3+5*twist,
        3-8*hang-7*pull+6*twist,
        -12+32*twist-23*pull+14*hang-16*scoop,
        10+15*tension+6*pull },0.12+0.52*tension
end
function CURVE.release(t,tension,from)
    local recoil=mix(POSE.rest,POSE.letgo,0.48+0.52*tension)
    recoil[8]=-24
    if t < 0.35 then return mix(from or POSE.strain, recoil, easeOut(t / 0.35)), 0 end
    return mix(recoil, POSE.rest, smooth((t - 0.35) / 0.65)), 0
end
function CURVE.restore(t) return mix(POSE.letgo, POSE.rest, smooth(t)), 0 end

-- ---------------------------------------------------------------- state
local S = setmetatable({}, { __mode = "k" }) -- per player

local function newState()
    local s = { pos = {}, vel = {}, time = 0, phase = nil, broken = false, w = 0 }
    for i = 1, N do s.pos[i], s.vel[i] = 0, 0 end
    return s
end

local function step(s, target, spring, dt)
    local k, z = spring.k, spring.z
    local c = 2 * z * math.sqrt(k)
    -- substep for stability under frame spikes
    local n = math.max(1, math.ceil(dt / (1 / 240)))
    local h = dt / n
    for _ = 1, n do
        for i = 1, N do
            local a = k * ((target[i] or 0) - s.pos[i]) - c * s.vel[i]
            s.vel[i] = s.vel[i] + a * h
            s.pos[i] = s.pos[i] + s.vel[i] * h
        end
    end
    for i = 1, 3 do s.pos[i] = clamp(s.pos[i], -A.MAX_OFS, A.MAX_OFS) end
    for i = 4, 6 do s.pos[i] = clamp(s.pos[i], -A.MAX_ROT, A.MAX_ROT) end
    s.pos[7] = clamp(s.pos[7], -80, 80)
    s.pos[8] = clamp(s.pos[8], -45, 45)
end

-- Velocity kicks when a phase begins (deg/s, cm/s): this is what makes it feel heavy.
local KICK = {
    throw   = { 60, 10, 30, -90, -60, 70 },      -- the whip leaves the shoulder
    catch   = { 110, 12, 42, -80, -20, 45 },  -- line straightens before the brace
    release = { -90, 20, -40, 160, 70, -90 },    -- tension lets go, arm springs open
    slide   = { -60, -20, -170, -140, -60, 40, -220, 0 },  -- dropped to the floor
    kick    = { 120, 0, 30, 160, -40, 90, 0, -200 },        -- palm slaps the wall
    shove   = { 120, 0, 30, 160, -40, 90, 0, -200 },
    vault   = { 140, 10, -40, -120, -20, 20, -160, -150 },  -- reaching for the lip
    carve   = { -60, -55, -65, 110, 75, -100, -130, 80 },
    land    = { 30, -40, -260, -230, -30, 60, -180, -120 }, -- impact throws the hand down
}
-- Impulses inside a gesture, fired once when t crosses the beat.
local BEAT = {
    kick  = { { 0.18, { -40, 0, -10, 90, 30, -40, 0, 120 } }, { 0.36, { -230, -40, -90, 60, 90, -50, 0, 80 } } },
    shove = { { 0.18, { -40, 0, -10, 90, 30, -40, 0, 120 } }, { 0.36, { -230, -40, -90, 60, 90, -50, 0, 80 } } },
    vault = { { 0.26, { -40, 0, -150, -60, 0, 0, 0, 160 } }, { 0.66, { -60, 30, 90, 170, 60, -60, 120, -160 } } },
    dash  = { { 0.42, { 0, 0, 0, -30, 0, 0, 0, -160 } } },
    brace = { { 0.42, { 0, 0, 0, -30, 0, 0, 0, -160 } } },
}
local function impulse(s, kick, scale)
    for i = 1, #kick do s.vel[i] = s.vel[i] + kick[i] * scale end
end
-- Directional dash kick: the arm is flung opposite the burst.
local function dashKick(info)
    local side, fwd = info_(info, "side", -1, 1), info_(info, "fwd", -1, 1)
    return { -150 - 90 * fwd, -60 - 200 * side, -50, 140, 120 - 180 * side, -120 + 140 * side, -60, 260 }
end

-- Phase change and beats, shared by the engine path and the test simulation.
local function advance(s, phase, t, info)
    if s.phase ~= phase then
        if phase == "release" or phase == "recover" then
            s.from = { table.unpack(s.pos) }
            s.fromWeight = s.w
        elseif phase == "windup" then
            s.from = { table.unpack(s.pos) }
            s.fromWeight = nil
        end
        s.enterW = s.w
        local kick = (phase == "dash" or phase == "brace") and dashKick(info) or KICK[phase]
        if kick then
            local scale = 1
            if phase == "release" then scale = 0.25 + 0.75 * info_(info,"tension",0,1)
            elseif phase == "catch" and info and info.tension then scale = 0.6 + 0.6 * info.tension
            elseif phase == "land" then scale = 0.4 + 0.8 * (info and tonumber(info.power) or 0.6)
            elseif phase == "slide" then scale = 0.6 + 0.4 * clamp(((info and tonumber(info.speed)) or 900) / 1500, 0, 1) end
            impulse(s, kick, scale)
        end
        s.phase, s.beatT = phase, -1
    end
    for _, beat in ipairs(BEAT[phase] or {}) do
        if s.beatT < beat[1] and t >= beat[1] then impulse(s, beat[2], 1) end
    end
    s.beatT = t
end

-- How much of the procedural pose shows, before smoothing.
local function weightTarget(s, phase, t, aiming)
    local env = ENVELOPE[phase]
    local w = 1
    if env then w = lerp(s.enterW or 0, 1, smooth(t / env[1])) * (1 - smooth((t - env[2]) / (1 - env[2]))) end
    if phase == "release" then w = (s.fromWeight or 1) * (1 - smooth((t - 0.12) / 0.82))
    elseif phase == "recover" then w = (s.fromWeight or 1) * (1 - smooth(t)) end
    -- Native weapon pose wins while aiming down sights, except while on the line.
    if aiming and not GRAPPLE[phase] then return 0, false end
    return w, env ~= nil or phase == "release" or phase == "recover"
end
local function blendWeight(s, target, scripted, dt)
    -- Smoothed so phase changes never pop; scripted fade-outs are followed exactly
    -- so a finished gesture reaches zero before A.reset removes the copy.
    if scripted and target < s.w then s.w = target
    else s.w = s.w + (target - s.w) * (1 - math.exp(-dt * (scripted and 40 or 24))) end
    return s.w
end

-- ---------------------------------------------------------------- engine side
local function valid(o) return o ~= nil and o.IsValid and o:IsValid() end

local function getMesh(p)
    local m
    pcall(function() m = p["Current Player Mesh Ref"] end)
    if valid(m) then return m end
    for _, n in ipairs({ "PlayerMesh_New", "PlayerMesh_Classic" }) do
        pcall(function() m = p[n] end)
        if valid(m) then
            local vis = true
            pcall(function() vis = m:IsVisible() end)
            if vis then return m end
        end
    end
end

local function getCam(p)
    local cam
    pcall(function() cam = p.Controller.PlayerCameraManager end)
    if valid(cam) then return cam end
end

local function vec(x, y, z) return { X = x, Y = y, Z = z } end
local function add(a,b,k)
    k=k or 1
    return vec(a.X+k*b.X,a.Y+k*b.Y,a.Z+k*b.Z)
end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function length(a) return math.sqrt(dot(a,a)) end
local function unit(a)
    local n=math.max(length(a),1e-7)
    return vec(a.X/n,a.Y/n,a.Z/n)
end
local function cross(a,b)
    return vec(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X)
end
local function rotate(q,a) return vec(qrot(q,a.X,a.Y,a.Z)) end
local function M3(a,k) return vec(a.X*k,a.Y*k,a.Z*k) end
local function quat(r) return quatFromRot(r.Pitch,r.Yaw,r.Roll) end
local function turn(a,b)
    a,b=unit(a),unit(b)
    local axis=cross(a,b)
    local w=1+dot(a,b)
    if w<1e-6 then
        axis=unit(cross(a,math.abs(a.X)<0.8 and vec(1,0,0) or vec(0,1,0)))
        w=0
    end
    local n=math.sqrt(dot(axis,axis)+w*w)
    return {x=axis.X/n,y=axis.Y/n,z=axis.Z/n,w=w/n}
end
local function bend(a,b,c,target,pole)
    local upper,lower=add(b,a,-1),add(c,b,-1)
    local l,h=length(upper),length(lower)
    local reach=add(target,a,-1)
    local d=clamp(length(reach),math.abs(l-h)+0.1,l+h-0.15)
    local dir=unit(reach)
    local along=(d*d+l*l-h*h)/(2*d)
    local side=unit(add(pole,dir,-dot(pole,dir)))
    local elbow=add(add(a,dir,along),side,math.sqrt(math.max(0,l*l-along*along)))
    local wrist=add(a,dir,d)
    return turn(upper,add(elbow,a,-1)),turn(lower,add(wrist,elbow,-1)),wrist,elbow
end
A._math.bend=bend

local function restoreBase(s)
    if valid(s.copy) then
        pcall(function() s.copy:SetVisibility(false,false) end)
        pcall(function() s.copy:K2_DestroyComponent(s.copy) end)
    end
    s.knife=nil
    if s.hidden and valid(s.mesh) then
        pcall(function() s.mesh:UnHideBoneByName(FName("shoulder_l")) end)
    end
    s.mesh,s.copy,s.hidden=nil,nil,nil
end

local function setup(s,p,m)
    if s.mesh and s.mesh:GetAddress()==m:GetAddress() then return end
    restoreBase(s)
    assert(m:GetBoneIndex(FName("arm_stretch_l"))>=0,"unsupported arms")
    assert(not m:IsBoneHiddenByName(FName("shoulder_l")),"left arm hidden")
    local c=p:AddComponentByClass(StaticFindObject("/Script/Engine.PoseableMeshComponent"),true,
        {Rotation={W=1},Translation=vec(0,0,0),Scale3D=vec(1,1,1)},false)
    s.mesh,s.copy=m,c
    c:SetVisibility(false,false)
    c:SetCollisionEnabled(0)
    c:SetCastShadow(false)
    c:SetHiddenInGame(false,false)
    c:SetBoundsScale(4.0)
    assert(c:K2_AttachToComponent(m,FName("None"),2,2,2,false))
    c:SetSkeletalMesh(m.SkeletalMesh,true)
    for i=0,m:GetNumMaterials()-1 do c:SetMaterial(i,m:GetMaterial(i)) end
    c:CopyPoseFromSkeletalComponent(m)
    -- Only the left branch renders on the copy. Never touch weapon sockets.
    c:SetBoneScaleByName(FName("shoulder_r"),vec(0,0,0),1)
    -- The stock knife is a bone of the arms; a copy made mid stab would freeze it in the air.
    c:SetBoneScaleByName(FName("Utility_Knife"),vec(0,0,0),1)
    local function point(name)
        local a=c:GetBoneLocationByName(FName(name),1)
        return vec(a.X,a.Y,a.Z)
    end
    s.bones={}
    for _,name in ipairs({"arm_stretch_l","forearm_stretch_l","hand_l"}) do
        local id=FName(name)
        table.insert(s.bones,{id=id,pos=point(name),q=quat(c:GetBoneRotationByName(id,1))})
    end
    s.digits={}
    for finger,name in ipairs({"index","middle","ring","pinky"}) do
        for i=1,3 do
            local id=FName(name..i.."_l")
            if m:GetBoneIndex(id)>=0 then
                table.insert(s.digits,{id=id,finger=finger,joint=i,q=quat(c:GetBoneRotationByName(id,1))})
            end
        end
    end
    s.palm=add(point("middle1_l"),s.bones[3].pos,-1)
    s.across=add(point("index1_l"),point("pinky1_l"),-1)
end

-- ---------------------------------------------------------------- the blade
-- The game's own knife, made long, in the raised hand: dark steel with one hot gold edge. Two
-- mesh components on the player, not actors. They use the arm's own first-person material, so they
-- sit in the fist at any field of view. A.wield raises it, A.sheathe hides it, A.drop removes it.
A.KNIFE = {
    mesh = "/Game/CustomContent/Assets/PlayerAssets/SM_Knife",
    steel = "/Game/CustomContent/Assets/PlayerAssets/MI_Grenade_Knife_Bullet_New",
    strip = "/Engine/BasicShapes/Cube",
    scale = { 1.7, 2.0, 2.4 },          -- thick, wide, long: 34 cm of blade past the fist
    grip = -4.6,                        -- the middle of the handle, in its own cm
    palm = 7.5, inside = 3.0,           -- where the fist closes: out from the wrist, in from the back of the hand
    lean = 0.30,                        -- tipped forward out of the fist
    edge = { y = -1.34, z0 = 2.5, z1 = 11.0, thick = 0.20, wide = 0.42 },
    gold = { 1, 0.52, 0.06 },
}
A.SLASH = 0.52
local WIELD = setmetatable({}, { __mode = "k" })
local function named(path)
    local full = path .. "." .. path:match("[^/]+$")
    local o = StaticFindObject(full)
    if valid(o) then return o end
    if A.mayLoad and LoadAsset then pcall(LoadAsset, full) o = StaticFindObject(full) end
    return valid(o) and o or nil
end
-- While the ship is built, never in play: loading stalls the game.
function A.prepare(pin)
    if not StaticFindObject then return end
    A.mayLoad = true
    for _, path in ipairs({ A.KNIFE.mesh, A.KNIFE.steel, A.KNIFE.strip }) do
        local ok, o = pcall(named, path)
        if ok and o and pin then pin(o) end
    end
    A.mayLoad = false
end
local function part(p, parent, mesh)
    local c = p:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"), true,
        { Rotation = { W = 1 }, Translation = vec(0, 0, 0), Scale3D = vec(1, 1, 1) }, false)
    c:SetMobility(2)
    c:SetCollisionEnabled(0)
    c:SetCastShadow(false)
    c:SetStaticMesh(mesh)
    c:SetVisibility(false, false)
    c:K2_AttachToComponent(parent, FName("None"), 2, 2, 2, false)
    return c
end
local function forge(p, m)
    local k = A.KNIFE
    local mesh, steel, strip = named(k.mesh), named(k.steel), named(k.strip)
    assert(mesh and steel and strip, "no knife in this game")
    local b = { on = false, parent = m }
    b.steel = part(p, m, mesh)
    b.edge = part(p, b.steel, strip)
    b.steel:SetMaterial(0, steel)
    b.steel:SetBoundsScale(3)
    b.edge:SetBoundsScale(3)
    b.steel:SetRelativeScale3D(vec(k.scale[1], k.scale[2], k.scale[3]))
    local e = k.edge
    b.edge:K2_SetRelativeLocation(vec(0, e.y, (e.z0 + e.z1) / 2), false, {}, true)
    b.edge:SetRelativeScale3D(vec(e.thick / 100, e.wide / 100, (e.z1 - e.z0) / 100))
    b.hot = b.edge:CreateDynamicMaterialInstance(0, steel, FName("None"))
    b.hot:SetVectorParameterValue(FName("Emissive Color"), { R = k.gold[1], G = k.gold[2], B = k.gold[3], A = 1 })
    return b
end
-- The press still runs the stock stab, for its hit and its sound. Its own short knife must not
-- fly past beside the long one, so that bone is hidden until a press comes with no long blade.
local function stockKnife(w, on)
    local b = w and w.made
    if not b or (b.stock ~= false) == on or not valid(b.parent) then return end
    b.stock = on
    pcall(function()
        if on then b.parent:UnHideBoneByName(FName("Utility_Knife"))
        else b.parent:HideBoneByName(FName("Utility_Knife"), 0) end
    end)
end
local function showBlade(w, on)
    local b = w and w.made
    if not b or b.on == on then return end
    b.on = on
    if on then stockKnife(w, false) end
    if valid(b.steel) then b.steel:SetVisibility(on, false) end
    if valid(b.edge) then b.edge:SetVisibility(on, false) end
end
function A.drop(p)
    local w = p and WIELD[p]
    if not w then return end
    stockKnife(w, true)
    WIELD[p] = nil
    local b = w.made
    for _, c in ipairs(b and { b.edge, b.steel } or {}) do
        if valid(c) then pcall(function() c:K2_DestroyComponent(c) end) end
    end
end
-- heat: how bright the edge burns.
function A.wield(p, heat)
    local w = WIELD[p] or {}
    WIELD[p] = w
    w.up = true
    w.heat = heat or 1
end
-- Down, once a swing already under way is through.
function A.sheathe(p)
    local w = p and WIELD[p]
    if not w then return end
    w.up = false
    if not w.swing then showBlade(w, false) end
end
function A.swing(p)
    local w = p and WIELD[p]
    if w and w.up then w.swing = 0 return true end
    stockKnife(w, true)
    return false
end
function A.swinging(p)
    local w = p and WIELD[p]
    return w ~= nil and w.swing ~= nil
end
function A.wielding(p)
    local w = p and WIELD[p]
    return w ~= nil and (w.up == true or w.swing ~= nil) and not w.broken
end
-- In the fist of the pose just made. Everything here is in the frame of the arms.
local function hold(s, p, m)
    local w, c, k = WIELD[p], s.copy, A.KNIFE
    if not w or w.broken then return end
    if w.made and (not valid(w.made.steel) or not valid(w.made.edge) or w.made.parent:GetAddress() ~= m:GetAddress()) then
        local up, swing, heat = w.up, w.swing, w.heat
        A.drop(p)
        w = { up = up, swing = swing, heat = heat }
        WIELD[p] = w
    end
    if not w.made then w.made = forge(p, m) end
    local b, hand = w.made, s.bones[3]
    if not s.knife then
        -- Once a pose: how the handle lies in the hand, in the hand's own frame.
        local thumb, out = unit(s.across), unit(s.palm)
        local inside = unit(cross(out, thumb))
        local z = unit(add(thumb, out, k.lean))
        local y = unit(add(M3(out, -1), z, dot(out, z)))        -- the edge looks away from the wrist
        local q = turn(vec(0, 0, 1), z)
        q = qmul(turn(rotate(q, vec(0, 1, 0)), y), q)
        local at = add(M3(out, k.palm), inside, k.inside)
        local back = qinv(hand.q)
        s.knife = { q = qmul(back, q), at = rotate(back, add(at, z, -k.grip * k.scale[3])) }
    end
    local at = c:GetBoneLocationByName(hand.id, 1)
    local q = quat(c:GetBoneRotationByName(hand.id, 1))
    local pitch, yaw, roll = rotFromQuat(qmul(q, s.knife.q))
    b.steel:K2_SetRelativeLocationAndRotation(add(at, rotate(q, s.knife.at)), { Pitch = pitch, Yaw = yaw, Roll = roll }, false, {}, true)
    local heat = math.floor(w.heat * 8 + 0.5) / 8
    if heat ~= b.heat then
        b.heat = heat
        b.hot:SetScalarParameterValue(FName("Emissive Strength"), heat)
    end
    showBlade(w, true)
end

local function apply(s,cam,phase,t,p,weight)
    local c,o=s.copy,s.pos
    -- Camera manager caches the previous frame. Use the live camera origin
    -- for the IK solve so a fast reel cannot leave the hand behind the eye.
    local camera=p["Current Camera Ref"]
    local eye=valid(camera) and camera:K2_GetComponentLocation() or cam:GetCameraLocation()
    local view=quat(cam:GetCameraRotation())
    local origin=c:K2_GetComponentLocation()
    local basis=quat(c:K2_GetComponentRotation())
    local scale=c:K2_GetComponentScale()
    local function localDir(x,y,z)
        local a=rotate(qinv(basis),rotate(view,vec(x,y,z)))
        return vec(a.X/scale.X,a.Y/scale.Y,a.Z/scale.Z)
    end
    local a,b,h=table.unpack(s.bones)
    local offset=rotate(qinv(basis),add(eye,origin,-1))
    local base=vec(offset.X/scale.X,offset.Y/scale.Y,offset.Z/scale.Z)
    local goal=add(base,localDir(37+o[1],-10+o[2]+o[5]*0.32,-7+o[3]+o[4]*0.25))
    local elbow=clamp(o[7]/85+o[2]/42,-0.8,0.8)
    local upper,lower,wrist=bend(a.pos,b.pos,h.pos,goal,localDir(0,-0.75+0.4*elbow,-1-0.35*elbow))
    -- Align the palm with the throw, then roll the thumb up around that axis.
    local forward=unit(localDir(1,0.22+o[5]*0.014,0.06+o[4]*0.02))
    local palm=turn(s.palm,forward)
    local function projected(v) return unit(add(v,forward,-dot(v,forward))) end
    -- Thumb-up reference, then the extra roll channel turns it about the finger axis.
    local up=projected(localDir(0,-0.45+o[6]*0.03,1))
    local roll=rad(o[7])
    up=add(M3(up,cos(roll)),cross(forward,up),sin(roll))
    palm=qmul(turn(projected(rotate(palm,s.across)),up),palm)
    local function pose(bone,q)
        local k=q.w<0 and -weight or weight
        local w=1-weight+k*q.w
        local n=math.sqrt(w*w+k*k*(1-q.w*q.w))
        local delta={x=k*q.x/n,y=k*q.y/n,z=k*q.z/n,w=w/n}
        local p,y,r=rotFromQuat(qmul(delta,bone.q))
        c:SetBoneRotationByName(bone.id,{Pitch=p,Yaw=y,Roll=r},1)
    end
    pose(a,upper)
    pose(b,lower)
    pose(h,palm)
    -- Grip is a spring channel too, including interrupted casts.
    local fist=GRAPPLE[phase] or A.wielding(p)
    local curl=A.wielding(p) and math.max(26,o[8]) or o[8]+(fist and 0 or 16)
    -- Component-space rotations are cumulative along each finger.
    -- The outer fingers close first, the index stays long through release.
    local axis=unit(s.across)
    local grip=fist and math.max(0,curl) or 0
    for _,bone in ipairs(s.digits) do
        local bendScale=(0.76+0.09*bone.finger)*(bone.joint==1 and 1 or 1.34)
        local closure=grip*(bone.joint==1 and 0.65 or bone.joint==2 and 2.1 or 2.85)
        local angle=rad(clamp(curl*bendScale+closure+1.6*(bone.finger-2.5),-48,130))*0.5
        local k=sin(angle)
        pose(bone,qmul(palm,{x=axis.X*k,y=axis.Y*k,z=axis.Z*k,w=cos(angle)}))
    end
    if not s.hidden then
        s.mesh:HideBoneByName(FName("shoulder_l"),0)
        s.hidden=true
        c:SetVisibility(true,false)
    end
    local hand=c:GetBoneLocationByName(h.id,0)
    local finger=c:GetBoneLocationByName(FName("middle1_l"),0)
    -- First-person materials use a narrower projection than world geometry.
    -- Match the apparent knuckle position while retaining the depth of the grip.
    local knuckle=add(hand,add(finger,hand,-1),0.9)
    local ray=add(knuckle,eye,-1)
    local fwd=rotate(view,vec(1,0,0))
    local projection=math.tan(rad(clamp(cam:GetFOVAngle(),30,145)*0.5))/math.tan(rad(37.5))
    return add(knuckle,add(ray,fwd,-dot(ray,fwd)),projection-1)
end

-- Camera turn rate -> lag offsets, so a flick of the view drags the heavy arm behind it.
local function sway(s, cam, dt)
    local ok, r = pcall(function() return cam:GetCameraRotation() end)
    if not ok or not r then return 0, 0 end
    local p, y = r.Pitch, r.Yaw
    local dp, dy = 0, 0
    if s.lastP and dt > 0 then
        dp = normDeg(p - s.lastP) / dt
        dy = normDeg(y - s.lastY) / dt
    end
    s.lastP, s.lastY = p, y
    return clamp(-dp * A.SWAY, -A.SWAY_MAX, A.SWAY_MAX), clamp(-dy * A.SWAY, -A.SWAY_MAX, A.SWAY_MAX)
end

-- Aim the braced arm a little toward the line (world dir -> camera-frame yaw/pitch).
local function aimAt(cam, dir)
    if not dir then return 0, 0 end
    local ok, r = pcall(function() return cam:GetCameraRotation() end)
    if not ok or not r then return 0, 0 end
    local q = qinv(quatFromRot(r.Pitch, r.Yaw, r.Roll))
    local x, y, z = qrot(q, dir.X, dir.Y, dir.Z)
    -- Keep following the line above and beside the player through the apex.
    -- Fade yaw behind the shoulder instead of flipping at the rear seam.
    local horizontal=math.sqrt(x*x+y*y)
    local pitch=deg(atan2(z,horizontal))
    local yaw=deg(atan2(y,math.max(1,math.abs(x))))
    return clamp(pitch*0.36,-18,22),clamp(yaw*0.35,-15,15)
end

local function handWorld(s, p, mesh, cam)
    local hand
    if valid(mesh) then
        pcall(function()
            local h = mesh:GetSocketLocation(FName(A.HAND_BONE))
            if h and (h.X ~= 0 or h.Y ~= 0 or h.Z ~= 0) then hand = vec(h.X, h.Y, h.Z) end
        end)
    end
    if not cam then return hand end
    local ok, loc, rot = pcall(function() return cam:GetCameraLocation(), cam:GetCameraRotation() end)
    if not ok or not loc then return hand end
    local q = quatFromRot(rot.Pitch, rot.Yaw, rot.Roll)
    if hand then
        local fx, fy, fz = qrot(q, A.PALM, 0, 0)
        return vec(hand.X + fx, hand.Y + fy, hand.Z + fz)
    end
    -- fallback: lower-left of view, moved by the animated offsets
    local o = s.pos
    local x, y, z = qrot(q, 38 + o[1], -16 + o[2] - o[5] * 0.6, -18 + o[3] + o[4] * 0.6)
    return vec(loc.X + x, loc.Y + y, loc.Z + z)
end

-- ---------------------------------------------------------------- public
-- Spring target for this frame, without engine objects (also used by the test hook).
local function target(s, phase, t, info, sp, sy, ap, ay)
    local tension = clamp(info and tonumber(info.tension) or (phase == "pull" and 0.6 or 0), 0, 1)
    local goal, shake = CURVE[phase](t, tension, s.from, info)
    goal = { table.unpack(goal) }
    for i = #goal + 1, N do goal[i] = 0 end
    if sp then
        local heavy = (phase == "pull" or phase == "catch") and 1.4 or (phase == "slide" and 0.6 or 1)
        goal[4] = goal[4] + sp * heavy
        goal[5] = goal[5] + sy * heavy
        goal[2] = goal[2] + sy * 0.25 * heavy
        goal[3] = goal[3] + sp * 0.2 * heavy
        if (phase == "flight" or phase == "catch" or phase == "pull") and info and info.dir then
            goal[2] = goal[2] + ay*0.24
            goal[3] = goal[3] + ap*0.20
            goal[7] = goal[7] + ay*0.72
            goal[4] = goal[4] + ap
            goal[5] = goal[5] + ay
        end
    end
    -- muscle tremor rides on the target, so the spring filters it into weight rather than jitter
    if shake and shake > 0 then
        local tm = s.time
        goal[1] = goal[1] + noise(tm * 1.7, 1.3) * 0.5 * shake
        goal[3] = goal[3] + noise(tm * 2.1, 4.1) * 0.6 * shake
        goal[4] = goal[4] + noise(tm * 2.3, 2.2) * 1.2 * shake
        goal[6] = goal[6] + noise(tm * 1.9, 7.7) * 1.4 * shake
        if phase == "slide" then goal[8] = goal[8] + noise(tm * 3.1, 9.4) * 6 * shake end
    end
    return goal
end

-- Read engine transforms once, even when a hitch spans several poses.
local LINE_CHANNELS={"stroke","bank","side","reel","tension"}
local function animate(s,phase,t,dt,info,cam,aiming)
    local sp,sy,ap,ay
    if cam then
        sp,sy=sway(s,cam,dt)
        ap,ay=aimAt(cam,info and info.dir)
    end
    local timed=info and info.flight and info.age
    if timed then dt=math.min(dt,info.released or info.age) end
    local n=timed and math.max(1,math.ceil(dt*240)) or 1
    local h=dt/n
    local prev=timed and s.lastGrip
    local sample=info
    if prev and info.age>prev.age then
        sample={swing=info.swing,enemy=info.enemy,dir=info.dir}
    end
    s.lastGrip=timed and info or nil
    for i=1,n do
        if sample~=info then
            for _,key in ipairs(LINE_CHANNELS) do
                sample[key]=lerp(prev[key] or 0,info[key] or 0,i/n)
            end
        end
        if timed then
            local back=(n-i)*h
            phase,t=A.grapplePhase(info.age-back,info.flight,info.released and info.released-back)
        end
        s.time=s.time+h
        advance(s,phase,t,sample)
        step(s,target(s,phase,t,sample,sp,sy,ap,ay),SPRING[phase],h)
        local goal,scripted=weightTarget(s,phase,t,aiming)
        blendWeight(s,goal,scripted,h)
    end
    return s.w
end

-- Drive the left arm. phase: a grapple phase (windup .. release) or a movement
-- gesture (dash, kick, vault, land, recover; sustained slide and carve; brace and
-- shove are older names for dash and kick). info is optional per phase:
--   grapple: dir, tension, swing, reel, stroke, bank, side     dash/brace: side, fwd, up
--   slide: speed, steer     land: power   vault: height
-- Returns the palm's world position, or nil while the native animation owns the arm.
function A.pose(p, phase, t, dt, info)
    if not valid(p) then return nil end
    dt = clamp(tonumber(dt) or 0, 0, 0.1)
    t = clamp(tonumber(t) or 0, 0, 1)
    if not CURVE[phase] then return nil end
    local s = S[p] if not s then s = newState() S[p] = s end
    -- A swing of the long blade takes the arm from whatever it was doing, the line included.
    local w = WIELD[p]
    if w and w.swing then
        w.swing = w.swing + dt
        if w.swing >= A.SLASH then
            w.swing = nil
            if not w.up then showBlade(w, false) end
        else phase, t, info = "slash", w.swing / A.SLASH, nil end
    end
    local cam = getCam(p)
    -- Native weapon animation has priority: reloads and weapon switches always,
    -- ADS for movement gestures. The arm fades back in from zero afterwards.
    local tools=p.BP_PlayerTools
    local aiming=false
    if valid(tools) then
        local weapon=tools["Current Equipped Weapon"]
        if s.weapon and s.weapon~=weapon then s.switchEnd=s.time+0.32 end
        s.weapon=weapon
        aiming=tools["Is Aiming?"]==true
        -- The stock knife swing owns both arms, as a reload does, on the line too.
        if tools["Is Reloading?"] or s.time<(s.switchEnd or 0) or (info and info.knife and not A.wielding(p)) then
            s.time=s.time+dt
            if s.copy then restoreBase(s) end
            s.w,s.enterW,s.fromWeight=0,0,0
            showBlade(w,false)
            return nil
        end
    end
    local weight=animate(s,phase,t,dt,info,cam,aiming)
    if aiming and not GRAPPLE[phase] and weight<0.03 then
        showBlade(w,false)
        if s.copy then restoreBase(s) end
        s.w,s.enterW=0,0
        return nil
    end
    local mesh = getMesh(p)
    if valid(mesh) and cam and not s.broken then
        local ok,result=pcall(function()
            setup(s,p,mesh)
            return apply(s,cam,phase,t,p,weight)
        end)
        if ok then
            if A.wielding(p) then
                local fine,why=pcall(hold,s,p,mesh)
                if not fine then
                    print("[OD] blade error ",why,"\n")
                    A.drop(p)
                    WIELD[p]={broken=true}
                end
            end
            s.hand=result return result
        end
        print("[OD] arm error ",result,"\n")
        s.broken=true
        restoreBase(s)
    end
    s.hand=handWorld(s,p,mesh,cam)
    return s.hand
end
-- Last palm position the arm reported this pose cycle (nil if none).
function A.hand(p)
    local s = p and S[p]
    return s and s.hand
end
-- Current phase name, or nil when the arm is idle.
function A.phase(p)
    local s = p and S[p]
    return s and s.phase
end
function A.reset(p)
    local s = p and S[p]
    if s then
        restoreBase(s)
        S[p] = nil
    end
    showBlade(p and WIELD[p], false)     -- no hand, no blade
end

-- Test hook: run the spring and weight model with no engine objects.
function A._simulate(phase, t, dt, s, info, aiming)
    s = s or newState()
    animate(s,phase,t,dt,info,nil,aiming)
    return s
end
A._POSE = POSE

return A
