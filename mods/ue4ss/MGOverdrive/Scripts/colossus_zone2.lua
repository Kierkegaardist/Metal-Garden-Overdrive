-- Boiler transepts on the outboard faces. Only the two flywheels need
-- independent transforms. The remaining steel rides UE attachments.
local W=require("world")
local L=require("colossus_loco")
local v=W.v
local Z={}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end

-- Hull-relative motion keeps the steel registered even during a stagger.
local function plate(b,depth,drop,roll)
    local c=b.grate.StaticMeshComponent
    local off=b.grateOff
    c:K2_SetRelativeLocation(v(off.X,off.Y+b.side*depth,off.Z-drop),false,{},true)
    local rot=b.castDoor and {Pitch=-roll,Yaw=b.side*90,Roll=0} or {Pitch=0,Yaw=0,Roll=b.side*roll}
    c:K2_SetRelativeRotation(rot,false,{},true)
    b.grateAngle=roll
end

local function movePlate(b,now)
    if not b.plateAt then return end
    local t=math.max(0,now-b.plateAt)
    if b.breached then
        -- Shear the dogs, buckle out, then drop clear under gravity.
        if t>=2.4 then
            hide(b.grate,true)
            b.plateAt=nil
            return
        end
        local release=1-math.exp(-7*t)
        plate(b,205*release+115*t,490*t*t+100*t,26*release+52*t)
    elseif t<0.7 then
        local deflection=b.stroke*math.sin(24*t)*math.exp(-7*t)
        plate(b,-deflection,0,deflection*.16)
    else
        plate(b,0,0,0)
        b.plateAt=nil
    end
end

-- Integrate a smooth pulse of excess speed analytically. The wheel
-- retains its extra travel when the surge ends, even across a hitch.
local function wheelAngle(b,now)
    local u=b.overloadAt and math.min(1,math.max(0,(now-b.overloadAt)/4.5)) or 0
    return b.side*(28*now+90*(u-math.sin(2*math.pi*u)/(2*math.pi)))%360
end

local function stem(b,travel)
    local c=b.valve.StaticMeshComponent
    local off=b.valveOff
    c:K2_SetRelativeLocation(v(off.X,off.Y+b.side*travel,off.Z),false,{},true)
    c:K2_SetRelativeRotation({Pitch=0,Yaw=b.side*90,Roll=travel*.82},false,{},true)
    b.travel=travel
end

function Z.breachGrate(p,m,b,source,wp)
    if not b or b.breached then return false end
    b.breached=true
    if b.grateInfo then
        b.grateInfo.hp=0
        b.grateInfo.revision=(b.grateInfo.revision or 0)+1
    end
    b.plateAt=m.time or 0
    enableCol(b.grate,false)
    -- Reveal the glowing interior pressure valve inside the breached boiler chamber!
    if b.valve and not b.valveBlown then
        hide(b.valve,false)
        enableCol(b.valve,true)
    end
    local pos=wp or m:getDeckPoint(b.grateOff)
    W.vfx(p,"wallBreak",pos,1.9)
    W.vfx(p,"sparks",pos,1.6)
    W.vfx(p,"steam",pos,2.2)
    W.fxAt(p,"impactLarge",pos,0.78,0.90,"boiler_breach_"..b.side)
    W.fxAt(p,"heavyDoor",pos,0.85,0.76,"boiler_door_"..b.side)
    if m.stats then m.stats.shortcutsBreached=(m.stats.shortcutsBreached or 0)+1 end
    if m.rewardSiphon then m:rewardSiphon(p,15,"boiler_breach") end
    if m.feedbackHit then m:feedbackHit(p,pos,"BOILER BREACHED — ENTER & BLOW VALVE!",0,120,true) end
    if m.announce then m:announce("BOILER BREACHED — GO INSIDE & BLOW PRESSURE VALVE!",3.8) end
    print(string.format("[Colossus] interior boiler shortcut breached (%s) via %s\n",b.side==1 and "fore" or "aft",source or "weapon"))
    return true
end

function Z.hitGrate(p,m,part,damage,weapon,point,charge)
    local b=part and part.obj
    if not b or b.breached then return false end
    local coilPiercing=weapon=="coil" and (charge or 0)>=0.45
    -- Charged coil gun blows open the exterior hull grate in one shot; other weapons chip it down.
    local mult=coilPiercing and 4.0 or 0.75
    part.hp=math.max(0,part.hp-damage*mult)
    b.plateAt=m.time or 0
    b.stroke=math.min(29,damage*.65)
    local wp=point or m:getDeckPoint(b.grateOff)
    W.vfx(p,"sparks",wp,1.15)
    W.fxAt(p,"ring",wp,1.25,0.65,"boiler_grate_hit_"..b.side)
    if m.feedbackHit then m:feedbackHit(p,wp,"BOILER GRATE",part.hp,part.maxHp,coilPiercing or part.hp<=0) end
    if part.hp<=0 then
        Z.breachGrate(p,m,b,coilPiercing and "coil" or (weapon or "weapon"),wp)
    end
    return coilPiercing
end

-- Blow the interior boiler pressure valve from inside the ribcage: triggers a massive internal
-- backdraft that damages the linked dorsal system (Cooling or Drive) and overpressures the updraft!
function Z.blowValve(p,m,b,source,wp)
    if not b or b.valveBlown then return false end
    b.valveBlown=true
    b.struckAt=nil
    b.overloadAt=m.time or 0
    b.surgeUntil=(m.time or 0)+4.5
    if b.valveInfo then
        b.valveInfo.hp=0
        b.valveInfo.revision=(b.valveInfo.revision or 0)+1
    end
    hide(b.valve,true)
    enableCol(b.valve,false)
    local pos=wp or m:getDeckPoint(b.valveOff)
    W.vfx(p,"megaBoom",pos,2.4)
    W.vfx(p,"steam",pos,3.2)
    W.vfx(p,"sparks",pos,2.2)
    W.fxAt(p,"explosion",pos,0.65,0.95,"boiler_valve_boom_"..b.side)
    W.fxAt(p,"stoneShake",pos,0.72,0.88,"boiler_valve_shake_"..b.side)
    W.fxAt(p,"foghorn",pos,0.76,0.82,"boiler_valve_horn_"..b.side)
    L.stagger(m.loco,2.4,-2.2,b.side*2.6)
    if m.stats then m.stats.valvesBlown=(m.stats.valvesBlown or 0)+1 end
    if m.rewardSiphon then m:rewardSiphon(p,20,"boiler_valve") end
    -- Route internal pressure detonation straight into Cooling (fore) or Drive (aft) system!
    local targetId=(b.side==1) and "cooling" or "drive"
    local dm=m.dismantle
    local sys=dm and dm.byId and dm.byId[targetId]
    local intact=sys and not sys.destroyed
    if intact then
        local Dismantle=require("colossus_dismantle")
        if not sys.coverOpen then Dismantle.openCover(p,m,sys,"boiler_valve") end
        if sys.coreInfo and sys.coreInfo.hp>0 then
            Dismantle.hit(p,m,sys.coreInfo,110*((m.damageDealtMult) or 1.0),"boiler_valve",m:getDeckPoint(sys.off),0)
        end
    end
    -- Preserve the system kill or Crown exposure announcement.
    if m.announce and not (intact and sys.destroyed) then
        local state=intact and string.format("%s CORE %d%%",string.upper(targetId),math.ceil(100*sys.hp/sys.maxHp))
            or "BOILER VENTED"
        m:announce(state.." — UPDRAFT SURGING!",4.0)
    end
    print(string.format("[Colossus] interior boiler pressure valve blown (%s) via %s\n",b.side==1 and "fore" or "aft",source or "weapon"))
    return true
end

function Z.hitValve(p,m,part,damage,weapon,point,charge)
    local b=part and part.obj
    if not b or b.valveBlown or not b.breached then return false end
    local coilPiercing=weapon=="coil" and (charge or 0)>=0.45
    part.hp=math.max(0,part.hp-damage*(coilPiercing and 1.5 or 1.0))
    b.struckAt=m.time
    b.recoil=math.min(34,damage*.85)
    local wp=point or m:getDeckPoint(b.valveOff)
    W.vfx(p,"sparks",wp,1.4)
    W.vfx(p,"steam",wp,1.5)
    W.fxAt(p,"mechDamage",wp,0.95,0.78,"boiler_valve_hit_"..b.side)
    if m.feedbackHit then m:feedbackHit(p,wp,"PRESSURE VALVE",part.hp,part.maxHp,coilPiercing or part.hp<=0) end
    if part.hp<=0 then
        Z.blowValve(p,m,b,weapon or "weapon",wp)
    end
    return coilPiercing
end

function Z.reset(m)
    local hpScale=(m.config and m.config.hpScale) or 1.0
    for _,b in ipairs(m.boilers or {}) do
        if b.travel then stem(b,0) end
        b.struckAt,b.jetHitAt,b.jetFxAt,b.grateFxAt=nil,nil,nil,nil
        if b.grateAngle then plate(b,0,0,0) end
        b.plateAt,b.overloadAt,b.wheelAngle=nil,nil,nil
        b.breached=false
        b.valveBlown=false
        b.surgeUntil=0
        b.spokeAt=0
        b.shortSteamAt=0
        if b.grateInfo then
            local gHp=math.floor(120*hpScale+0.5)
            b.grateInfo.hp=gHp
            b.grateInfo.maxHp=gHp
        end
        hide(b.grate,false)
        enableCol(b.grate,true)
        if b.valveInfo then
            local vHp=math.floor(90*hpScale+0.5)
            b.valveInfo.hp=vHp
            b.valveInfo.maxHp=vHp
            b.valveInfo.ripProgress=0
        end
        hide(b.valve,true)
        enableCol(b.valve,false)
    end
    if m.stats then
        m.stats.shortcutsBreached=0
        m.stats.valvesBlown=0
    end
end

function Z.build(m,p,keep,fixed,linked)
    m.boilers={}
    local hp,hr=m:getHullFrame()
    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local function at(x,y,z) return v(s*x,s*y,z) end
        local b={
            side=s,
            vent=at(-1100,5100,-3260),
            hub=at(-1820,3910,-1630),
            grateOff=at(-2780,5060,-2440),
            shortcutVent=at(-2780,4660,-2860),
            valveOff=at(-2780,4400,-2320),
            breached=false,
            valveBlown=false,
            surgeUntil=0,
            spokeAt=0,
            shortSteamAt=0,
        }
        table.insert(m.boilers,b)
        -- The hall floor is the head of the keel stair (colossus_zone1).
        fixed(at(-2200,5115,-870),v(640,1770,130),"metalBlack","truss"..tag)
        fixed(b.vent,v(1050,1240,100),"grate","vent"..tag)
        fixed(at(-1100,5100,-3330),v(1100,1290,80),"metalAged")
        fixed(at(0,5100,300),v(1080,1330,100),"deck","rim"..tag)
        fixed(at(-550,5100,300),v(28,1180,48),"metalBeam")
        for _,k in ipairs({-1,1}) do
            fixed(at(-1100+k*460,5100,-3205),v(54,1060,16),"metalBeam")
            fixed(at(-1100,5100+k*680,-1480),v(105,105,3690),"pipe")
            fixed(at(-1100,5100+k*680,-40),v(142,142,95),"cementDark")
        end
        -- Sculpted brutalist outboard boiler transept gantry (replaces flat rectangular cube frame).
        local gOff=at(-1900,5850,0)
        local gRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
        if m.spawnPart then
            local gWp=L.localToWorld(gOff,hp,hr)
            local gWr=gRot and L.composeRot(hr,gRot) or hr
            local gantry=m.spawnPart("gantry",gWp,gWr,v(3560,580,4600),"cement")
            m:attachToHull(gantry,gOff,gRot)
            m:registerActor(gantry,"gantry"..tag,true,gOff,gRot)
        end
        -- Sculpted 24-segment cast-iron & steel industrial flywheel (1 actor per side, frees 32 actors).
        local pos=L.localToWorld(b.hub,hp,hr)
        if m.spawnPart then
            b.gear=m.spawnPart("flywheel",pos,hr,v(2400,420,2400),"iron")
        else
            b.gear=keep(W.box(p,pos,v(620,660,620),"cementDark",true,false,hr))
        end
        m:registerActor(b.gear,"flywheel"..tag,false)
        -- Recessed warm furnace backlight inside turbine cavern silhouetting the spinning iron spokes!
        local lamp=keep(W.lamp(p,L.localToWorld(at(-1860,3680,-1630),hp,hr),{R=1.0,G=0.48,B=0.16,A=1},4200,24500))
        lamp:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        -- M8 Interior Boiler-Core Shortcut: coil-breachable hull grate + internal steam-duct landing
        -- flanking behind the Zone 3 dorsal quay & sniper tower (0 extra moving roots).
        local grate=fixed(b.grateOff,v(840,120,920),"rust1","boiler_grate"..tag)
        local gInfo=m.tracked[grate:GetAddress()]
        gInfo.hp=120
        gInfo.maxHp=120
        gInfo.kind="boiler_grate"
        gInfo.obj=b
        b.grate=grate
        b.castDoor=m.serviceKit
        -- The guides carry the blast door down to the duct ledge, leaving the jet open above.
        for _,k in ipairs({-1,1}) do
            fixed(at(-2780+k*460,5060,-2255),v(94,172,1410),"metalBeam")
            fixed(at(-2780+k*460,5150,-2210),v(48,18,360),"oxide")
        end
        fixed(at(-2780,5060,-1930),v(924,148,108),"metalBlack")
        fixed(at(-2780,4260,-2140),v(310,134,1440),"pipe")
        b.grateInfo=gInfo
        -- Warm amber furnace bleed light right behind the exterior grate so players spot the breachable entrance!
        local gLamp=keep(W.lamp(p,L.localToWorld(at(-2780,5300,-2420),hp,hr),{R=1.0,G=0.54,B=0.20,A=1},2400,22000))
        if W.valid(gLamp) and gLamp.K2_AttachToActor then
            gLamp:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        end
        b.grateLamp=gLamp
        fixed(at(-2780,4660,-2920),v(1040,760,84),"grate","shortcut_duct"..tag)
        -- Out of the shaft, through the gap in the parapet and down onto the ruin's ramp.
        fixed(at(-3060,3675,320),v(360,1230,92),"deck","shortcut_exit"..tag)
        fixed(at(-2700,4090,320),v(360,400,92),"deck")
        -- Playable Interior Boiler Cavern: staggered mid-shaft catwalk galleries + warm furnace lamp
        -- so breaching the grate puts the player inside a lit, navigable vertical engine room (0 movers).
        fixed(at(-2190,4440,-1820),v(480,440,64),"grate","boiler_catwalk_lo"..tag)
        fixed(at(-3010,4080,-820),v(400,440,64),"grate","boiler_catwalk_hi"..tag)
        local intLamp=keep(W.lamp(p,L.localToWorld(at(-2780,4480,-1650),hp,hr),{R=1.0,G=0.47,B=0.16,A=1},2600,16500))
        intLamp:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        b.intLamp=intLamp
        -- Interior pressurized boiler valve: revealed inside the breached chamber (0 extra movers).
        local valve=fixed(b.valveOff,v(294,190,322),"beacon","boiler_valve"..tag,nil,true)
        local vInfo=m.tracked[valve:GetAddress()]
        vInfo.hp=90
        vInfo.maxHp=90
        vInfo.kind="boiler_valve"
        vInfo.rippable=true
        vInfo.obj=b
        b.valve=valve
        b.valveInfo=vInfo
        hide(valve,true)
        enableCol(valve,false)
    end
end

function Z.move(m,hp,hr,teleport,place)
    for _,b in ipairs(m.boilers) do
        movePlate(b,m.time)
        if b.castDoor and b.breached and not b.valveBlown then
            local t=b.struckAt and m.time-b.struckAt or 1
            if t>=.65 then b.struckAt=nil end
            local pull=math.min(1,(b.valveInfo.ripProgress or 0)*2)
            local kick=b.struckAt and b.recoil*math.sin(21*t)*math.exp(-6*t) or 0
            local travel=66*pull-kick
            if travel~=(b.travel or 0) then stem(b,travel) end
        end
        b.wheelAngle=wheelAngle(b,m.time)
        place(b.gear,L.localToWorld(b.hub,hp,hr),L.composeRot(hr,{Pitch=b.wheelAngle}),teleport)
        b.previous=not teleport and b.world or nil
        b.world=L.localToWorld(b.vent,hp,hr)
        b.shortPrev=not teleport and b.shortWorld or nil
        b.shortWorld=L.localToWorld(b.shortcutVent,hp,hr)
        if teleport then b.nextSteam=nil b.shortSteamAt=0 end
    end
    return #m.boilers
end

function Z.tick(m,p,pos,dt,runState)
    if not pos or dt<=0 then return end
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(pos,hp,hr)
    local fwd,right,up=L.rotBasis(hr)
    for _,b in ipairs(m.boilers) do
        local d=W.add(q,b.vent,-1)
        if not b.nextSteam or m.time>=b.nextSteam then
            b.nextSteam=m.time+0.48
            W.vfx(p,"steam",W.add(b.world,v(0,0,85)),1.65)
            if W.len(d)<5000 then W.fxAt(p,"hiss",b.world,0.82,0.36,"boiler"..b.side) end
        end
        -- Once you ride it the column holds on a little past its rim.
        local hold=b.riding and 130 or 0
        b.riding=d.Z>40 and d.Z<3530 and math.abs(d.X)<440+hold and math.abs(d.Y)<520+hold
        if b.riding then
            local cm=p.CharacterMovement
            local vel=W.copy(cm.Velocity)
            -- Entrain the rider in the moving column while preserving steering.
            local flow=W.add(b.world,b.previous or b.world,-1)
            local gain=math.min(1,dt*4)
            -- Air is drawn in at the rim: it carries you off the edge and leaves the middle to you.
            local function draw(a,core) return a>core and (core-a)*3 or a<-core and (-core-a)*3 or 0 end
            flow=W.add(flow,fwd,draw(d.X,220)*dt)
            flow=W.add(flow,right,draw(d.Y,300)*dt)
            vel.X=vel.X+gain*(flow.X/dt-vel.X)
            vel.Y=vel.Y+gain*(flow.Y/dt-vel.Y)
            -- The last three metres bend toward the outfeed apron. Scale
            -- the impulse by time in the nozzle, leaving the arc steerable.
            if d.Z>3200 then
                vel=W.add(vel,fwd,b.side*3800*dt)
            end
            vel.Z=math.max(vel.Z,1650+flow.Z/dt)
            cm:SetMovementMode(3,0)
            cm.Velocity=vel
            if runState then runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.8) end
        end

        -- Exterior breachable grate tell: periodic escaping steam & sparks before breach!
        if not b.breached and m.time>=(b.grateFxAt or 0) then
            b.grateFxAt=m.time+1.4
            local gWp=m:getDeckPoint(b.grateOff)
            if W.len(W.add(pos,gWp,-1))<8000 then
                W.vfx(p,"steam",gWp,1.2)
                W.vfx(p,"sparks",gWp,0.95)
            end
        end

        -- Breached interior boiler cavern: rhythmic cross-jet hazard + vertical updraft chimney.
        if b.breached and b.shortWorld then
            local sd=W.add(q,b.shortcutVent,-1)
            local surging=m.time<(b.surgeUntil or 0)
            local ilc=W.valid(b.intLamp) and b.intLamp.PointLightComponent or nil
            -- Rhythmic horizontal steam cross-jet inside the breached chamber before valve is blown.
            if not b.valveBlown then
                local cyc=(m.time+(b.side==1 and 0 or 2.5))%5.5
                local jetBase=W.add(b.shortcutVent,v(0,-140*b.side,720))
                local jetWp=m:getDeckPoint(jetBase)
                if cyc>3.0 and cyc<=4.1 then
                    -- Flash interior lamp bright warning red-orange during the 1.1 s steam jet windup!
                    if W.valid(ilc) then
                        local strobe=0.7+0.6*math.sin(m.time*26)
                        pcall(ilc.SetLightColor,ilc,{R=1.0,G=0.34,B=0.09,A=1},false)
                        pcall(ilc.SetIntensity,ilc,34000*strobe)
                    end
                    if m.time>=(b.jetFxAt or 0) then
                        b.jetFxAt=m.time+0.28
                        W.vfx(p,"steam",jetWp,1.35)
                        W.vfx(p,"sparks",jetWp,1.1)
                        if W.len(sd)<2600 then W.fxAt(p,"steamValve",jetWp,1.1,0.52,"int_jet_warn_"..b.side) end
                    end
                elseif cyc>4.1 then
                    if W.valid(ilc) then
                        pcall(ilc.SetLightColor,ilc,{R=1.0,G=0.45,B=0.12,A=1},false)
                        pcall(ilc.SetIntensity,ilc,46000)
                    end
                    if m.time>=(b.jetFxAt or 0) then
                        b.jetFxAt=m.time+0.22
                        -- Span 3 horizontal steam bursts across the full shaft width to match the damage volume!
                        for _,ox in ipairs({-240,0,240}) do
                            W.vfx(p,"steam",m:getDeckPoint(W.add(jetBase,v(ox,0,0))),2.2)
                        end
                        if W.len(sd)<2600 then W.fxAt(p,"hiss",jetWp,0.68,0.65,"int_jet_fire_"..b.side) end
                    end
                    if math.abs(sd.X)<420 and math.abs(sd.Y)<360 and sd.Z>520 and sd.Z<1050 and m.time>=(b.jetHitAt or 0) then
                        b.jetHitAt=m.time+0.6
                        local tools=p and p.BP_PlayerTools
                        if tools and (tools["Current Player Health"] or 0)>0 then
                            local dmg=10*((m.damageTakenMult) or 1.0)
                            tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-dmg)
                            if m.stats then m.stats.damageTaken=(m.stats.damageTaken or 0)+dmg end
                        end
                        if runState then runState.dip=math.max(runState.dip or 0,1.6) end
                    end
                elseif W.valid(ilc) then
                    pcall(ilc.SetLightColor,ilc,{R=1.0,G=0.47,B=0.16,A=1},false)
                    pcall(ilc.SetIntensity,ilc,16500)
                end
            elseif W.valid(ilc) then
                -- Supercharged bright white-amber lamp during the 4.5 s updraft surge after valve blow!
                pcall(ilc.SetLightColor,ilc,surging and {R=1.0,G=0.82,B=0.42,A=1} or {R=1.0,G=0.52,B=0.19,A=1},false)
                pcall(ilc.SetIntensity,ilc,surging and 58000 or 20000)
            end
            if m.time>=(b.shortSteamAt or 0) then
                b.shortSteamAt=m.time+(surging and 0.25 or 0.55)
                W.vfx(p,"steam",W.add(b.shortWorld,v(0,0,90)),surging and 2.6 or 1.8)
                if surging then
                    -- Rising vertical steam column up the chimney so the supercharged updraft is unmistakable!
                    W.vfx(p,"steam",W.add(b.shortWorld,v(0,0,900)),2.4)
                    W.vfx(p,"steam",W.add(b.shortWorld,v(0,0,1800)),2.4)
                end
                if not b.valveBlown and b.valveOff then
                    local vWp=m:getDeckPoint(b.valveOff)
                    W.vfx(p,"sparks",vWp,1.25)
                    W.vfx(p,"steam",vWp,1.0)
                end
                if W.len(sd)<4200 then W.fxAt(p,"hiss",b.shortWorld,surging and 1.1 or 0.92,surging and 0.55 or 0.38,"boiler_short_"..b.side) end
            end
            if sd.Z>30 and sd.Z<3320 and math.abs(sd.X)<460 and math.abs(sd.Y)<360 then
                local cm=p.CharacterMovement
                local vel=W.copy(cm.Velocity)
                local flow=W.add(b.shortWorld,b.shortPrev or b.shortWorld,-1)
                local gain=math.min(1,dt*7)
                -- Draw riders toward the jet axis between the truss and gallery.
                flow=W.add(flow,fwd,-sd.X*2.6*dt)
                flow=W.add(flow,right,-sd.Y*2.6*dt)
                vel.X=vel.X+gain*(flow.X/dt-vel.X)
                vel.Y=vel.Y+gain*(flow.Y/dt-vel.Y)
                vel.Z=math.max(vel.Z,(surging and 2350 or 1920)+flow.Z/dt)
                cm:SetMovementMode(3,0)
                if sd.Z>2960 then vel=W.add(vel,right,-b.side*2400*dt) end
                cm.Velocity=vel
                if runState then
                    runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.8)
                    runState.dip=math.max(runState.dip or 0,surging and 1.2 or 0.55)
                end
            end
        end

        -- Interactive spinning flywheel spokes (radius 350..1240 cm, 6 spokes at 28 deg/s).
        -- Rising side slingshots the player upward as a skill boost; opposing side clangs & deflects.
        if m.stage~="escaped" and m.time>=(b.spokeAt or 0) then
            local dy=q.Y-b.hub.Y
            if math.abs(dy)<300 then
                local dx=q.X-b.hub.X
                local dz=q.Z-b.hub.Z
                local r=math.sqrt(dx*dx+dz*dz)
                if r>350 and r<1240 then
                    local playerAng=math.deg(math.atan(dz,dx))
                    local wheelAng=wheelAngle(b,m.time)
                    local relAng=((playerAng-wheelAng)%60+60)%60
                    if relAng<10 or relAng>50 then
                        b.spokeAt=m.time+0.55
                        -- Tangential direction in hull XZ plane along wheel rotation.
                        local omega=math.rad(b.side*28)
                        local tx=-omega*dz
                        local tz=omega*dx
                        local tLen=math.sqrt(tx*tx+tz*tz)
                        if tLen>1e-3 then
                            tx,tz=tx/tLen,tz/tLen
                            local boost=(tz>0.15) and 1180 or 860
                            local outSign=dy>=0 and 1 or -1
                            local impulse=v(
                                fwd.X*tx*boost+up.X*tz*boost+right.X*outSign*380,
                                fwd.Y*tx*boost+up.Y*tz*boost+right.Y*outSign*380,
                                math.max(tz>0.15 and 760 or 260,fwd.Z*tx*boost+up.Z*tz*boost+right.Z*outSign*380)
                            )
                            local cm=p.CharacterMovement
                            if cm then
                                cm:SetMovementMode(3,0)
                                cm.Velocity=impulse
                            end
                            W.vfx(p,"sparks",pos,1.2)
                            W.fxAt(p,"ring",pos,tz>0.15 and 1.15 or 0.78,0.68,"flywheel_hit_"..b.side)
                            if tz<=0.15 then
                                local tools=p and p.BP_PlayerTools
                                if tools and (tools["Current Player Health"] or 0)>12 then
                                    tools["Current Player Health"]=tools["Current Player Health"]-10
                                    if m.stats then m.stats.damageTaken=(m.stats.damageTaken or 0)+10 end
                                end
                                if runState then runState.dip=math.max(runState.dip or 0,2.0) end
                            end
                        end
                    end
                end
            end
        end
    end
end
return Z
