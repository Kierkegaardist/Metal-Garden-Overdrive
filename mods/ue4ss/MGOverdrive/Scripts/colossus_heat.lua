-- The Scrape: hot skin. Hang still on a line and the plate you hang from burns you off. Owner: Heat (hq/plans/act2.md).
-- The heat belongs to you, not to the plate: a new hook on another plate changes nothing, only speed cools it.
--
-- m.heat, for whoever draws it:
--   u        0..1. 0 is cold
--   at       world point of the hot spot, nil when cold. Follows the ship, and stays there while it cools
--   n        world normal of the plate there, towards you, nil when cold
--   part     the tracked part it is on
--   burning  true while it climbs: you are slow, and on it
--   left     seconds until it burns you if you stop dead, nil unless burning
--   feet     true when it is under your boots or at your hands, not on the line
--   wide     true once the ship is angry: standing on the hull burns too
--   burnAt   m.time of the last burn, nil before the first
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Heat={}
Heat.SLOW=1200        -- cm/s against the hull. Under this the plate heats
Heat.FULL=900         -- it climbs at its full rate under this, and eases off up to SLOW: the top of
                      -- an honest swing is slow for two seconds and must not burn
Heat.CLIMB=3.0        -- seconds from cold to a burn
Heat.ANGRY=2.2        -- the same once the other heart is dead
Heat.COOL=1.2         -- seconds from hot to cold
Heat.DAMAGE=14
Heat.SHOVE=1000       -- cm/s off the plate
Heat.WARN=1.2         -- seconds before a burn that it is called
Heat.LEAST=0.9        -- seconds you always have, however hot it was when you slowed down again
Heat.HOP=0.8          -- off the line but still slow: it keeps its heat this long
Heat.SHOCK=1.6        -- after another hit it does not climb this long: the lock, and a second to get going
Heat.AFTER=0.35       -- what is left right after a burn
Heat.GIVE=1.5         -- from the ship saying the deck is hot to the first of it
Heat.LOOK=0.15        -- seconds between looks at what you stand on

-- Cold for good: the quay with its gangway, and the grab.
local COLD={"^z3quay","^z3gangway","^dredge_grab","^grab_"}
function Heat.hot(part)
    if not part then return false end
    local role=part.role or ""
    for _,k in ipairs(COLD) do if role:find(k) then return false end end
    return true
end

local function hush(h)
    if h.tell then h.tell.over=true h.tell=nil end
end
local function cold(h)
    hush(h)
    h.u,h.at,h.n,h.part,h.burning,h.left,h.feet=0,nil,nil,nil,false,nil,false
    h.q,h.nq,h.off,h.flown=nil,nil,0,nil
end

function Heat.build(m,p,keep)
    local h={}
    m.heat=h
    Heat.reset(m)
    return h
end
function Heat.reset(m)
    local h=m.heat
    if not h then return end
    cold(h)
    h.wide,h.wideAt,h.burnAt,h.lookAt,h.stand=false,nil,nil,0,nil
    h.key,h.hn,h.last,h.rel=nil,nil,nil,nil      -- the line's own: which cast, how its plate faces, the pace on it
end
function Heat.clear(m) m.heat=nil end

-- The hot spot is kept in the hull's own space, so it rides along when you are gone.
local function mark(m,h,part,at,n)
    local hp,hr=m:getHullFrame()
    h.part,h.at=part,W.copy(at)
    h.q=L.worldToLocal(at,hp,hr)
    h.nq=n and L.worldToLocal(add(hp,n),hp,hr) or h.hn
    h.n=h.nq and add(L.localToWorld(h.nq,hp,hr),hp,-1) or nil
end
local function ride(m,h)
    if not h.q then return end
    local hp,hr=m:getHullFrame()
    h.at=L.localToWorld(h.q,hp,hr)
    if h.nq then h.n=add(L.localToWorld(h.nq,hp,hr),hp,-1) end
end

-- Which way the plate faces: one ray for each new hook.
local function face(p,pos,at)
    local d=add(at,pos,-1)
    local dir=unit(d)
    if len(d)<1 then return v(0,0,-1) end
    local _,n=W.hit(p,pos,add(at,dir,60))
    if n and len(n)>.5 and n.X*dir.X+n.Y*dir.Y+n.Z*dir.Z<0 then return W.copy(n) end
    return v(-dir.X,-dir.Y,-dir.Z)
end

-- What of the ship you stand on or hold on to, looked at a few times a second.
local function footing(m,p,h,pos,runState)
    local now=m.time or 0
    if now<h.lookAt then return h.stand end
    h.lookAt,h.stand=now+Heat.LOOK,nil
    local move=p and p.CharacterMovement
    local f=runState and runState.flow
    local to
    if move and move.MovementMode==1 then to=v(0,0,-190)
    elseif f and f.wall and (runState.time or 0)<(f.wallUntil or 0) then to=add(v(0,0,0),unit(f.wall),-160) end
    if not to then return nil end
    local at,n,actor=W.hit(p,pos,add(pos,to))
    local part=at and W.valid(actor) and m.tracked[actor:GetAddress()]
    if part and Heat.hot(part) then h.stand={part=part,at=at,n=n and W.copy(n) or v(0,0,1)} end
    return h.stand
end

-- Speed that counts. A leg swings under you while you hang still on it, so there it is the
-- slower of the two: against the hull and against the leg.
local function pace(m,h,pos,at,part,dt)
    local s=Threat.speed(m)
    if part.isHullChild or part.role=="hull" then h.last=nil return s end
    local d=add(pos,at,-1)
    if h.last then
        local r=len(add(d,h.last,-1))/dt
        h.rel=(h.rel or r)+(r-(h.rel or r))*(1-math.exp(-dt*14))
        s=math.min(s,h.rel)
    end
    h.last=d
    return s
end

local function burn(m,p,h,pos)
    local n,at=h.n or v(0,0,1),h.at
    if not Threat.hit(p,m,pos,{kind="heat",damage=Heat.DAMAGE,source=at,
        impulse=v(n.X*Heat.SHOVE,n.Y*Heat.SHOVE,n.Z*Heat.SHOVE+250)}) then return false end
    if h.tell then Threat.land(h.tell,true) h.tell=nil end
    h.u,h.burnAt,h.burning,h.left=Heat.AFTER,m.time or 0,false,nil
    W.vfx(p,"sparks",at,2.6)
    W.vfx(p,"steam",add(at,n,60),1.6)
    W.fxAt(p,"hiss",at,.72,1,"heat_burn",.1)
    W.fxAt(p,"metalScreech",at,1.5,.55,"heat_snap",.1)
    return true
end

function Heat.tick(m,p,pos,dt,runState)
    local h,hunt=m.heat,m.hunt
    if not h or dt<=0 then return end
    local tools=p and p.BP_PlayerTools
    if not pos or not hunt or m.stage~="hunt" or not Hunt.has(m,"heat")
        or not (hunt.all or hunt.phase=="hunt2")
        or tools and (tools["Current Player Health"] or 0)<=0 then
        if h.u>0 or h.at or h.tell then cold(h) end
        h.wide=false
        return
    end
    local now=m.time or 0
    -- It says so before the deck starts to burn.
    if hunt.angry and not h.wide then
        h.wide,h.wideAt=true,now+Heat.GIVE
        W.fxAt(p,"steamValve",pos,.5,1,"heat_wide",0,"tell")
        W.vfx(p,"steam",m:getDeckPoint(v(0,0,60)),3)
        if m.announce then m:announce("THE HULL IS RED HOT. STAY OFF IT",3) end
    elseif not hunt.angry then h.wide=false end

    -- What you are on.
    local part,at,n,feet=m.hookedPart,m.hookedAt,nil,false
    if part and at and Heat.hot(part) then
        local key=runState and runState.grip or part
        if key~=h.key then 
            h.key,h.last,h.rel=key,nil,nil
            local hp,hr=m:getHullFrame()
            h.hn=L.worldToLocal(add(hp,face(p,pos,at)),hp,hr)
        end
    else
        part,h.key,h.last=nil,nil,nil
        if not m.hooked and h.wide and now>=h.wideAt and Threat.speed(m)<Heat.SLOW then
            local s=footing(m,p,h,pos,runState)
            if s then part,at,n,feet=s.part,s.at,s.n,true end
        end
    end

    -- Somebody else's blow has just thrown you about: let you get going first.
    local hitAt=(m.graceUntil or 0)-Threat.GRACE
    local shocked=hitAt>0 and now-hitAt<Heat.SHOCK and math.abs(hitAt-(h.burnAt or -9))>.02
    if shocked then h.u=math.min(h.u,.5) end

    local s=part and pace(m,h,pos,at,part,dt) or Threat.speed(m)
    local slow=s<Heat.SLOW
    h.burning,h.left=false,nil
    if part and slow then
        h.off,h.feet=0,feet
        mark(m,h,part,at,n)
        if shocked then hush(h) return end
        local span=h.wide and Heat.ANGRY or Heat.CLIMB
        if h.flown then h.flown=nil h.u=math.min(h.u,1-Heat.LEAST/span) end
        h.burning=true
        h.u=math.min(1,h.u+dt/span*math.min(1,(Heat.SLOW-s)/(Heat.SLOW-Heat.FULL)))
        h.left=(1-h.u)*span
        if not h.tell and h.left<=Heat.WARN then
            h.tell=Threat.warn(m,{kind="heat",answer="move",lands=h.left,radius=300,power=.4,at=function() return h.at or pos end})
        end
        if h.tell then h.tell.lands=h.tell.age+h.left end
        -- Not on top of a bigger blow, nor inside the grace of the last one. It waits, hot.
        if h.u>=1-1e-6 and not Threat.clash(m,0) then burn(m,p,h,pos) end
        return
    end
    -- Off the line and slow: a hop to the next plate is no way out.
    if not part and slow and not m.hooked and h.u>0 and h.off<Heat.HOP then
        h.off=h.off+dt
        ride(m,h)
        if h.tell then h.tell.lands=h.tell.age+(1-h.u)*(h.wide and Heat.ANGRY or Heat.CLIMB) end
        return
    end
    if h.u<=0 then
        if h.at then cold(h) end
        return
    end
    hush(h)
    h.flown=true
    h.u=math.max(0,h.u-dt/Heat.COOL)
    if part then h.feet=feet mark(m,h,part,at,n) else ride(m,h) end
    if h.u<=0 then cold(h) end
end

return Heat
