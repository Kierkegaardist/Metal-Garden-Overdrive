-- Overdrive: The Colossus — Living Boss Director & Interactive Body Mechanics.
-- Turns the 200 m walking shipyard into an active, escalating 4-Act boss fight with
-- unmistakable 3D diegetic visual tells (readable even with HUD hidden):
--   1. Bow Harbor Eye: glowing furnace iris + intensifying charge orb/light + sweeping laser & ground scorch ring (shoot out to blind + smoking shattered socket).
--   2. Great Bell Toll: keel bell golden flare + closing deck seams (jump/grapple airborne -> Overdrive weapon light).
--   3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous billowing 3-fan exhaust plumes & warm turbine glow.
--   4. Swinging Bow Clamshell Grab: glowing lantern & beacon ring on the swinging 42 m bow grapple mount (0 extra moving roots).
--   5. Kinetic Slingshot Boosts & Overheat Rage escalation across Acts I-IV.
local W=require("world")
local L=require("colossus_loco")
local Hazards=require("colossus_hazards")
local Warden=require("colossus_warden")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Boss={}

-- Prow pivot + sounder axis + 227 cm along the downward optical axis.
Boss.BOW_EYE_OFF=v(10285,0,-727)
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
-- Keep the interior clear when the player is standing inside the burn radius.
local function setEyeRim(p,slot,target,width)
    local radius=480
    for i=1,12 do
        local a=i*math.pi/6
        local pos=add(target,v(radius*math.cos(a),radius*math.sin(a),-60))
        local rot={Yaw=90+i*30,Pitch=0,Roll=0}
        local size=v(184,width,width)
        local part=slot[i]
        if not W.valid(part) then
            part=W.box(p,pos,size,"amber",false,false,rot)
            slot[i]=part
        elseif part.K2_SetActorLocationAndRotation then
            part:K2_SetActorLocationAndRotation(pos,rot,false,{},true)
            setScale(part,v(1.84,width/100,width/100))
        end
    end
end
local function clearSlot(slot)
    if not slot then return end
    for i=#slot,1,-1 do W.destroy(slot[i]) slot[i]=nil end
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
        eyeCooldown=1.25,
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
        bellCooldown=2.0,
        bellWarnAt=0,
        bellSeams={},
        bellLips={},
        bellBlastAge=nil,
        bellFoot=nil,
        -- 3. Stern Exhaust Turbine jetwash plumes & glow.
        sternFxAt=0,
        sternPlumeAt=0,
        -- 4. Overdrive damage window earned from skillful Bell Toll dodges.
        overdriveUntil=0,
        overdriveMult=1.35,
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
    local eyeOrbOff=add(Boss.BOW_EYE_OFF,v(-200,0,66))
    local eyeOrb=fixed(eyeOrbOff,v(130,130,130),"beacon",nil,nil,true)
    if W.valid(eyeOrb) then
        b.eyeOrb=eyeOrb
        b.actorCount=b.actorCount+1
    end
    local eyeLightWp=L.localToWorld(add(Boss.BOW_EYE_OFF,v(115,0,-38)),hp,hr)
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
    b.eyeCooldown=1.25
    b.lastBroken=0
    b.recoverUntil=0
    b.threat=nil
    b.waiting={}
    b.beat=0
    b.eyeLost=nil
    b.eyeRecoil=nil
    b.eyeFxAt=nil
    b.eyeTarget=nil
    b.eyeBurnAt=0
    b.eyeSmokeAt=0
    b.eyeGlintAt=0
    clearSlot(b.eyeBeam)
    clearSlot(b.eyeAura)
    clearSlot(b.eyeRing)
    clearSlot(b.bellSeams)
    clearSlot(b.bellLips)
    b.bellBlastAge=nil
    b.bellFoot=nil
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
    b.bellCooldown=2.0
    b.bellWarnAt=0
    b.sternFxAt=0
    b.sternPlumeAt=0
    b.overdriveUntil=0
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
    clearSlot(b.bellSeams)
    clearSlot(b.bellLips)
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
    local now=m.time or 0
    if now>=(b.eyeFxAt or 0) then
        b.eyeFxAt=now+0.065
        W.vfx(p,"sparks",wp,1.5)
        W.vfx(p,"mechDmg",wp,1.1)
        W.fxAt(p,"mechDamage",wp,0.85,0.85,"bow_eye_hit")
    end
    if m.feedbackHit then m:feedbackHit(p,wp,"BOW HARBOR EYE",b.eyeHp,b.eyeMaxHp,coilPiercing or b.eyeHp<=0) end
    if b.eyeHp<=0 then
        b.eyeBlinded=true
        b.eyeRecoil=nil
        b.eyeTarget=nil
        b.eyeLost=nil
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
        -- Group pellets into one mechanical recoil. The aiming rim and
        -- collision stay fixed to the optical axis throughout the blink.
        local hit=b.eyeRecoil
        if not hit or now-hit.at>=0.065 then
            hit={at=now,strength=0}
            b.eyeRecoil=hit
        end
        hit.strength=math.min(1,hit.strength+math.max(0.28,damage*mult/80))
        -- A shot wakes the lens without skipping the charge.
        if b.eyePhase=="idle" and (m.time or 0)>=(b.recoverUntil or 0) then
            b.eyeCooldown=math.min(b.eyeCooldown,b.eyeAge+0.25)
        end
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

local function releaseEye(b,cooldown)
    b.eyePhase="idle"
    b.eyeAge=0
    b.eyeCooldown=cooldown
    b.eyeTarget=nil
    b.eyeLost=nil
    clearSlot(b.eyeBeam)
    clearSlot(b.eyeAura)
    clearSlot(b.eyeRing)
    setLight(b.eyeLight,22000,EYE_IDLE_COL)
    if W.valid(b.eyeOrb) then setScale(b.eyeOrb,v(1.25,1.25,1.25)) end
end

local function iris(m,b,intensity,color,scale)
    local hit=b.eyeRecoil
    if hit then
        local t=(m.time or 0)-hit.at
        if t<0 or t>=0.52 then
            b.eyeRecoil=nil
        else
            local flash=math.max(0,1-t/0.07)*hit.strength
            local close=math.sin(t*math.pi/0.26)*math.exp(-5*t)*hit.strength
            scale=scale*(1-0.8*close)
            intensity=intensity*(1-1.08*close)+65000*flash
        end
    end
    setLight(b.eyeLight,intensity,color)
    if W.valid(b.eyeOrb) then setScale(b.eyeOrb,v(scale,scale,scale)) end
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
        inFront=q.X>8500 and b.bellPhase=="idle" and not b.bellBlastAge and dist>900 and dist<22000 and math.abs(q.Y)<12500
    end
    -- Brief occlusion pauses the charge. Discharge cuts out immediately.
    if b.eyePhase=="charge" or b.eyePhase=="fire" then
        if not inFront or W.hit(p,eyeWp,pos,b.eyeActor) then
            b.eyeLost=(b.eyeLost or 0)+dt
            if not inFront or b.eyePhase=="fire" or b.eyeLost>=0.25 then
                if b.eyePhase=="charge" then b.threat=nil end
                releaseEye(b,1.5)
            else
                clearSlot(b.eyeBeam)
                clearSlot(b.eyeRing)
            end
            return
        end
        b.eyeLost=nil
    end
    if b.eyePhase=="idle" then
        clearSlot(b.eyeBeam)
        clearSlot(b.eyeAura)
        clearSlot(b.eyeRing)
        -- Steady breathing furnace iris pulse + occasional glint when player is in front of prow.
        local pulse=0.82+0.28*math.sin((m.time or 0)*2.4)
        iris(m,b,22000*pulse,EYE_IDLE_COL,1.25+0.20*math.sin((m.time or 0)*2.4))
        if inFront and (m.time or 0)>=(b.eyeGlintAt or 0) then
            b.eyeGlintAt=(m.time or 0)+2.2
            W.vfx(p,"sparks",eyeWp,1.0)
        end
        b.eyeAge=b.eyeAge+dt
        local cd=(b.act>=3) and 8.5 or 11.5
        if b.eyeAge>=math.min(b.eyeCooldown,cd) and inFront and pos then
            if not W.hit(p,eyeWp,pos,b.eyeActor) and Boss.claim(m,"eye") then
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
        iris(m,b,(28000+155000*u*u)*strobe,EYE_CHARGE_COL,1.4+2.8*u)
        -- Clearly visible sweeping laser sight + contracting ground scorch ring at eyeTarget!
        local pulseW=3+3*u
        W.line(p,b.eyeBeam,eyeWp,b.eyeTarget,pulseW,"amber")
        setEyeRim(p,b.eyeRing,b.eyeTarget,3+5*u)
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
        iris(m,b,220000+40000*math.sin(b.eyeAge*38),EYE_FIRE_COL,4.4+0.6*math.sin(b.eyeAge*34))
        -- Blazing double-layered furnace beam + wide scorch ring at impact point.
        W.line(p,b.eyeBeam,eyeWp,b.eyeTarget,52,"beacon")
        W.line(p,b.eyeAura,eyeWp,b.eyeTarget,86,"amber")
        setEyeRim(p,b.eyeRing,b.eyeTarget,12)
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
            releaseEye(b,(b.act>=3) and 8.5 or 11.5)
        end
    end
end

-- Four split seams ride the contact plane, never the airborne pawn.
-- The two halves draw apart for two beats, then snap together at the toll.
local function drawSeams(m,b,p)
    local hp,hr=m:getHullFrame()
    local t=b.bellAge
    local lift=math.min(1,t/1.6)*math.min(1,(2.4-t)/0.28)
    local gap=12+72*lift
    for i=1,8 do
        local row=math.floor((i-1)/2)
        local off=add(b.bellFoot,v((row-1.5)*310,(i%2==0 and 1 or -1)*(gap+275),0))
        local wp=L.localToWorld(off,hp,hr)
        local a=b.bellSeams[i]
        if not W.valid(a) then
            b.bellSeams[i]=W.box(p,wp,v(6,550,5),"amber",false,false,hr)
        elseif a.K2_SetActorLocationAndRotation then
            a:K2_SetActorLocationAndRotation(wp,hr,false,{},true)
        end
        -- Paired iron lips rise on beat two and drop together at impact.
        local rise=math.max(0,math.min(1,(t-0.8)/0.88,(2.4-t)/0.24))
        local edge=add(off,v(row<2 and -13 or 13,0,-4+22*rise))
        local ep=L.localToWorld(edge,hp,hr)
        local lip=b.bellLips[i]
        if not W.valid(lip) then
            b.bellLips[i]=W.box(p,ep,v(18,550,10),"metalBeam",false,false,hr)
        elseif lip.K2_SetActorLocationAndRotation then
            lip:K2_SetActorLocationAndRotation(ep,hr,false,{},true)
        end
        if t>=b.bellWarnAt and i%2==0 then
            local vent=L.localToWorld(add(off,v(0,-275,0)),hp,hr)
            W.vfx(p,t<0.8 and "dust" or "sparks",vent,0.65+0.45*lift)
        end
    end
    if t>=b.bellWarnAt then b.bellWarnAt=b.bellWarnAt+0.8 end
end

local function deckContact(m,p,pos)
    local cap=p and p.CapsuleComponent
    local h=cap and cap.GetScaledCapsuleHalfHeight and cap:GetScaledCapsuleHalfHeight() or 90
    return L.worldToLocal(add(pos,v(0,0,4-h)),m:getHullFrame())
end

local function tickBellToll(m,b,p,pos,onHull,ground,dt,runState)
    if b.bellBlastAge then
        b.bellBlastAge=b.bellBlastAge+dt
        local fade=math.max(0,1-b.bellBlastAge/0.4)
        setLight(b.bellLight,240000*fade,BELL_TOLL_COL)
        if fade==0 then b.bellBlastAge=nil end
    end
    if not onHull then
        if b.bellPhase~="idle" then
            b.bellPhase="idle"
            b.bellAge=0
            clearSlot(b.bellSeams)
            clearSlot(b.bellLips)
            setLight(b.bellLight,0,BELL_WARN_COL)
        end
        return
    end
    b.bellAge=b.bellAge+dt
    if b.bellPhase=="idle" then
        local cd=(b.act>=4) and 13.0 or ((b.act>=3) and 16.5 or 22.0)
        if ground and b.bellAge>=math.min(b.bellCooldown,cd) and Boss.claim(m,"bell") then
            b.bellPhase="windup"
            b.bellAge=0
            b.bellFoot=deckContact(m,p,pos)
            b.bellWarnAt=0
            local bp=m:toWorld(m.loco.bellHinge)
            W.fxAt(p,"creak",bp,0.58,0.88,"bell_toll_windup")
            W.fxAt(p,"stoneShake",bp,0.72,0.82,"bell_toll_rumble")
            W.fx(p,"alarm",0.72,0.45,"bell_toll_ui_warn",0.5)
            if m.announce then m:announce("KEEL BELL WINDING UP — JUMP OR GRAPPLE AIRBORNE!",2.5) end
        end
    elseif b.bellPhase=="windup" then
        local u=math.max(0,math.min(1,b.bellAge/2.4))
        local beat=1-(b.bellAge%0.8)/0.8
        setLight(b.bellLight,(30000+155000*u)*(0.65+0.55*beat),BELL_WARN_COL)
        if ground then
            local foot=deckContact(m,p,pos)
            local delta=add(foot,b.bellFoot,-1)
            if math.abs(delta.Z)>12 or len(delta)>460 then b.bellFoot=foot end
        end
        if b.bellAge<2.4 then
            if runState and b.bellAge>=b.bellWarnAt then
                runState.dip=math.max(runState.dip or 0,0.85+0.5*u)
            end
            drawSeams(m,b,p)
        end
        if b.bellAge>=2.4 then
            -- Only a completed toll transfers momentum into the return swing.
            m.loco.bellVel=math.max(-14,m.loco.bellVel-9)
            b.bellPhase="idle"
            b.bellAge=0
            b.bellCooldown=(b.act>=4) and 13.0 or ((b.act>=3) and 16.5 or 22.0)
            local bp=m:toWorld(m.loco.bellHinge)
            W.fxAt(p,"bell",bp,0.56,1.0,"boss_bell_toll")
            W.fxAt(p,"ring",bp,0.38,0.85,"boss_bell_overtone")
            W.fxAt(p,"impactLarge",bp,0.62,0.90,"boss_bell_impact")
            W.vfx(p,"dustWide",m:getDeckPoint(b.bellFoot),2.6)
            clearSlot(b.bellSeams)
            clearSlot(b.bellLips)
            b.bellBlastAge=0
            setLight(b.bellLight,240000,BELL_TOLL_COL)
            if runState then runState.dip=math.max(runState.dip or 0,3.6) end
            if ground and pos then
                -- Player stayed grounded on the hull -> blasted by resonance shockwave!
                hurtPlayer(p,m,pos,bp,20,v(0,0,640),1)
                if m.announce then m:announce("BELL SHOCKWAVE HIT — GET AIRBORNE NEXT TOLL!",2.8) end
            else
                -- Player jumped, grappled, or rode a steam updraft -> clean Overdrive dodge reward!
                b.overdriveUntil=(m.time or 0)+4.0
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

-- 4. Diegetic shimmer on the swinging Bow Grab lantern.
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
end

-- Eye and Bell get first refusal each tick. Other weapons queue by source,
-- keeping their place only while still in range and ready to fire.
function Boss.claim(m,kind,source)
    local b=m.boss
    if not b then return true end
    local now=m.time or 0
    local beat=b.beat or 0
    if source then
        b.waiting=b.waiting or {}
        local ticket=b.waiting[source]
        if not ticket or ticket.seen<beat-1 then
            b.serial=(b.serial or 0)+1
            ticket={order=b.serial}
            b.waiting[source]=ticket
        end
        ticket.seen=beat
        for _,other in pairs(b.waiting) do
            if other.seen>=beat-1 and other.order<ticket.order then return false end
        end
    end
    if b.threat or now+1e-6<(b.recoverUntil or 0) then return false end
    if source then b.waiting[source]=nil end
    b.threat={kind=kind,source=source,start=now}
    return true
end

local function advanceThreat(m,b)
    b.beat=(b.beat or 0)+1
    local t=b.threat
    if Warden.missilesActive(m) then
        if not t or t.kind~="warden" then
            -- Native attacks cannot be unscheduled. Clear the competing tell
            -- before its damage tick and let the salvo own this turn.
            if t then
                Hazards.cancelAttacks(m)
                if t.kind=="eye" then releaseEye(b,1.5) end
                if t.kind=="bell" then
                    b.bellPhase,b.bellAge,b.bellBlastAge="idle",0,nil
                    clearSlot(b.bellSeams)
                    clearSlot(b.bellLips)
                    setLight(b.bellLight,0,BELL_WARN_COL)
                end
            end
            b.waiting[m.warden]=nil
            b.threat={kind="warden",source=m.warden,start=m.time,native=true}
        end
        return
    end
    if not t then return end
    local k,s=t.kind,t.source
    -- Follow actual phases so drive damage and power modifiers cannot
    -- shorten a reservation. Native salvos have no Lua completion event.
    if k=="eye" and (b.eyePhase=="charge" or b.eyePhase=="fire")
        or k=="bell" and (b.bellPhase=="windup" or b.bellBlastAge)
        or k=="crane" and (s.phase=="windup" or s.phase=="sweep")
        or k=="steam" and (s.phase=="telegraph" or s.phase=="purge")
        or k=="flak" and #m.hazards.flaks>0
        or k=="warden" and not t.native and s.alive and m.time-t.start<3.2 then return end
    b.threat=nil
    b.recoverUntil=math.max(b.recoverUntil or 0,m.time+(b.act>=4 and 0.55 or 0.85))
end

function Boss.tick(m,p,pos,ground,dt,runState)
    local b=m and m.boss
    if not b or dt<=0 then return end
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        if not b.eyeBlinded and b.eyePhase~="idle" then releaseEye(b,1.25) end
        clearSlot(b.bellSeams)
        clearSlot(b.bellLips)
        setLight(b.bellLight,0,BELL_WARN_COL)
        b.bellBlastAge=nil
        b.bellPhase="idle"
        b.threat=nil
        b.act=5
        return
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local onHull=q~=nil and math.abs(q.X)<8500 and math.abs(q.Y)<6800 and q.Z>-6800
    updateAct(m,b,onHull)
    advanceThreat(m,b)
    -- Match the hull stagger. Breaking a system buys a safe reposition,
    -- even on the last frame of a charge or toll.
    local broken=m.dismantle and m.dismantle.broken or 0
    if broken>(b.lastBroken or 0) then
        Hazards.cancelAttacks(m)
        b.waiting={}
        local t=b.threat
        if not t or t.kind~="warden" then b.threat=nil end
        b.recoverUntil=(m.time or 0)+2.0
        if not b.eyeBlinded then releaseEye(b,2.0) end
        b.bellPhase="idle"
        b.bellAge=0
        b.bellCooldown=2.0
        b.bellBlastAge=nil
        clearSlot(b.bellSeams)
        clearSlot(b.bellLips)
        setLight(b.bellLight,0,BELL_WARN_COL)
    end
    b.lastBroken=broken
    tickBowEye(m,b,p,pos,q,dt,runState)
    tickBellToll(m,b,p,pos,onHull and q.Z>0,ground,dt,runState)
    tickSternJetwash(m,b,p,pos,q,dt,runState)
    tickDiegeticCues(m,b,p,pos)
end

return Boss
