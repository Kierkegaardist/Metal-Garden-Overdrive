-- Overdrive: The Colossus (M6) — Multi-Stage Non-Linear Fortress Dismantling,
-- Grapple-Ripped Armor Covers, Retaining Pins, Permanent Battle Damage & Exposed Crown Finale.
-- All actors attach natively to hullRoot (0 extra moving roots) and sit clear of both M4 routes.
local W=require("world")
local L=require("colossus_loco")
local Collapse=require("colossus_collapse")
local v,add=W.v,W.add

local D={}

D.ACTOR_BUDGET=26
D.RIP_TIME=0.65

-- While the hunt is on, the four systems, their covers, pins and lamps are scenery. Nothing
-- opens them, nothing breaks them and they do not ask to be shot (hq/plans/the-hunt.md, 5).
local function scenery(m) return m.hunt~=nil and not m.hunt.all end

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end

-- Four non-linear fortress systems (destroy in any order):
--   tracking : Zone 3 fore ruin terrace flank -> disables fore searchlight & slows flak
--   cooling  : Zone 3 fore quay inboard flank -> disables fore steam purge & overheats furnaces
--   hoist    : Zone 3 aft ruin terrace flank  -> cuts dorsal garrison reinforcements
--   drive    : Zone 3 aft quay inboard flank  -> cripples stride speed (0.55x) & slows cranes
local SYSTEM_SPECS={
    {
        id="tracking",name="Tracking Observatory",
        off=v(5400,-1650,1060),coreSize=v(340,340,380),
        coverOff=v(5400,-1420,1060),coverSize=v(380,65,420),
        protect="rip",hp=180,coverHp=120,
        listPitch=0.4,listRoll=1.6,
    },
    {
        id="cooling",name="Cooling Furnaces",
        off=v(2350,3030,560),coreSize=v(400,320,360),
        coverOff=v(2350,2820,560),coverSize=v(440,60,380),
        pinOff=v(2350,2750,790),pinSize=v(120,120,120),
        protect="pin",hp=200,pinHp=40,
        listPitch=-0.6,listRoll=-1.6,
    },
    {
        id="hoist",name="Garrison Hoists",
        off=v(-5400,1650,1060),coreSize=v(340,340,380),
        coverOff=v(-5400,1420,1060),coverSize=v(380,65,420),
        protect="rip",hp=180,coverHp=120,
        listPitch=-1.2,listRoll=-1.2,
    },
    {
        id="drive",name="Drive Turbines",
        off=v(-2350,-3030,560),coreSize=v(400,320,360),
        coverOff=v(-2350,-2820,560),coverSize=v(440,60,380),
        pinOff=v(-2350,-2750,790),pinSize=v(120,120,120),
        protect="pin",hp=220,pinHp=40,
        listPitch=1.1,listRoll=1.3,
    },
}

function D.build(m,p,fixed)
    local dm={
        systems={},
        byId={},
        order={},
        splits={},
        broken=0,
        overdrive=1.0,
        crownExposed=false,
        crownDestroyed=false,
        shutters={},
        crownCore=nil,
        actorCount=0,
    }
    m.dismantle=dm
    m.stats=m.stats or {
        friendlyKills=0,platesCracked=0,damageTaken=0,shockwaves=0,
        garrisonsDestroyed=0,pinsSnapped=0,coversRipped=0,pierceHits=0,legsCrippled=0,
    }

    local function count(a)
        dm.actorCount=dm.actorCount+1
        return a
    end

    -- Cooling and Drive are the two ribs of Act 2 (colossus_ribs.lua hangs them in the hull sides). Same
    -- actors, same count: a heart for the drum, a knee lock for the pin, a torn rib for the cradle.
    -- Tracking is the heart of Act 3 (colossus_sight.lua hangs it on the rear tower), without a latch.
    local function part(key,off,size,mat,role,yaw)
        local rot={Pitch=0,Yaw=yaw,Roll=0}
        local hp,hr=m:getHullFrame()
        local boxes=m.proxyCount or 0
        local a=count(m.spawnPart(key,m:getDeckPoint(off),L.composeRot(hr,rot),size,mat,true))
        m:attachToHull(a,off,rot)
        m:registerActor(a,role,true,off,rot)
        return a,(m.proxyCount or 0)==boxes
    end
    for _,spec in ipairs(SYSTEM_SPECS) do
        local rib=spec.protect=="pin"
        local gold=rib or spec.id=="tracking"
        local yaw=spec.off.Y<0 and 90 or -90
        local real={}
        local core
        if gold then core,real.core=part("heart",spec.off,spec.coreSize,"oxide","sys_"..spec.id,yaw)
        else core=count(fixed(spec.off,spec.coreSize,"oxide","sys_"..spec.id)) end
        local coreInfo=m.tracked[core:GetAddress()]
        coreInfo.hp=spec.hp
        coreInfo.maxHp=spec.hp
        coreInfo.kind="sys_core"

        local cover=count(fixed(spec.coverOff,spec.coverSize,"cementDark","cover_"..spec.id))
        local coverInfo=m.tracked[cover:GetAddress()]
        coverInfo.hp=spec.coverHp or 140
        coverInfo.maxHp=coverInfo.hp
        coverInfo.kind="sys_cover"
        coverInfo.rippable=spec.protect=="rip"

        local pin,pinInfo=nil,nil
        if spec.pinOff then
            pin,real.pin=part("legLock",spec.pinOff,spec.pinSize,"yellow","pin_"..spec.id,0)
            pinInfo=m.tracked[pin:GetAddress()]
            pinInfo.hp=spec.pinHp or 40
            pinInfo.maxHp=pinInfo.hp
            pinInfo.kind="sys_pin"
        end

        local beacon,frame
        if m.frameKit then
            local hp,hr=m:getHullFrame()
            local rot={Yaw=spec.off.Y<0 and 90 or -90,Pitch=0,Roll=0}
            local boxes=m.proxyCount or 0
            frame=count(m.spawnPart(gold and "ribframe" or "frame",m:getDeckPoint(spec.off),L.composeRot(hr,rot),nil,"iron"))
            real.frame=(m.proxyCount or 0)==boxes
            m:attachToHull(frame,spec.off,rot)
            m:registerActor(frame,"frame_"..spec.id,true,spec.off,rot)
            if not gold then frame:SetActorScale3D(v(math.abs(spec.coverOff.Y-spec.off.Y)/230,spec.coverSize.X/380,
                (spec.off.Z-(spec.pinOff and 350 or 800))/260)) end
        else
            beacon=count(fixed(add(spec.off,v(0,0,260)),v(120,120,120),"beacon"))
        end

        local sys={
            id=spec.id,name=spec.name,spec=spec,off=spec.off,
            core=core,coreInfo=coreInfo,
            cover=cover,coverInfo=coverInfo,coverOpen=false,ripProgress=0,
            pin=pin,pinInfo=pinInfo,pinSnapped=false,
            beacon=beacon,
            frame=frame,real=real,       -- real: which of them are the cooked parts, not stand-in boxes
            hp=spec.hp,maxHp=spec.hp,destroyed=false,
            vfxAt=0,
        }
        coreInfo.obj=sys
        coverInfo.obj=sys
        if pinInfo then pinInfo.obj=sys end
        dm.systems[#dm.systems+1]=sys
        dm.byId[spec.id]=sys
    end

    -- Zone 4 Crown Citadel Finale: 2 blast shutters shielding the exposed Crown Core at summit spire.
    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local shOff=v(-400+s*340,-700,7450)
        local sh=count(fixed(shOff,v(120,660,720),"cementDark","crown_shutter"..tag))
        dm.shutters[#dm.shutters+1]={id="shutter"..tag,off=shOff,actor=sh,open=false}
    end
    local coreOff=v(-400,-700,7450)
    local crownActor=count(fixed(coreOff,v(440,440,560),"amber","crown_core"))
    local crownInfo=m.tracked[crownActor:GetAddress()]
    crownInfo.hp=360
    crownInfo.maxHp=360
    crownInfo.kind="crown_core"
    local crownObj={
        id="crown_core",off=coreOff,actor=crownActor,info=crownInfo,
        hp=360,maxHp=360,destroyed=false,vfxAt=0,
    }
    crownInfo.obj=crownObj
    dm.crownCore=crownObj
    hide(crownActor,true)
    enableCol(crownActor,false)
end

local function updateHullDamageState(m)
    local dm=m.dismantle
    if not dm then return end
    local pitch,roll=0,0
    for _,sys in ipairs(dm.systems) do
        if sys.destroyed then
            pitch=pitch+(sys.spec.listPitch or 0)
            roll=roll+(sys.spec.listRoll or 0)
        end
    end
    if dm.crownExposed then
        pitch=pitch-1.6
        roll=roll+1.8
    end
    L.setList(m.loco,pitch,roll)
    local driveDown=dm.byId.drive and dm.byId.drive.destroyed
    local baseStride=(m.config and m.config.strideScale) or 1.0
    local speedScale=driveDown and 0.55 or (baseStride*(1.0-0.08*dm.broken))
    L.setSpeedScale(m.loco,speedScale)
    dm.overdrive=((m.config and m.config.power) or 1.0)+0.15*dm.broken+(dm.crownExposed and 0.25 or 0)
end

-- Local +X is the service face. Move the actual door about the
-- outboard hinge, so the grapple rides the deflecting steel.
local function doorPose(sys,angle)
    local spec=sys.spec
    local yaw=spec.off.Y<0 and 90 or -90
    local rad=math.rad(angle)
    local arm=spec.coverSize.X/2
    local off=L.localToWorld(v(arm*math.sin(rad),arm*(1-math.cos(rad)),0),spec.coverOff,{Yaw=yaw})
    local c=sys.cover.StaticMeshComponent
    c:K2_SetRelativeLocation(off,false,{},true)
    c:K2_SetRelativeRotation({Pitch=0,Yaw=yaw+angle,Roll=0},false,{},true)
    sys.angle=angle
end

local function drumPose(sys,travel)
    local c=sys.core.StaticMeshComponent
    local side=sys.off.Y<0 and 1 or -1
    c:K2_SetRelativeLocation(add(sys.off,v(0,-side*travel,0)),false,{},true)
    c:K2_SetRelativeRotation({Pitch=0,Yaw=side*90,Roll=travel*0.8},false,{},true)
end

local function actuate(m,sys)
    if not m.serviceKit then return end
    local angle=0
    if sys.openAt then
        local t=math.max(0,m.time-sys.openAt)/sys.duration
        local u=math.min(1,t)
        local travel=u*u*(3-2*u)
        local tail=math.max(0,t-1)
        angle=sys.fromAngle+(156-sys.fromAngle)*travel+15*math.sin(5*tail)*math.exp(-3.6*tail)
        if t>=3 then angle=156 sys.openAt=nil enableCol(sys.cover,true) end -- at rest it is a door again
    elseif sys.coverOpen then
        angle=156
    else
        local pull=math.min(1,sys.ripProgress/D.RIP_TIME)
        angle=17*pull*pull
        if sys.rattle then
            local t=m.time-sys.rattle
            angle=angle-sys.force*math.sin(31*t)*math.exp(-10*t)
            if t>.55 then sys.rattle=nil end
        end
    end
    if angle~=(sys.angle or 0) then doorPose(sys,angle) end
    if sys.stroke and not sys.destroyed then
        local t=m.time-sys.stroke
        if t>=.85 then
            sys.stroke=nil
            drumPose(sys,0)
        else
            drumPose(sys,sys.kick*math.sin(17*t)*math.exp(-6*t))
        end
    end
end

function D.openCover(p,m,sys,source)
    if not sys or sys.coverOpen or scenery(m) then return false end
    sys.coverOpen=true
    sys.ripProgress=D.RIP_TIME
    if sys.coverInfo then
        sys.coverInfo.hp=0
        sys.coverInfo.revision=(sys.coverInfo.revision or 0)+1
    end
    if m.serviceKit then
        sys.openAt=m.time
        sys.fromAngle=sys.angle or 0
        sys.duration=source=="grapple" and .39 or .32
    else
        hide(sys.cover,true)
    end
    enableCol(sys.cover,false)
    if sys.pin and not sys.pinSnapped then
        sys.pinSnapped=true
        if sys.pinInfo then
            sys.pinInfo.hp=0
            sys.pinInfo.revision=(sys.pinInfo.revision or 0)+1
        end
        hide(sys.pin,true)
        enableCol(sys.pin,false)
    end
    local wp=m:getDeckPoint(sys.spec.coverOff)
    W.vfx(p,"wallBreak",wp,1.5)
    W.vfx(p,"sparks",wp,1.4)
    W.fxAt(p,"impactLarge",wp,0.92,0.82,"cover_open_"..sys.id)
    if source=="grapple" and m.stats then
        m.stats.coversRipped=(m.stats.coversRipped or 0)+1
    elseif source=="pin" and m.stats then
        m.stats.pinsSnapped=(m.stats.pinsSnapped or 0)+1
    end
    print("[Colossus] armor cover opened: ",sys.id," via ",source or "weapon","\n")
    return true
end

function D.exposeCrown(p,m)
    local dm=m.dismantle
    if not dm or dm.crownExposed or scenery(m) then return false end
    dm.crownExposed=true
    for _,sh in ipairs(dm.shutters) do
        sh.open=true
        hide(sh.actor,true)
        enableCol(sh.actor,false)
        W.vfx(p,"wallBreak",m:getDeckPoint(sh.off),2.2)
    end
    if dm.crownCore then
        hide(dm.crownCore.actor,false)
        enableCol(dm.crownCore.actor,true)
    end
    local wp=m:getDeckPoint(dm.crownCore.off)
    W.vfx(p,"megaBoom",wp,2.4)
    W.fxAt(p,"foghorn2",wp,0.64,1.0,"crown_expose_horn")
    W.fxAt(p,"heavyDoor",wp,0.68,0.92,"crown_expose_shutter")
    if not require("colossus_boss").phrase(m) then W.fxAt(p,"bell",m:toWorld(m.loco.bellHinge),0.62,0.92,"crown_expose_bell") end
    L.stagger(m.loco,2.6,-3.2,3.4)
    updateHullDamageState(m)
    if m.announce then m:announce("CROWN CITADEL EXPOSED — DETONATE THE CORE!",4.5) end
    print("[Colossus] CROWN CITADEL EXPOSED — shutters sheared open, surviving systems overclocked\n")
    return true
end

local SYSTEM_EFFECTS={
    tracking="FORE SEARCHLIGHT BLINDED!",
    cooling="STEAM PURGE RUPTURED!",
    hoist="AFT REINFORCEMENTS CUT!",
    drive="TITAN STRIDE CRIPPLED!",
}

function D.destroySystem(p,m,sys,source)
    local dm=m.dismantle
    if not dm or not sys or sys.destroyed or scenery(m) then return false end
    sys.destroyed=true
    sys.hp=0
    if sys.coreInfo then
        sys.coreInfo.hp=0
        sys.coreInfo.revision=(sys.coreInfo.revision or 0)+1
    end
    if not sys.coverOpen then D.openCover(p,m,sys,"breach") end
    hide(sys.core,true)
    enableCol(sys.core,false)
    hide(sys.beacon,true)
    enableCol(sys.beacon,false)
    dm.broken=dm.broken+1
    dm.order[#dm.order+1]=sys.id
    dm.splits=dm.splits or {}
    dm.splits[sys.id]=m.time or 0
    local wp=m:getDeckPoint(sys.off)
    W.vfx(p,"mechBoom",wp,2.6)
    W.vfx(p,"wallBreak",wp,2.0)
    W.fxAt(p,"explosion",wp,0.68,0.95,"sys_boom_"..sys.id)
    W.fxAt(p,"stoneShake",wp,0.72,0.86,"sys_groan_"..sys.id)
    if not require("colossus_boss").phrase(m) then W.fxAt(p,"bell",m:toWorld(m.loco.bellHinge),0.68,0.82,"sys_bell_"..sys.id) end
    L.stagger(m.loco,2.0,(sys.spec.listPitch or 0)*1.6,(sys.spec.listRoll or 0)*1.6)
    updateHullDamageState(m)
    if m.rewardSiphon then m:rewardSiphon(p,25,"sys_"..sys.id) end
    if m.feedbackHit then m:feedbackHit(p,wp,string.upper(sys.name).." DESTROYED!",0,sys.maxHp,true) end
    if m.announce then
        local fxText=SYSTEM_EFFECTS[sys.id] or ""
        m:announce(string.format("%s DOWN (%d/%d) — %s",string.upper(sys.name),dm.broken,#dm.systems,fxText),4.0)
    end
    print(string.format("[Colossus] system destroyed (%d/4): %s (%s) via %s\n",
        dm.broken,sys.id,sys.name,source or "weapon"))
    if dm.broken>=#dm.systems then
        D.exposeCrown(p,m)
    end
    return true
end

function D.hit(p,m,part,damage,weapon,point,charge)
    local dm=m.dismantle
    if not dm or not part or scenery(m) then return false end
    local coilPiercing=weapon=="coil" and (charge or 0)>=0.45
    local mult=coilPiercing and 1.35 or 1.0

    if part.kind=="sys_pin" then
        local sys=part.obj
        if not sys or sys.pinSnapped then return false end
        part.hp=math.max(0,part.hp-damage)
        local wp=point or m:getDeckPoint(sys.spec.pinOff)
        W.vfx(p,"sparks",wp,1.1)
        W.fxAt(p,"ring",wp,1.35,0.68,"pin_hit_"..sys.id)
        if m.feedbackHit then m:feedbackHit(p,wp,string.upper(sys.id).." PIN",part.hp,part.maxHp,part.hp==0) end
        if part.hp==0 then
            D.openCover(p,m,sys,"pin")
            if m.rewardSiphon then m:rewardSiphon(p,12,"pin_"..sys.id) end
            if m.announce then m:announce(string.upper(sys.name).." EXPOSED — DESTROY CORE!",3.0) end
        end
        return coilPiercing
    elseif part.kind=="sys_cover" then
        local sys=part.obj
        if not sys or sys.coverOpen then return false end
        local wp=point or m:getDeckPoint(sys.spec.coverOff)
        sys.rattle=m.time
        sys.force=math.min(3,damage*.06)
        if coilPiercing then
            -- Charged coil gun pierces straight through armor covers into the core behind!
            part.hp=math.max(0,part.hp-damage*0.85)
            W.vfx(p,"sparks",wp,1.2)
            W.fxAt(p,"blast",wp,1.1,0.65,"cover_pierce_"..sys.id)
            if m.stats then m.stats.pierceHits=(m.stats.pierceHits or 0)+1 end
            if m.feedbackHit then m:feedbackHit(p,wp,string.upper(sys.id).." COVER PIERCED",part.hp,part.maxHp,true) end
            if part.hp==0 then
                D.openCover(p,m,sys,"coil")
                if m.rewardSiphon then m:rewardSiphon(p,12,"cover_"..sys.id) end
            end
            return true
        end
        part.hp=math.max(0,part.hp-damage*0.45)
        W.vfx(p,"sparks",wp,0.75)
        W.fxAt(p,"ring",wp,1.5,0.48,"cover_clang_"..sys.id)
        local hint=sys.spec.protect=="rip" and " (GRAPPLE-RIP!)" or " (SNAP PIN!)"
        if m.feedbackHit then m:feedbackHit(p,wp,string.upper(sys.id).." COVER"..hint,part.hp,part.maxHp,false) end
        if part.hp==0 then
            D.openCover(p,m,sys,weapon)
            if m.rewardSiphon then m:rewardSiphon(p,12,"cover_"..sys.id) end
        end
        return false
    elseif part.kind=="sys_core" then
        local sys=part.obj
        if not sys or sys.destroyed then return false end
        local remaining=sys.stroke and math.max(0,1-(m.time-sys.stroke)*16) or 0
        sys.stroke=m.time
        sys.kick=math.min(42,(sys.kick or 0)*remaining+damage*mult*.58)
        sys.hp=math.max(0,sys.hp-damage*mult)
        part.hp=sys.hp
        local wp=point or m:getDeckPoint(sys.off)
        W.vfx(p,"mechDmg",wp,1.2)
        W.fxAt(p,"mechDamage",wp,0.92,0.72,"core_hit_"..sys.id)
        if m.feedbackHit then m:feedbackHit(p,wp,string.upper(sys.name).." CORE",sys.hp,sys.maxHp,coilPiercing or sys.hp<=0) end
        if sys.hp<=0 then
            D.destroySystem(p,m,sys,weapon)
        end
        return coilPiercing
    elseif part.kind=="crown_core" then
        local core=part.obj
        if not dm.crownExposed or not core or core.destroyed then return false end
        core.hp=math.max(0,core.hp-damage*mult)
        part.hp=core.hp
        local wp=point or m:getDeckPoint(core.off)
        if core.hp>0 and weapon~="bell" and m.zone4 then
            -- Tip away from the shooter, including shots from either stair.
            -- Add momentum to the current rock instead of restarting it.
            local source=m.lastPlayerPos or wp
            local q=L.worldToLocal(source,m:getHullFrame())
            local x,y=q.X-core.off.X,q.Y-core.off.Y
            local radius=math.sqrt(x*x+y*y)
            if radius<1 then x,y,radius=1,0,1 end
            local kick=m.zone4.coreRock or {pitch=0,roll=0,pv=0,rv=0}
            local impulse=math.min(80,damage*mult*0.9)/radius
            kick.pv=kick.pv+x*impulse
            kick.rv=kick.rv-y*impulse
            local limit=math.max(1,math.sqrt(kick.pv^2+kick.rv^2)/88)
            kick.pv,kick.rv=kick.pv/limit,kick.rv/limit
            m.zone4.coreRock=kick
        end
        W.vfx(p,"mechDmg",wp,1.5)
        W.fxAt(p,"mechDamage",wp,0.75,0.85,"crown_hit")
        if m.feedbackHit then m:feedbackHit(p,wp,"CROWN CORE",core.hp,core.maxHp,coilPiercing or core.hp<=0) end
        if core.hp<=0 then
            core.destroyed=true
            dm.crownDestroyed=true
            dm.splits=dm.splits or {}
            dm.splits.crown=m.time or 0
            part.revision=(part.revision or 0)+1
            hide(core.actor,true)
            enableCol(core.actor,false)
            W.vfx(p,"megaBoom",wp,3.5)
            W.vfx(p,"mechBoom",wp,3.0)
            W.fxAt(p,"explosion",wp,0.45,1.0,"crown_detonate")
            W.fxAt(p,"foghorn",wp,0.52,1.0,"crown_death_horn")
            L.stagger(m.loco,4.0,-4.5,5.0)
            print("[Colossus] CROWN CORE DESTROYED — triggering Great Collapse! order=",
                table.concat(dm.order,"->"),"\n")
            Collapse.start(p,m)
        end
        return coilPiercing
    end
    return false
end

-- Emit live grapple-strain sparks, creaking metallic tension audio & HUD rip progress.
local function ripPulse(p,m,info,wp,progress,targetTime,label)
    local u=math.max(0,math.min(1,progress/math.max(0.01,targetTime)))
    local now=m.time or 0
    if now>=(info.ripFxAt or 0) then
        info.ripFxAt=now+0.16
        if wp then
            W.vfx(p,"sparks",wp,0.9+0.6*u)
            W.fxAt(p,"creak",wp,1.05+0.45*u,0.52,"rip_strain_"..(info.role or "part"))
        end
        W.fx(p,"ring",0.95+0.75*u,0.26,"rip_tick",0.12)
        if m.lastRunState then m.lastRunState.dip=math.max(m.lastRunState.dip or 0,0.45+0.6*u) end
    end
    if m.feedbackHit then
        m.targetText=string.format("RIPPING %s %d%%",label,math.floor(u*100+0.5))
        m.targetUntil=now+0.6
    end
end

-- Returns a grapple pull callback for rippable system armor covers, fuel canisters, boiler valves & leg locks.
-- In the hunt only the canisters are left: a knee is broken with guns, under fire.
function D.pullCallback(m,info)
    if not info or scenery(m) and info.kind~="ordnance" then return nil end
    if info.kind=="sys_cover" and info.rippable and info.obj and not info.obj.coverOpen then
        local sys=info.obj
        return function(p,dt,load,reel)
            sys.ripProgress=(sys.ripProgress or 0)+dt*(reel and reel>0 and 1.35 or 1.0)
            local wp=m:getDeckPoint(sys.spec.coverOff)
            ripPulse(p,m,info,wp,sys.ripProgress,D.RIP_TIME,string.upper(sys.id).." COVER")
            if sys.ripProgress>=D.RIP_TIME then
                D.openCover(p,m,sys,"grapple")
                if m.rewardSiphon then m:rewardSiphon(p,15,"rip_"..sys.id) end
                if m.announce then m:announce(string.upper(sys.name).." COVER RIPPED — BLAST CORE!",3.2) end
                return true
            end
            return false
        end
    end
    -- M9 volatile deck ordnance canisters snap & detonate rapidly on grapple-yank!
    if info.kind=="ordnance" and info.rippable and info.obj and not info.obj.detonated then
        local ord=info.obj
        return function(p,dt,load,reel)
            info.ripProgress=(info.ripProgress or 0)+dt*(reel and reel>0 and 1.5 or 1.0)
            ripPulse(p,m,info,m:getDeckPoint(ord.off),info.ripProgress,0.22,"FUEL CANISTER")
            if info.ripProgress>=0.22 then
                local Hazards=require("colossus_hazards")
                Hazards.detonateOrdnance(p,m,ord,"grapple")
                return true
            end
            return false
        end
    end
    -- Interior boiler pressure valve: grapple-rip or shoot inside a breached boiler duct!
    if info.kind=="boiler_valve" and info.obj and not info.obj.valveBlown then
        local b=info.obj
        return function(p,dt,load,reel)
            info.ripProgress=(info.ripProgress or 0)+dt*(reel and reel>0 and 1.4 or 1.0)
            ripPulse(p,m,info,m:getDeckPoint(b.valveOff),info.ripProgress,0.50,"BOILER VALVE")
            if info.ripProgress>=0.50 then
                local Boilers=require("colossus_zone2")
                Boilers.blowValve(p,m,b,"grapple")
                return true
            end
            return false
        end
    end
    -- Leg ankle/knee caps (M4/M6 Walking Mausoleum homage) can also be ripped off with the grapple!
    if not info.kind and info.hp and info.hp>0 and info.shell then
        return function(p,dt,load,reel)
            info.ripProgress=(info.ripProgress or 0)+dt*(reel and reel>0 and 1.35 or 1.0)
            local wp=W.valid(info.actor) and info.actor.K2_GetActorLocation and info.actor:K2_GetActorLocation() or nil
            ripPulse(p,m,info,wp,info.ripProgress,D.RIP_TIME,"LEG LOCK")
            if info.ripProgress>=D.RIP_TIME then
                if m.stats then m.stats.coversRipped=(m.stats.coversRipped or 0)+1 end
                m:hit(p,info.actor,info.hp+10,"grapple")
                return true
            end
            return false
        end
    end
    return nil
end

function D.tick(m,p,dt)
    local dm=m.dismantle
    if not dm or dt<=0 then return end
    local quiet=scenery(m)
    if quiet~=(dm.quiet or false) then
        dm.quiet=quiet
        for _,sys in ipairs(dm.systems) do hide(sys.beacon,quiet or sys.destroyed) end
    end
    for _,sys in ipairs(dm.systems) do
        actuate(m,sys)
        if sys.destroyed then
            if m.time>=(sys.vfxAt or 0) then
                sys.vfxAt=m.time+1.35
                local wp=m:getDeckPoint(sys.off)
                if not m.life or #m.life.wounds==0 then W.vfx(p,"smoke",add(wp,v(0,0,80)),2.0) end
                W.vfx(p,"sparks",add(wp,v(0,0,40)),1.2)
            end
        elseif not quiet and m.stage=="hunt" and m.time>=(sys.flareAt or 0) then
            -- Diegetic spark beacon on intact fortress systems so players can spot them in fog!
            sys.flareAt=m.time+(sys.coverOpen and 1.15 or 2.2)
            local off=sys.coverOpen and sys.off or (sys.spec.pinOff or sys.spec.coverOff)
            W.vfx(p,"sparks",add(m:getDeckPoint(off),v(0,0,60)),sys.coverOpen and 1.35 or 0.95)
        end
    end
    if dm.crownExposed and not dm.crownDestroyed and dm.crownCore and m.time>=(dm.crownCore.vfxAt or 0) then
        dm.crownCore.vfxAt=m.time+1.1
        W.vfx(p,"sparks",m:getDeckPoint(dm.crownCore.off),1.5)
    end
end

function D.reset(m)
    local dm=m.dismantle
    if not dm then return end
    local hpScale=(m.config and m.config.hpScale) or 1.0
    dm.order={}
    dm.splits={}
    dm.broken=0
    dm.overdrive=(m.config and m.config.power) or 1.0
    dm.crownExposed=false
    dm.crownDestroyed=false
    for _,sys in ipairs(dm.systems) do
        local sHp=math.floor(sys.spec.hp*hpScale+0.5)
        local cHp=math.floor((sys.spec.coverHp or 140)*hpScale+0.5)
        local pHp=math.floor((sys.spec.pinHp or 40)*hpScale+0.5)
        sys.maxHp=sHp
        sys.hp=sHp
        sys.destroyed=false
        if m.serviceKit then
            if sys.angle then doorPose(sys,0) end
            if sys.stroke then drumPose(sys,0) end
        end
        sys.openAt,sys.rattle,sys.stroke=nil,nil,nil
        sys.coverOpen=false
        sys.ripProgress=0
        sys.pinSnapped=false
        sys.vfxAt=0
        if sys.coreInfo then sys.coreInfo.hp=sHp sys.coreInfo.maxHp=sHp end
        if sys.coverInfo then sys.coverInfo.hp=cHp sys.coverInfo.maxHp=cHp end
        if sys.pinInfo then sys.pinInfo.hp=pHp sys.pinInfo.maxHp=pHp end
        hide(sys.core,false)
        enableCol(sys.core,true)
        hide(sys.cover,false)
        enableCol(sys.cover,true)
        if sys.pin then
            hide(sys.pin,false)
            enableCol(sys.pin,true)
        end
        hide(sys.beacon,scenery(m))
        enableCol(sys.beacon,true)
    end
    for _,sh in ipairs(dm.shutters) do
        sh.open=false
        hide(sh.actor,false)
        enableCol(sh.actor,true)
    end
    if dm.crownCore then
        local crHp=math.floor(360*hpScale+0.5)
        dm.crownCore.maxHp=crHp
        dm.crownCore.hp=crHp
        dm.crownCore.destroyed=false
        dm.crownCore.vfxAt=0
        if dm.crownCore.info then dm.crownCore.info.hp=crHp dm.crownCore.info.maxHp=crHp end
        hide(dm.crownCore.actor,true)
        enableCol(dm.crownCore.actor,false)
    end
    if m.stats then
        m.stats.pinsSnapped=0
        m.stats.coversRipped=0
        m.stats.pierceHits=0
        m.stats.legsCrippled=0
        m.stats.defendersKilled=0
    end
end

function D.clear(m)
    m.dismantle=nil
end

return D
