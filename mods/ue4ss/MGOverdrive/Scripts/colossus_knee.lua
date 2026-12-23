-- The Scrape: the knee fight. Owner: Knee. The calls below are the contract (hq/plans/act1-better.md).
--   shut    most of the time. Shots ring off
--   open    while the leg is in the air and a moment after it lands. Orange: shoot
--   blast   an open lock defends itself: steam down the line between it and you. Move sideways
--   tendon  the lock is off and a small gold heart hangs out of the socket. Cut it, the ship drops
-- One tendon at a time. While it hangs the other locks hold, and it waits for as long as it takes.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Threat=require("colossus_threat")
local v,add,len=W.v,W.add,W.len

local Knee={}
Knee.AFTER=1.5            -- seconds a lock stays open after its foot lands
Knee.WAIT=8.5             -- shut this long without a step, it opens anyway: a halted or limping ship
Knee.FORCE=2.8            -- for this long
Knee.GRACE=0.25           -- a shot this late still counts
Knee.SWING=0.22           -- seconds the shutter takes
-- The blast, by the number of knees already broken.
Knee.RANGE=4500           -- cm from the lock. Further off it leaves you alone
Knee.NEXT=6500            -- the second of two still finds you out to here: the leg swings a long way
Knee.LONG=5200            -- how far the steam reaches, or a little past you if the leg swings away
Knee.READY=0.35           -- the lock is open this long before it answers
Knee.WARN={1.4,1.1,1.05,1.0}
Knee.SHOTS={1,1,2,2}
Knee.FAN={0,0,0,900}      -- cm to each side of you, one more jet there
Knee.FAN_MAX=22           -- degrees, close in
Knee.AGAIN=0.3            -- between two in a row
Knee.REST=3               -- a lock that stays open for long starts over
Knee.HOLD=0.25            -- seconds the steam can hurt
Knee.TRACK=500            -- cm/s: how fast it can follow you. Hanging still or drifting is no answer
Knee.DAMAGE=20
-- The tendon, in the frame of the knee landing. It hangs by its foot from the empty socket.
Knee.SCALE=0.63
Knee.RADIUS=200
Knee.STEM=267
Knee.DROOP=18
Knee.SOCKET=v(0,-90,350)  -- Y outboard

local function hunt() return require("colossus_hunt") end
local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function solid(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function side(leg) return leg.spec.hip.Y<0 and -1 or 1 end
-- Same frame as the landing the lock and the tendon ride on.
local function frame(m,i)
    local leg=m.loco.legs[i]
    return L.localToWorld(v(0,side(leg)*1180,-330),m:toWorld(leg.kneePos),leg.levelRot),leg.levelRot
end
-- Middle of the lock, in the world.
function Knee.at(m,i)
    local at,rot=frame(m,i)
    return L.localToWorld(v(0,side(m.loco.legs[i])*Knee.SOCKET.Y,Knee.SOCKET.Z),at,rot)
end

-- colossus.lua darkens the three bars of a lock whose part says it is shut.
local function shutter(m,i,shut)
    local k=m.knees[i]
    k.shut=shut
    local part=m.legActors[i] and m.legActors[i].knee
    if not part then return end
    part.shut=shut
    if m.showLock then m:showLock(part) end
end

local function pose(m,i,o,dt)
    o.t=o.t+dt
    local s=side(m.loco.legs[i])
    -- It falls out of the socket, bounces on its stem and goes on swaying.
    local droop=Knee.DROOP+30*math.exp(-3*o.t)*math.sin(9*o.t)+3*math.sin(2.1*o.t)
    local rot=L.composeRot({Pitch=0,Yaw=5*math.sin(1.6*o.t),Roll=0},{Pitch=0,Yaw=0,Roll=s*(90+droop)})
    local _,_,out=L.rotBasis(rot)
    local stem=Knee.STEM*math.min(1,0.35+o.t/0.3)
    local rel=add(v(0,s*Knee.SOCKET.Y,Knee.SOCKET.Z),out,stem)
    W.pose(o.actor,rel,rot)
    local at,r=frame(m,i)
    o.at=L.localToWorld(rel,at,r)
end

local function dropHook(o) o.info.revision=(o.info.revision or 0)+1 end
local function put(o)
    o.open,o.dead,o.hp,o.beat,o.t,o.cutAt=false,false,1,0,0,-1
    o.info.hp=1
    hide(o.actor,true)
    solid(o.actor,false)
end

function Knee.build(m,p,keep)
    m.knees={}
    for i,leg in ipairs(m.loco.legs) do
        local k={open=0,shut=true,hold=0,shutT=0,openT=0,shots=0,nextAt=0,graceUntil=0}
        m.knees[i]=k
        local parts=m.legActors[i]
        local deck=parts and parts.deck and parts.deck.actor
        if m.hunt and m.hunt.byId.bell and W.valid(deck) then
            local at,rot=frame(m,i)
            local s=side(leg)
            local spin={Pitch=0,Yaw=0,Roll=s*(90+Knee.DROOP)}
            local proxies=m.proxyCount or 0
            local a=m.spawnPart("heart",L.localToWorld(v(0,s*(Knee.STEM+Knee.SOCKET.Y),Knee.SOCKET.Z),at,rot),L.composeRot(rot,spin),
                v(Knee.RADIUS*2,Knee.RADIUS*2,Knee.RADIUS*2),"amber",true)
            if W.valid(a) then
                if (m.proxyCount or 0)==proxies and a.SetActorScale3D then a:SetActorScale3D(v(Knee.SCALE,Knee.SCALE,Knee.SCALE)) end
                a:K2_AttachToActor(deck,FName("None"),1,1,1,false)
                local c=a.StaticMeshComponent
                -- Stops shots and hooks, not a flier.
                if W.valid(c) and c.SetCollisionResponseToChannel then c:SetCollisionResponseToChannel(2,0) end
                local id="knee_"..leg.id
                m:registerActor(a,"heart_"..id,false)
                local info=m.tracked[a:GetAddress()]
                local o={id=id,name="Knee tendon",kind="tendon",small=true,index=i,actor=a,info=info,radius=Knee.RADIUS,max=1,at=Knee.at(m,i)}
                info.kind,info.obj,info.maxHp="heart",o,1
                put(o)
                k.heart=o
                m.hunt.hearts[#m.hunt.hearts+1]=o
            end
        end
    end
    -- White streaks rushing down the line of the blast. Three, shared by all four knees.
    m.kneeJets={}
    for i=1,3 do
        m.kneeJets[i]=Fx.make(m,"Fall",{parent=false,hidden=true,wide=2,set={Loop=1,Box=1,Life=.45,Gravity=0,Out=0,Up=9000,
            Size=70,Grow=1.6,Stretch=.0010,Density=.9,Opacity=.8,Shade={2.3,2.4,2.5},SunCol={1,1,1}}})
    end
    return m.knees
end

local function callOff(k)
    if k.blast then k.blast.warn.over=true k.blast=nil end
    k.shots=0
end
function Knee.reset(m)
    local list=m.knees
    if not list then return end
    list.out,list.phase=nil,nil
    for i,k in ipairs(list) do
        callOff(k)
        k.open,k.hold,k.shutT,k.openT,k.nextAt,k.graceUntil,k.tendon=0,0,0,0,0,0,nil
        if k.heart then
            dropHook(k.heart)
            put(k.heart)
        end
        shutter(m,i,not m.impervious)
    end
    for _,j in pairs(m.kneeJets or {}) do j.left=nil j:show(false) end
end
function Knee.clear(m) m.knees,m.kneeJets=nil,nil end

-- May a shot hurt this lock now?
function Knee.open(m,index)
    local list=m.knees
    local k=list and list[index]
    if not k or m.hunt and m.hunt.all then return true end
    if list.out then return false end
    return not k.shut or (m.time or 0)<k.graceUntil
end

-- The lock is shot off. True: the knee fight takes it from here and calls m:dropKnee itself.
function Knee.unlock(p,m,index,point,weapon)
    local list=m.knees
    local k=list and list[index]
    local o=k and k.heart
    if not o or not W.valid(o.actor) or not m.hunt or m.hunt.all or list.out then return false end
    callOff(k)
    put(o)
    o.open=true
    k.tendon,k.weapon,list.out=o,weapon,index
    pose(m,index,o,0)
    hide(o.actor,false)
    solid(o.actor,true)
    for i,other in ipairs(list) do
        callOff(other)
        other.hold,other.graceUntil=0,0
        shutter(m,i,true)
    end
    W.vfx(p,"steam",o.at,2.2)
    W.fxAt(p,"heavyDoor",o.at,0.9,0.9,"tendon_open")
    W.fxAt(p,"bell",o.at,1.5,0.7,"tendon_open_bell")
    return true
end

-- Hunt.cut found the blade on it. Any speed will do.
function Knee.sever(p,m,o,point)
    local list=m.knees
    local k=list[o.index]
    o.hp,o.info.hp=0,0
    o.open,o.dead,o.beat=false,true,0
    dropHook(o)
    hide(o.actor,true)
    solid(o.actor,false)
    k.tendon,list.out=nil,nil
    W.vfx(p,"steam",o.at,3)
    W.fxAt(p,"metalScreech",o.at,0.8,0.9,"tendon_snap")
    m:dropKnee(p,o.index,point or o.at,k.weapon or "blade")
end

---------------------------------------------------------------- the blast
-- The turn that points a swarm's own Z along d.
local function facing(d)
    return {Pitch=math.deg(math.atan(-math.sqrt(d.X*d.X+d.Y*d.Y),d.Z)),Yaw=math.deg(math.atan(d.Y,d.X)),Roll=0}
end
-- n: which jet of the fan, -1, 0 or 1.
local function jet(b,n)
    local a=math.rad(n*b.fan)
    local c,s=math.cos(a),math.sin(a)
    return v(b.dir.X*c-b.dir.Y*s,b.dir.X*s+b.dir.Y*c,b.dir.Z)
end
function Knee.width(d) return 300+0.06*d end

local function aim(m,i,b)
    b.from=Knee.at(m,i)
    b.target=m:getDeckPoint(b.q)
    local d=add(b.target,b.from,-1)
    local n=len(d)
    if n>1 then b.dir=v(d.X/n,d.Y/n,d.Z/n) b.far=n end
    b.reach=math.max(Knee.LONG,b.far+700)
    b.fan=b.wide>0 and math.min(Knee.FAN_MAX,math.deg(math.atan(b.wide,math.max(1,b.far)))) or 0
end
-- Steel between the lock and you: no shot for you, no steam for it.
local function clear(p,b,pos)
    local d=add(pos,b.from,-1)
    local n=len(d)
    if n<700 then return true end
    return not W.hit(p,add(b.from,d,400/n),add(b.from,d,1-150/n))
end

local function begin(p,m,i,k,pos,broken)
    local q=L.worldToLocal(pos,m:getHullFrame())
    local b={age=0,lands=Knee.WARN[broken+1],q=q,dir=v(0,0,1),far=0,wide=Knee.FAN[broken+1],puffAt=0,sent=0}
    aim(m,i,b)
    if not clear(p,b,pos) then return false end
    b.at=function() return b.target end
    k.blast=b
    b.radius=Knee.width(b.far)
    b.warn=Threat.warn(m,{kind="kneeblast",lands=b.lands,at=b.at,radius=b.radius,answer="move",power=0.35+0.15*broken,index=i})
    W.fxAt(p,"hiss",b.from,1.3,1,"knee_hiss",0.1,"tell")
    return true
end

local function caught(b,pos)
    local d=add(pos,b.from,-1)
    for n=b.fan>0 and -1 or 0,b.fan>0 and 1 or 0 do
        local j=n==0 and b.dir or jet(b,n)
        local along=d.X*j.X+d.Y*j.Y+d.Z*j.Z
        if along>0 and along<b.reach and len(add(d,j,-along))<=Knee.width(along) then return j end
    end
end

-- Three puffs to a jet, near ones first, never more than two started in a frame.
local PUFF={.14,.4,.74}
local function blow(p,m,b)
    local jets=b.fan>0 and 3 or 1
    for _=1,2 do
        if b.sent>=jets*3 then return end
        local step=math.floor(b.sent/jets)+1
        local n=jets==1 and 0 or b.sent%jets-1
        b.sent=b.sent+1
        W.vfx(p,"steam",add(b.from,jet(b,n),PUFF[step]*b.reach),2.2+1.1*step)
    end
end

local function tickBlast(p,m,i,k,pos,dt,runState)
    local b=k.blast
    b.age=b.age+dt
    if not b.struck then
        if pos then
            local q=L.worldToLocal(pos,m:getHullFrame())
            local d=add(q,b.q,-1)
            local n=len(d)
            if n>0 then b.q=add(b.q,d,math.min(1,Knee.TRACK*dt/n)) end
        end
        aim(m,i,b)
        -- It spits before it blows, faster and faster.
        if b.age>=b.puffAt then
            local u=b.age/b.lands
            b.puffAt=b.age+0.34-0.2*u
            W.vfx(p,"vapor",add(b.from,b.dir,250),0.8+1.2*u)
        end
        if b.age<b.lands then return end
        b.struck=b.age
        for n=b.fan>0 and -1 or 0,b.fan>0 and 1 or 0 do
            local h=m.kneeJets and m.kneeJets[n+2]
            if h then
                local d=jet(b,n)
                h:vec("Extent",170,170,b.reach/2)
                h:burst(add(b.from,d,b.reach/2),0.6,facing(d))
            end
        end
        W.fxAt(p,"steamValve",b.from,0.7,1,"knee_blast",0.1)
        W.fxAt(p,"blast",b.from,1.3,0.6,"knee_blast_kick",0.1)
    end
    blow(p,m,b)
    if not b.hit and pos then
        local j=caught(b,pos)
        if j and clear(p,b,pos) then
            b.hit=Threat.hit(p,m,pos,{kind="kneeblast",damage=Knee.DAMAGE,source=b.from,
                impulse=v(j.X*1500,j.Y*1500,j.Z*900+350)})
            if b.hit and runState then runState.dip=math.max(runState.dip or 0,3) end
        end
    end
    if not b.told then b.told=true Threat.land(b.warn,b.hit) elseif b.hit then b.warn.hit=true end
    if b.age>=b.struck+Knee.HOLD then
        k.blast=nil
        k.shots=k.shots-1
        k.nextAt=k.openT+(k.shots>0 and Knee.AGAIN or Knee.REST)
    end
end

-- After Hunt.tick, with the ship already moved.
function Knee.tick(m,p,pos,dt,runState)
    local list,h=m.knees,m.hunt
    if not list or not h or dt<=0 then return end
    for _,j in pairs(m.kneeJets) do j:age(dt) end
    if h.all then
        for i,k in ipairs(list) do if k.shut then shutter(m,i,false) k.open=1 end end
        return
    end
    local stand=h.phase=="stand" and m.stage=="hunt"
    -- Up again: whoever does not step soon opens by the clock, one after another.
    if stand and list.phase~="stand" and list.phase then
        for i,k in ipairs(list) do k.shutT=Knee.WAIT-2*i end
    end
    list.phase=h.phase
    if list.out then
        local k=list[list.out]
        if stand then pose(m,list.out,k.heart,dt)
        elseif m.stage~="hunt" or h.act~=1 then
            put(k.heart)
            k.tendon,list.out=nil,nil
        else pose(m,list.out,k.heart,dt) end
    end
    local broken=math.min(3,#h.order)
    -- One thing to read at a time: no steam while a leg is coming at you.
    local swat=m.swat and (m.swat.phase=="wind" or m.swat.phase=="strike")
    for i,k in ipairs(list) do
        local part=m.legActors[i] and m.legActors[i].knee
        local whole=part and (part.hp or 0)>0
        local may=stand and whole and not list.out and not m.wake
        if not may then
            k.hold=0
            callOff(k)
        elseif m.loco.legs[i].swinging then k.hold=Knee.AFTER
        else
            k.hold=math.max(0,k.hold-dt)
            if k.hold==0 then
                k.shutT=k.shutT+dt
                if k.shutT>=Knee.WAIT then k.hold=Knee.FORCE end
            end
        end
        local shut=k.hold<=0
        if shut~=k.shut then
            shutter(m,i,shut)
            k.graceUntil=shut and may and (m.time or 0)+Knee.GRACE or 0
            if not shut then k.shutT,k.openT,k.shots,k.nextAt=0,0,0,Knee.READY end
            if whole and pos then
                local at=Knee.at(m,i)
                if len(add(pos,at,-1))<12000 then
                    W.fxAt(p,"heavyDoor",at,shut and 1.15 or 1.5,0.7,"knee_shutter_"..i)
                end
            end
        end
        k.open=math.max(0,math.min(1,k.open+(shut and -dt or dt)/Knee.SWING))
        if not shut then k.openT=k.openT+dt end
        if k.blast and swat and not k.blast.struck then callOff(k) k.nextAt=k.openT+Knee.REST end
        if k.blast then tickBlast(p,m,i,k,pos,dt,runState)
        elseif not shut and pos and k.openT>=k.nextAt and not swat and hunt().has(m,"kneeblast")
                and len(add(pos,Knee.at(m,i),-1))<=(k.shots>0 and Knee.NEXT or Knee.RANGE) and not Threat.clash(m,Knee.WARN[broken+1]) then
            if k.shots<=0 then k.shots=Knee.SHOTS[broken+1] end
            if not begin(p,m,i,k,pos,broken) then k.nextAt=k.openT+0.15 end
        end
    end
end
return Knee
