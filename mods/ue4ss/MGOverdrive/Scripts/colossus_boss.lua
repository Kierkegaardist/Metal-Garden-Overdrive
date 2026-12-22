-- Overdrive: The Colossus — Living Boss Director & Interactive Body Mechanics.
-- Turns the 200 m walking shipyard into an active, escalating 4-Act boss fight with
-- unmistakable 3D diegetic visual tells (readable even with HUD hidden):
--   1. Bow Harbor Eye (colossus_eye.lua): a lamp that focuses, boils a line across the route, then cuts it.
--   2. Great Bell Toll: deck plates lift on their hinges for two beats, then slam (jump/grapple airborne -> Overdrive weapon light).
--   3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous billowing 3-fan exhaust plumes & warm turbine glow.
--   4. Swinging Bow Clamshell Grab: glowing lantern & beacon ring on the swinging 42 m bow grapple mount (0 extra moving roots).
--   5. Kinetic Slingshot Boosts & Overheat Rage escalation across Acts I-IV.
local W=require("world")
local L=require("colossus_loco")
local Hazards=require("colossus_hazards")
local Warden=require("colossus_warden")
local Eye=require("colossus_eye")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Boss={}

Boss.BOW_EYE_OFF=Eye.OFF
Boss.BOW_EYE_HP=Eye.HP
Boss.ACTOR_BUDGET=9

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
        -- 1. Bow Harbor Eye state is seeded by Eye.build.
        eyeBlinded=false,
        eyePhase="idle",
        eyeAge=0,
        eyeCooldown=1.25,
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
    Eye.build(m,p,b,fixed,track)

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
    b.act=1
    b.lastBroken=0
    b.recoverUntil=0
    b.threat=nil
    b.waiting={}
    b.beat=0
    Eye.reset(m,b)
    clearSlot(b.bellSeams)
    clearSlot(b.bellLips)
    b.bellBlastAge=nil
    b.bellFoot=nil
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
    Eye.clear(b)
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

function Boss.hitBowEye(p,m,part,damage,weapon,point,charge)
    return Eye.hit(p,m,damage,weapon,point,charge)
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

-- The deck itself warns. Eight tread plates around the contact point lift on
-- their outer hinges for two beats, breathe steam from the dark gap, and slam
-- on the frame that checks for feet. They ride the hull, never the airborne pawn.
local PLATE=v(150,430,9)
local function drawSeams(m,b,p)
    local hp,hr=m:getHullFrame()
    local t=b.bellAge
    local beat=math.min(1,t/0.8)
    local second=math.max(0,math.min(1,(t-0.8)/0.8))
    local slam=math.max(0,math.min(1,(2.4-t)/0.12))
    local lift=(7*beat*beat*(3-2*beat)+13*second*second*(3-2*second))*slam
    -- Flush with the deck at first, so they rise out of it instead of appearing.
    local seat=-6*math.max(0,1-t/0.3)
    for i=1,8 do
        local row=math.floor((i-1)/2)
        local out=row<2 and -1 or 1
        local hinge=add(b.bellFoot,v((row-1.5)*330+out*75,(i%2==0 and 1 or -1)*300,seat))
        local a=math.rad(lift)
        local gap=L.localToWorld(add(hinge,v(-out*75,0,-1.2)),hp,hr)
        local pit=b.bellSeams[i]
        if not W.valid(pit) then
            b.bellSeams[i]=W.box(p,gap,v(PLATE.X,PLATE.Y,4),"metalBlack",false,false,hr)
        elseif pit.K2_SetActorLocationAndRotation then
            pit:K2_SetActorLocationAndRotation(gap,hr,false,{},true)
        end
        local mid=add(hinge,v(-out*75*math.cos(a),0,75*math.sin(a)-1))
        local wp=L.localToWorld(mid,hp,hr)
        local rot=L.composeRot(hr,{Pitch=-out*lift,Yaw=0,Roll=0})
        local plate=b.bellLips[i]
        if not W.valid(plate) then
            b.bellLips[i]=W.box(p,wp,PLATE,"metalBlack",false,false,rot)
        elseif plate.K2_SetActorLocationAndRotation then
            plate:K2_SetActorLocationAndRotation(wp,rot,false,{},true)
        end
        if t>=b.bellWarnAt then
            local vent=L.localToWorld(add(hinge,v(-out*140,(row%2==0 and 1 or -1)*150,6)),hp,hr)
            W.vfx(p,t<0.8 and "dust" or "steam",vent,t<0.8 and 0.9 or 0.55)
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
                if t.kind=="eye" then Eye.release(b,1.5) end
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
        if not b.eyeBlinded and b.eyePhase~="idle" then Eye.release(b,1.25) end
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
        if not b.eyeBlinded then Eye.release(b,2.0) end
        b.bellPhase="idle"
        b.bellAge=0
        b.bellCooldown=2.0
        b.bellBlastAge=nil
        clearSlot(b.bellSeams)
        clearSlot(b.bellLips)
        setLight(b.bellLight,0,BELL_WARN_COL)
    end
    b.lastBroken=broken
    Eye.tick(m,b,p,pos,q,ground,dt,runState,Boss.claim,hurtPlayer)
    tickBellToll(m,b,p,pos,onHull and q.Z>0,ground,dt,runState)
    tickSternJetwash(m,b,p,pos,q,dt,runState)
    tickDiegeticCues(m,b,p,pos)
end

return Boss
