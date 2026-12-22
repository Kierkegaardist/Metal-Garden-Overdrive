-- Overdrive: The Colossus (M5) — Colossal Environmental Attacks, Friendly-Fire
-- Physics Interactions & Volumetric Lighting / Atmosphere Pass.
-- All geometry stays hull-local relative to hullRoot (dorsal deck Z = 0, +X fore)
-- and leaves both validated M4 beach-to-Crown routes unobstructed.
local W=require("world")
local L=require("colossus_loco")
local E=require("encounters")
local Crane=require("colossus_crane")
local Vents=require("colossus_vents")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local H={}

H.ACTOR_BUDGET=48
H.MOVER_BUDGET=4

-- Cold light looks for you. Hot light (the Eye, steam, furnaces) hurts you.
local COLD_SEARCH={R=0.80,G=0.90,B=1.0,A=1}
H.SPOT_RADIUS=720      -- the pool on the deck is exactly the detection radius
local PURGE_WARM={R=1.0,G=0.45,B=0.12,A=1}
local PURGE_HOT={R=1.0,G=0.18,B=0.04,A=1}

local function clamp(x,a,b) return math.max(a or 0,math.min(b or 1,x)) end
local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
-- What you cannot see must not stop you.
local function show(a,on) hide(a,not on) enableCol(a,on) end
local function aimRot(from,to)
    local d=add(to,from,-1)
    return {
        Yaw=math.deg(math.atan(d.Y,d.X)),
        Pitch=math.deg(math.atan(d.Z,math.sqrt(d.X*d.X+d.Y*d.Y))),
        Roll=0,
    }
end

local function hurtPlayer(p,m,pos,source,amount,impulse,kind)
    if m and m.impervious then return false end
    local tools=p and p.BP_PlayerTools
    if not tools or (tools["Current Player Health"] or 0)<=0 then return false end
    local scaled=amount*((m and m.damageTakenMult) or 1.0)
    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-scaled)
    if m and m.stats then m.stats.damageTaken=(m.stats.damageTaken or 0)+scaled end
    if tools["Play Damage Visual Effects"] then
        pcall(tools["Play Damage Visual Effects"],tools,pos,source,kind or 1)
    end
    if impulse and p.CharacterMovement then
        p.CharacterMovement:SetMovementMode(3,0)
        p.CharacterMovement.Velocity=impulse
    end
    return true
end

-- Colossus-scale strikes (footfalls, sweeping cranes, flak, steam purges, dropped cargo)
-- crush or launch enemy defenders caught in the blast radius and credit friendly kills.
function H.strikeDefenders(p,m,center,radius,height,dmg,push,source)
    local st=E.state and E.state()
    if not st or not st.enemies then return 0 end
    local hits=0
    local r2=radius*radius
    for _,e in ipairs(st.enemies) do
        local a=e.actor
        if not e.dead and W.valid(a) and not a["Is Dead?"] then
            local ep=W.copy(a:K2_GetActorLocation())
            local d=add(ep,center,-1)
            if d.X*d.X+d.Y*d.Y<=r2 and math.abs(d.Z)<=height then
                local away=unit(v(d.X,d.Y,0))
                if len(away)<0.1 then away=v(1,0,0) end
                if a["Take Damage"] then
                    pcall(a["Take Damage"],a,dmg,ep,center,2,a.Mesh,false,false,true)
                end
                if W.valid(a) and a["Is Dead?"] then
                    if m and m.stats then
                        m.stats.friendlyKills=(m.stats.friendlyKills or 0)+1
                    end
                elseif W.valid(a) and a.LaunchCharacter and push then
                    pcall(a.LaunchCharacter,a,add(v(0,0,540),away,push),true,true)
                end
                hits=hits+1
            end
        end
    end
    return hits
end

-- When the solid plate fails, two torn halves spring apart. Their
-- permanent curl stays below step height and does not catch the capsule.
local function setSplit(pl,age)
    local u=clamp(age/.23)
    local load=1-(1-u)^3
    local ring=math.sin(age*17)*math.exp(-5.4*age)
    for _,leaf in ipairs(pl.leaves) do
        local k=leaf.side
        local angle=(k>0 and 3.8 or 2.4)*load+9*ring
        local rise=180*math.sin(math.rad(angle))
        local c=leaf.actor.StaticMeshComponent
        if c and c.K2_SetRelativeLocation then
            c:K2_SetRelativeLocation(add(pl.off,v(k*(188+23*load+17*ring),0,4+rise)),false,{},true)
            c:K2_SetRelativeRotation({Pitch=-k*angle,Yaw=0,Roll=0},false,{},true)
        end
    end
end

-- Crack a hull armor plate (from dropped cargo, baited crane/steam blast, or heavy fire).
function H.crackPlate(p,m,plate,source,wp)
    if not plate or plate.cracked then return false end
    plate.cracked=true
    plate.hp=0
    hide(plate.actor,true)
    enableCol(plate.actor,false)
    hide(plate.vent,false)
    plate.splitAt=m.time
    setSplit(plate,0)
    for _,leaf in ipairs(plate.leaves) do show(leaf.actor,true) end
    if plate.info then plate.info.hp=0 plate.info.revision=(plate.info.revision or 0)+1 end
    local pos=wp or m:getDeckPoint(plate.off)
    W.vfx(p,"wallBreak",pos,1.8)
    W.vfx(p,"mechDmg",pos,1.6)
    W.fxAt(p,"explosion",pos,0.78,0.85,"plate_crack_"..plate.id)
    if m.stats then m.stats.platesCracked=(m.stats.platesCracked or 0)+1 end
    print("[Colossus] hull plating cracked: ",plate.id," via ",source or "weapon","\n")
    return true
end

-- Detonate a hull-attached volatile furnace fuel canister (shoot or grapple-yank):
-- wipes defenders, cracks nearby hull plates, blows open covers/pins, splashes Warden, and chains!
function H.detonateOrdnance(p,m,ord,source,wp)
    if not ord or ord.detonated then return false end
    ord.detonated=true
    if ord.info then
        ord.info.hp=0
        ord.info.revision=(ord.info.revision or 0)+1
    end
    hide(ord.actor,true)
    enableCol(ord.actor,false)
    local pos=wp or m:getDeckPoint(ord.off)
    local radius=1450
    W.vfx(p,"megaBoom",pos,2.2)
    W.vfx(p,"mechBoom",pos,1.8)
    W.vfx(p,"sparks",pos,2.0)
    W.fxAt(p,"explosion",pos,0.88,0.94,"ord_boom_"..ord.id)
    local hits=H.strikeDefenders(p,m,pos,radius,750,340,1450,"ordnance")
    if m.stats then
        m.stats.ordnanceDetonated=(m.stats.ordnanceDetonated or 0)+1
        m.stats.ordnanceHits=(m.stats.ordnanceHits or 0)+hits
    end
    -- Crack adjacent hull armor plates.
    for _,pl in ipairs((m.hazards and m.hazards.plates) or {}) do
        if not pl.cracked and len(add(m:getDeckPoint(pl.off),pos,-1))<=radius then
            H.crackPlate(p,m,pl,"ordnance",pos)
        end
    end
    -- Blow open adjacent fortress system covers/pins and splash core damage.
    local dm=m.dismantle
    if dm then
        local Dismantle=require("colossus_dismantle")
        for _,sys in ipairs(dm.systems or {}) do
            if not sys.destroyed and len(add(m:getDeckPoint(sys.off),pos,-1))<=radius then
                if not sys.coverOpen then Dismantle.openCover(p,m,sys,"ordnance") end
                if sys.coreInfo and sys.coreInfo.hp>0 then
                    Dismantle.hit(p,m,sys.coreInfo,95*((m.damageDealtMult) or 1.0),"ordnance",pos,0)
                end
            end
        end
    end
    -- Splash Iron Warden if within blast radius.
    if m.warden and m.warden.alive then
        local Warden=require("colossus_warden")
        Warden.splash(p,m,pos,radius,220,"ordnance")
    end
    -- Chain-detonate any neighboring canisters within radius.
    for _,other in ipairs((m.hazards and m.hazards.ordnance) or {}) do
        if not other.detonated and len(add(m:getDeckPoint(other.off),pos,-1))<=radius then
            H.detonateOrdnance(p,m,other,"chain")
        end
    end
    print("[Colossus] volatile deck ordnance detonated: ",ord.id," via ",source or "weapon"," hits=",hits,"\n")
    return true
end

-- Trigger a suspended Zone 3 crane cargo drop onto the deck below (crushes defenders + cracks plating).
function H.dropCargo(p,m,cargo,source)
    if not cargo or cargo.dropped then return false end
    cargo.dropped=true
    cargo.falling=true
    cargo.fallT=0
    if cargo.pinInfo then
        cargo.pinInfo.hp=0
        cargo.pinInfo.revision=(cargo.pinInfo.revision or 0)+1
    end
    hide(cargo.pin,true)
    enableCol(cargo.pin,false)
    local wp=m:getDeckPoint(cargo.pinOff)
    W.vfx(p,"sparks",wp,1.4)
    W.fxAt(p,"ring",wp,1.2,0.72,"cargo_pin_"..cargo.id)
    W.fxAt(p,"creak",wp,0.75,0.78,"cargo_drop_"..cargo.id)
    print("[Colossus] fortress cargo dropped: ",cargo.id," via ",source or "pin","\n")
    return true
end

-- Seismic footfall shockwave: called on each Colossus foot touchdown.
function H.onFootfall(p,m,wp,pos,runState)
    if not wp then return end
    local shockRadius=2800
    local crushRadius=1250
    -- Friendly-fire shockwave against any defenders near the footpad / seabed.
    H.strikeDefenders(p,m,add(wp,v(0,0,120)),shockRadius,720,240,1250,"footfall")
    if pos then
        local d=add(pos,wp,-1)
        local horiz=math.sqrt(d.X*d.X+d.Y*d.Y)
        if horiz<shockRadius and math.abs(d.Z)<520 then
            local away=unit(v(d.X,d.Y,0))
            if len(away)<0.1 then away=v(1,0,0) end
            local scale=1-clamp(horiz/shockRadius)
            local dmg=horiz<crushRadius and 32 or math.floor(10+14*scale)
            local push=650+750*scale
            hurtPlayer(p,m,pos,wp,dmg,add(v(0,0,460+260*scale),away,push),1)
            if m.stats then m.stats.shockwaves=(m.stats.shockwaves or 0)+1 end
        end
    end
end

function H.build(m,p,keep,fixed)
    local hp,hr=m:getHullFrame()
    local hz={
        cranes={},
        searchlights={},
        purges={},
        cargos={},
        plates={},
        ordnance={},
        flaks={},
        smokestacks={
            {off=v(-1828, 1701,9860),scale=8.2},
            {off=v(-2164,-2898,9065),scale=7.4},
        },
        sternVents={
            v(-9250,-1240,-760),
            v(-9250,    0,-580),
            v(-9250, 1240,-760),
        },
        ribs={v(4000,-3200,-900),v(4000,3200,-900),v(0,-3200,-900),v(0,3200,-900)},
        smokeAt=0,
        sternAt=0.35,
        emberAt=0,
        spotted=false,
        actorCount=0,
    }
    m.hazards=hz
    m.stats=m.stats or {friendlyKills=0,platesCracked=0,damageTaken=0,shockwaves=0,garrisonsDestroyed=0}

    local function countActor(a)
        hz.actorCount=hz.actorCount+1
        return a
    end

    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local function at(x,y,z) return v(s*x,s*y,z) end

        -- 1. Quay crane and its drum (colossus_crane.lua).
        hz.cranes[#hz.cranes+1]=Crane.build(m,p,s,tag,keep,fixed,countActor)

        -- 2. Suspended Fortress Cargo Pod + Shootable Retaining Pin + Crackable Hull Armor Plate.
        -- The aft Crown stair crosses this bay at Z=1410. Hang the
        -- aft clevis under the slab, clear of the stair collision.
        local startOff=at(4000,1400,s==1 and 1450 or 1135)
        -- Local mesh floor is -54.5 cm. Seat it on the split steel at Z=378.
        local landOff=at(4000,1400,484)
        local cargoWp=L.localToWorld(startOff,hp,hr)
        local cargoActor=countActor(W.mesh and keep(W.mesh(p,"cargoPod",cargoWp,v(2.15,1.65,1.95),hr,true))
            or fixed(startOff,v(460,460,320),"metalPatina","cargo"..tag))
        if W.mesh and W.valid(cargoActor) then
            if cargoActor.K2_AttachToActor then cargoActor:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false) end
            m:registerActor(cargoActor,"cargo"..tag,true,startOff)
        end
        local pinOff=at(4000,s==1 and 1590 or 1650,startOff.Z+188)
        countActor(fixed(at(4000,1510,startOff.Z+248),v(112,314,100),"metalBeam"))
        local pinActor=countActor(fixed(pinOff,v(110,110,120),"oxide","cargo_pin"..tag))
        local pinInfo=m.tracked[pinActor:GetAddress()]
        pinInfo.hp=35
        pinInfo.maxHp=35
        pinInfo.kind="cargo_pin"

        -- Hull armor plate seated on the crane yard deck directly beneath the suspended cargo pod.
        local plateOff=at(4000,1400,358)
        local plateActor=countActor(fixed(plateOff,v(760,760,36),"cementDark","hull_plate"..tag))
        local plateInfo=m.tracked[plateActor:GetAddress()]
        plateInfo.hp=180
        plateInfo.maxHp=180
        plateInfo.kind="hull_plate"
        local ventGlow=countActor(fixed(at(4000,1400,352),v(25,670,14),"amber"))
        local leaves={}
        for _,k in ipairs({-1,1}) do
            local leaf=countActor(fixed(add(plateOff,v(k*188,0,4)),v(376,760,26),"metalAged"))
            show(leaf,false)
            leaves[#leaves+1]={actor=leaf,side=k}
            countActor(fixed(at(4000+k*364,1400,378),v(30,754,6),"stripes"))
        end
        hide(ventGlow,true)

        local plate={
            id="plate"..tag,side=s,off=plateOff,actor=plateActor,vent=ventGlow,
            leaves=leaves,info=plateInfo,hp=180,maxHp=180,cracked=false,smokeAt=0,
        }
        plateInfo.obj=plate
        hz.plates[#hz.plates+1]=plate

        local cargo={
            id="cargo"..tag,side=s,startOff=startOff,landOff=landOff,pinOff=pinOff,
            actor=cargoActor,pin=pinActor,pinInfo=pinInfo,plate=plate,
            dropped=false,falling=false,fallT=0,
        }
        pinInfo.obj=cargo
        hz.cargos[#hz.cargos+1]=cargo

        -- 3. Steam duct and its three deck lids (colossus_vents.lua).
        hz.purges[#hz.purges+1]=Vents.build(m,p,s,tag,keep,fixed,countActor)

        -- 4. Colossal Volumetric Searchlight (real SpotLight + translucent godray shaft),
        --    seated flush high on each Zone 4 switchback tower inner iron pier (x=+-3000, y=+-2160, z=7200).
        local hubOff=at(3000,2160,7200)
        local hubWp=L.localToWorld(hubOff,hp,hr)
        local spot=countActor(keep(W.spot(p,hubWp,hr,COLD_SEARCH,26000,16000,16,6)))
        if W.valid(spot) and spot.SpotLightComponent and spot.SpotLightComponent.SetVolumetricScatteringIntensity then
            pcall(spot.SpotLightComponent.SetVolumetricScatteringIntensity,spot.SpotLightComponent,1.4)
        end
        if W.valid(spot) and spot.SpotLightComponent and spot.SpotLightComponent.SetIntensityUnits then
            spot.SpotLightComponent:SetIntensityUnits(1) -- candelas
            spot.SpotLightComponent:SetCastShadows(true) -- a dark patch is a real hiding place
        end
        local hood=countActor(fixed(hubOff,v(260,260,220),"metalBlack"))
        local shell=hood and hood.StaticMeshComponent
        if W.valid(shell) and shell.SetCastShadow then shell:SetCastShadow(false) end
        hz.searchlights[#hz.searchlights+1]={
            id="search"..tag,side=s,hubOff=hubOff,light=spot,hood=hood,
            target=L.localToWorld(at(3800,400,400),hp,hr),
            los=false,spotted=false,checkAt=0,flakAt=6.0+(s==1 and 0 or 3.0),
        }

        -- 5. M9 Interactive Volatile Furnace Fuel Canisters (3 per side = 6 total, 0 extra movers).
        local ordSpecs={
            {id="ord_yard"..tag,  off=at(3850, 450,455)},
            {id="ord_ruins"..tag, off=at(5200,-1350,905)},
            {id="ord_quay"..tag,  off=at(1920,3010,455)},
        }
        for _,ospec in ipairs(ordSpecs) do
            local can=countActor(fixed(ospec.off,v(130,130,210),"oxide",ospec.id,nil,true))
            local oInfo=m.tracked[can:GetAddress()]
            oInfo.hp=30
            oInfo.maxHp=30
            oInfo.kind="ordnance"
            oInfo.rippable=true
            local ord={id=ospec.id,side=s,off=ospec.off,actor=can,info=oInfo,detonated=false}
            oInfo.obj=ord
            hz.ordnance[#hz.ordnance+1]=ord
        end
    end
end

function H.move(m,hp,hr,teleport,place)
    local hz=m.hazards
    if not hz then return 0 end
    local moved=0
    for _,cr in ipairs(hz.cranes) do
        moved=moved+Crane.move(cr,hp,hr,teleport,place)
    end
    for _,sl in ipairs(hz.searchlights) do
        local hub=L.localToWorld(sl.hubOff,hp,hr)
        sl.hubWorld=hub
        local rot=aimRot(hub,sl.target or add(hub,v(0,0,-2000)))
        place(sl.light,hub,rot,teleport)
        moved=moved+1
    end
    return moved
end

function H.reset(m)
    local hz=m.hazards
    if not hz then return end
    hz.spotted=false
    hz.smokeAt=0
    hz.smokeSeeded=false
    hz.sternAt=0.35
    hz.emberAt=0
    for _,f in ipairs(hz.flaks) do
    end
    hz.flaks={}
    for _,cr in ipairs(hz.cranes) do
        Crane.reset(cr)
    end
    for _,sl in ipairs(hz.searchlights) do
        sl.los=false
        sl.spotted=false
        sl.checkAt=0
        sl.flakAt=6.0+(sl.side==1 and 0 or 3.0)
    end
    for _,pg in ipairs(hz.purges) do
        Vents.reset(pg)
    end
    for _,cg in ipairs(hz.cargos) do
        cg.dropped=false
        cg.falling=false
        cg.fallT=0
        cg.bounce,cg.struck,cg.restOff=nil,nil,nil
        if cg.pinInfo then cg.pinInfo.hp=cg.pinInfo.maxHp end
        hide(cg.pin,false)
        enableCol(cg.pin,true)
        local hp,hr=m:getHullFrame()
        if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
            cg.actor:K2_SetActorLocationAndRotation(L.localToWorld(cg.startOff,hp,hr),hr,false,{},true)
        end
    end
    for _,pl in ipairs(hz.plates) do
        pl.splitAt=nil
        for _,leaf in ipairs(pl.leaves) do show(leaf.actor,false) end
        pl.cracked=false
        pl.hp=pl.maxHp
        pl.smokeAt=0
        if pl.info then pl.info.hp=pl.maxHp end
        hide(pl.actor,false)
        enableCol(pl.actor,true)
        hide(pl.vent,true)
    end
    for _,ord in ipairs(hz.ordnance or {}) do
        ord.detonated=false
        if ord.info then ord.info.hp=ord.info.maxHp ord.info.ripProgress=0 end
        hide(ord.actor,false)
        enableCol(ord.actor,true)
    end
    if m.stats then
        m.stats.friendlyKills=0
        m.stats.platesCracked=0
        m.stats.damageTaken=0
        m.stats.shockwaves=0
        m.stats.garrisonsDestroyed=0
        m.stats.ordnanceDetonated=0
        m.stats.ordnanceHits=0
        m.stats.slams=0
        m.stats.reelKicks=0
        m.stats.overchargeShots=0
        m.stats.wardenDefeated=false
    end
end

function H.clear(m)
    local hz=m.hazards
    if not hz then return end
    for _,sl in ipairs(hz.searchlights) do
    end
    for _,f in ipairs(hz.flaks) do
    end
    hz.flaks={}
    m.hazards=nil
end

local function claim(m,kind,source)
    return require("colossus_boss").claim(m,kind,source)
end

local function tickCranes(m,p,pos,q,dt)
    local dm=m.dismantle
    local driveDown=dm and dm.byId and dm.byId.drive and dm.byId.drive.destroyed
    local rate=(driveDown and 0.65 or 1.0)*(dm and dm.crownExposed and 1.25 or 1.0)
    for _,cr in ipairs(m.hazards.cranes) do
        Crane.tick(m,p,cr,pos,q,dt*rate,claim,hurtPlayer,H)
    end
end

local function tickSearchlightsAndFlak(m,p,pos,dt,runState)
    local hz=m.hazards
    local dm=m.dismantle
    local trackDown=dm and dm.byId and dm.byId.tracking and dm.byId.tracking.destroyed
    local overclock=dm and dm.crownExposed
    local hp,hr=m:getHullFrame()
    local anySpotted=false
    -- The lights go back to sweeping while the Eye has the bow.
    local yield=require("colossus_boss").eyeTurn(m)
    for _,sl in ipairs(hz.searchlights) do
        if trackDown and sl.side==1 then
            sl.los=false
            sl.spotted=false
            if W.valid(sl.light) and sl.light.SpotLightComponent and sl.light.SpotLightComponent.SetIntensity then
                sl.light.SpotLightComponent:SetIntensity(0)
            end
        else
            local hub=sl.hubWorld or L.localToWorld(sl.hubOff,hp,hr)
            if pos and m.time>=(sl.checkAt or 0) then
                sl.checkAt=m.time+(trackDown and 0.36 or 0.22)
                local d=len(add(pos,hub,-1))
                -- The lamp is bolted into its own tower.
                local route=m.zone4 and m.zone4.routes[sl.side]
                sl.los=d<24000 and not W.hit(p,hub,pos,route and route.tower)
            end
            -- The deck lights take their bearings from the Lantern.
            if yield or m.lantern and m.lantern.phase=="dark" then sl.los=false end
            -- A shell in the air pins the light to where it will land.
            local held
            for _,f in ipairs(hz.flaks) do if f.light==sl then held=f end end
            local desired
            if held then
                desired=held.target
            elseif sl.los and pos then
                desired=pos
            else
                local sweepRate=(overclock and 0.85 or 0.55)*(trackDown and 0.65 or 1.0)
                local sweep=m.time*sweepRate+sl.side*1.5
                desired=L.localToWorld(v(sl.side*(3200+math.sin(sweep)*2200),sl.side*(600+math.cos(sweep*0.7)*1800),450),hp,hr)
            end
            local blend=1-math.exp(-dt*(held and 14 or sl.los and (overclock and 3.2 or 2.4) or 1.2))
            sl.target=sl.target and add(sl.target,add(desired,sl.target,-1),blend) or desired
            local wasSpotted=sl.spotted
            sl.spotted=sl.los and pos~=nil and len(add(pos,sl.target,-1))<H.SPOT_RADIUS
            if sl.spotted then anySpotted=true end
            if sl.spotted and not wasSpotted then
                W.fxAt(p,"mechTrack",hub,1.05,0.58,"col_search_"..sl.id)
            end
            if W.valid(sl.light) and sl.light.SpotLightComponent then
                local c=sl.light.SpotLightComponent
                local reach=len(add(sl.target,hub,-1))
                -- Same brightness on the deck at any range. A held pool burns
                -- brighter as the shell comes down.
                local lux=held and 5+11*(held.age/held.fuse)^2
                    or sl.spotted and 5 or (overclock and 3.5 or 2.5)
                if c.SetIntensity then c:SetIntensity((m.wake and m.wake<3.5 and 0 or lux)*(reach/100)^2) end
                if c.SetOuterConeAngle then
                    local cone=math.deg(math.atan(H.SPOT_RADIUS/math.max(reach,H.SPOT_RADIUS)))
                    c:SetOuterConeAngle(cone)
                    c:SetInnerConeAngle(cone*0.8)
                end
            end
            -- Overhead flak barrage when spotlight holds lock.
            if sl.spotted and pos and m.time>=sl.flakAt and require("colossus_boss").claim(m,"flak",sl) then
                local cd=(overclock and 3.1 or 4.8)*(trackDown and 1.45 or 1.0)
                sl.flakAt=m.time+cd
                local aim=W.copy(pos)
                W.fxAt(p,"alarm",hub,0.88,0.62,"flak_warn_"..sl.id)
                W.fxAt(p,"missileFire",hub,0.75,0.65,"flak_fire_"..sl.id)
                hz.flaks[#hz.flaks+1]={
                    hub=hub,target=aim,fuse=overclock and 0.95 or 1.15,age=0,light=sl,
                }
            end
        end
    end
    hz.spotted=anySpotted

    for i=#hz.flaks,1,-1 do
        local f=hz.flaks[i]
        f.age=f.age+dt
        if f.age>=f.fuse then
            W.vfx(p,"mechBoom",f.target,1.8)
            W.vfx(p,"sparks",f.target,1.5)
            W.fxAt(p,"distantCannon",f.target,0.85,0.88,"flak_cannon")
            W.fxAt(p,"explosion",f.target,0.86,0.78,"flak_boom")
            H.strikeDefenders(p,m,f.target,680,460,180,1050,"flak")
            if pos then
                local d=add(pos,f.target,-1)
                local dist=len(d)
                if dist<560 then
                    local away=unit(v(d.X,d.Y,0))
                    if len(away)<0.1 then away=v(1,0,0) end
                    hurtPlayer(p,m,pos,f.target,22,add(v(0,0,340),away,520),1)
                end
                if runState and dist<4200 then
                    runState.dip=math.max(runState.dip or 0,(1-dist/4200)*2.4)
                end
            end
            table.remove(hz.flaks,i)
        end
    end
end

local function tickPurges(m,p,pos,q,dt)
    local dm=m.dismantle
    local coolDown=dm and dm.byId and dm.byId.cooling and dm.byId.cooling.destroyed
    for _,pg in ipairs(m.hazards.purges) do
        Vents.tick(m,p,pg,pos,q,dt,coolDown and pg.side==1,claim,hurtPlayer,H)
    end
end

local function tickCargoAndPlates(m,p,pos,dt,runState)
    local hz=m.hazards
    local hp,hr=m:getHullFrame()
    for _,cg in ipairs(hz.cargos) do
        if cg.falling then
            cg.fallT=cg.fallT+dt
            local u=clamp(cg.fallT/math.sqrt(2*(cg.startOff.Z-cg.landOff.Z)/1225))
            -- A shoulder under the hoist takes the first impact. The pod
            -- glances toward the outboard edge, then crushes the deck.
            if u>=.42 and not cg.struck then
                cg.struck=true
                local w=m.warden
                if w and w.alive and W.valid(w.actor) then
                    local center=m:getDeckPoint(cg.startOff)
                    if require("colossus_warden").splash(p,m,center,590,240,"cargo_drop") then
                        cg.restOff=add(cg.landOff,v(-110*cg.side,200*cg.side,0))
                        W.vfx(p,"sparks",add(center,v(0,0,-200)),1.6)
                    end
                end
            end
            local curOff=add(cg.startOff,add(cg.landOff,cg.startOff,-1),u*u)
            if cg.restOff then curOff=add(curOff,add(cg.restOff,cg.landOff,-1),clamp((u-.42)/.58)) end
            local wp=L.localToWorld(curOff,hp,hr)
            if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
                local tilt=math.sin(math.pi*u)*cg.side
                if cg.restOff then tilt=tilt+2*cg.side*math.sin(math.pi*clamp((u-.42)/.58)) end
                local rot=L.composeRot(hr,{Pitch=4*tilt,Yaw=6*tilt,Roll=-3*tilt})
                cg.actor:K2_SetActorLocationAndRotation(wp,rot,false,{},false)
            end
            if u>=1 then
                cg.falling=false
                cg.bounce=m.time
                W.vfx(p,"dustWide",wp,3.4)
                W.vfx(p,"wallBreak",wp,1.8)
                W.fxAt(p,"impactLarge",wp,0.68,0.92,"cargo_slam_"..cg.id)
                H.strikeDefenders(p,m,wp,950,480,320,1350,"cargo_drop")
                if cg.plate and not cg.plate.cracked then
                    H.crackPlate(p,m,cg.plate,"cargo_drop",wp)
                end
                if pos and len(add(pos,wp,-1))<480 then
                    hurtPlayer(p,m,pos,wp,24,v(0,0,580),1)
                end
                if runState and pos and len(add(pos,wp,-1))<5000 then
                    runState.dip=math.max(runState.dip or 0,3.2)
                end
            end
        elseif cg.bounce then
            local t=m.time-cg.bounce
            if t>=.85 then t=0 cg.bounce=nil end
            -- Rock about alternate edges as the suspension load comes off.
            local a=math.sin(21*t)*math.exp(-6*t)
            local q=add(cg.restOff or cg.landOff,v(0,0,24*math.abs(a)))
            local rot=L.composeRot(hr,{Pitch=cg.plate.side*8*a,Yaw=0,Roll=0})
            if W.valid(cg.actor) and cg.actor.K2_SetActorLocationAndRotation then
                cg.actor:K2_SetActorLocationAndRotation(L.localToWorld(q,hp,hr),rot,false,{},false)
            end
        end
    end
    for _,pl in ipairs(hz.plates) do
        if pl.splitAt then
            local age=m.time-pl.splitAt
            if age>=1.15 then age=4 pl.splitAt=nil end
            setSplit(pl,age)
        end
        if pl.cracked and m.time>=(pl.smokeAt or 0) then
            pl.smokeAt=m.time+1.4
            local wp=m:getDeckPoint(pl.off)
            W.vfx(p,"smoke",add(wp,v(0,0,60)),1.35)
            W.vfx(p,"sparks",add(wp,v(0,0,40)),0.9)
        end
    end
end

local function tickAtmosphere(m,p,dt)
    local hz=m.hazards
    -- Dramatic rising dark smoke plumes from the triple soaring Crown Cathedral smokestacks.
    -- Seed stacked puffs on first tick so full billowing columns are immediately visible from beach spawn!
    local columns=m.life and #m.life.stacks>0
    if not columns and m.time>=(hz.smokeAt or 0) then
        local firstBurst=not hz.smokeSeeded
        hz.smokeSeeded=true
        hz.smokeAt=m.time+0.68
        for _,st in ipairs(hz.smokestacks) do
            local off=st.off or st
            local sc=st.scale or 6.5
            local wp=m:getDeckPoint(off)
            W.vfx(p,"smoke",wp,sc)
            W.vfx(p,"steam",add(wp,v(0,0,460)),sc*0.58)
            if firstBurst then
                W.vfx(p,"smoke",add(wp,v(0,0,780)),sc*1.12)
                W.vfx(p,"smoke",add(wp,v(0,0,1520)),sc*1.22)
            end
        end
    end
    -- Rhythmic pressurized steam venting from the 3 lathe-sculpted Stern reactor exhaust cones.
    if hz.sternVents and m.time>=(hz.sternAt or 0) then
        hz.sternAt=m.time+1.10
        for _,off in ipairs(hz.sternVents) do
            W.vfx(p,"steam",m:getDeckPoint(off),3.4)
        end
    end
    -- Subtle furnace ember sparks drifting from the louvered hull ribs.
    if m.time>=(hz.emberAt or 0) then
        hz.emberAt=m.time+2.2
        local idx=(math.floor(m.time)%#hz.ribs)+1
        W.vfx(p,"sparks",m:getDeckPoint(hz.ribs[idx]),1.1)
    end
    -- Gentle breathing furnace glow on interior hull PointLights (zero whiteout).
    if m.furnaceLights then
        local purging=false
        for _,pg in ipairs(hz.purges) do
            if pg.phase=="telegraph" or pg.phase=="purge" then purging=true break end
        end
        local pulse=0.88+0.14*math.sin(m.time*(purging and 5.2 or 1.4))
        local atmScale=1.0
        if m.atmosphere and m.atmosphere.phase then
            local Atm=require("colossus_atmosphere")
            local pSpec=Atm.PHASES[m.atmosphere.phase]
            if pSpec and pSpec.furnaceScale then atmScale=pSpec.furnaceScale end
        end
        for _,fl in ipairs(m.furnaceLights) do
            if W.valid(fl.actor) and fl.actor.PointLightComponent then
                local c=fl.actor.PointLightComponent
                if c.SetIntensity then c:SetIntensity(fl.baseInt*pulse*atmScale*(m.power or 1)) end
                if fl.warm and c.SetLightColor then
                    c:SetLightColor(purging and PURGE_HOT or PURGE_WARM,false)
                end
            end
        end
    end
end

function H.cancelAttacks(m)
    local hz=m.hazards
    if not hz then return end
    if m.lantern then require("colossus_lantern").cancel(m) end
    if m.shake then require("colossus_shake").cancel(m) end
    for _,cr in ipairs(hz.cranes) do Crane.cancel(cr) end
    for _,pg in ipairs(hz.purges) do Vents.cancel(pg) end
    for i=#hz.flaks,1,-1 do
        W.destroy(hz.flaks[i].beam and hz.flaks[i].beam.rope)
        table.remove(hz.flaks,i)
    end
end

function H.tick(m,p,pos,dt,runState)
    local hz=m.hazards
    if not hz or dt<=0 then return end
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        -- Shut off searchlight beams & flak lines cleanly during Great Collapse.
        for _,sl in ipairs(hz.searchlights or {}) do
            sl.spotted=false
            if W.valid(sl.light) and sl.light.SpotLightComponent and sl.light.SpotLightComponent.SetIntensity then
                sl.light.SpotLightComponent:SetIntensity(0)
            end
        end
        H.cancelAttacks(m)
        hz.spotted=false
        return
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local power=(m.config and m.config.power) or 1.0
    tickCranes(m,p,pos,q,dt*power)
    tickSearchlightsAndFlak(m,p,pos,dt*power,runState)
    tickPurges(m,p,pos,q,dt*power)
    tickCargoAndPlates(m,p,pos,dt,runState)
    tickAtmosphere(m,p,dt)
end

-- Impervious mode: keep the cranes swaying and the deck atmosphere alive,
-- with no crane swings at the player, searchlights, flak, purges or falling cargo.
function H.tickScenery(m,p,pos,dt)
    if not m.hazards or dt<=0 then return end
    -- No player position: the cranes never see you, so they only idle-sway.
    tickCranes(m,p,nil,nil,dt)
    tickAtmosphere(m,p,dt)
end

return H
