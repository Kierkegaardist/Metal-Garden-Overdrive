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

function Z.breachGrate(p,m,b,source,wp)
    if not b or b.breached then return false end
    b.breached=true
    if b.grateInfo then
        b.grateInfo.hp=0
        b.grateInfo.revision=(b.grateInfo.revision or 0)+1
    end
    hide(b.grate,true)
    enableCol(b.grate,false)
    local pos=wp or m:getDeckPoint(b.grateOff)
    W.vfx(p,"wallBreak",pos,1.9)
    W.vfx(p,"sparks",pos,1.6)
    W.vfx(p,"steam",pos,2.2)
    W.fxAt(p,"impactLarge",pos,0.78,0.90,"boiler_breach_"..b.side)
    W.fxAt(p,"heavyDoor",pos,0.85,0.76,"boiler_door_"..b.side)
    if m.stats then m.stats.shortcutsBreached=(m.stats.shortcutsBreached or 0)+1 end
    if m.announce then m:announce("BOILER SHORTCUT BREACHED",3.0) end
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
    local wp=point or m:getDeckPoint(b.grateOff)
    W.vfx(p,"sparks",wp,1.15)
    W.fxAt(p,"ring",wp,1.25,0.65,"boiler_grate_hit_"..b.side)
    if part.hp<=0 then
        Z.breachGrate(p,m,b,coilPiercing and "coil" or (weapon or "weapon"),wp)
    end
    return coilPiercing
end

function Z.reset(m)
    local hpScale=(m.config and m.config.hpScale) or 1.0
    for _,b in ipairs(m.boilers or {}) do
        b.breached=false
        b.spokeAt=0
        b.shortSteamAt=0
        if b.grateInfo then
            local gHp=math.floor(120*hpScale+0.5)
            b.grateInfo.hp=gHp
            b.grateInfo.maxHp=gHp
        end
        hide(b.grate,false)
        enableCol(b.grate,true)
    end
    if m.stats then m.stats.shortcutsBreached=0 end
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
            grateOff=at(-2600,3520,-2800),
            shortcutVent=at(-2600,3080,-2860),
            breached=false,
            spokeAt=0,
            shortSteamAt=0,
        }
        table.insert(m.boilers,b)
        -- Leave the drop open below the overhead purchase.
        fixed(at(-3290,4400,-3400),v(1020,1790,95),"grate","nave"..tag)
        fixed(at(-2200,4930,-870),v(820,2200,190),"cementDark","truss"..tag)
        fixed(at(-2200,4930,-975),v(36,240,14),"amber")
        fixed(b.vent,v(1050,1240,100),"grate","vent"..tag)
        fixed(at(-1100,5100,-3330),v(1100,1290,80),"stripes")
        fixed(at(0,5100,300),v(1080,1330,100),"deck","rim"..tag)
        fixed(at(-550,5100,300),v(28,1180,48),"stripes")
        for _,k in ipairs({-1,1}) do
            fixed(at(-1100+k*460,5100,-3205),v(54,1060,16),"stripes")
            fixed(at(-1100,5100+k*680,-1480),v(105,105,3690),"pipe")
            fixed(at(-1100,5100+k*680,-40),v(142,142,95),"cementDark")
        end
        -- Sculpted brutalist outboard boiler transept gantry (replaces flat rectangular cube frame).
        local gOff=at(-1900,5850,0)
        local gRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
        if m.spawnPart then
            local gWp=L.localToWorld(gOff,hp,hr)
            local gWr=gRot and L.composeRot(hr,gRot) or hr
            local gantry=m.spawnPart("gantry",gWp,gWr,v(3560,580,4600),"cement",false)
            m:attachToHull(gantry,gOff,gRot)
        end
        -- Sculpted 24-segment cast-iron & steel industrial flywheel (1 actor per side, frees 32 actors).
        local pos=L.localToWorld(b.hub,hp,hr)
        if m.spawnPart then
            b.gear=m.spawnPart("flywheel",pos,hr,v(2400,420,2400),"iron",false)
        else
            b.gear=keep(W.box(p,pos,v(620,660,620),"cementDark",false,false,hr))
        end
        local lamp=keep(W.lamp(p,L.localToWorld(at(-1910,4530,-1810),hp,hr),true,3400,17500))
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
        b.grateInfo=gInfo
        fixed(at(-2600,3080,-2920),v(1040,760,84),"grate","shortcut_duct"..tag)
        fixed(at(-2600,3080,320),v(960,820,92),"deck","shortcut_exit"..tag)
    end
end

function Z.move(m,hp,hr,teleport,place)
    for _,b in ipairs(m.boilers) do
        place(b.gear,L.localToWorld(b.hub,hp,hr),L.composeRot(hr,{Pitch=b.side*m.time*28%360}),teleport)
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
        if d.Z>40 and d.Z<3530 and math.abs(d.X)<440 and math.abs(d.Y)<520 then
            local cm=p.CharacterMovement
            local vel=W.copy(cm.Velocity)
            -- Entrain the rider in the moving column while preserving steering.
            local flow=W.add(b.world,b.previous or b.world,-1)
            local gain=math.min(1,dt*4)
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

        -- Breached interior steam-duct shortcut: rapid vertical ribcage launch behind dorsal defenses.
        if b.breached and b.shortWorld then
            local sd=W.add(q,b.shortcutVent,-1)
            if m.time>=(b.shortSteamAt or 0) then
                b.shortSteamAt=m.time+0.55
                W.vfx(p,"steam",W.add(b.shortWorld,v(0,0,90)),1.8)
                if W.len(sd)<4200 then W.fxAt(p,"hiss",b.shortWorld,0.92,0.38,"boiler_short_"..b.side) end
            end
            if sd.Z>30 and sd.Z<3320 and math.abs(sd.X)<460 and math.abs(sd.Y)<360 then
                local cm=p.CharacterMovement
                local vel=W.copy(cm.Velocity)
                local flow=W.add(b.shortWorld,b.shortPrev or b.shortWorld,-1)
                local gain=math.min(1,dt*4.5)
                vel.X=vel.X+gain*(flow.X/dt-vel.X)
                vel.Y=vel.Y+gain*(flow.Y/dt-vel.Y)
                vel.Z=math.max(vel.Z,1920+flow.Z/dt)
                cm:SetMovementMode(3,0)
                cm.Velocity=vel
                if runState then runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.8) end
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
                    local wheelAng=(b.side*m.time*28)%360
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
