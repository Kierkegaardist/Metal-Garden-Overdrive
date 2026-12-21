-- Overdrive: The Colossus — Living Boss Director & Interactive Body Mechanics.
-- Turns the 200 m walking shipyard into an active, escalating 4-Act boss fight with
-- unmistakable 3D diegetic visual tells (readable even with HUD hidden):
--   1. Bow Harbor Eye: glowing furnace iris + intensifying charge orb/light + sweeping laser & ground scorch ring (shoot out to blind + smoking shattered socket).
--   2. Great Bell Toll: keel bell golden flare + synchronized ship furnace-light countdown + contracting deck warning ring (jump/grapple airborne -> expanding shockwave & Overdrive golden aura).
--   3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous billowing 3-fan exhaust plumes & warm turbine glow.
--   4. Swinging Bow Clamshell Grab: glowing lantern & beacon ring on the swinging 42 m bow grapple mount (0 extra moving roots).
--   5. Kinetic Slingshot Boosts & Overheat Rage escalation across Acts I-IV.
local W=require("world")
local L=require("colossus_loco")
local Hazards=require("colossus_hazards")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Boss={}

Boss.BOW_EYE_OFF=v(7550,0,-680)
Boss.BOW_EYE_HP=160
Boss.ACTOR_BUDGET=8

local EYE_IDLE_COL={R=1.0,G=0.45,B=0.08,A=1}
local EYE_CHARGE_COL={R=1.0,G=0.68,B=0.18,A=1}
local EYE_FIRE_COL={R=1.0,G=0.90,B=0.45,A=1}
local BELL_WARN_COL={R=1.0,G=0.62,B=0.12,A=1}
local BELL_TOLL_COL={R=1.0,G=0.92,B=0.48,A=1}
local GRAB_BEACON_COL={R=1.0,G=0.72,B=0.20,A=1}
local STERN_GLOW_COL={R=1.0,G=0.42,B=0.08,A=1}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function setLight(a,intensity,color)
    if not W.valid(a) then return end
    local c=a.PointLightComponent
    if not W.valid(c) then return end
    if c.SetIntensity then pcall(c.SetIntensity,c,intensity) end
    if color and c.SetLightColor then pcall(c.SetLightColor,c,color,false) end
end
local function setScale(a,sc)
    if W.valid(a) and a.SetActorScale3D then a:SetActorScale3D(sc) end
end
local function setRing(p,slot,pos,radius,height,mat)
    if not pos then return end
    if not W.valid(slot.actor) then
        slot.actor=W.box(p,pos,v(radius*2,radius*2,height),mat or "amber",false,true)
    end
    if W.valid(slot.actor) then
        if slot.actor.K2_SetActorLocationAndRotation then
            slot.actor:K2_SetActorLocationAndRotation(pos,{Pitch=0,Yaw=0,Roll=0},false,{},true)
        end
        setScale(slot.actor,v((radius*2)/100,(radius*2)/100,height/100))
    end
end
local function clearSlot(slot)
    if not slot then return end
    if slot.rope then W.destroy(slot.rope) slot.rope=nil end
    if slot.actor then W.destroy(slot.actor) slot.actor=nil end
end

local function hurtPlayer(p,m,pos,source,amount,impulse,kind)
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

function Boss.build(m,p,fixed,linked,keep)
    local hp,hr=m:getHullFrame()
    local b={
        act=1,
        -- 1. Bow Harbor Eye weakpoint (aligned with sculpted prow lens; glowing iris + charge light).
        eyeOff=Boss.BOW_EYE_OFF,
        eyeHp=Boss.BOW_EYE_HP,
        eyeMaxHp=Boss.BOW_EYE_HP,
        eyeBlinded=false,
        eyePhase="idle",
        eyeAge=0,
        eyeCooldown=6.5,
        eyeTarget=nil,
        eyeBeam={},
        eyeAura={},
        eyeRing={},
        eyeBurnAt=0,
        eyeSmokeAt=0,
        eyeGlintAt=0,
        -- 2. Great Bell Toll deck-wide shockwave attack & contracting floor warning ring.
        bellPhase="idle",
        bellAge=0,
        bellCooldown=16.0,
        bellWarnAt=0,
        bellRing={},
        bellBlastAge=nil,
        bellBlastPos=nil,
        -- 3. Stern Exhaust Turbine jetwash plumes & glow.
        sternFxAt=0,
        sternPlumeAt=0,
        -- 4. Overdrive damage window earned from skillful Bell Toll dodges.
        overdriveUntil=0,
        overdriveMult=1.35,
        odFxAt=0,
        -- 5. Swinging bow clamshell grab grapple mount + glowing lantern beacon.
        grabMount=nil,
        grabFxAt=0,
        actorCount=0,
    }
    local function track(a)
        if keep and W.valid(a) then keep(a) end
        if W.valid(a) then b.actorCount=b.actorCount+1 end
        return a
    end
    -- Hidden targetable weakpoint seated directly at the glowing Bow Harbor Lens (0 movers).
    local eyeActor=fixed(Boss.BOW_EYE_OFF,v(360,520,520),"iron","bow_eye",nil,true)
    if W.valid(eyeActor) then
        hide(eyeActor,true)
        local eInfo=m.tracked[eyeActor:GetAddress()]
        if eInfo then
            eInfo.hp=Boss.BOW_EYE_HP
            eInfo.maxHp=Boss.BOW_EYE_HP
            eInfo.kind="bow_eye"
            eInfo.obj=b
            b.eyeInfo=eInfo
        end
        b.eyeActor=eyeActor
        b.actorCount=b.actorCount+1
    end
    -- Visible diegetic Bow Eye furnace iris orb + dedicated furnace light (attached to hullRoot, 0 movers).
    local eyeOrbOff=add(Boss.BOW_EYE_OFF,v(220,0,0))
    local eyeOrb=fixed(eyeOrbOff,v(130,130,130),"beacon",nil,nil,true)
    if W.valid(eyeOrb) then
        b.eyeOrb=eyeOrb
        b.actorCount=b.actorCount+1
    end
    local eyeLightWp=L.localToWorld(add(Boss.BOW_EYE_OFF,v(320,0,0)),hp,hr)
    local eyeLight=track(W.lamp(p,eyeLightWp,EYE_IDLE_COL,7200,22000))
    if W.valid(eyeLight) and m.hullRoot and eyeLight.K2_AttachToActor then
        eyeLight:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    b.eyeLight=eyeLight

    -- Keel Great Bell resonance flare light (attached to hullRoot at keel bell hinge, 0 movers).
    local bellOff=v(0,0,-2900)
    local bellLightWp=L.localToWorld(bellOff,hp,hr)
    local bellLight=track(W.lamp(p,bellLightWp,BELL_WARN_COL,9600,0))
    if W.valid(bellLight) and m.hullRoot and bellLight.K2_AttachToActor then
        bellLight:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    b.bellLight=bellLight

    -- Stern Exhaust Turbine warm exhaust glow behind the 3 spinning stern fans (0 movers).
    local sternLightOff=v(-9850,0,-800)
    local sternLightWp=L.localToWorld(sternLightOff,hp,hr)
    local sternLight=track(W.lamp(p,sternLightWp,STERN_GLOW_COL,6200,26000))
    if W.valid(sternLight) and m.hullRoot and sternLight.K2_AttachToActor then
        sternLight:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    b.sternLight=sternLight

    -- Live grapple-catch collar + glowing lantern beacon attached natively to the swinging 42 m bow grab (0 movers).
    if W.valid(m.grab) and linked then
        local grabPos=m.grab.K2_GetActorLocation and m.grab:K2_GetActorLocation() or m:getDeckPoint(v(12350,0,2830))
        local collar=linked(m.grab,grabPos,hr,v(0,0,-3400),v(480,480,420),"iron","grab_mount",nil,true)
        if W.valid(collar) then
            hide(collar,true)
            b.grabMount=collar
            b.actorCount=b.actorCount+1
        end
        local grabRing=linked(m.grab,grabPos,hr,v(0,0,-3400),v(220,220,75),"beacon",nil,nil,true)
        if W.valid(grabRing) then
            b.grabBeacon=grabRing
            b.actorCount=b.actorCount+1
        end
        local grabLightWp=L.localToWorld(v(0,0,-3400),grabPos,hr)
        local grabLight=track(W.lamp(p,grabLightWp,GRAB_BEACON_COL,4200,22000))
        if W.valid(grabLight) and grabLight.K2_AttachToActor then
            grabLight:K2_AttachToActor(m.grab,FName("None"),1,1,1,false)
        end
        b.grabLight=grabLight
    end
    m.boss=b
    return b
end

function Boss.reset(m)
    local b=m and m.boss
    if not b then return end
    local hpScale=(m.config and m.config.hpScale) or 1.0
    b.act=1
    b.eyeMaxHp=math.floor(Boss.BOW_EYE_HP*hpScale+0.5)
    b.eyeHp=b.eyeMaxHp
    b.eyeBlinded=false
    b.eyePhase="idle"
    b.eyeAge=0
    b.eyeCooldown=6.5
    b.eyeTarget=nil
    b.eyeBurnAt=0
    b.eyeSmokeAt=0
    b.eyeGlintAt=0
    clearSlot(b.eyeBeam)
    clearSlot(b.eyeAura)
    clearSlot(b.eyeRing)
    clearSlot(b.bellRing)
    b.bellBlastAge=nil
    b.bellBlastPos=nil
    if b.eyeInfo then
        b.eyeInfo.hp=b.eyeMaxHp
        b.eyeInfo.maxHp=b.eyeMaxHp
    end
    if W.valid(b.eyeActor) then enableCol(b.eyeActor,true) end
    if W.valid(b.eyeOrb) then
        hide(b.eyeOrb,false)
        setScale(b.eyeOrb,v(1.3,1.3,1.3))
    end
    setLight(b.eyeLight,22000,EYE_IDLE_COL)
    setLight(b.bellLight,0,BELL_WARN_COL)
    setLight(b.sternLight,26000,STERN_GLOW_COL)
    b.bellPhase="idle"
    b.bellAge=0
    b.bellCooldown=16.0
    b.bellWarnAt=0
    b.sternFxAt=0
    b.sternPlumeAt=0
    b.overdriveUntil=0
    b.odFxAt=0
    b.grabFxAt=0
    if m.stats then
        m.stats.bowEyeBlinded=false
        m.stats.bellDodges=0
        m.stats.sternLaunches=0
    end
end

function Boss.clear(m)
    local b=m and m.boss
    if not b then return end
    clearSlot(b.eyeBeam)
    clearSlot(b.eyeAura)
    clearSlot(b.eyeRing)
    clearSlot(b.bellRing)
    m.boss=nil
end

function Boss.overdriveMultiplier(m)
    local b=m and m.boss
    if b and (m.time or 0)<(b.overdriveUntil or 0) then
        return b.overdriveMult or 1.35
    end
    return 1.0
end

-- Shooting the glowing Bow Harbor Eye: damages & permanently blinds the Colossus's fore furnace beam!
function Boss.hitBowEye(p,m,part,damage,weapon,point,charge)
    local b=m and m.boss
    if not b or b.eyeBlinded then return false end
    local coilPiercing=weapon=="coil" and (charge or 0)>=0.45
    local mult=coilPiercing and 1.5 or 1.0
    b.eyeHp=math.max(0,b.eyeHp-damage*mult)
    if b.eyeInfo then b.eyeInfo.hp=b.eyeHp end
    local wp=point or m:getDeckPoint(b.eyeOff)
    W.vfx(p,"sparks",wp,1.8)
    W.vfx(p,"mechDmg",wp,1.4)
    W.fxAt(p,"mechDamage",wp,0.85,0.85,"bow_eye_hit")
    if m.feedbackHit then m:feedbackHit(p,wp,"BOW HARBOR EYE",b.eyeHp,b.eyeMaxHp,coilPiercing or b.eyeHp<=0) end
    if b.eyeHp<=0 then
        b.eyeBlinded=true
        b.eyePhase="blinded"
        clearSlot(b.eyeBeam)
        clearSlot(b.eyeAura)
        clearSlot(b.eyeRing)
        if b.eyeInfo then b.eyeInfo.revision=(b.eyeInfo.revision or 0)+1 end
        enableCol(b.eyeActor,false)
        hide(b.eyeOrb,true)
        setLight(b.eyeLight,0,EYE_IDLE_COL)
        W.vfx(p,"megaBoom",wp,2.8)
        W.vfx(p,"wallBreak",wp,2.2)
        W.vfx(p,"smoke",wp,2.6)
        W.fxAt(p,"explosion",wp,0.58,1.0,"bow_eye_boom")
        W.fxAt(p,"foghorn2",wp,0.55,1.0,"bow_eye_shriek")
        W.fxAt(p,"stoneShake",wp,0.68,0.90,"bow_eye_shake")
        L.stagger(m.loco,3.5,-3.6,3.2)
        if m.stats then m.stats.bowEyeBlinded=true end
        if m.rewardSiphon then m:rewardSiphon(p,25,"bow_eye") end
        if m.announce then m:announce("BOW HARBOR EYE SHATTERED — FORE BEAM BLINDED!",4.2) end
        print("[Colossus] BOW HARBOR EYE shattered via ",weapon or "weapon","\n")
    else
        -- Interruption flinch if hit hard while charging
        if b.eyePhase=="charge" and damage*mult>=80 then
            b.eyeAge=math.max(0,b.eyeAge-0.6)
            L.stagger(m.loco,0.7,-0.6,0.6)
        end
    end
    return coilPiercing
end

-- Update 4-Act Boss Escalation state.
local function updateAct(m,b,onHull)
    local dm=m.dismantle
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        b.act=5
    elseif dm and dm.crownExposed then
        b.act=4
    elseif dm and (dm.broken or 0)>=2 then
        b.act=3
    elseif onHull or (dm and (dm.broken or 0)>=1) then
        b.act=2
    else
        b.act=1
    end
end

-- 1. Bow Harbor Eye sweeping furnace beam when player is in front of the prow.
local function tickBowEye(m,b,p,pos,q,dt,runState)
    local eyeWp=m:getDeckPoint(b.eyeOff)
    if b.eyeBlinded then
        clearSlot(b.eyeBeam)
        clearSlot(b.eyeAura)
        clearSlot(b.eyeRing)
        -- Persistent smoking/sparking shattered eye socket so the blinded state reads from 150 m away.
        if (m.time or 0)>=(b.eyeSmokeAt or 0) then
            b.eyeSmokeAt=(m.time or 0)+1.35
            if not pos or len(add(pos,eyeWp,-1))<26000 then
                W.vfx(p,"smoke",eyeWp,2.0)
                W.vfx(p,"sparks",eyeWp,1.2)
            end
        end
        return
    end
    local inFront=false
    if pos and q then
        local dist=len(add(pos,eyeWp,-1))
        inFront=q.X>2200 and dist>900 and dist<22000 and math.abs(q.Y)<12500
    end
    if b.eyePhase=="idle" then
        clearSlot(b.eyeBeam)
        clearSlot(b.eyeAura)
        clearSlot(b.eyeRing)
        -- Steady breathing furnace iris pulse + occasional glint when player is in front of prow.
        local pulse=0.82+0.28*math.sin((m.time or 0)*2.4)
        setLight(b.eyeLight,22000*pulse,EYE_IDLE_COL)
        if W.valid(b.eyeOrb) then
            local sc=1.25+0.20*math.sin((m.time or 0)*2.4)
            setScale(b.eyeOrb,v(sc,sc,sc))
        end
        if inFront and (m.time or 0)>=(b.eyeGlintAt or 0) then
            b.eyeGlintAt=(m.time or 0)+2.2
            W.vfx(p,"sparks",eyeWp,1.0)
        end
        b.eyeAge=b.eyeAge+dt
        local cd=(b.act>=3) and 8.5 or 11.5
        if b.eyeAge>=math.min(b.eyeCooldown,cd) and inFront and pos then
            if not W.hit(p,eyeWp,pos) then
                b.eyePhase="charge"
                b.eyeAge=0
                b.eyeTarget=W.copy(pos)
                W.fxAt(p,"foghorn",eyeWp,0.88,0.82,"bow_eye_charge_horn")
                W.fxAt(p,"alarm",eyeWp,0.95,0.68,"bow_eye_charge_alarm")
                if m.announce then m:announce("BOW EYE CHARGING — DODGE OR SHOOT THE LENS!",2.6) end
            end
        end
    elseif b.eyePhase=="charge" then
        b.eyeAge=b.eyeAge+dt
        local u=math.max(0,math.min(1,b.eyeAge/2.1))
        if pos then
            -- Tracks player with smooth lag so dashes/grapples can outrun the lock!
            local blend=1-math.exp(-dt*2.4)
            b.eyeTarget=add(b.eyeTarget,add(pos,b.eyeTarget,-1),blend)
        end
        -- Escalating furnace light + swelling charge orb at the Bow Eye itself!
        local strobe=0.85+0.25*math.sin(b.eyeAge*22)
        setLight(b.eyeLight,(28000+155000*u*u)*strobe,EYE_CHARGE_COL)
        if W.valid(b.eyeOrb) then
            local sc=1.4+2.8*u
            setScale(b.eyeOrb,v(sc,sc,sc))
        end
        -- Clearly visible sweeping laser sight + contracting ground scorch ring at eyeTarget!
        local pulseW=10+22*u
        W.line(p,b.eyeBeam,eyeWp,b.eyeTarget,pulseW,"amber")
        local ringR=math.max(160,520*(1-0.62*u))
        setRing(p,b.eyeRing,add(b.eyeTarget,v(0,0,-35)),ringR,18,"amber")
        if math.floor((b.eyeAge-dt)/0.22)<math.floor(b.eyeAge/0.22) then
            W.vfx(p,"sparks",eyeWp,1.4+1.0*u)
            W.vfx(p,"sparks",b.eyeTarget,1.4)
        end
        if b.eyeAge>=2.1 then
            b.eyePhase="fire"
            b.eyeAge=0
            b.eyeBurnAt=0
            W.fxAt(p,"blast",eyeWp,0.58,0.95,"bow_eye_fire")
            W.fxAt(p,"explosion",b.eyeTarget,0.72,0.85,"bow_eye_impact")
            W.vfx(p,"megaBoom",b.eyeTarget,2.0)
        end
    elseif b.eyePhase=="fire" then
        b.eyeAge=b.eyeAge+dt
        if pos then
            -- Slow sweep during discharge so a fast lateral swing clears it cleanly
            local blend=1-math.exp(-dt*0.95)
            b.eyeTarget=add(b.eyeTarget,add(pos,b.eyeTarget,-1),blend)
        end
        setLight(b.eyeLight,220000+40000*math.sin(b.eyeAge*38),EYE_FIRE_COL)
        if W.valid(b.eyeOrb) then
            local sc=4.4+0.6*math.sin(b.eyeAge*34)
            setScale(b.eyeOrb,v(sc,sc,sc))
        end
        -- Blazing double-layered furnace beam + wide scorch ring at impact point.
        W.line(p,b.eyeBeam,eyeWp,b.eyeTarget,52,"beacon")
        W.line(p,b.eyeAura,eyeWp,b.eyeTarget,86,"amber")
        setRing(p,b.eyeRing,add(b.eyeTarget,v(0,0,-30)),480,24,"beacon")
        if (m.time or 0)>=(b.eyeBurnAt or 0) then
            b.eyeBurnAt=(m.time or 0)+0.24
            W.vfx(p,"sparks",b.eyeTarget,2.0)
            W.vfx(p,"steam",b.eyeTarget,2.0)
            W.vfx(p,"mechDmg",b.eyeTarget,1.6)
            Hazards.strikeDefenders(p,m,b.eyeTarget,520,420,160,1100,"bow_eye")
            if pos and len(add(pos,b.eyeTarget,-1))<480 then
                local away=unit(add(pos,eyeWp,-1))
                hurtPlayer(p,m,pos,eyeWp,20,add(v(0,0,460),away,920),1)
                if runState then runState.dip=math.max(runState.dip or 0,2.8) end
            end
        end
        if b.eyeAge>=1.5 then
            b.eyePhase="idle"
            b.eyeAge=0
            b.eyeCooldown=(b.act>=3) and 8.5 or 11.5
            clearSlot(b.eyeBeam)
            clearSlot(b.eyeAura)
            clearSlot(b.eyeRing)
        end
    end
end

-- Pulse all hull furnace lights during the Great Bell Toll countdown so the entire ship throbs.
local function pulseHullFurnaces(m,boost)
    for _,fl in ipairs(m.furnaceLights or {}) do
        if W.valid(fl.actor) and W.valid(fl.actor.PointLightComponent) then
            pcall(fl.actor.PointLightComponent.SetIntensity,fl.actor.PointLightComponent,fl.baseInt*boost)
        end
    end
end

-- 2. Great Bell Toll: telegraphed deck-wide shockwave (jump/grapple airborne to dodge -> +35% Overdrive!).
local function tickBellToll(m,b,p,pos,onHull,ground,dt,runState)
    -- Animate expanding golden floor shockwave ring after the bell tolls.
    if b.bellBlastAge~=nil then
        b.bellBlastAge=b.bellBlastAge+dt
        if b.bellBlastAge<0.40 and b.bellBlastPos then
            local t=b.bellBlastAge/0.40
            local r=160+3000*t
            setRing(p,b.bellRing,b.bellBlastPos,r,22*(1-0.6*t),"beacon")
            setLight(b.bellLight,240000*(1-t),BELL_TOLL_COL)
        else
            b.bellBlastAge=nil
            b.bellBlastPos=nil
            clearSlot(b.bellRing)
            setLight(b.bellLight,0,BELL_WARN_COL)
        end
    end

    if not onHull then
        if b.bellPhase~="idle" then
            b.bellPhase="idle"
            b.bellAge=0
            clearSlot(b.bellRing)
            setLight(b.bellLight,0,BELL_WARN_COL)
        end
        return
    end
    b.bellAge=b.bellAge+dt
    if b.bellPhase=="idle" then
        local cd=(b.act>=4) and 13.0 or ((b.act>=3) and 16.5 or 22.0)
        if b.bellAge>=math.min(b.bellCooldown,cd) then
            b.bellPhase="windup"
            b.bellAge=0
            b.bellWarnAt=0
            local bp=m:toWorld(m.loco.bellHinge)
            W.fxAt(p,"creak",bp,0.58,0.88,"bell_toll_windup")
            W.fxAt(p,"stoneShake",bp,0.72,0.82,"bell_toll_rumble")
            W.fx(p,"alarm",0.72,0.45,"bell_toll_ui_warn",0.5)
            if m.announce then m:announce("GREAT BELL WINDING UP — JUMP OR GRAPPLE AIRBORNE!",2.5) end
        end
    elseif b.bellPhase=="windup" then
        local u=math.max(0,math.min(1,b.bellAge/2.4))
        local beat=0.5+0.5*math.sin(b.bellAge*(6+14*u))
        -- 1. Flare the Great Bell's keel resonance light & throb the ship's furnace lights!
        setLight(b.bellLight,(30000+155000*u)*(0.65+0.55*beat),BELL_WARN_COL)
        pulseHullFurnaces(m,1.0+0.9*u*beat)
        -- 2. Contracting ground-level warning ring under the player's feet -> unmistakably reads "GET OFF THE FLOOR!"
        if pos then
            local floorZ=pos.Z-85
            local ringR=math.max(120,880*(1-0.84*u))
            setRing(p,b.bellRing,v(pos.X,pos.Y,floorZ),ringR,16,u>0.72 and "beacon" or "amber")
        end
        if (m.time or 0)>=(b.bellWarnAt or 0) then
            b.bellWarnAt=(m.time or 0)+(0.42-0.18*u)
            if pos then
                W.vfx(p,"sparks",add(pos,v(0,0,-70)),1.2+0.6*u)
                W.vfx(p,"dust",add(pos,v(0,0,-75)),1.4)
            end
            if runState then runState.dip=math.max(runState.dip or 0,0.85+0.5*u) end
        end
        if b.bellAge>=2.4 then
            b.bellPhase="idle"
            b.bellAge=0
            b.bellCooldown=(b.act>=4) and 13.0 or ((b.act>=3) and 16.5 or 22.0)
            local bp=m:toWorld(m.loco.bellHinge)
            W.fxAt(p,"bell",bp,0.56,1.0,"boss_bell_toll")
            W.fxAt(p,"ring",bp,0.38,0.85,"boss_bell_overtone")
            W.fxAt(p,"impactLarge",bp,0.62,0.90,"boss_bell_impact")
            if pos then
                W.vfx(p,"dustWide",add(pos,v(0,0,-40)),3.6)
                b.bellBlastAge=0
                b.bellBlastPos=v(pos.X,pos.Y,pos.Z-80)
                setRing(p,b.bellRing,b.bellBlastPos,220,24,"beacon")
            end
            setLight(b.bellLight,240000,BELL_TOLL_COL)
            if runState then runState.dip=math.max(runState.dip or 0,3.6) end
            if ground and pos then
                -- Player stayed grounded on the hull -> blasted by resonance shockwave!
                hurtPlayer(p,m,pos,bp,20,v(0,0,640),1)
                if m.announce then m:announce("BELL SHOCKWAVE HIT — GET AIRBORNE NEXT TOLL!",2.8) end
            else
                -- Player jumped, grappled, or rode a steam updraft -> clean Overdrive dodge reward!
                b.overdriveUntil=(m.time or 0)+4.0
                if pos then W.vfx(p,"sparks",pos,2.2) end
                if m.stats then m.stats.bellDodges=(m.stats.bellDodges or 0)+1 end
                if m.rewardSiphon then m:rewardSiphon(p,10,"bell_dodge") end
                if m.announce then m:announce("BELL DODGED! OVERDRIVE +35% DMG (4s)",3.0) end
                print("[Colossus] player dodged Great Bell Toll -> Overdrive 4s\n")
            end
        end
    end
end

-- 3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous visible exhaust plumes.
local function tickSternJetwash(m,b,p,pos,q,dt,runState)
    local dm=m.dismantle
    local driveDown=dm and dm.byId and dm.byId.drive and dm.byId.drive.destroyed
    local power=driveDown and 0.55 or 1.0
    -- Modulate stern exhaust glow to reflect Drive Turbine health.
    setLight(b.sternLight,(driveDown and 10000 or 26000)*(0.88+0.12*math.sin((m.time or 0)*7)),STERN_GLOW_COL)

    -- Continuous billowing 3-fan exhaust plumes whenever player is within 220 m of the stern,
    -- curving aft and upward along the exact catapult corridor so the updraft is unmistakable!
    if (m.time or 0)>=(b.sternPlumeAt or 0) then
        b.sternPlumeAt=(m.time or 0)+(driveDown and 0.72 or 0.42)
        local sternCenter=m:getDeckPoint(v(-10400,0,-700))
        if not pos or len(add(pos,sternCenter,-1))<22000 then
            for _,fy in ipairs({-1320,0,1320}) do
                local p1=m:getDeckPoint(v(-9900,fy,-780))
                local p2=m:getDeckPoint(v(-11400,fy,-320))
                W.vfx(p,"steam",p1,1.9*power)
                W.vfx(p,"bayMist",p2,2.2*power)
            end
        end
    end

    if not pos or not q then return end
    if q.X<-9100 and q.X>-13200 and math.abs(q.Y)<2100 and q.Z>-1750 and q.Z<450 then
        local _,hr=m:getHullFrame()
        local fwd,_,up=L.rotBasis(hr)
        local cm=p and p.CharacterMovement
        if cm then
            local vel=W.copy(cm.Velocity)
            -- Blast aft (-fwd) and high upward (+up) so players can slingshot up onto aft decks!
            local pushAft=1450*power
            local pushUp=1680*power
            vel.X=vel.X+(-fwd.X*pushAft-vel.X)*math.min(1,dt*4.5)
            vel.Y=vel.Y+(-fwd.Y*pushAft-vel.Y)*math.min(1,dt*4.5)
            vel.Z=math.max(vel.Z,pushUp)
            cm:SetMovementMode(3,0)
            cm.Velocity=vel
        end
        if runState then
            runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.8)
            runState.dip=math.max(runState.dip or 0,1.1*power)
        end
        if (m.time or 0)>=(b.sternFxAt or 0) then
            b.sternFxAt=(m.time or 0)+0.45
            W.vfx(p,"steam",pos,2.2)
            W.fxAt(p,"hiss",pos,0.75,0.68,"stern_jetwash")
            if m.stats then m.stats.sternLaunches=(m.stats.sternLaunches or 0)+1 end
        end
    end
end

-- 4. Diegetic shimmer on the swinging Bow Grab lantern & active Overdrive golden aura.
local function tickDiegeticCues(m,b,p,pos)
    local now=m.time or 0
    if W.valid(b.grabLight) then
        setLight(b.grabLight,18000+7000*math.sin(now*3.8),GRAB_BEACON_COL)
    end
    if W.valid(b.grabMount) and now>=(b.grabFxAt or 0) then
        b.grabFxAt=now+1.8
        local gp=b.grabMount.K2_GetActorLocation and b.grabMount:K2_GetActorLocation() or nil
        if gp and (not pos or len(add(pos,gp,-1))<22000) then
            W.vfx(p,"sparks",gp,1.15)
        end
    end
    -- Active Overdrive (+35% DMG) golden spark aura around player so the buff is felt in-world.
    if pos and now<(b.overdriveUntil or 0) and now>=(b.odFxAt or 0) then
        b.odFxAt=now+0.32
        W.vfx(p,"sparks",add(pos,v(0,0,25)),0.85)
    end
end

function Boss.tick(m,p,pos,ground,dt,runState)
    local b=m and m.boss
    if not b or dt<=0 then return end
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        clearSlot(b.eyeBeam)
        clearSlot(b.eyeAura)
        clearSlot(b.eyeRing)
        clearSlot(b.bellRing)
        b.bellBlastAge=nil
        b.bellPhase="idle"
        b.act=5
        return
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local onHull=q~=nil and math.abs(q.X)<8500 and math.abs(q.Y)<6800 and q.Z>-6800
    updateAct(m,b,onHull)
    tickBowEye(m,b,p,pos,q,dt,runState)
    tickBellToll(m,b,p,pos,onHull,ground,dt,runState)
    tickSternJetwash(m,b,p,pos,q,dt,runState)
    tickDiegeticCues(m,b,p,pos)
end

return Boss
