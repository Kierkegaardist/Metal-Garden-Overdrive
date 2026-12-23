-- The Scrape: the Tracking heart, the last one in its body. Owner: Sight (hq/plans/act3.md).
--   shut    a shutter over it, high on its back. Nothing you do opens it
--   open    while the ship is blind (Lantern.blind), and not a moment longer. Damage stays
-- It hangs on the aft wall of the rear tower, 45 m above the deck, between the wall and the two funnels. A flier
-- crosses the ship's back there on one straight line, 9 m from any steel. Nothing you can stand on is near enough to
-- cut from (hunt/sight.lua flies it, tools/solid was used to find it).
-- The three actors are the Tracking parts of colossus_dismantle.lua. Under m.hunt.all they go back there.
local W=require("world")
local L=require("colossus_loco")
local v=W.v

local Sight={}
Sight.HP=150              -- three passes at full speed
Sight.RADIUS=240
Sight.SCALE=0.8
Sight.AT=v(-5800,1200,4500)       -- middle of the mouth of the frame, in hull space
Sight.FACE=v(-1,0,0)      -- astern
Sight.HEART=60            -- cm out from the mouth
Sight.DOOR=60
Sight.UP=0.35             -- seconds the shutter takes to fly up
Sight.DOWN=0.7            -- and to come down
Sight.OUT=0.35            -- seconds the heart takes to come out, or go in
-- The way up, in hull space: 6 m clear of steel, straight lines between, and something to hook ahead of each point.
-- One for each flank. m.sight.path is the one on your side as the shutter opens.
Sight.WAY={[1]={v(-7000,6200,-1500),v(-6900,4500,1200),v(-6800,3300,3200),v(-6500,1800,4450)},
    [-1]={v(-7000,-6200,-1500),v(-6900,-4500,1200),v(-6800,-3300,3200),v(-6500,-1200,4450)}}
Sight.CROSS=800           -- cm past the keel line before the other flank is yours
local SINK=260            -- how far back the heart waits
local DOOR=v(1.6,780/378,680/410)
local HATCH=v(1,1,1)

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
-- y across the ship, out from the wall, up. Measured from the mouth of the frame.
local function spot(y,out,z) local a=Sight.AT return v(a.X-out,a.Y+y,a.Z+z) end

-- The shutter hangs from the top of the frame. h: how much of it is down.
local function rollPose(si,h,force)
    if si.real.cover then size(si.cover,v(DOOR.X,DOOR.Y,DOOR.Z*math.max(0.03,h))) end
    W.pose(si.cover,spot(0,Sight.DOOR,340*(1-h)),{Pitch=0,Yaw=180,Roll=0},force)
end
local function heartPose(m,si,force)
    local o=si.heart
    local u=smooth(o.out)
    local q=spot(0,Sight.HEART-SINK*(1-u),0)
    if force or o.open or o.sent~=u then
        o.sent=u
        W.pose(o.actor,q,{Pitch=o.open and 3*math.sin(2.1*o.t) or 0,Yaw=90,Roll=180},force)
    end
    o.at=m:getDeckPoint(q)
end

local function put(m,si)
    local o=si.heart
    o.max=math.floor(Sight.HP*((m.config and m.config.hpScale) or 1)+0.5)
    o.hp,o.open,o.dead,o.beat,o.t,o.out,o.cutAt,o.sent=o.max,false,false,0,0,0,-1,nil
    o.info.hp,o.info.maxHp=o.hp,o.max
    si.door,si.left,si.down,si.cut,si.smokeAt="shut",0,1,nil,nil
    si.side,si.path=1,Sight.WAY[1]
    letGo(o.info) letGo(si.coverInfo)
end
-- Onto the rear tower.
local function mount(m,si)
    local o,sys=si.heart,si.sys
    put(m,si)
    o.info.kind,o.info.obj="heart",o
    if si.real.core then size(o.actor,v(Sight.SCALE,Sight.SCALE,Sight.SCALE)) end
    pawns(o.actor,false)
    if W.valid(sys.frame) then
        W.pose(sys.frame,spot(0,0,0),{Pitch=0,Yaw=90,Roll=0},true)
        solid(sys.frame,false)
        hide(sys.frame,not si.real.frame)
    end
    hide(o.actor,true) solid(o.actor,false)
    hide(si.cover,false) solid(si.cover,true)
    rollPose(si,1,true)
    heartPose(m,si,true)
    si.at=m:getDeckPoint(spot(0,Sight.DOOR,0))
end
-- Back where it stood before there was a hunt: offline checks of the old systems.
local function unmount(m,si)
    local sys,o=si.sys,si.heart
    local spec=sys.spec
    local rot={Pitch=0,Yaw=spec.off.Y<0 and 90 or -90,Roll=0}
    put(m,si)
    o.info.kind,o.info.obj,o.info.hp,o.info.maxHp="sys_core",sys,sys.hp,sys.maxHp
    if si.real.core then size(o.actor,v(1,1,1)) end
    if si.real.cover then size(si.cover,HATCH) end
    if W.valid(sys.frame) then W.pose(sys.frame,sys.off,rot,true) solid(sys.frame,true) hide(sys.frame,true) end
    W.pose(o.actor,sys.off,rot,true)
    W.pose(si.cover,spec.coverOff,rot,true)
    pawns(o.actor,true)
    hide(o.actor,sys.destroyed) solid(o.actor,not sys.destroyed)
    hide(si.cover,false) solid(si.cover,not sys.coverOpen)
end
local function settle(m)
    local si=m.sight
    si.old=m.hunt and m.hunt.all and true or false
    local place=si.old and unmount or mount
    place(m,si)
end

function Sight.build(m,p,keep)
    local si={}
    m.sight=si
    local sys=m.dismantle and m.dismantle.byId.tracking
    if not sys or not m.hunt or not m.hunt.byId.bell or not W.valid(sys.core) or not W.valid(sys.cover) then return si end
    local o={id="tracking",name="Tracking heart",kind="sight",actor=sys.core,info=sys.coreInfo,radius=Sight.RADIUS}
    si.heart,si.sys,si.cover,si.coverInfo=o,sys,sys.cover,sys.coverInfo
    si.real={core=sys.real.core,frame=sys.real.frame,cover=m.serviceKit}
    si.side,si.face,si.path=1,Sight.FACE,Sight.WAY[1]
    m.hunt.hearts[#m.hunt.hearts+1]=o
    m.hunt.byId.tracking=o
    settle(m)
    return si
end
function Sight.reset(m)
    if m.sight and m.sight.heart and m.hunt then settle(m) end
end
function Sight.clear(m) m.sight=nil end

local function live(m)
    local h=m.hunt
    return h and not h.all and h.act==3 and h.phase=="hunt3" and m.stage=="hunt" and not m.impervious
end

local function open(p,m,si)
    local o=si.heart
    si.door="open"
    o.open,o.t=true,0
    hide(o.actor,false) solid(o.actor,true)
    solid(si.cover,false)
    letGo(si.coverInfo)
    W.vfx(p,"wallBreak",si.at,3)
    W.vfx(p,"steam",si.at,4)
    W.fxAt(p,"heavyDoor",si.at,0.5,1,"sight_open")
    W.fxAt(p,"metalScreech",si.at,0.7,1,"sight_open_cry")
    W.fxAt(p,"bell",o.at,1,0.9,"sight_open_bell")
end
local function close(p,m,si)
    local o=si.heart
    si.door,si.left="shut",0
    o.open=false
    solid(o.actor,false)
    letGo(o.info)
    -- Hurt once, it gets angry. Blinded in vain, it does not.
    if si.cut then m.hunt.angry,si.cut=true,nil end
    hide(si.cover,false)
    W.fxAt(p,"heavyDoor",si.at,0.66,1,"sight_shut")
end
-- Hunt.cut took the last of it. The mouth stays open and dark.
function Sight.fell(p,m,o)
    local si=m.sight
    si.door,si.left="open",0
    W.vfx(p,"mechBoom",o.at,2.8)
    W.vfx(p,"steam",o.at,4)
    W.fxAt(p,"explosion",o.at,0.5,1,"sight_dead")
    W.fxAt(p,"metalScreech",o.at,0.42,1,"sight_dead_cry")
    return si
end

function Sight.tick(m,p,pos,dt,runState)
    local si,h=m.sight,m.hunt
    if not si or not si.heart or not h or dt<=0 then return end
    if (h.all and true or false)~=si.old then settle(m) end
    if h.all then return end
    local o=si.heart
    si.at=m:getDeckPoint(spot(0,Sight.DOOR,0))
    if pos and si.door=="shut" then
        local y=L.worldToLocal(pos,m:getHullFrame()).Y
        if y*si.side<-Sight.CROSS then si.side=-si.side si.path=Sight.WAY[si.side] end
    end
    if o.dead then
        local now=m.time or 0
        if now>=(si.smokeAt or 0) then
            si.smokeAt=now+1.35
            W.vfx(p,"smoke",o.at,2.4)
        end
    else
        local left=live(m) and require("colossus_lantern").blind(m) or nil
        if left and left<=0 then left=nil end
        if left and not o.open then open(p,m,si) elseif not left and o.open then close(p,m,si) end
        si.left=left or 0
    end
    o.t=o.t+dt
    local was=si.down
    local want=si.door=="open" and 0 or 1
    if was~=want then
        si.down=want==0 and math.max(0,was-dt/Sight.UP) or math.min(1,was+dt/Sight.DOWN)
        rollPose(si,si.down)
        if si.down==0 then hide(si.cover,true) elseif si.down==1 then solid(si.cover,true) end
    end
    if o.dead then o.at=m:getDeckPoint(spot(0,Sight.HEART,0)) return end
    local out=o.out
    o.out=math.max(0,math.min(1,out+(o.open and dt or -dt)/Sight.OUT))
    heartPose(m,si)
    if out>0 and o.out==0 then hide(o.actor,true) end
end
return Sight
