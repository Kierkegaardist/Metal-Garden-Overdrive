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

-- Letting go of a taut swing keeps all of its speed and adds a little of its own,
-- most under the anchor and nothing on a line that runs level.
function M.sling(vel,delta,load)
    local dir=norm(delta)
    local speed=len(vel)
    if speed<650 or dir.Z<=0.3 then return vel end
    local tangent=math.max(0,1-math.abs(dot(dir,vel))/speed)
    local gain=math.max(1,math.min(3000/speed,1+0.17*(load or 1)*tangent*math.min(1,(dir.Z-0.3)/0.4)))
    return vec(vel.X*gain,vel.Y*gain,vel.Z>0 and vel.Z*gain or vel.Z)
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

-- The grapple line. One solver for both halves of the move, blended by c.reel:
--   reel 1  the winch hauls you down the line. Speed comes on hard, then builds.
--           You drift toward whatever you look at, so the view steers the flight.
--   reel 0  the line is a rope of fixed length. Speed you had becomes swing.
-- vel, delta (anchor minus player) and c are never changed.
-- c: reel 0..1, pay 0..1 (let line out), rope, rest (where the haul stops),
--    aim, wish, toward 0..1, gravity (the engine's, per s), hoist (cm/s of line to
--    take in to clear the floor), exit (speed to carry through the end, default 0).
-- Returns velocity, rope length, load 0..1, taut.
M.LINE = {
    SPEED=2450, BITE=14000, HAUL=4300,  -- top speed, pull at the start and at speed
    BRAKE=6800,                         -- deceleration into the anchor
    LOOK=2300, WISH=950, SETTLE=1.7,    -- sideways flight while hauling
    CARRY=0.95,                         -- gravity taken up by the winch
    TAKE=2400, PAY=1050,                -- slack taken up, line let out (cm/s)
    CATCH=26, KEEP=0.82,                -- how fast a fall is caught, energy kept
    PUMP=1900, PUMP_SPEED=2300,         -- steering in a swing
    MAX=2900,
    SLIP=9000,    -- the most the line can wrench you, cm/s^2; past that the drum slips
}
local function smooth(x) x=math.max(0,math.min(1,x)) return x*x*(3-2*x) end
M.smooth=smooth
function M.line(vel,delta,c,dt)
    local L=M.LINE
    local v,d=clean(vel),clean(delta)
    local rope=c.rope
    local rest=c.rest or 190
    dt=math.min(num(dt),0.1)
    if dt<=0 or len(d)<EPS then return v,rope,0,false end
    local cap=math.max(L.MAX,len(v))
    local reel,pay,exit=c.reel or 0,c.pay or 0,c.exit or 0
    local aim,wish=c.aim or vec(),c.wish or vec()
    local n=math.max(1,math.ceil(dt*120-1e-6))
    local h=dt/n
    local peak,taut=0,false
    for _=1,n do
        local axis,dist=norm(d)
        if dist<EPS then break end
        local along=dot(v,axis)
        local before=along
        local side=sub(v,scale(axis,along))
        local wishSide=sub(wish,scale(axis,dot(wish,axis)))
        if reel>0 then
            local room=math.max(0,dist-rest)
            local up=(c.gravity or 0)*L.CARRY*reel*math.min(1,room/350)*h
            along=along+up*axis.Z
            side=add(side,scale(sub(vec(0,0,1),scale(axis,axis.Z)),up))
            local top=math.min(L.SPEED,math.sqrt(exit*exit+2*L.BRAKE*room))
            if exit==0 then top=math.min(top,room*10) end
            if along<top then
                local bite=1-smooth(along/1500)
                along=math.min(top,along+(L.HAUL+(L.BITE-L.HAUL)*bite)*reel*h)
            elseif top<L.SPEED then
                along=math.max(top,along-L.BRAKE*2.5*reel*h)
            end
            local look=sub(aim,scale(axis,dot(aim,axis)))
            -- Strafe bends the flight. Forward does not: the line already goes there.
            local ahead=norm(vec(axis.X,axis.Y,0))
            local strafe=sub(wish,scale(ahead,dot(wish,ahead)))
            strafe=sub(strafe,scale(axis,dot(strafe,axis)))
            local want=add(scale(look,L.LOOK),scale(strafe,L.WISH))
            local settle=(L.SETTLE+2.6*(c.toward or 0)+(exit==0 and 7*(1-math.min(1,room/500)) or 0))*reel
            side=add(side,scale(sub(want,side),1-math.exp(-settle*h)))
        end
        -- Line length. The haul follows you in; slack is wound up, never yanked.
        if reel>0.5 then rope=math.min(rope,math.max(rest,dist)) end
        rope=rope+L.PAY*pay*h
        if dist<rope then rope=math.max(dist,rest,rope-L.TAKE*(1-pay)*h) end
        if c.hoist then rope=math.max(rest,rope-c.hoist*h) end
        local gap=dist-rope
        taut=gap>-8
        if gap>-1 then
            -- Catch over a few frames, and turn the fall into swing.
            local need=math.max(0,math.min(1200,gap*12))
            if along<need then
                local was=along
                along=along+math.min(L.SLIP*h,(need-along)*(1-math.exp(-L.CATCH*h)))
                if gap>45 then rope=dist-45 end
                if was<0 then
                    local dir,speed=norm(side)
                    if speed<80 then dir=norm(wishSide) end
                    local lost=was*was-math.min(0,along)^2
                    if len(dir)>0.5 then side=scale(dir,math.sqrt(speed*speed+L.KEEP*lost)) end
                end
            end
        end
        if reel<1 then
            local going=dot(side,wishSide)/math.max(0.2,len(wishSide))
            local room=1-smooth((going-L.PUMP_SPEED+900)/900)
            side=add(side,scale(wishSide,(1-reel)*(taut and L.PUMP or 1100)*room*h))
        end
        peak=math.max(peak,math.abs(along-before)/h)
        v=clampLen(add(side,scale(axis,along)),cap)
        d=sub(d,scale(v,h))
    end
    local spin=len(sub(v,scale(norm(d),dot(v,norm(d)))))
    local load=0
    if taut or reel>0 then
        load=math.min(1,0.18+peak/16000+(taut and spin*spin/math.max(200,len(d))/5200 or 0)+reel*0.16)
    end
    return v,rope,load,taut
end

return M
