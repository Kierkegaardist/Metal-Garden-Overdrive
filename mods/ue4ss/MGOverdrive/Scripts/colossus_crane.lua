-- The Scrape: quay crane. A jib on the tower pier hangs an iron drum over the
-- quay. The drum is the attack: it hurts where it is and nowhere else.
--   windup  the jib lines up over the player while the drum is paid out and
--           drawn back. Past Crane.LOCK the line it will swing along is fixed
--   sweep   a free pendulum, once out and once back
--   recover the winch reels it in
-- The drum is heavy enough to break what it meets: crew, fuel canisters and
-- the armour over the quay's fortress system.
--
-- Everything below works in lane space: hull-local, with the aft side turned
-- half a circle onto the fore side.
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local v,add,len=W.v,W.add,W.len

local Crane={}

Crane.PIVOT=v(2500,2745,2050)      -- in the machinery bay of the quay arch
Crane.RADIUS=1550                  -- length of the jib mesh
Crane.TOP=1900                     -- underside of the trolley
Crane.CHAIN=1397                   -- drum skims 18 cm over the deck (Z=350)
Crane.STOW=300
Crane.REACH={480,1290}
Crane.ARC={math.rad(130),math.rad(196)} -- clear of the Crown and the pier
Crane.REST={angle=math.rad(150),reach=880}
Crane.DRUM=135                     -- radius seen and radius that hits
Crane.DRAW=math.rad(42)
Crane.RATE=1.85                    -- rad/s, so one crossing takes about 1.8 s
Crane.LOCK=1.05
Crane.WINDUP=1.7
Crane.RECOVER=1.6
Crane.COOLDOWN=5.0
Crane.DAMAGE=26
Crane.BREAK=1200                   -- drum speed needed to tear armour open
-- From Act 2 on these two hang in the hull's sides, behind the rib doors, and are for the Hand and the blade.
Crane.RIBBED={cooling=true,drive=true}
-- In Act 3 the parts of these make the Tracking heart, and it is for the blade alone.
Crane.SIGHT={tracking=true,hoist=true}
function Crane.spared(m,id)
    local act=m.hunt and m.hunt.act or 1
    return act>=2 and Crane.RIBBED[id] or act>=3 and Crane.SIGHT[id] or false
end
Crane.ZONE={x={450,2300},y={2150,3100},z={300,900}}

local PYLON={off=v(3730,3070,1000),size=v(160,160,1300)}

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function ease(t) t=clamp(t,0,1) return t*t*(3-2*t) end
local function lane(cr,a) return v(cr.side*a.X,cr.side*a.Y,a.Z) end

function Crane.build(m,p,s,tag,keep,fixed,countActor)
    local hp,hr=m:getHullFrame()
    local pivotOff=v(s*Crane.PIVOT.X,s*Crane.PIVOT.Y,Crane.PIVOT.Z)
    local wp=L.localToWorld(pivotOff,hp,hr)
    local jib=countActor(m.sweepKit and m.spawnPart("sweep",wp,hr,v(1550,180,180),"rust5",true)
        or keep(W.box(p,wp,v(1550,180,180),"rust5",true,false,hr)))
    m:registerActor(jib,"crane_arm"..tag,false)
    local cr={id="crane"..tag,side=s,pivotOff=pivotOff,radius=Crane.RADIUS,actor=jib}
    -- Shelf that carries the kingpin, let into the back wall of the bay.
    countActor(fixed(v(s*2610,s*2745,1903),v(480,300,70),"metalBlack",nil,nil,false,"JibSeat"))
    local at=v(s*1700,s*2745,1500)
    cr.trolley=countActor(fixed(at,v(170,190,60),"metalBlack"))
    cr.chain=countActor(fixed(at,v(26,26,100),"cable",nil,nil,true))
    cr.drum=countActor(fixed(at,v(246,246,236),"rust1","crane_drum"..tag,nil,true))
    cr.belt=countActor(fixed(at,v(270,270,62),"stripes",nil,nil,true,"RamBelt"))
    Crane.reset(cr)
    return cr
end

-- The warning lasts until the drum first crosses the bottom of its swing.
local function hush(cr,landed,hit)
    local w=cr.tell
    if not w then return end
    cr.tell=nil
    if landed then Threat.land(w,hit) else w.over=true end
end

function Crane.reset(cr)
    hush(cr)
    cr.phase="idle"
    cr.age=cr.side==1 and 0 or 2.5
    cr.angle,cr.reach=Crane.REST.angle,Crane.REST.reach
    cr.chainLen=Crane.STOW
    cr.swing,cr.swingVel=0,0
    cr.way=1
    cr.turns=0
    cr.struck=false
    cr.lastQ=nil
    cr.level=nil
end

-- Point the chain hangs from, and the drum's centre.
function Crane.hang(cr)
    return v(Crane.PIVOT.X+math.cos(cr.angle)*cr.reach,Crane.PIVOT.Y+math.sin(cr.angle)*cr.reach,Crane.TOP)
end
function Crane.drumAt(cr,swing,chain)
    swing,chain=swing or cr.swing,chain or cr.chainLen
    return add(Crane.hang(cr),v(math.sin(swing)*chain,0,-math.cos(swing)*chain))
end

function Crane.move(cr,hp,hr,teleport,place)
    local turn=cr.side<0 and 180 or 0
    local mid=v(cr.pivotOff.X+cr.side*math.cos(cr.angle)*Crane.RADIUS/2,
        cr.pivotOff.Y+cr.side*math.sin(cr.angle)*Crane.RADIUS/2,cr.pivotOff.Z)
    local yaw=math.deg(cr.angle)+turn
    place(cr.actor,L.localToWorld(mid,hp,hr),L.composeRot(hr,{Pitch=0,Yaw=yaw,Roll=0}),teleport)
    cr.pivotWorld=L.localToWorld(cr.pivotOff,hp,hr)
    local top,drum=Crane.hang(cr),Crane.drumAt(cr)
    cr.drumWorld=L.localToWorld(lane(cr,drum),hp,hr)
    -- Yaw is applied before pitch, so +pitch always leans the drum along the lane.
    local lean={Pitch=math.deg(cr.swing),Yaw=turn,Roll=0}
    W.pose(cr.trolley,lane(cr,add(top,v(0,0,30))),{Pitch=0,Yaw=yaw,Roll=0},teleport)
    W.pose(cr.chain,lane(cr,add(top,add(drum,top,-1),0.5)),lean,teleport)
    if teleport or cr.chainLen~=cr.chainSent then
        cr.chainSent=cr.chainLen
        if W.valid(cr.chain) and cr.chain.SetActorScale3D then cr.chain:SetActorScale3D(v(.26,.26,cr.chainLen/100)) end
    end
    W.pose(cr.drum,lane(cr,drum),lean,teleport)
    W.pose(cr.belt,lane(cr,drum),lean,teleport)
    return 1
end

function Crane.inZone(cr,q)
    if not q then return false end
    local a,z=lane(cr,q),Crane.ZONE
    return a.X>z.x[1] and a.X<z.x[2] and a.Y>z.y[1] and a.Y<z.y[2] and a.Z>z.z[1] and a.Z<z.z[2]
end

-- Jib angle and trolley reach that put the drum over a lane point.
function Crane.aim(a)
    local dx,dy=a.X-Crane.PIVOT.X,a.Y-Crane.PIVOT.Y
    local ang=math.atan(dy,dx)
    if ang<0 then ang=ang+2*math.pi end
    return clamp(ang,Crane.ARC[1],Crane.ARC[2]),clamp(math.sqrt(dx*dx+dy*dy),Crane.REACH[1],Crane.REACH[2])
end

local function gap(c,off,size)
    local function d(x,o,s) return math.max(0,math.abs(x-o)-s/2) end
    return len(v(d(c.X,off.X,size.X),d(c.Y,off.Y,size.Y),d(c.Z,off.Z,size.Z)))
end

-- First solid thing the drum is touching, in lane space.
function Crane.contact(m,cr,c)
    if gap(c,PYLON.off,PYLON.size)<Crane.DRUM then return {kind="wall"} end
    for _,sys in ipairs(m.dismantle and m.dismantle.systems or {}) do
        local s=sys.spec
        if lane(cr,sys.off).X>0 and not sys.destroyed and not Crane.spared(m,sys.id) then
            if not sys.coverOpen then
                if s.pinOff and gap(c,lane(cr,s.pinOff),s.pinSize)<Crane.DRUM then return {kind="pin",sys=sys} end
                if gap(c,lane(cr,s.coverOff),s.coverSize)<Crane.DRUM then return {kind="cover",sys=sys} end
            end
            if gap(c,lane(cr,sys.off),s.coreSize)<Crane.DRUM then return {kind="core",sys=sys} end
        end
    end
end

local function strike(m,p,cr,hit,wp,speed)
    W.vfx(p,"sparks",wp,1.9)
    W.fxAt(p,"impactLarge",wp,0.72,0.95,"crane_clang_"..cr.id)
    if not hit.sys or speed<Crane.BREAK then return end
    local D=require("colossus_dismantle")
    if hit.kind=="core" then
        D.hit(p,m,hit.sys.coreInfo,110,"crane",wp,0)
    else
        D.openCover(p,m,hit.sys,"crane")
        if m.announce then m:announce("THE CRANE TORE "..string.upper(hit.sys.name).." OPEN",3.0) end
    end
end

-- Distance from the drum to the capsule's core line.
local function reachOf(c,a)
    return len(v(a.X-c.X,a.Y-c.Y,math.max(0,math.abs(a.Z-c.Z)-56)))
end

local function swing(m,p,cr,pos,a,qv,dt,hurt,H)
    local steps=math.max(1,math.ceil(dt/0.012))
    local h=dt/steps
    for _=1,steps do
        local was,vel=cr.swing,cr.swingVel
        cr.swingVel=vel+(-Crane.RATE^2*math.sin(cr.swing)-0.08*vel)*h
        cr.swing=cr.swing+cr.swingVel*h
        local c=Crane.drumAt(cr)
        local hit=Crane.contact(m,cr,c)
        if hit then
            cr.swing=was
            cr.swingVel=-0.45*vel
            strike(m,p,cr,hit,m:getDeckPoint(lane(cr,c)),math.abs(vel)*Crane.CHAIN)
        end
        if vel*cr.swingVel<0 then
            cr.turns=cr.turns+1
        end
        -- A rebound off armour must not hit the same player twice.
        if cr.struck and cr.age-cr.struckAge>1.1 then
            cr.struck=false
        end
        if was*cr.swing<0 then
            hush(cr,true,false)
            local under=m:getDeckPoint(lane(cr,add(c,v(0,0,-Crane.DRUM))))
            W.vfx(p,"dust",under,1.5)
            W.fxAt(p,"air",cr.drumWorld or under,0.46,0.95,"crane_go_"..cr.id)
        end
        -- Only a drum that is moving into you hurts. Riding it is safe.
        if a and not cr.struck and reachOf(c,a)<Crane.DRUM+45 then
            local dv=v(math.cos(cr.swing)*cr.swingVel*Crane.CHAIN-qv.X,-qv.Y,math.sin(cr.swing)*cr.swingVel*Crane.CHAIN-qv.Z)
            local d=add(a,c,-1)
            if len(dv)>350 and d.X*dv.X+d.Y*dv.Y+d.Z*dv.Z>0 then
                cr.struck,cr.struckAge=true,cr.age
                hush(cr,true,true)
                local dir=cr.swingVel>0 and 1 or -1
                local _,hr=m:getHullFrame()
                local fwd=L.rotBasis(hr)
                hurt(p,m,pos,m:getDeckPoint(lane(cr,c)),Crane.DAMAGE,add(v(0,0,480),fwd,dir*cr.side*1080))
                W.fxAt(p,"impactLarge",pos,0.95,0.78,"crane_hit_"..cr.id)
            end
        end
    end
    local c=Crane.drumAt(cr)
    local wp=m:getDeckPoint(lane(cr,c))
    for _,ord in ipairs(m.hazards.ordnance) do
        if not ord.detonated and len(add(lane(cr,ord.off),c,-1))<Crane.DRUM+100 then
            H.detonateOrdnance(p,m,ord,"crane")
        end
    end
    if m.time>=(cr.crewAt or 0) and math.abs(cr.swingVel)>0.5 then
        cr.crewAt=m.time+0.2
        H.strikeDefenders(p,m,wp,230,190,210,1300,"crane")
    end
end

-- Draw the drum toward the side the player is heading for, so it comes at
-- them from the front, unless something solid is in the way.
local function drawSide(m,cr,qv)
    local way=qv.X<-60 and -1 or 1
    for _=1,2 do
        local clear=true
        for i=0,8 do
            if Crane.contact(m,cr,Crane.drumAt(cr,way*Crane.DRAW*i/8,Crane.CHAIN)) then clear=false end
        end
        if clear then return way end
        way=-way
    end
    return -1 -- over the open quay
end

function Crane.cancel(cr)
    hush(cr)
    if cr.phase=="windup" or cr.phase=="sweep" then cr.phase,cr.age="recover",0 end
end

function Crane.tick(m,p,cr,pos,q,dt,claim,hurt,H)
    cr.age=cr.age+dt
    local a=q and lane(cr,q)
    local qv=v(0,0,0)
    if a and cr.lastQ and dt>0 then
        qv=add(v(0,0,0),add(a,cr.lastQ,-1),1/dt)
        if len(qv)>4500 then qv=v(0,0,0) end
    end
    cr.lastQ=a
    local goal,reach=Crane.REST.angle+0.03*math.sin(m.time*0.5+cr.side),Crane.REST.reach
    local rate=1.6
    if cr.phase=="idle" then
        cr.chainLen=Crane.STOW
        cr.swing,cr.swingVel=0.035*math.sin(m.time*1.7+cr.side),0
        if cr.age>=Crane.COOLDOWN*(cr.lull or 1) and Crane.inZone(cr,q) and claim(m,"crane",cr) then
            cr.phase,cr.age="windup",0
            cr.turns,cr.struck=0,false
            cr.goal,cr.goalReach=Crane.aim(a)
            cr.way=nil
            cr.from=cr.swing
            -- dt may run fast or slow against the clock the warning is read by.
            local clock=dt>0 and (m.stepDt or dt)/dt or 1
            cr.tell=Threat.warn(m,{kind="crane",answer="move",radius=Crane.DRUM+45,power=.5,
                lands=(Crane.WINDUP+math.pi/2/Crane.RATE)*clock,at=function() return cr.drumWorld end})
            W.fxAt(p,"gear",cr.pivotWorld,0.72,0.8,"crane_gear_"..cr.id)
            W.fxAt(p,"hoist",cr.drumWorld,1.25,0.8,"crane_winch_"..cr.id)
            if m.announce then m:announce("CRANE DRUM — GET OFF ITS LINE",1.8) end
        end
    elseif cr.phase=="windup" then
        if cr.age<Crane.LOCK then
            if a then cr.goal,cr.goalReach=Crane.aim(a) end
        elseif not cr.way then
            cr.goal,cr.goalReach=cr.angle,cr.reach
            cr.way=drawSide(m,cr,qv)
        end
        goal,reach,rate=cr.goal,cr.goalReach,6.5
        -- Paid out first, then drawn back along the committed line.
        cr.chainLen=Crane.STOW+(560-Crane.STOW)*ease(cr.age/0.8)
        cr.swing=cr.from*(1-ease(cr.age/0.5))
        if cr.way then
            local u=ease((cr.age-Crane.LOCK)/(Crane.WINDUP-0.15-Crane.LOCK))
            cr.chainLen=560+(Crane.CHAIN-560)*u
            cr.swing=cr.way*Crane.DRAW*math.min(1,u*1.25)
        end
        if cr.age>=Crane.WINDUP then
            cr.phase,cr.age="sweep",0
            cr.chainLen=Crane.CHAIN
            cr.swing,cr.swingVel=(cr.way or 1)*Crane.DRAW,0
            W.fxAt(p,"creak",cr.drumWorld,0.8,0.95,"crane_drop_"..cr.id)
        end
    elseif cr.phase=="sweep" then
        goal,reach=cr.angle,cr.reach
        swing(m,p,cr,pos,a,qv,dt,hurt,H)
        if cr.turns>=2 or cr.age>6 then
            hush(cr)
            cr.phase,cr.age="recover",0
            W.fxAt(p,"hoist",cr.drumWorld,1.05,0.7,"crane_winch_"..cr.id)
        end
    elseif cr.phase=="recover" then
        -- Lift clear of head height before the drum can cross the deck again.
        cr.chainLen=cr.chainLen+(Crane.STOW-cr.chainLen)*(1-math.exp(-dt*4))
        cr.swingVel=cr.swingVel+(-9*math.sin(cr.swing)-2.6*cr.swingVel)*dt
        cr.swing=cr.swing+cr.swingVel*dt
        if cr.age>=Crane.RECOVER then cr.phase,cr.age="idle",0 end
    end
    local k=1-math.exp(-dt*rate)
    cr.angle=cr.angle+(goal-cr.angle)*k
    cr.reach=cr.reach+(reach-cr.reach)*k
    -- The jib only carries the drum, so its pressure glass stays dark.
    if m.showSweep then m:showSweep(cr,0) end
end

return Crane
