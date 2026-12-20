-- The Dredger: offensive machinery, real SpotLight searchlight, lattice sweeper,
-- grounded turrets/harpoon, Cascade steam updrafts, and friendly-fire strikes.
local W=require("world")
local E=require("encounters")
local v,add,len,unit=W.v,W.add,W.len,W.unit
local H={}

local function clamp(t,a,b) return math.max(a or 0,math.min(b or 1,t)) end
local function ease(t) t=clamp(t) return t*t*(3-2*t) end
local function at(m,x,y,z) return add(m.origin,v(x,y,z)) end
local function place(actor,pos,yaw,pitch,roll)
    if not W.valid(actor) or not actor.K2_SetActorLocationAndRotation then return end
    actor:K2_SetActorLocationAndRotation(pos,{Pitch=pitch or 0,Roll=roll or 0,Yaw=yaw or 0},false,{},false)
end
local function hide(actor,flag)
    if W.valid(actor) and actor.SetActorHiddenInGame then actor:SetActorHiddenInGame(flag) end
end
local function aimRot(from,to)
    local d=add(to,from,-1)
    return {
        Yaw=math.deg(math.atan(d.Y,d.X)),
        Pitch=math.deg(math.atan(d.Z,math.sqrt(d.X*d.X+d.Y*d.Y))),
        Roll=0,
    }
end

local function hurtPlayer(p,m,pos,source,amount,impulse,kind)
    local tools=p.BP_PlayerTools
    if not tools or tools["Current Player Health"]<=0 then return end
    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-amount)
    m.report.damageTaken=(m.report.damageTaken or 0)+amount
    if tools["Play Damage Visual Effects"] then
        tools["Play Damage Visual Effects"](tools,pos,source,kind or 1)
    end
    if impulse then
        p.CharacterMovement:SetMovementMode(3,0)
        p.CharacterMovement.Velocity=impulse
    end
end

-- Committed machine strikes also crush or blast Dredger defenders in the zone.
function H.strikeDefenders(p,m,center,radius,height,dmg,push)
    local st=E.state and E.state()
    if not st or not st.enemies then return 0 end
    local hits=0
    for _,e in ipairs(st.enemies) do
        local a=e.actor
        if not e.dead and W.valid(a) and not a["Is Dead?"] then
            local ep=W.copy(a:K2_GetActorLocation())
            local d=add(ep,center,-1)
            if d.X*d.X+d.Y*d.Y<=radius*radius and math.abs(d.Z)<=height then
                local away=unit(v(d.X,d.Y,0))
                if len(away)<0.1 then away=v(0,1,0) end
                a["Take Damage"](a,dmg,ep,center,2,a.Mesh,false,false,true)
                if W.valid(a) and a["Is Dead?"] then
                    m.report.machineFriendlyKills=(m.report.machineFriendlyKills or 0)+1
                elseif W.valid(a) and a.LaunchCharacter and push then
                    a:LaunchCharacter(add(v(0,0,520),away,push),true,true)
                end
                hits=hits+1
            end
        end
    end
    return hits
end

function H.build(p,m,box,keep,target,mesh)
    -- 1. Tracking Searchlight: real UE5 SpotLight + subtle translucent godray cone (NO solid white lightsaber!).
    m.searchHub=at(m,-680,-1760,5020)
    m.searchHood=mesh("lightHood",-680,-1760,5020,v(0.95,1.1,0.95),{Pitch=-35,Yaw=90,Roll=0},false)
    m.searchBeam={}
    m.searchLight=keep(W.spot(p,m.searchHub,{Pitch=-35,Yaw=90,Roll=0},{R=1,G=0.86,B=0.58,A=1},8400,45000,13,5))
    m.searchPool=keep(W.lamp(p,at(m,0,-400,140),{R=1,G=0.82,B=0.48,A=1},950,16000))
    m.searchMarker=box(0,-400,14,220,220,4,"beacon",false,true)

    -- 2. Sweeping Crane Arm: mounted on dedicated outer east pedestal (1060,-1720,3260) clear of Tier 2 deck & turret_e!
    m.sweepPivot=at(m,1060,-1720,3260)
    box(1060,-1720,3180,220,220,160,"hullDark",true,true)
    mesh("gearLarge",1060,-1720,3220,v(0.5,0.5,0.5),{Pitch=90,Yaw=0,Roll=0},false)
    m.sweepBoom={}
    m.sweepJib=mesh("tower",1060,-1720,3260,v(0.55,0.55,1.45),{Pitch=90,Yaw=0,Roll=0},false)
    m.sweepTip=target(box(1060,-440,3260,165,165,180,"yellowAbs",true))
    m.sweepClaw=mesh("cargoClaw",1060,-440,3200,v(1.2,0.9,1.2),{Pitch=0,Yaw=0,Roll=0},false)
    m.sweepBand=box(1060,-440,3260,185,185,48,"stripes",false)
    m.sweepBeacon=mesh("beaconMesh",1060,-1660,3380,v(2.6,2.6,2.2),nil,false)

    -- 3. Twin Mounted Turrets seated flush on Tier 2 deck (Z = 3210) with barrels and slew rings.
    m.turrets={}
    local turretSpecs={
        {id="turret_w",x=-820,y=-1550,z=3210},
        {id="turret_e",x=820,y=-1550,z=3210},
    }
    for _,spec in ipairs(turretSpecs) do
        box(spec.x,spec.y,spec.z+22,190,190,44,"hullDark",true,true)
        local body=box(spec.x,spec.y,spec.z+108,165,185,130,"hullDark",true)
        local barrel=box(spec.x,spec.y+115,spec.z+115,36,160,36,"pipe",false)
        local drum=mesh("chimney",spec.x+(spec.x<0 and -85 or 85),spec.y-10,spec.z+80,v(1.2,1.2,1.2),{Pitch=0,Yaw=0,Roll=90},false)
        local lamp=box(spec.x,spec.y+96,spec.z+140,34,12,20,"beacon",false)
        local t={
            id=spec.id,actor=body,barrel=barrel,drum=drum,lamp=lamp,
            pos=at(m,spec.x,spec.y,spec.z+115),hp=90,maxHp=90,beam={},lock=nil,fireAt=0,
        }
        m.turrets[#m.turrets+1]=t
        m:registerPart(body,t,"turret")
    end

    -- 4. Anchor Harpoon Launcher seated flush on static Tier 3 rear bridge (Z = 4730).
    m.harpoonPos=at(m,0,-1820,4865)
    box(0,-1860,4765,240,220,70,"hullDark",true,true)
    m.harpoonBody=box(0,-1860,4875,210,230,150,"rust5",true)
    mesh("gearLarge",-118,-1860,4860,v(0.28,0.28,0.28),{Pitch=0,Yaw=90,Roll=0},false)
    m.harpoonBarrel=box(0,-1670,4885,54,230,54,"pipe",false)
    m.harpoonLamp=box(0,-1740,4920,44,12,22,"amber",false)
    m.harpoon={
        id="harpoon",actor=m.harpoonBody,barrel=m.harpoonBarrel,lamp=m.harpoonLamp,pos=m.harpoonPos,
        hp=120,maxHp=120,beam={},cable={},bolt=nil,stake=nil,
    }
    m:registerPart(m.harpoonBody,m.harpoon,"turret")
    m.stakeActor=box(0,-400,20,55,55,210,"hullDark",true,true)
    m.stakeTip=mesh("beaconMesh",0,-400,125,v(2.4,2.4,2.0),nil,false)

    -- 5. Steam Updraft Vents: real SM_Chimney_01 exhaust stacks seated flush, zero lift/leg obstruction!
    m.vents={}
    local ventCoords={
        {-860,-2140,2045,0},    -- Deck 1 NW corner (clear of West Leg AND West Lift slide lane!)
        {860,-1680,2045,3.2},   -- Deck 1 East corner
        {820,-2120,3210,1.6},   -- Deck 2 East Sponson (seated flush on solid deck!)
    }
    for i,c in ipairs(ventCoords) do
        local nozzle=box(c[1],c[2],c[3]+28,135,135,56,"hullDark",true,true)
        mesh("chimney",c[1],c[2],c[3]+12,v(2.6,2.6,1.6),nil,false)
        local glow=box(c[1],c[2],c[3]+62,92,92,10,"beacon",false,true)
        m.vents[i]={
            localPos=v(c[1],c[2],c[3]+55),pos=at(m,c[1],c[2],c[3]+55),
            nozzle=nozzle,glow=glow,offset=c[4],state="idle",burnAt=0,vfxAt=0,
        }
    end
    m.turretBolts={}
end

function H.clear(m)
    W.destroy(m.searchBeam and m.searchBeam.rope)
    if m.searchBeam then m.searchBeam.rope=nil end
    W.destroy(m.sweepBoom and m.sweepBoom.rope)
    if m.sweepBoom then m.sweepBoom.rope=nil end
    if m.turrets then
        for _,t in ipairs(m.turrets) do W.destroy(t.beam.rope) t.beam.rope=nil end
    end
    if m.harpoon then
        W.destroy(m.harpoon.beam.rope) m.harpoon.beam.rope=nil
        W.destroy(m.harpoon.cable.rope) m.harpoon.cable.rope=nil
        if m.harpoon.bolt then W.destroy(m.harpoon.bolt.rope) m.harpoon.bolt=nil end
    end
    if m.turretBolts then
        for _,b in ipairs(m.turretBolts) do W.destroy(b.rope) end
        m.turretBolts={}
    end
end

function H.reset(m)
    H.clear(m)
    local cfg=m.config or {}
    m.spotted=false
    m.searchYaw,m.searchTimer,m.searchCheckAt=0,0,0
    m.searchTarget=at(m,0,-400,40)
    hide(m.searchMarker,true)
    hide(m.searchLight,false)
    hide(m.searchPool,false)

    m.sweepPhase,m.sweepAge,m.sweepAngle="idle",0,-0.45
    m.sweepHit=false
    m.sweepDetached=false
    hide(m.sweepBeacon,true)
    hide(m.sweepTip,false)
    hide(m.sweepClaw,false)
    hide(m.sweepBand,false)
    hide(m.sweepJib,false)

    local turretHp=cfg.fortified and 130 or 90
    for i,t in ipairs(m.turrets or {}) do
        t.hp,t.maxHp=turretHp,turretHp
        t.lock,t.lockAt,t.fireAt,t.sightAt=nil,0,6.5+i*1.8,0
        if W.valid(t.actor) then t.actor:SetActorHiddenInGame(false) t.actor:SetActorEnableCollision(true) end
        hide(t.barrel,false)
        hide(t.drum,false)
        hide(t.lamp,false)
    end

    if m.harpoon then
        m.harpoon.hp=cfg.fortified and 160 or 120
        m.harpoon.maxHp=m.harpoon.hp
        m.harpoon.phase,m.harpoon.age,m.harpoon.nextAt="idle",0,11.5
        m.harpoon.bolt,m.harpoon.stake=nil,nil
        if W.valid(m.harpoon.actor) then m.harpoon.actor:SetActorHiddenInGame(false) m.harpoon.actor:SetActorEnableCollision(true) end
        hide(m.harpoon.barrel,false)
        hide(m.harpoon.lamp,true)
    end
    if W.valid(m.stakeActor) then
        m.stakeActor:SetActorHiddenInGame(true)
        m.stakeActor:SetActorEnableCollision(false)
    end
    hide(m.stakeTip,true)

    for _,vt in ipairs(m.vents or {}) do
        vt.state,vt.burnAt,vt.vfxAt="idle",0,0
        hide(vt.glow,true)
    end
end

-- Update the Excavation Ram (preserves first-playable beach timing + friendly fire + excavation VFX).
function H.tickRam(p,m,q,pos,dt,runState)
    local phase,t=m.phase,m.age
    local function change(name) m.phase,m.age=name,0 end
    local rate=m.power or 1
    local scanWait=math.max(1.2,2.2/math.max(1,rate*0.85))
    if phase=="scan" then
        local blend=1-math.exp(-dt*(5*math.min(1.4,rate)))
        m.x=m.x+(math.min(1050,math.max(-330,q.X))-m.x)*blend
        m.y=m.y+(math.min(650,math.max(-800,q.Y))-m.y)*blend
        if t>=scanWait and q.Z<950 and math.abs(q.X-m.x)<280 and math.abs(q.Y-m.y)<280 then
            local floor=W.hit(p,at(m,m.x,m.y,700),at(m,m.x,m.y,-600))
            if floor then
                m.floor=floor.Z-m.origin.Z
                W.fxAt(p,"ring",at(m,m.x,m.y,m.z),0.48,0.86,"lock")
                W.fxAt(p,"horn",at(m,m.x,m.y,m.z),0.95,0.65,"ram_horn")
                change("lock")
            end
        end
    elseif phase=="lock" then
        if t>=1.05 then
            change("strike")
            W.fxAt(p,"air",at(m,m.x,m.y,m.z),0.65,0.75,"strike")
        end
    elseif phase=="strike" then
        m.z=3200+(m.floor+355-3200)*clamp(t/0.36)^2
        if t>=0.36 then
            change("buried")
            local impactPos=at(m,m.x,m.y,m.floor+60)
            W.fxAt(p,"coil",impactPos,0.58,0.88,"impact")
            W.fxAt(p,"impactLarge",impactPos,0.85,0.72,"ram_slam")
            W.dust(p,m,impactPos,3)
            W.vfx(p,"excavate",impactPos,1.5)
            W.vfx(p,"wallBreak",impactPos,1.1)
            if runState and len(add(pos,impactPos,-1))<2600 then
                runState.dip=math.max(runState.dip or 0,2.8)
            end
            H.strikeDefenders(p,m,at(m,m.x,m.y,m.floor+90),340,380,260,1150)
            if m.beachConduit and m.beachConduit.hp>0 and (m.x-380)^2+(m.y+740)^2<340^2 then
                m:damageSubsystem(p,m.beachConduit,100,"ram_self")
            end
            if (q.X-m.x)^2+(q.Y-m.y)^2<280^2 and math.abs(q.Z-m.floor)<390 then
                local away=unit(v(q.X-m.x,q.Y-m.y,0))
                if len(away)<0.1 then away=v(0,1,0) end
                hurtPlayer(p,m,pos,at(m,m.x,m.y,m.floor),40,add(v(0,0,620),away,1020),1)
            end
        end
    elseif phase=="buried" then
        if t>=1.45 then
            m.startX,m.startY=m.x,m.y
            change("haul")
            W.fxAt(p,"skim",at(m,m.x,m.y,m.z),0.52,0.48,"ram_haul")
            W.vfx(p,"fallingDirt",at(m,m.x,m.y,m.floor+180),1.2)
        end
    elseif phase=="haul" then
        local u=ease(t/1.85)
        m.z=m.floor+355+(2845-m.floor)*u
        m.x,m.y=m.startX*(1-u),m.startY+(-970-m.startY)*u
        if t>=1.85 then change("recover") end
    elseif phase=="recover" and t>=math.max(0.85,1.55/math.max(1,rate*0.8)) then
        change("scan")
    end
end

-- Tracking Searchlight: real UE5 SpotLight + subtle translucent godray shaft (zero blinding white tube).
function H.tickSearchlight(p,m,pos,dt)
    local alive=m.subsystems.tracker and m.subsystems.tracker.hp>0 and m.stage~="collapse" and m.stage~="escaped"
    if not alive then
        m.spotted=false
        if m.searchBeam and W.valid(m.searchBeam.rope) then
            W.destroy(m.searchBeam.rope) m.searchBeam.rope=nil
        end
        hide(m.searchMarker,true)
        hide(m.searchLight,true)
        hide(m.searchPool,true)
        return
    end
    m.searchTimer=m.searchTimer+dt*(m.power or 1)
    if m.time>=(m.searchCheckAt or 0) then
        m.searchCheckAt=m.time+0.18
        local d=len(add(pos,m.searchHub,-1))
        m.searchLos=d<7600 and not W.hit(p,m.searchHub,pos)
    end
    local desired
    if m.searchLos then
        desired=pos
    else
        local sx=math.sin(m.searchTimer*0.72)*1250
        local sy=-950+math.cos(m.searchTimer*0.51)*850
        desired=at(m,sx,sy,m.searchTimer%6<3 and 100 or 2060)
    end
    local blend=1-math.exp(-dt*(m.searchLos and 2.6 or 1.4)*(m.power or 1))
    m.searchTarget=add(m.searchTarget,add(desired,m.searchTarget,-1),blend)
    local toPlayer=len(add(pos,m.searchTarget,-1))
    local wasSpotted=m.spotted
    m.spotted=m.searchLos and toPlayer<520
    if m.spotted and not wasSpotted then
        W.fxAt(p,"mechTrack",m.searchHub,1.15,0.52,"search_lock")
    end
    local rot=aimRot(m.searchHub,m.searchTarget)
    if W.valid(m.searchHood) and m.searchHood.K2_SetActorLocationAndRotation then
        m.searchHood:K2_SetActorLocationAndRotation(m.searchHub,rot,false,{},false)
    end
    if W.valid(m.searchLight) then
        hide(m.searchLight,false)
        if m.searchLight.K2_SetActorLocationAndRotation then
            m.searchLight:K2_SetActorLocationAndRotation(m.searchHub,rot,false,{},false)
        end
        local c=m.searchLight.SpotLightComponent or m.searchLight.PointLightComponent
        if W.valid(c) and c.SetLightColor then
            c:SetLightColor(m.spotted and {R=1,G=0.22,B=0.06,A=1} or {R=1,G=0.86,B=0.58,A=1},false)
        end
    end
    -- Subtle translucent godray shaft (MI_FakeGodray_01) instead of blinding white block.
    W.line(p,m.searchBeam,m.searchHub,m.searchTarget,m.spotted and 18 or 12,"godray")
    place(m.searchMarker,add(m.searchTarget,v(0,0,10)),m.searchTimer*35)
    hide(m.searchMarker,not m.spotted)
    if W.valid(m.searchPool) then
        hide(m.searchPool,false)
        place(m.searchPool,add(m.searchTarget,v(0,0,160)))
        local c=m.searchPool.PointLightComponent
        if W.valid(c) and c.SetLightColor then
            c:SetLightColor(m.spotted and {R=1,G=0.22,B=0.06,A=1} or {R=1,G=0.82,B=0.48,A=1},false)
        end
    end
end

-- Sweeping Crane Arm: lattice truss jib sweeping clear of East Tier 2; grappleable & damages defenders.
function H.tickSweeper(p,m,q,pos,dt)
    if m.sweepDetached or m.stage=="collapse" or m.stage=="escaped" or (m.subsystems.core and m.subsystems.core.hp<=0) then
        hide(m.sweepBeacon,true)
        return
    end
    local rate=(m.power or 1)*(m.hp<=0 and 0.68 or 1)
    m.sweepAge=m.sweepAge+dt*rate
    local radius=1280
    local function setPhase(name) m.sweepPhase,m.sweepAge=name,0 end
    if m.sweepPhase=="idle" then
        m.sweepAngle=-0.45+0.12*math.sin(m.time*0.9)
        if m.sweepAge>=4.6 and q.Z>1200 and q.Z<3850 and q.X>-600 and q.Y>-2500 and q.Y<400 then
            setPhase("windup")
            m.sweepHit=false
            W.fxAt(p,"gear",m.sweepPivot,0.82,0.68,"sweep_warn")
            W.fxAt(p,"horn",m.sweepPivot,1.18,0.52,"sweep_horn")
        end
    elseif m.sweepPhase=="windup" then
        local u=ease(m.sweepAge/1.15)
        m.sweepAngle=-0.45-0.38*u
        if m.sweepAge>=1.15 then
            setPhase("sweep")
            W.fxAt(p,"air",m.sweepPivot,0.55,0.82,"sweep_go")
        end
    elseif m.sweepPhase=="sweep" then
        local u=ease(m.sweepAge/1.35)
        m.sweepAngle=-0.83+2.25*u
        local tipWorld=add(m.sweepPivot,v(-math.sin(m.sweepAngle)*radius,math.cos(m.sweepAngle)*radius,0))
        for _,frac in ipairs({0.55,0.80,1.0}) do
            local pt=add(m.sweepPivot,add(tipWorld,m.sweepPivot,-1),frac)
            if not m.sweepHit and len(add(pos,pt,-1))<235 then
                m.sweepHit=true
                local tangent=unit(v(-math.cos(m.sweepAngle),-math.sin(m.sweepAngle),0))
                hurtPlayer(p,m,pos,pt,28,add(v(0,0,510),tangent,1180),1)
                W.fxAt(p,"impactLarge",pt,1.1,0.75,"sweep_hit")
            end
            H.strikeDefenders(p,m,pt,245,220,180,1250)
        end
        if m.sweepAge>=1.35 then setPhase("recover") end
    elseif m.sweepPhase=="recover" then
        local u=ease(m.sweepAge/1.9)
        m.sweepAngle=1.42*(1-u)-0.45*u
        if m.sweepAge>=1.9 then setPhase("idle") end
    end
    local tipPos=add(m.sweepPivot,v(-math.sin(m.sweepAngle)*radius,math.cos(m.sweepAngle)*radius,0))
    local yawDeg=math.deg(m.sweepAngle)
    place(m.sweepTip,tipPos,yawDeg)
    place(m.sweepClaw,add(tipPos,v(0,0,-75)),yawDeg)
    place(m.sweepBand,add(tipPos,v(0,0,18)),yawDeg)
    -- Aim the SM_ElectricalTower_01 lattice truss along the crane boom!
    local dir=unit(add(tipPos,m.sweepPivot,-1))
    local boomYaw=math.deg(math.atan(dir.Y,dir.X))
    place(m.sweepJib,m.sweepPivot,boomYaw,-90,0)
    W.line(p,m.sweepBoom,m.sweepPivot,tipPos,28,"hullDark")
    local flash=m.sweepPhase=="windup" and (m.sweepAge%0.26<0.15) or m.sweepPhase=="sweep"
    hide(m.sweepBeacon,not flash)
end

-- Twin Mounted Turrets + shared bolt simulation (thin tasteful laser threads).
function H.tickTurrets(p,m,pos,dt)
    local active=m.stage~="collapse" and m.stage~="escaped"
    local tracked=m.subsystems.tracker and m.subsystems.tracker.hp>0
    local cadence=(m.power or 1)*(tracked and 1 or 0.58)*(m.spotted and 1.25 or 1)
    for _,t in ipairs(m.turrets or {}) do
        if not active or t.hp<=0 then
            if W.valid(t.beam.rope) then W.destroy(t.beam.rope) t.beam.rope=nil end
            hide(t.lamp,true)
            hide(t.barrel,t.hp<=0)
        else
            if m.time>=(t.sightAt or 0) then
                t.sightAt=m.time+0.24
                local d=len(add(pos,t.pos,-1))
                t.canSee=d<7400 and not W.hit(p,t.pos,pos,t.actor)
            end
            if t.lock then
                local wall=W.hit(p,t.pos,t.lock,t.actor)
                local rot=aimRot(t.pos,t.lock)
                if W.valid(t.barrel) and t.barrel.K2_SetActorLocationAndRotation then
                    local dir=unit(add(t.lock,t.pos,-1))
                    t.barrel:K2_SetActorLocationAndRotation(add(t.pos,dir,105),rot,false,{},false)
                end
                W.line(p,t.beam,t.pos,wall or t.lock,m.time>t.fireAt-0.2 and 2.4 or 1.2,"amber")
                if m.time>=t.fireAt then
                    W.destroy(t.beam.rope) t.beam.rope=nil
                    if not wall then
                        local dir=unit(add(t.lock,t.pos,-1))
                        m.turretBolts[#m.turretBolts+1]={
                            pos=add(t.pos,dir,120),source=t.pos,dir=dir,owner=t.actor,
                            speed=2600,amount=11,width=12,material="amber",expire=m.time+3.0,
                        }
                        W.fxAt(p,"air",t.pos,1.25,0.42,"turret_"..t.id)
                    end
                    t.lock=nil
                    t.fireAt=m.time+(2.9/cadence)
                end
            elseif t.canSee and m.time>=t.fireAt then
                local vel=p.CharacterMovement.Velocity
                local lead=tracked and (m.spotted and 0.24 or 0.14) or 0.03
                t.lock=add(pos,vel,lead)
                t.fireAt=m.time+(tracked and 0.85 or 1.25)/math.min(1.4,cadence)
                W.fxAt(p,"ring",t.pos,1.55,0.32,"tlock_"..t.id)
            end
        end
    end
    local cap=p.CapsuleComponent
    local half,rad=cap:GetScaledCapsuleHalfHeight(),cap:GetScaledCapsuleRadius()
    local Pit=require("pitcombat")
    for i=#m.turretBolts,1,-1 do
        local b=m.turretBolts[i]
        local nextPos=add(b.pos,b.dir,dt*b.speed)
        local wall=W.hit(p,b.pos,nextPos,W.valid(b.owner) and b.owner or nil)
        local travel=len(add(wall or nextPos,b.pos,-1))
        local hit=Pit.contact(b.pos,b.dir,travel,pos,half,rad)
        if hit then
            hurtPlayer(p,m,pos,b.source,b.amount,b.impulse,0)
            if b.onHit then b.onHit(p,m,pos) end
        elseif wall and b.onWall then
            b.onWall(p,m,wall)
        end
        if hit or wall or m.time>b.expire then
            W.destroy(b.rope)
            table.remove(m.turretBolts,i)
        else
            W.line(p,b,add(nextPos,b.dir,-105),nextPos,b.width or 12,b.material or "amber")
            b.pos=nextPos
        end
    end
end

-- Anchor Harpoon Launcher: grounded on Tier 3 rear bridge, embeds grappleable anchor stake.
function H.tickHarpoon(p,m,pos,dt)
    local h=m.harpoon
    if not h then return end
    local active=m.stage~="collapse" and m.stage~="escaped" and h.hp>0
    if h.stake then
        if m.time>=h.stake.expire or not active then
            h.stake=nil
            W.destroy(h.cable.rope) h.cable.rope=nil
            if W.valid(m.stakeActor) then
                m.stakeActor:SetActorHiddenInGame(true)
                m.stakeActor:SetActorEnableCollision(false)
            end
            hide(m.stakeTip,true)
        else
            W.line(p,h.cable,h.pos,h.stake.pos,8,"cable")
        end
    end
    if not active then
        W.destroy(h.beam.rope) h.beam.rope=nil
        hide(h.lamp,true)
        hide(h.barrel,h.hp<=0)
        return
    end
    local tracked=m.subsystems.tracker and m.subsystems.tracker.hp>0
    local rate=(m.power or 1)*(tracked and 1 or 0.55)
    h.age=h.age+dt*rate
    if h.phase=="idle" then
        hide(h.lamp,true)
        if m.time>=(h.nextAt or 0) and len(add(pos,h.pos,-1))<7200 and not W.hit(p,h.pos,pos,h.actor) then
            h.phase,h.age="lock",0
            local vel=p.CharacterMovement.Velocity
            h.aim=add(pos,vel,tracked and 0.22 or 0.04)
            W.fxAt(p,"horn",h.pos,1.35,0.58,"harp_warn")
        end
    elseif h.phase=="lock" then
        hide(h.lamp,h.age%0.22>=0.13)
        local wall=W.hit(p,h.pos,h.aim,h.actor)
        W.line(p,h.beam,h.pos,wall or h.aim,h.age>0.85 and 2.5 or 1.3,"amber")
        if h.age>=1.25 then
            W.destroy(h.beam.rope) h.beam.rope=nil
            h.phase,h.age="idle",0
            h.nextAt=m.time+(tracked and 7.2 or 11.5)/math.min(1.5,m.power or 1)
            local dir=unit(add(h.aim,h.pos,-1))
            local pullBack=add(v(0,0,360),unit(add(h.pos,pos,-1)),880)
            W.fxAt(p,"missileFire",h.pos,1.15,0.68,"harp_fire")
            m.turretBolts[#m.turretBolts+1]={
                pos=add(h.pos,dir,150),source=h.pos,dir=dir,owner=h.actor,
                speed=3000,amount=16,width=16,material="amber",impulse=pullBack,expire=m.time+2.8,
                onHit=function(pl,mach,hitPos)
                    W.fxAt(pl,"impactLarge",hitPos,1.3,0.7,"harp_hit")
                end,
                onWall=function(pl,mach,wallPos)
                    H.strikeDefenders(pl,mach,wallPos,200,220,160,850)
                    h.stake={pos=wallPos,expire=mach.time+7.5}
                    place(mach.stakeActor,add(wallPos,v(0,0,75)))
                    place(mach.stakeTip,add(wallPos,v(0,0,175)))
                    if W.valid(mach.stakeActor) then
                        mach.stakeActor:SetActorHiddenInGame(false)
                        mach.stakeActor:SetActorEnableCollision(true)
                    end
                    hide(mach.stakeTip,false)
                    W.fxAt(pl,"impactLarge",wallPos,0.95,0.62,"harp_embed")
                    W.vfx(pl,"sparks",wallPos,1.1)
                end,
            }
        end
    end
end

-- Steam Vents: Cascade smoke/steam plumes (ZERO solid white W.line poles!), periodic updrafts,
-- permanently open in high-lift mode once cooling is broken.
function H.tickVents(p,m,pos,dt,ground)
    local vented=m.subsystems.cooling and m.subsystems.cooling.hp<=0
    local collapsing=m.stage=="collapse"
    for i,vt in ipairs(m.vents or {}) do
        local active,warn
        if vented or collapsing then
            active,warn=true,false
        else
            local cyc=(m.time+vt.offset)%8.4
            warn=cyc>=4.5 and cyc<5.6
            active=cyc>=5.6
        end
        if warn and vt.state~="warn" then
            vt.state="warn"
            W.fxAt(p,"hiss",vt.pos,1.25,0.52,"vent_warn_"..i)
            W.vfx(p,"steam",add(vt.pos,v(0,0,35)),0.75)
        elseif active and vt.state~="erupt" then
            vt.state="erupt"
            W.fxAt(p,"hiss",vt.pos,0.78,0.72,"vent_go_"..i)
        elseif not warn and not active then
            vt.state="idle"
        end
        hide(vt.glow,not (warn or active))
        if active then
            if m.time>=(vt.vfxAt or 0) then
                vt.vfxAt=m.time+0.44
                W.vfx(p,"steam",add(vt.pos,v(0,0,60)),vented and 1.7 or 1.3)
                W.vfx(p,"dustWide",add(vt.pos,v(0,0,460)),vented and 1.6 or 1.2)
            end
            local height=vented and 1780 or 1420
            local d=add(pos,vt.pos,-1)
            local horiz=d.X*d.X+d.Y*d.Y
            if horiz<195*195 and d.Z>-60 and d.Z<height then
                local vel=W.copy(p.CharacterMovement.Velocity)
                local boost=vented and 1480 or 1240
                if not ground or vel.Z>120 or d.Z>135 or vented then
                    p.CharacterMovement:SetMovementMode(3,0)
                    vel.Z=math.max(vel.Z,boost)
                    p.CharacterMovement.Velocity=vel
                elseif m.time>=vt.burnAt then
                    vt.burnAt=m.time+0.85
                    hurtPlayer(p,m,pos,vt.pos,8,v(vel.X,vel.Y,860),0)
                end
            end
        end
    end
end

function H.tick(p,m,q,pos,dt,ground,runState)
    H.tickRam(p,m,q,pos,dt,runState)
    H.tickSearchlight(p,m,pos,dt)
    H.tickSweeper(p,m,q,pos,dt)
    H.tickTurrets(p,m,pos,dt)
    H.tickHarpoon(p,m,pos,dt)
    H.tickVents(p,m,pos,dt,ground)
end

return H
