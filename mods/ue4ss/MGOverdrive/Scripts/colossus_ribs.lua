-- The Scrape: the ribs. Two doors in the hull's sides and the heart behind each. Owner: Ribs (hq/plans/act2.md).
--   shut    most of the time. Shots ring off
--   breath  it lets off steam and its latch glows orange. Shoot the latch off, or wait for the next time
--   open    the heart is out: BARE seconds if the ship's own hand tore the door off, HUNG if you shot the latch
-- The heart keeps its damage. Dead, its door stays open and dark.
-- Each hangs on the outermost face of the flank, the forward leg of the boiler gantry. From far ahead to far
-- astern a flier can hold one straight line past it with 4 m and more of clear air, and there is no floor within
-- reach (hunt/ribs.lua flies it, tools/solid was used to find it). Frame, latch and heart cannot be stood on.
-- The eight actors are the Cooling and Drive parts of colossus_dismantle.lua. Under m.hunt.all they go back there.
local W=require("world")
local L=require("colossus_loco")
local v,add,len=W.v,W.add,W.len

local Ribs={}
Ribs.BARE=14              -- seconds, door ripped off
Ribs.HUNG=8               -- seconds, latch shot off
Ribs.FIRST=9              -- seconds of Act 2 before the first door breathes
Ribs.REST=9               -- and between one and the next
Ribs.REST_ANGRY=6
Ribs.BREATH=5             -- seconds a latch glows
Ribs.GRACE=0.25           -- a shot this late still counts
Ribs.LATCH=150            -- three pistol shots
Ribs.BITE=2200            -- cm along the hull from a door that still count as the door
Ribs.STUCK=4              -- a bite that is never ripped is forgotten after this long
Ribs.SWING=0.5            -- seconds the door takes to fall open
Ribs.SHUT=0.7             -- and to close
Ribs.OUT=0.35             -- seconds the heart takes to come out, or go in
Ribs.RADIUS=240
Ribs.SCALE=0.8
-- Middle of the mouth of each frame, in hull space. The ship is itself turned round, so the forward legs of the
-- two gantries are not opposite each other. The hand comes from the bow and hits those legs first.
Ribs.AT={v(-600,6220,-1500),v(3400,-6220,-1500)}
Ribs.HEART=60             -- cm outboard of that
Ribs.DOOR=60
Ribs.LOCK=200
local SINK=260            -- how far back the heart waits
local HINGE=v(0,240,-340) -- outboard, up: the door falls outward and hangs from the sill
local ANGLE=165
local DOOR=v(1.6,780/378,680/410)
local HATCH=v(60/65,440/380,1/1.105)
-- cooling on the +Y flank, drive on the -Y flank. What each death switches off.
local LIST={{id="cooling",name="Cooling heart",side=1,ends="heat"},{id="drive",name="Drive heart",side=-1,ends="hand"}}

local function hunt() return require("colossus_hunt") end
local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function solid(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function size(a,s) if W.valid(a) and a.SetActorScale3D then a:SetActorScale3D(s) end end
local function letGo(info) if info then info.revision=(info.revision or 0)+1 end end
local function smooth(u) u=math.max(0,math.min(1,u)) return u*u*(3-2*u) end
local function pawns(a,block)
    local c=W.valid(a) and a.StaticMeshComponent
    if W.valid(c) and c.SetCollisionResponseToChannel then c:SetCollisionResponseToChannel(2,block and 2 or 0) end
end
-- x along the hull, out from it, up. Measured from the mouth of the frame.
local function spot(r,x,out,z) local a=Ribs.AT[r.index] return v(a.X+x,a.Y+r.side*out,a.Z+z) end

---------------------------------------------------------------- moving the parts
-- u: 0 shut, 1 hanging open from the sill.
local function doorPose(r,u,force)
    local a=ANGLE*u
    local c,s=math.cos(math.rad(a)),math.sin(math.rad(a))
    local y,z=Ribs.DOOR-HINGE.Y,-HINGE.Z
    W.pose(r.cover,spot(r,0,HINGE.Y+y*c+z*s,HINGE.Z-y*s+z*c),L.composeRot({Pitch=0,Yaw=0,Roll=r.side*a},{Pitch=0,Yaw=r.side*90,Roll=0}),force)
end
-- A new shutter rolling down over the hole. h: how much of it is down.
local function rollPose(r,h)
    if r.real.cover then size(r.cover,v(DOOR.X,DOOR.Y,DOOR.Z*h)) end
    W.pose(r.cover,spot(r,0,Ribs.DOOR,340*(1-h)),{Pitch=0,Yaw=r.side*90,Roll=0})
end
-- Torn off it goes with the hand: forward and out, then down into the bay.
local function flyPose(r,t)
    W.pose(r.cover,spot(r,1500*t,HINGE.Y+1100*t,650*t-490*t*t),
        L.composeRot({Pitch=-95*t,Yaw=60*t*r.side,Roll=r.side*170*t},{Pitch=0,Yaw=r.side*90,Roll=0}))
end
local function heartPose(m,r,force)
    local o=r.heart
    local u=smooth(o.out)
    local sway=o.open and 3*math.sin(2.1*o.t) or 0
    local q=spot(r,0,Ribs.HEART-SINK*(1-u),0)
    if o.open or o.sent~=u then
        o.sent=u
        W.pose(o.actor,q,{Pitch=sway,Yaw=0,Roll=180},force)
    end
    o.at=m:getDeckPoint(q)
end
local function show(m,r,shut)
    r.info.shut=shut
    if m.showLock then m:showLock(r.info) end
end

local function put(m,r)
    local o=r.heart
    local k=(m.config and m.config.hpScale) or 1
    o.max=math.floor(hunt().HP*k+0.5)
    o.hp,o.open,o.dead,o.beat,o.t,o.out,o.cutAt,o.sent=o.max,false,false,0,0,0,-1,nil
    o.info.hp,o.info.maxHp=o.hp,o.max
    r.door,r.latch,r.left,r.age,r.swing,r.how,r.done,r.bitAt,r.graceUntil,r.smokeAt="shut",0,0,0,0,nil,nil,nil,0,nil
    r.latchMax=math.floor(Ribs.LATCH*k+0.5)
    r.latchHp=r.latchMax
    r.info.hp,r.info.maxHp,r.info.pressure=r.latchHp,r.latchMax,nil
    letGo(o.info) letGo(r.info) letGo(r.coverInfo)
end

-- Into the hull sides.
local function mount(m,r)
    local o,sys=r.heart,r.sys
    put(m,r)
    o.info.kind,o.info.obj="heart",o
    r.info.kind,r.info.obj="rib_latch",r
    if r.real.core then size(o.actor,v(Ribs.SCALE,Ribs.SCALE,Ribs.SCALE)) end
    pawns(o.actor,false)
    pawns(r.lock,false)
    if r.real.cover then size(r.cover,DOOR) end
    if W.valid(sys.frame) then
        W.pose(sys.frame,spot(r,0,0,0),{Pitch=0,Yaw=r.side<0 and 180 or 0,Roll=0},true)
        solid(sys.frame,false)
        hide(sys.frame,not r.real.frame)
    end
    hide(o.actor,true) solid(o.actor,false)
    hide(r.cover,false) solid(r.cover,true)
    hide(r.lock,false) solid(r.lock,false)
    W.pose(r.lock,spot(r,0,Ribs.LOCK,0),{Pitch=0,Yaw=0,Roll=0},true)
    doorPose(r,0,true)
    heartPose(m,r,true)
    r.at=m:getDeckPoint(spot(r,0,Ribs.DOOR,0))
    show(m,r,true)
end
-- An act 3 that starts here: both hearts are out, the doors torn off and dark.
local function spent(m,r)
    local o=r.heart
    o.dead,o.hp,o.info.hp=true,0,0
    r.done,r.door,r.how,r.swing,r.latchHp,r.info.hp=true,"open","rip",2,0,0
    hide(r.cover,true) solid(r.cover,false)
    hide(r.lock,true)
end
-- Back where they stood before there was a hunt: offline checks of the old systems.
local function unmount(m,r)
    local sys,o=r.sys,r.heart
    local spec=sys.spec
    local rot={Pitch=0,Yaw=r.side*-90,Roll=0}
    put(m,r)
    o.info.kind,o.info.obj,o.info.hp,o.info.maxHp="sys_core",sys,sys.hp,sys.maxHp
    r.info.kind,r.info.obj,r.info.shut="sys_pin",sys,nil
    r.info.maxHp=math.floor(spec.pinHp*((m.config and m.config.hpScale) or 1)+0.5)
    r.info.hp=sys.pinSnapped and 0 or r.info.maxHp
    if r.real.cover then size(r.cover,HATCH) end
    if W.valid(sys.frame) then W.pose(sys.frame,sys.off,rot,true) solid(sys.frame,true) hide(sys.frame,true) end
    W.pose(o.actor,sys.off,rot,true)
    W.pose(r.cover,spec.coverOff,rot,true)
    W.pose(r.lock,spec.pinOff,{Pitch=0,Yaw=0,Roll=0},true)
    pawns(o.actor,true) pawns(r.lock,true)
    hide(o.actor,sys.destroyed) solid(o.actor,not sys.destroyed)
    hide(r.cover,false) solid(r.cover,true)
    hide(r.lock,sys.pinSnapped) solid(r.lock,not sys.pinSnapped)
end
local function settle(m)
    local list=m.ribs
    list.old=m.hunt and m.hunt.all and true or false
    for _,r in ipairs(list) do
        (list.old and unmount or mount)(m,r)
        if not list.old and m.hunt and m.hunt.act==3 then spent(m,r) end
    end
end

---------------------------------------------------------------- the calls
function Ribs.build(m,p,keep)
    local list={next=Ribs.FIRST}
    m.ribs=list
    local dm=m.dismantle
    if not dm or not m.hunt or not m.hunt.byId.bell then return list end
    for i,s in ipairs(LIST) do
        local sys=dm.byId[s.id]
        if sys and W.valid(sys.core) and W.valid(sys.cover) and W.valid(sys.pin) then
            local o={id=s.id,name=s.name,kind="rib",index=i,actor=sys.core,info=sys.coreInfo,radius=Ribs.RADIUS}
            local r={id=s.id,index=i,side=s.side,ends=s.ends,heart=o,sys=sys,cover=sys.cover,coverInfo=sys.coverInfo,
                lock=sys.pin,info=sys.pinInfo,real={core=sys.real.core,frame=sys.real.frame,cover=m.serviceKit}}
            list[#list+1]=r
            m.hunt.hearts[#m.hunt.hearts+1]=o
            m.hunt.byId[s.id]=o
        end
    end
    settle(m)
    return list
end
function Ribs.reset(m)
    local list=m.ribs
    if not list or not list.next then return end
    list.next=Ribs.FIRST
    if m.hunt then settle(m) end
end
function Ribs.clear(m) m.ribs=nil end

local function live(m)
    local h=m.hunt
    return m.ribs and h and not h.all and (h.act or 1)==2 and h.phase=="hunt2" and m.stage=="hunt" and not m.impervious
end
local function whole(r) return not r.heart.dead end

local function open(p,m,r,sec,how)
    local o=r.heart
    local was=r.door
    if was~="open" then
        r.age,r.how=0,how
        o.open,o.t=true,0
        hide(o.actor,false)
        solid(o.actor,true)
    elseif how=="rip" and r.how~="rip" then r.age,r.how=0,how end
    if how=="rip" and r.real.cover then size(r.cover,DOOR) end
    r.door,r.latch,r.latchHp,r.graceUntil="open",0,0,0
    r.left=math.max(was=="open" and r.left or 0,sec)
    r.info.hp=0
    letGo(r.info) letGo(r.coverInfo)
    hide(r.lock,true) solid(r.lock,false)
    solid(r.cover,false)
    if was~="open" or how=="rip" then
        W.vfx(p,"wallBreak",r.at,how=="rip" and 3 or 1.8)
        W.vfx(p,"steam",r.at,3)
        W.fxAt(p,"heavyDoor",r.at,how=="rip" and 0.55 or 0.8,1,"rib_open_"..r.id)
        W.fxAt(p,"bell",o.at,1.1,0.8,"rib_open_bell_"..r.id)
        if how=="rip" then W.fxAt(p,"metalScreech",r.at,0.6,1,"rib_rip_"..r.id) end
    end
end
local function close(p,m,r)
    local o=r.heart
    r.door,r.left,r.age="shut",0,0
    o.open=false
    solid(o.actor,false)
    letGo(o.info)
    r.latchHp=r.latchMax
    r.info.hp=r.latchHp
    m.ribs.next=m.hunt.angry and Ribs.REST_ANGRY or Ribs.REST
    if r.how=="rip" then hide(r.cover,false) rollPose(r,0.03) end
    W.fxAt(p,"heavyDoor",r.at,0.66,0.9,"rib_shut_"..r.id)
end

-- Where the hand hit the ship: whose door is that? Generous along the hull, never through it.
function Ribs.bite(p,m,point)
    if not live(m) or not point then return nil end
    local q=L.worldToLocal(point,m:getHullFrame())
    local best,gap
    for _,r in ipairs(m.ribs) do
        if whole(r) and r.side*q.Y>0 then
            local c=spot(r,0,0,0)
            local d=math.sqrt((q.X-c.X)^2+(q.Z-c.Z)^2)
            if d<=Ribs.BITE and (not gap or d<gap) then best,gap=r,d end
        end
    end
    if best then best.bitAt=m.time or 0 end
    return best
end
-- It tears free and takes the door with it.
function Ribs.rip(p,m,rib)
    if not rib then return false end
    rib.bitAt=nil
    if not live(m) or not whole(rib) then return false end
    open(p,m,rib,Ribs.BARE,"rip")
    if m.stats then m.stats.coversRipped=(m.stats.coversRipped or 0)+1 end
    L.stagger(m.loco,1.6,-1.2,rib.side*2.6)
    return true
end
-- The door nearest to here that still has a heart behind it.
function Ribs.aim(m,pos)
    if not m.ribs or not m.hunt or m.hunt.all then return nil end
    local best,gap
    for _,r in ipairs(m.ribs) do
        if whole(r) then
            local d=pos and r.at and len(add(r.at,pos,-1)) or 0
            if not gap or d<gap then best,gap=r,d end
        end
    end
    return best,gap
end
-- May a shot hurt this latch now?
function Ribs.lit(m,r)
    return live(m) and whole(r) and r.latchHp>0 and (r.door=="breath" or r.door=="shut" and (m.time or 0)<r.graceUntil) or false
end
-- A shot at a latch. Returns whether the shot goes on through it.
function Ribs.hit(p,m,rib,damage,weapon,point)
    if not Ribs.lit(m,rib) then return false end
    rib.latchHp=math.max(0,rib.latchHp-damage)
    rib.info.hp=rib.latchHp
    local at=point or rib.at
    W.vfx(p,"sparks",at,1.45)
    W.fxAt(p,"mechDamage",at,0.95,0.75,"latch_hit_"..rib.id)
    if m.feedbackHit then m:feedbackHit(p,at,"LATCH",rib.latchHp,rib.latchMax,rib.latchHp==0) end
    if rib.latchHp==0 then open(p,m,rib,Ribs.HUNG,"latch")
    else show(m,rib,false) end
    return false
end
-- Hunt.cut took the last of it.
function Ribs.fell(p,m,o)
    local r=m.ribs[o.index]
    r.done,r.left,r.door,r.latch=true,0,"open",0
    m.ribs.next=Ribs.REST_ANGRY
    W.vfx(p,"megaBoom",o.at,2)
    W.vfx(p,"mechBoom",o.at,2.6)
    W.vfx(p,"steam",o.at,4)
    W.fxAt(p,"explosion",o.at,0.6,1,"rib_dead_"..r.id)
    W.fxAt(p,"metalScreech",o.at,0.5,1,"rib_dead_cry_"..r.id)
    return r
end

local function breathe(p,m,r)
    r.door,r.age="breath",0
    show(m,r,false)
    solid(r.lock,true)
    W.vfx(p,"steam",r.at,2.4)
    W.fxAt(p,"steamValve",r.at,0.9,0.9,"rib_breath_"..r.id)
end
local function hold(m,r)
    r.door,r.age,r.graceUntil="shut",0,(m.time or 0)+Ribs.GRACE
    show(m,r,true)
    m.ribs.next=m.hunt.angry and Ribs.REST_ANGRY or Ribs.REST
end

-- The door itself: falling open, flying off, closing.
local function moveDoor(m,r,dt)
    if r.door=="open" then
        if r.how=="rip" then
            if r.swing~=2 then
                if r.age<4 then flyPose(r,r.age) else hide(r.cover,true) r.swing=2 end
            end
        elseif r.swing<1 then
            r.swing=math.min(1,r.swing+dt/Ribs.SWING)
            doorPose(r,r.swing*r.swing)
        end
    elseif r.swing~=0 or r.how then
        if r.how=="rip" then
            local h=math.min(1,0.03+r.age/Ribs.SHUT)
            rollPose(r,h)
            r.swing=1-h
        else
            r.swing=math.max(0,r.swing-dt/Ribs.SHUT)
            doorPose(r,smooth(r.swing))
        end
        if r.swing==0 then
            r.how=nil
            doorPose(r,0)
            solid(r.cover,true)
            hide(r.lock,false)
            show(m,r,true)
        end
    end
end

function Ribs.tick(m,p,pos,dt,runState)
    local list,h=m.ribs,m.hunt
    if not list or not list.next or not h or dt<=0 then return end
    if (h.all and true or false)~=list.old then settle(m) end
    if h.all then return end
    local on=live(m)
    local now=m.time or 0
    local busy=false
    for _,r in ipairs(list) do
        local o=r.heart
        r.age=r.age+dt
        r.at=m:getDeckPoint(spot(r,0,Ribs.DOOR,0))
        if r.bitAt and now-r.bitAt>Ribs.STUCK then r.bitAt=nil end
        if whole(r) then
            if not on then
                if r.door=="open" then close(p,m,r) elseif r.door=="breath" then hold(m,r) end
            elseif r.door=="open" then
                r.left=math.max(0,r.left-dt)
                -- The hand is in this very door: it is about to be torn off, so do not close it first.
                if r.left<=0 and not r.bitAt then close(p,m,r) end
            elseif r.door=="breath" then
                if r.age>=(r.puffAt or 0) then
                    r.puffAt=r.age+0.7
                    W.vfx(p,"vapor",r.at,2)
                end
                if r.age>=Ribs.BREATH then r.puffAt=nil hold(m,r) end
            end
        elseif now>=(r.smokeAt or 0) then
            r.smokeAt=now+1.35
            W.vfx(p,"smoke",o.at,2.2)
        end
        if r.door=="breath" then r.latch=math.min(1,r.latch+dt/0.3) else r.latch=math.max(0,r.latch-dt/0.3) end
        if whole(r) and r.door~="shut" or r.bitAt then busy=true end
        o.t=o.t+dt
        local out=o.out
        o.out=math.max(0,math.min(1,out+(o.open and dt or -dt)/Ribs.OUT))
        if not o.dead then
            heartPose(m,r)
            if out>0 and o.out==0 then hide(o.actor,true) end
        else o.at=m:getDeckPoint(spot(r,0,Ribs.HEART,0)) end
        moveDoor(m,r,dt)
    end
    if on and not busy then
        list.next=list.next-dt
        if list.next<=0 then
            local r=Ribs.aim(m,pos)
            if r and r.swing==0 and not r.how then breathe(p,m,r) end
        end
    end
end
return Ribs
