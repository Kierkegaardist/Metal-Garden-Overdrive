-- MGOverdrive motion math. Pure Lua, no UE calls.
-- All vectors are plain {X=,Y=,Z=} tables in cm (velocities cm/s), Z up.
-- Every function returns a NEW velocity table and never mutates inputs.
-- The caller owns UE integration, cooldowns, input and termination.

local M = {}

-- Tuning ---------------------------------------------------------------
M.cfg = {
    -- grapple
    PULL_RANGE        = 4800,  -- beyond this pull() is a no-op (caller detaches)
    PULL_REEL_SPEED   = 2200,  -- target closing speed toward the anchor
    PULL_REEL_ACCEL   = 9000,  -- how fast closing speed approaches the target
    PULL_ARRIVE_GAIN  = 5.0,   -- closing speed limit near anchor = dist * gain
    PULL_STEER_ACCEL  = 3550,  -- wish steering, applied perpendicular to the rope
    PULL_MAX_SPEED    = 2700,  -- total speed cap while reeling (swing + reel)
    PULL_SWING_DAMP   = 0.28,   -- tangential decay per second far from the anchor (keeps swing)
    PULL_ARRIVE_DAMP  = 2.8,   -- extra tangential decay per second at the anchor (no orbiting)
    PULL_ARRIVE_DIST  = 900,   -- the extra decay ramps in inside this distance
    -- dash
    DASH_SPEED        = 1660,  -- minimum speed after a dash
    DASH_MAX_SPEED    = 3200,  -- carried speed is kept, up to this
    -- wall kick
    KICK_OUT          = 1180,   -- push away from the wall
    KICK_UP           = 900,   -- minimum upward speed after a kick
    KICK_WISH         = 350,   -- extra push along the wish direction
    KICK_MAX_HSPEED   = 2600,  -- horizontal cap after a kick
    -- slide
    SLIDE_BOOST       = 450,   -- added to horizontal speed
    SLIDE_MIN_SPEED   = 1320,  -- floor on horizontal speed after the boost
    SLIDE_MAX_SPEED   = 2400,  -- boost never pushes past this (faster input is kept)
}

local EPS = 1e-4

-- Vector helpers (exported for the caller and tests) ---------------------
local function vec(x, y, z) return { X = x or 0, Y = y or 0, Z = z or 0 } end
local function num(n) if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then return 0 end return n end
local function clean(v) if type(v) ~= "table" then return vec() end return vec(num(v.X), num(v.Y), num(v.Z)) end
local function add(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
local function sub(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
local function scale(a, s) return vec(a.X * s, a.Y * s, a.Z * s) end
local function dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
local function len(a) return math.sqrt(dot(a, a)) end
local function hlen(a) return math.sqrt(a.X * a.X + a.Y * a.Y) end
local function norm(a)
    local l = len(a)
    if l < EPS then return vec(), 0 end
    return scale(a, 1 / l), l
end
local function clampLen(a, maxLen)
    local l = len(a)
    if l > maxLen and l > EPS then return scale(a, maxLen / l) end
    return a
end
local function approach(cur, target, step)
    if cur < target then return math.min(cur + step, target) end
    return math.max(cur - step, target)
end

M.vec, M.add, M.sub, M.scale, M.dot, M.len, M.hlen, M.norm = vec, add, sub, scale, dot, len, hlen, norm

-- Grapple ----------------------------------------------------------------
-- velocity:       current velocity
-- offsetToAnchor: anchor position minus player position
-- wish:           normalized horizontal input, or zero
-- dt:             seconds this tick
-- Reels toward the anchor while keeping the tangential (swing) part.
-- Closing speed only ever rises toward the reel target (never braked below what
-- the player already has), except near the anchor where it is limited so the
-- player arrives instead of overshooting. Releasing is the caller just
-- stopping calls: whatever this last returned is the carried velocity.
function M.pull(velocity, offsetToAnchor, wish, dt, reel)
    local c = M.cfg
    local v = clean(velocity)
    local dir, dist = norm(clean(offsetToAnchor))
    dt = num(dt)
    if dt <= 0 or dist < EPS or dist > c.PULL_RANGE then return v end
    dt = math.min(dt, 0.1) -- hitch guard

    local radial = dot(v, dir)                 -- + = moving toward anchor
    local tangential = sub(v, scale(dir, radial))

    local target = math.min(c.PULL_REEL_SPEED, dist * c.PULL_ARRIVE_GAIN)
    if reel then target=math.min(2600,dist*6) end
    local newRadial
    if radial < target then
        newRadial = approach(radial, target, c.PULL_REEL_ACCEL * dt)
    elseif radial > target and target < c.PULL_REEL_SPEED then
        -- arriving: bleed closing speed so we do not slam through the anchor
        newRadial = approach(radial, target, c.PULL_REEL_ACCEL * 1.5 * dt)
    else
        newRadial = radial -- faster than reel speed from a dive: keep it
    end

    -- light swing decay, much stronger close in so the player lands instead of orbiting
    local closeness = math.max(0, 1 - dist / c.PULL_ARRIVE_DIST)
    local damp = c.PULL_SWING_DAMP + c.PULL_ARRIVE_DAMP * closeness * closeness
    tangential = scale(tangential, math.exp(-damp * dt))

    -- steering: wish projected onto the plane perpendicular to the rope
    local w = clean(wish)
    w.Z = 0
    local wn = norm(w)
    local steer = sub(wn, scale(dir, dot(wn, dir)))
    tangential = add(tangential, scale(steer, c.PULL_STEER_ACCEL * dt))

    local out = add(tangential, scale(dir, newRadial))
    -- cap total speed, but never below the reel target and never cut the reel itself
    local cap = math.max(c.PULL_MAX_SPEED, newRadial)
    if len(out) > cap then
        local tCap = math.sqrt(math.max(cap * cap - newRadial * newRadial, 0))
        out = add(clampLen(tangential, tCap), scale(dir, newRadial))
    end
    return out
end

-- At the bottom of an overhead swing, turn line tension into horizontal speed.
function M.sling(vel,delta,load)
    local dir=norm(delta)
    local speed=hlen(vel)
    if speed<650 or dir.Z<0.7 then return vel end
    local tangent=math.max(0,1-math.abs(dot(dir,vel))/speed)
    local gain=math.max(1,math.min(3000/speed,1+0.21*(load or 1)*tangent*(dir.Z-0.7)/0.3))
    return vec(vel.X*gain,vel.Y*gain,vel.Z)
end

-- Dash -------------------------------------------------------------------
-- Redirects current speed into `direction`, with at least DASH_SPEED.
-- Cancels falling when dashing horizontally (Z follows the dash direction).
function M.dash(velocity, direction)
    local c = M.cfg
    local v = clean(velocity)
    local dir = norm(clean(direction))
    if len(dir) < EPS then return v end
    local speed = math.min(math.max(len(v), c.DASH_SPEED), math.max(c.DASH_MAX_SPEED, c.DASH_SPEED))
    return scale(dir, speed)
end

-- Wall kick --------------------------------------------------------------
-- Removes velocity going into the wall, pushes out and up, plus wish nudge.
function M.kick(velocity, wallNormal, wish)
    local c = M.cfg
    local v = clean(velocity)
    local n = clean(wallNormal)
    n.Z = 0
    n = norm(n)
    if len(n) < EPS then return v end

    local into = dot(v, n)
    local h = vec(v.X, v.Y, 0)
    if into < 0 then h = sub(h, scale(n, into)) end
    h = add(h, scale(n, c.KICK_OUT))

    local w = clean(wish)
    w.Z = 0
    local wn = norm(w)
    local wd = dot(wn, n)
    if wd < 0 then wn = sub(wn, scale(n, wd)) end -- never push back into the wall
    h = add(h, scale(wn, c.KICK_WISH))

    -- cap horizontal, but never below the outward push
    local cap = math.max(c.KICK_MAX_HSPEED, c.KICK_OUT)
    h = clampLen(h, cap)
    if dot(h, n) < c.KICK_OUT * 0.5 then h = add(h, scale(n, c.KICK_OUT * 0.5 - dot(h, n))) end

    return vec(h.X, h.Y, math.max(v.Z, c.KICK_UP))
end

-- Slide ------------------------------------------------------------------
-- Carry the entry impulse through compression, then progressively scrub speed.
function M.coast(speed,age)
    return speed*math.exp(-0.32*age-0.56*age*age)
end
-- Boosts horizontal speed along `direction` (falls back to current heading).
-- Keeps downward Z (slopes), drops upward Z.
function M.slide(velocity, direction)
    local c = M.cfg
    local v = clean(velocity)
    local d = clean(direction)
    d.Z = 0
    d = norm(d)
    if len(d) < EPS then d = norm(vec(v.X, v.Y, 0)) end
    if len(d) < EPS then return v end

    local hs = hlen(v)
    local boosted = math.max(hs + c.SLIDE_BOOST, c.SLIDE_MIN_SPEED)
    if hs < c.SLIDE_MAX_SPEED then boosted = math.min(boosted, c.SLIDE_MAX_SPEED) else boosted = hs end
    local h = scale(d, boosted)
    return vec(h.X, h.Y, math.min(v.Z, 0))
end

-- Integrated reel strength. Ease into the load, then bite and settle.
function M.tension(t)
    local ramp=math.min(t,0.075)
    return 0.25*ramp+0.75*ramp*ramp/0.075
        +1.75*math.max(0,math.min(t,0.13)-0.075)+math.max(0,t-0.13)
end

function M.recoil(vel,aim,ground)
    local kick=ground and 670 or 880
    local out=sub(vel,scale(aim,kick))
    -- A steep downward blast can arrest a fall and launch from a platform.
    if aim.Z < -0.5 then out.Z=math.max(out.Z,-aim.Z*620) end
    if ground then out.Z=math.max(115,out.Z) end
    return clampLen(out,math.max(3200,len(vel)))
end

-- A line can pull but cannot push. Predict extension at the end of the
-- step so the catch works even when a fast swing crosses the slack boundary.
function M.pendulum(vel,delta,wish,dt,rope,reel)
    local axis,dist=norm(delta)
    dt=math.min(dt,0.05)
    if dist<EPS or dt<=0 then return vel,0 end
    local along=dot(vel,axis)
    local tangent=sub(vel,scale(axis,along))
    local steer=sub(wish,scale(axis,dot(wish,axis)))
    local speed=len(tangent)
    local bend=speed*speed/math.max(200,dist)
    local gap=dist-rope
    local strain=gap+dt*(0.5*bend*dt-along)
    local taut=math.max(0,math.min(1,1+strain/65))
    -- Pump at the bottom of the arc. Lateral input still banks higher up.
    local pump=math.max(0,dot(steer,tangent)/math.max(1,speed))*math.max(0,axis.Z)
    local drive=1800+taut*(1050+980*pump)
    tangent=add(tangent,scale(steer,drive*dt))
    local correction=0
    if strain>0 then
        local wanted=math.min(1900,0.5*bend*dt+math.min(gap/dt,math.max(0,gap)*14+(reel or 0)))
        correction=math.max(0,wanted-along)
        -- Round the corner on a fast catch. Only recover part of the outward
        -- speed, and only along an existing swing or a deliberate steer.
        if along<0 and correction>0 then
            local direction,n=norm(tangent)
            if n>100 then
                local lost=along*along-math.min(0,along+correction)^2
                tangent=scale(direction,math.sqrt(n*n+0.48*lost))
            end
        end
        along=along+correction
    end
    local load=math.min(1,taut*(0.20+0.31*math.max(0,axis.Z)+bend/6500)
        +correction/math.max(1,dt*12000))
    return clampLen(add(tangent,scale(axis,along)),3100),load
end

return M
