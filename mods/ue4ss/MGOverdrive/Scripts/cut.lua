-- The Cut: a melee pass through an open heart. Owner: Flier.
-- press on the melee key, tick every frame while the player is alive.
--   A press counts a little early (EARLY) and a little late (LATE). In between, the whole
--   stretch flown this frame is tested, so no speed or frame rate can step over a heart.
--   One pass, one cut: you have to leave a heart's reach before it can be cut again.
--   Nothing here writes the player's velocity. The heart stops colliding with you instead.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Hunt=require("colossus_hunt")
local B=require("feedback")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Cut={}
Cut.cfg={
    EARLY=0.15,LATE=0.10,     -- s a press may come before or after the heart
    BEST=0.10,                -- s of speed remembered, so grazing it on the way in costs nothing
    AWAY=150,                 -- cm past reach that ends a pass
    GHOST=1200,               -- cm/s from which a flier goes through the heart, not into it
    WAKE=2500,                -- cm from its skin at which the blade answers a heart
    CLEAR=220,                -- cm from its skin before it is solid again
    -- Hit stop. Only the player's own clock slows, and with it the camera, the knife and the
    -- ship, which all run on it. Real seconds. SLOW=1 turns it off.
    SLOW=0.12,STOP=0.075,STOP_KILL=0.11,
}
local C=Cut.cfg

local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end

-- 0.12 for a slow cut, 1 for a perfect one. Speed is damage, and this is how you feel it.
function Cut.power(speed) return 0.12+0.88*math.max(0,math.min(1,(Hunt.cutDamage(speed)-15)/35)) end

-- Hit stop ---------------------------------------------------------------
local function unfreeze(s)
    local h=s.hitch
    s.hitch=nil
    if h and W.valid(h.p) then h.p.CustomTimeDilation=h.rate end
end
local function freeze(p,s,seconds)
    local rate=p.CustomTimeDilation
    if s.hitch or C.SLOW>=1 or seconds<=0 or type(rate)~="number" or rate<=0 then return end
    s.hitch={p=p,rate=rate,left=seconds}
    p.CustomTimeDilation=rate*C.SLOW
end
-- dt is the slowed time by the time this is called again. Count real seconds.
local function thaw(s,dt)
    local h=s.hitch
    if not h then return end
    h.left=h.left-dt/C.SLOW
    if h.left<=1e-4 then unfreeze(s) end
end

-- Passing through the heart ----------------------------------------------
local function solid(s)
    local g=s.ghost
    s.ghost=nil
    if g and W.valid(g.actor) and W.valid(g.p) then g.p.CapsuleComponent:IgnoreActorWhenMoving(g.actor,false) end
end
local function ghost(p,s,heart,gap,speed)
    local g=s.ghost
    if g then
        -- Solid again only once you are out, or the engine would shove you.
        local out=len(add(g.heart.at or g.at,s.cut.pos,-1))-(g.heart.radius or 0)
        g.at=g.heart.at or g.at
        if out>C.CLEAR and not (heart==g.heart and gap<=Hunt.REACH and speed>=C.GHOST) then solid(s) end
        return
    end
    if heart and gap<=Hunt.REACH and speed>=C.GHOST and s.airborne and W.valid(heart.actor)
            and p.CapsuleComponent and p.CapsuleComponent.IgnoreActorWhenMoving then
        s.ghost={p=p,heart=heart,actor=heart.actor,at=heart.at}
        p.CapsuleComponent:IgnoreActorWhenMoving(heart.actor,true)
    end
end

-- What a cut looks and sounds like ---------------------------------------
-- Gold flies the way you flew. One swarm, thrown again for every cut.
local function gold(m)
    if m.cutGold==nil then
        m.cutGold=Fx.make(m,"Ember",{parent=false,hidden=true,wide=2,
            set={Rise=700,Spread=260,Size=15,Swirl=110,Density=.6,Heat={20,36,12}}}) or false
    end
    return m.cutGold or nil
end
local function show(p,s,m,heart,point,dir,k,died)
    local g=gold(m)
    if g then
        g:set("Density",0.2+0.8*k)
        g:set("Size",9+9*k)
        g:set("Spread",120+260*k)
        g:set("Rise",300+900*k)
        g:vec("Wind",dir.X*(400+1800*k),dir.Y*(400+1800*k),dir.Z*(400+1800*k))
        g:burst(point,0.5+0.5*k)
    end
    -- Sparks along the line of the blade: one for a scratch, five for a clean pass.
    local n=k<0.4 and 0 or k<0.8 and 1 or 2
    for i=-n,n do W.vfx(p,"sparks",add(point,dir,i*190),0.6+1.5*k-0.25*math.abs(i)) end
    if k>0.5 then W.vfx(p,"mechDmg",point,0.7+0.8*k) end
    -- Blade, then metal, then weight. A slow cut only gets a scrape.
    W.fxAt(p,"ring",point,0.7+0.85*k,0.25+0.5*k,"cut_blade",0.1)
    W.fx(p,"skim",0.9+0.75*k,0.18+0.4*k,"cut_swish",0.1)
    if k>=0.4 then W.fxAt(p,"impactLarge",point,1.55-0.5*k,0.3+0.6*k,"cut_bite",0.1) end
    if k>=0.8 then
        W.fx(p,"air",1.7,0.5,"cut_rush",0.1)
        W.fxAt(p,"mechDamage",point,0.8,0.8,"cut_hurt",0.1)
    end
    if died then W.fxAt(p,"blast",point,0.72,0.9,"cut_kill",0.1) end
    -- Which way the heart went past, seen from the eye.
    local cam=p.Controller and p.Controller.PlayerCameraManager
    local yaw=math.rad(cam and cam:GetCameraRotation().Yaw or 0)
    local to=add(heart.at,s.cut.pos,-1)
    B.cut(p,s,k,to.Y*math.cos(yaw)-to.X*math.sin(yaw),to.Z,died)
end

local function strike(p,s,m,seen,speed)
    local c,heart=s.cut,seen.heart
    s.cutUntil=nil
    local dealt,died=Hunt.cut(p,m,heart,speed,seen.point)
    if not dealt or dealt<=0 then return end
    c.done[heart]=true
    -- It has done its work, or there is nothing left to cut: down at once.
    s.blade=nil
    B.sheathe(s)
    s.spent=false
    s.dashAt,s.kickAt=0,0
    s.cutHold=s.time+0.3          -- slide and melee held together must not turn this into a slam
    s.cutHit={at=s.time,speed=speed,damage=dealt,died=died or false,heart=heart.id}
    local k=Cut.power(speed)
    show(p,s,m,heart,seen.point,seen.dir,k,died)
    if died then freeze(p,s,C.STOP_KILL) elseif k>=0.4 then freeze(p,s,C.STOP*k) end
end

function Cut.press(p,s)
    s.cutUntil=s.time+C.EARLY
    B.swing(p,s)
end

-- What the blade knows: how near the heart is, and whether a press now would land. It looks
-- as far ahead as a press is kept, one frame short, so it never promises a cut it cannot give.
local function wake(p,s,m,c,heart,gap,pos,rel,dt)
    local b
    if heart and gap<=C.WAKE and not c.done[heart] then
        b=c.blade or {}
        c.blade=b
        b.near=math.max(0,math.min(1,1-math.max(0,gap-Hunt.REACH)/(C.WAKE-Hunt.REACH)))
        -- Speed against the heart itself: it swings on its chain.
        local to=add(heart.at,pos,-1)
        if b.heart==heart and b.to then rel=add(b.to,to,-1) rel=v(rel.X/dt,rel.Y/dt,rel.Z/dt) end
        b.heart,b.to=heart,to
        local seen=c.seen
        local land=gap<=Hunt.REACH or seen~=nil and seen.heart==heart and s.time-seen.at<=C.LATE+1e-6
        if not land then
            local d=v(rel.X*(C.EARLY-dt),rel.Y*(C.EARLY-dt),rel.Z*(C.EARLY-dt))
            local n=dot(d,d)
            local k=n>1 and math.max(0,math.min(1,dot(to,d)/n)) or 0
            land=len(add(to,d,-k))-(heart.radius or 0)<=Hunt.REACH
        end
        if land and not b.land then b.pulse=s.time end
        b.land=land
    elseif c.blade then c.blade.land,c.blade.pulse,c.blade.to=false,nil,nil end
    s.blade=b
    B.blade(p,s,m,dt)
end

function Cut.tick(p,s,pos,vel,dt)
    thaw(s,dt)
    local m=s.course and s.course.machine
    if not m or not m.hunt or m.impervious then
        if s.cut then Cut.reset(s) end
        s.cutUntil=nil
        return
    end
    local c=s.cut
    if not c or c.machine~=m then c={machine=m,done={},fast={}} s.cut=c end
    if m.cutGold and m.cutGold.age then m.cutGold:age(dt) end
    -- Work in the ship's frame: where the last position would be now, had it stood on the hull.
    local hp,hr=m:getHullFrame()
    local from,rel=pos,vel
    if c.q then
        local carried=L.localToWorld(c.q,hp,hr)
        if len(add(pos,carried,-1))<=math.max(400,9000*dt) then      -- further is a respawn
            from=carried
            rel=add(vel,add(carried,c.pos,-1),-1/dt)
        else c.fast,c.seen={},nil end
    end
    c.q,c.pos=L.worldToLocal(pos,hp,hr),W.copy(pos)
    -- The best of the last tenth: touching the heart on the way in must not cost the cut.
    local list,speed=c.fast,0
    list[#list+1]={t=s.time,n=len(rel)}
    while s.time-list[1].t>C.BEST+1e-6 do table.remove(list,1) end
    for _,x in ipairs(list) do speed=math.max(speed,x.n) end

    local heart,gap=Hunt.near(m,from,pos)
    for h in pairs(c.done) do
        if not h.open or h.dead or len(add(h.at,pos,-1))-(h.radius or 0)>Hunt.REACH+C.AWAY then c.done[h]=nil end
    end
    ghost(p,s,heart,gap,speed)
    if heart then
        gold(m)          -- made while the heart is coming at you, not on the frame of the cut
        if gap<=Hunt.REACH then
            local d=add(pos,from,-1)
            local n=dot(d,d)
            local near=add(from,d,n>1 and math.max(0,math.min(1,dot(add(heart.at,from,-1),d)/n)) or 0)
            local out=add(near,heart.at,-1)
            c.seen={heart=heart,at=s.time,dir=unit(len(rel)>1 and rel or out),
                point=add(heart.at,unit(out),math.min(len(out),heart.radius or 0))}
        end
    end
    wake(p,s,m,c,heart,gap,pos,rel,dt)
    if not s.cutUntil then return end
    if s.time>s.cutUntil+1e-6 then s.cutUntil=nil return end
    local seen=c.seen
    if not seen or s.time-seen.at>C.LATE+1e-6 or not seen.heart.open or seen.heart.dead then return end
    if c.done[seen.heart] then
        -- Still on the same pass. Say no, quietly.
        s.cutUntil=nil
        W.fxAt(p,"ring",seen.point,0.55,0.18,"cut_again",0.3)
        return
    end
    strike(p,s,m,seen,speed)
end

function Cut.reset(s)
    unfreeze(s)
    solid(s)
    local g=s.cut and s.cut.machine and s.cut.machine.cutGold
    if g and g.show then g.left=nil g:show(false) end
    s.blade=nil
    B.sheathe(s)
    s.cutUntil,s.cut,s.cutHold,s.cutHit=nil,nil,nil,nil
end
return Cut
