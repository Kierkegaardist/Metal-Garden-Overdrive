local W=require("world")
local M=require("motion")
local F=require("foundry")
local v,add,unit=W.v,W.add,W.unit
local Flow=require("flow")
local G=require("grapple")
local C=require("combat")
local E=require("encounters")
local B=require("feedback")
local HUD=require("hud")
local Cut=require("cut")
C.setOwnerCheck(E.member)
local keys={}
-- Live test driver (tools/tests/overdrive_test.lua). Only test deploys copy it
-- next to these scripts; a production install has no such module.
local T
do
    local ok,mod=pcall(require,"overdrive_test")
    if ok then T=mod print("[OD] TEST DRIVER LOADED\n")
    elseif not tostring(mod):find("not found") then print("[OD] test driver error ",mod,"\n") end
end
local function interrupt(p,s)
    G.release(p,s)
    s.glide=nil
    s.slamming=nil
    if s.flow then s.flow.airStart=nil end
end
local function down(pc,name)
    keys[name]=keys[name] or {KeyName=FName(name)}
    return pc:IsInputKeyDown(keys[name])
end
local function input(pc)
    return {hook=down(pc,"MiddleMouseButton"),fire=down(pc,"LeftMouseButton") or down(pc,"Gamepad_RightTrigger"),
        slide=down(pc,"C") or down(pc,"LeftControl") or down(pc,"RightControl"),
        melee=down(pc,"ThumbMouseButton2") or down(pc,"Gamepad_RightShoulder"),
        dash=down(pc,"ThumbMouseButton") or down(pc,"LeftAlt"),
        jump=down(pc,"SpaceBar"),reset=down(pc,"F8"),
        shift=down(pc,"LeftShift"),kneel=down(pc,"K"),hud=down(pc,"H"),
        mutator=down(pc,"M"),music=down(pc,"N")}
end
local function detach(p,s)
    if s.original then
        p.CharacterMovement.GroundFriction=s.original.frictionGround
        p.CharacterMovement.BrakingDecelerationWalking=s.original.brakeGround
        if s.original.grav then p.CharacterMovement.GravityScale=s.original.grav end
    end
    if s.duck then p["Is crouch key held?"]=false p["Call Un-Crouch"](p) s.duck=nil end
    G.updateVault(p,s,true)
    G.reset(p,s)
    B.reset(s)
    s.glide=nil
    s.slamming=nil
    s.spent=false
    s.flow=nil
    s.knock,s.hookLock=nil,nil
    Cut.reset(s)
    G.restoreWater(p,s)
end
local function reward(p,s)
    s.spent=false
    s.dashAt,s.kickAt=0,0
    if not (s.arena and s.arena.pack) then W.fx(p,"reward",1.55,0.65) end
end
local function wall(p,pos,forward,right)
    for _,axis in ipairs({right,forward}) do
        for _,sign in ipairs({1,-1}) do
            local _,n=W.hit(p,pos,add(pos,axis,sign*104))
            if n and math.abs(n.Z)<0.35 then return n end
        end
    end
end
-- The stock game puts melee on C, and C is our slide. Taken off while the mod plays, put back
-- after. In memory only: the player's own settings file is never written.
local function freeSlideKey(enabled)
    if not StaticFindObject then return end
    local ok,err=pcall(function()
        local is=StaticFindObject("/Script/Engine.Default__InputSettings")
        if not W.valid(is) or not is.ActionMappings then return end
        local bound=false
        is.ActionMappings:ForEach(function(_,e)
            local x=e:get()
            if x.ActionName:ToString()=="Melee" and x.Key.KeyName:ToString()=="C" then bound=true end
        end)
        local map={ActionName=FName("Melee"),bShift=false,bCtrl=false,bAlt=false,bCmd=false,Key={KeyName=FName("C")}}
        if enabled and bound then is:RemoveActionMapping(map,true) keys.tookC=true
        elseif not enabled and keys.tookC and not bound then is:AddActionMapping(map,true) keys.tookC=nil end
    end)
    if not ok then print("[OD] slide key: ",tostring(err),"\n") end
end
local function tune(p,s,enabled)
    local m=p.CharacterMovement
    if not s.original then
        s.original={air=m.AirControl,fall=p["Fall Speed for Taking Damage"],
            brake=m.BrakingDecelerationFalling,friction=m.FallingLateralFriction,
            grav=m.GravityScale or 1.0}
    end
    local old=s.original
    m.AirControl=enabled and math.max(0.72,old.air) or old.air
    m.BrakingDecelerationFalling=enabled and 0 or old.brake
    m.FallingLateralFriction=enabled and 0 or old.friction
    p["Fall Speed for Taking Damage"]=enabled and -100000 or old.fall
    if not s.speeds then
        s.speeds={}
        for _,name in ipairs({"Walking Speed","Strafing Speed","MaxSprintSpeed","Current Max Sprint Speed","SprintAcceleration","Walking Acceleration","First Jump Height"}) do
            s.speeds[name]=p[name]
        end
        old.impulse=p.CrouchSlideImpulseStrength
        old.walk=m.MaxWalkSpeed
        old.frictionGround=m.GroundFriction
        old.brakeGround=m.BrakingDecelerationWalking
        old.jump=m.JumpZVelocity
        old.knife=p.BP_PlayerTools["Has acquired Knife?"]
    end
    for name,value in pairs(s.speeds) do
        local factor=name=="First Jump Height" and 1.06 or name=="Walking Speed" and 1.16 or 1.23
        p[name]=enabled and value*factor or value
    end
    m.GroundFriction=old.frictionGround
    m.BrakingDecelerationWalking=old.brakeGround
    -- Native Ctrl can initiate its own slide before the mod sees the press.
    p.CrouchSlideImpulseStrength=enabled and 0 or old.impulse
    m.MaxWalkSpeed=enabled and p["Walking Speed"] or old.walk
    m.JumpZVelocity=enabled and 705 or old.jump
    if not enabled and old.grav then m.GravityScale=old.grav end
    p.BP_PlayerTools["Has acquired Knife?"]=not enabled and old.knife
    s.enabled=enabled
    freeSlideKey(enabled)
    print("[OD] movement",enabled,"\n")
end
local function leave(p,s)
    HUD.reset(s)
    detach(p,s)
    C.reset()
    -- The session travels back to the menu, which tears down this world with
    -- its course and gunners. Never destroy active AI from inside the tick.
    E.forget()
    s.course=nil
end
local function tick(p,s,dt)
    local pc=p.Controller
    if not W.valid(pc) or not pc:IsLocalPlayerController() or dt<=0 then return end
    local m=p.CharacterMovement
    local mode=m.MovementMode
    local ground=mode==1 or mode==2
    local swimming=G.isSwimming(p)
    s.airborne=not ground and not swimming
    local pos=W.copy(p:K2_GetActorLocation())
    s.time=s.time+dt
    W.audioTime=s.time
    local t=s.time
    local want=T and T.tick(p,s,dt,pc)
    if p["Is Player Dead?"] or down(pc,"F7") or want=="quit" then
        leave(p,s)
        if s.original then tune(p,s,false) end
        s.quit()
        return
    end
    if not s.live then
        if t>12 then error("dock timeout") end
        if not s.masked then
            pc.PlayerCameraManager:SetManualCameraFade(1,{R=0,G=0,B=0,A=1},true)
            p:DisableInput(pc)
            s.masked=true
        end
        if not s.ready or s.liftPending or s.arenaPending or t<0.25 then return end
        if not s.course then
            if s.arena and s.arena.prepare and not s.arena.prepare(p,s) then return end
            s.course=F.enter(p,s.arena,s.liftFailed)
            return
        end
        if not ground or W.len(add(pos,F.origin,-1))>200 then return end
        local floor=W.hit(p,pos,add(pos,v(0,0,-200)))
        if not floor or math.abs(floor.Z-F.origin.Z)>10 then return end
        local tools=p.BP_PlayerTools
        for i=2,0,-1 do tools["Pick up Weapon"](tools,i) end
        tools["Call Weapon Switch"](tools,0)
        print("[OD] loadout",tools["Has acquired Pistol?"],tools["Has acquired Shotgun?"],tools["Has acquired Sniper Rifle?"],"\n")
        p:EnableInput(pc)
        pc.PlayerCameraManager:StartCameraFade(1,0,0.38,{R=0,G=0,B=0,A=1},true,false)
        tune(p,s,true)
        E.start(p,F.origin,s.arena)
        s.armOwner=p
        s.live=true
        print("[OD] dock ready ",pos.Z,"\n")
        return
    end
    G.updateVault(p,s)
    local k=input(pc)
    if T then T.keys(k,p,s,pc) end
    local prev=s.prev
    s.prev=k
    -- With shift only the words go: the fight has to be readable without them.
    if k.hud and not prev.hud then
        if k.shift then s.noWords=not s.noWords else s.hudHidden=not s.hudHidden end
    end
    -- A restart asked for on a ladder or halfway up a ledge waits until you are off it.
    if k.reset and not prev.reset then s.resetAsked=k.shift and "full" or "again" end
    HUD.tick(p,s,dt,E.status())
    local blocked=not p["Is Input Enabled?"] or p["All Input but Looking Disabled?"] or pc:IsMoveInputIgnored()
    if s.course and F.tick(p,s.course,pos,ground,dt,s.grip and s.grip.latched,s) then detach(p,s) return end
    E.weapons(p,s,k.fire,blocked or p["Is Player on Ladder?"] or p["Is currently Mantling?"])
    E.tick(p,dt)
    -- The ship hit us: the line is cut, and stays cut for a moment.
    if s.knock then
        G.cut(p,s)
        interrupt(p,s)
        s.hookLock=t+(s.knock.lock or 0)
        s.knock=nil
    end
    if s.arena and p.BP_PlayerTools["Current Player Health"]<=0 then
        s.resetAsked=nil
        detach(p,s)
        C.reset()
        E.restart(p,F.origin,s.arena)
        F.reset(p,s.course)
        pc.PlayerCameraManager:StartCameraFade(1,0,0.5,{R=0.4,G=0,B=0,A=1},true,false)
        return
    end
    -- But not for ever: death restarts from these too, and so may you after a second.
    s.resetWait=s.course and s.resetAsked and (s.resetWait or 0)+dt or 0
    if blocked or s.resetWait<1 and (p["Is Player on Ladder?"] or p["Is currently Mantling?"] or
        (not ground and mode~=3 and not swimming)) then detach(p,s) return end
    if s.course and s.resetAsked then
        local full=s.resetAsked=="full"
        s.resetAsked=nil
        detach(p,s)
        if full or s.arena then s.course.index=1 C.reset() E.restart(p,F.origin,s.arena) end
        F.reset(p,s.course,full)
        return
    end
    B.tick(p,s,dt)
    local fired,kill=C.tick(p,dt,not ground)
    if kill then reward(p,s) end
    local cam=pc.PlayerCameraManager
    local r=cam:GetCameraRotation()
    local yaw,pitch=math.rad(r.Yaw),math.rad(r.Pitch)
    local forward=v(math.cos(yaw),math.sin(yaw),0)
    local right=v(-forward.Y,forward.X,0)
    local aim=v(forward.X*math.cos(pitch),forward.Y*math.cos(pitch),math.sin(pitch))
    local eye=W.copy(cam:GetCameraLocation())
    local move=p:GetLastMovementInputVector()
    local wish=unit(v(move.X,move.Y,0))
    local vel=W.copy(m.Velocity)
    -- Keep native water checks from re-locking Z while breaching out of water
    -- on a grapple pull/skim or water-breach dash, and restore swimming once clear.
    local breachHold=(t<(s.waterBreachUntil or 0) and vel.Z>80) or (s.grip and s.grip.latched and not s.grip.release)
    if swimming and breachHold then
        G.exitWater(p,s,pos)
        mode,swimming=3,false
    elseif s.swimRestore and not breachHold and t>=(s.waterBreachUntil or 0) then
        G.restoreWater(p,s)
    end
    s.flow=s.flow or {}
    local f=s.flow
    HUD.aim(s,s.grip and not s.grip.release or G.ready(p,s,eye,aim))
    local lift=s.course and s.course.lift
    if s.course and s.course.machine and s.course.machine.toggleKneel and s.course.machine.impervious and k.kneel and not prev.kneel then
        s.course.machine:toggleKneel()
    end
    if s.course and s.course.machine and s.course.machine.cycleMutator and k.mutator and not prev.mutator then
        s.course.machine:cycleMutator(p)
    end
    if s.course and s.course.machine and s.course.machine.toggleMusic and k.music and not prev.music then
        s.course.machine:toggleMusic()
    end
    if s.original and s.original.grav then
        local targetGrav=s.original.grav*((s.course and s.course.machine and s.course.machine.gravityScale) or 1.0)
        if math.abs((m.GravityScale or 1.0)-targetGrav)>0.01 then m.GravityScale=targetGrav end
    end
    local deckVelocity
    local rise=0
    if lift and ground and lift.deck and (lift.speed or 0)>0 then
        local _,_,base=W.hit(p,pos,add(pos,v(0,0,-160)))
        if W.valid(base) and base:GetAddress()==lift.deck:GetAddress() then rise=lift.speed end
    elseif s.course and s.course.machine and s.course.machine.baseRise and ground then
        local _,_,base=W.hit(p,pos,add(pos,v(0,0,-180)))
        if W.valid(base) then
            local machine=s.course.machine
            rise=math.max(0,machine:baseRise(base,pos) or 0)
            if machine.deckVelocity then deckVelocity=machine:deckVelocity(base,pos) end
        end
    elseif f.rise and f.rise>0 and not ground and k.jump and not prev.jump and vel.Z>200 then
        -- Native Jump may have entered Falling before ReceiveTick. Only
        -- restore a missing vertical component, never double an engine launch.
        vel.Z=math.max(vel.Z,m.JumpZVelocity+f.rise)
        m.Velocity=vel
    end
    f.rise=rise
    Flow.input(f,t,k,prev,ground,vel)
    if k.melee and not prev.melee and t>=(f.meleeAt or 0) then
        B.endGesture(s)
        local tools=p.BP_PlayerTools
        tools["Has acquired Knife?"]=true
        tools["InpActEvt_Melee_K2Node_InputActionEvent_6"](tools,{KeyName=FName("ThumbMouseButton2")})
        tools["Has acquired Knife?"]=false
        f.meleeAt=t+0.55
        Cut.press(p,s)
    end
    Cut.tick(p,s,pos,vel,dt)
    local active=s.grip and not s.grip.release
    local free=not (active and k.hook) and not f.dash
    local before=f.airStart
    local low,start=false,false
    if swimming then
        s.glide,f.airStart=nil,nil
    else
        vel,low,start=Flow.low(f,t,k,prev,ground,vel,wish,forward,
            k.shift or p["IsSprinting?"] or f.running,s.speeds["Walking Speed"]*1.16,free)
    end
    f.running=ground and not low and (k.shift or p["IsSprinting?"])
    if f.airStart and not before then W.fx(p,"skim",1.24,0.42) end
    if p["IsCrouchSliding?"] then
        p["Stop Slide Timeline"](p)
        p["IsCrouchSliding?"]=false
    end
    if low then
        local released=s.duck and not p["Is crouch key held?"]
        p["Is crouch key held?"]=true
        if (not s.duck or released) and not p.bIsCrouched then p["Perform Crouch"](p) end
        s.duck=true
    elseif s.duck or (not ground and k.slide and p["Is crouch key held?"]) then
        p["Is crouch key held?"]=false
        p["Call Un-Crouch"](p)
        s.duck=nil
    end
    local boost=start and t>=s.slideAt and M.dot(vel,wish)>=-0.2*M.hlen(vel)
    local sliding=boost or (low and s.glide~=nil)
    local skating=ground and (s.glide or f.carry or (not low and k.shift and W.len(wish)>0)) and M.dot(wish,vel)>=0
    m.GroundFriction=skating and 0.65 or s.original.frictionGround
    m.BrakingDecelerationWalking=skating and 140 or s.original.brakeGround
    if f.landed and not boost and f.vel.Z < -480 then
        s.dip=math.min(5,-f.vel.Z/300)
        if f.vel.Z < -850 then B.land(p,s,math.min(1,-f.vel.Z/1900)) end
    end
    if ground and not low and not p.bIsCrouched and W.len(wish)>0 and not p.BP_PlayerTools["Is Aiming?"] then
        local sprint=k.shift or p["IsSprinting?"]
        local target=sprint and s.speeds.MaxSprintSpeed*1.23 or s.speeds["Walking Speed"]*1.16
        p["Strafing Speed"]=target
        m.MaxWalkSpeed=target
        local along=M.dot(vel,wish)
        if along>=0 and along<target then
            f.pace=math.min(target,math.max(along,f.pace or 0)+dt*3250)
            vel=add(vel,wish,f.pace-along)
        else
            f.pace=math.max(0,math.min(target,along))
        end
    end
    if not ground or W.len(wish)==0 or low or p.BP_PlayerTools["Is Aiming?"] then
        f.pace=nil
        p["Strafing Speed"]=s.speeds["Strafing Speed"]*1.16
    end
    if ground then
        if s.slamming then
            local slam=s.slamming
            s.slamming=nil
            local machine=s.course and s.course.machine
            local dmgMult=(machine and machine.damageDealtMult) or 1.0
            W.vfx(p,"dustWide",pos,2.6)
            W.vfx(p,"sparks",pos,1.6)
            W.fxAt(p,"impactLarge",pos,0.78,0.88,"grapple_slam")
            s.dip=math.max(s.dip or 0,4.5)
            s.spent=false
            s.dashAt=0
            if machine and machine.onSlam then
                machine:onSlam(p,pos,950,110*dmgMult)
            end
        end
        vel=Flow.carry(f,t,vel,wish,sliding)
        -- Damp residual world-space turning-tangent kick when landing idle on a moving Colossus hull.
        if f.landed and not boost and not s.glide and W.len(wish)<0.05 and (not active or not k.hook)
                and s.course and s.course.machine and s.course.machine.stableFloor then
            local _,_,base=W.hit(p,pos,add(pos,v(0,0,-180)))
            if W.valid(base) and not s.course.machine:stableFloor(base) then
                s.hullLandDampUntil=t+0.18
            end
        end
        if s.hullLandDampUntil and t<=s.hullLandDampUntil then
            if boost or s.glide or W.len(wish)>=0.05 or (active and k.hook) then
                s.hullLandDampUntil=nil
            else
                f.carry=nil
                vel=v(0,0,vel.Z)
            end
        else
            s.hullLandDampUntil=nil
        end
        m.Velocity=vel
        s.spent=false
    elseif swimming then
        if s.slamming then
            s.slamming=nil
            W.fxAt(p,"waterSplash",pos,0.92,0.72,"slam_water")
            W.vfx(p,"steam",pos,1.5)
        end
        -- Let native swimming drive movement until the player grapples or dashes out.
        s.spent=false
    elseif not active or not k.hook then
        if not s.slamming and t>=(s.cutHold or 0) and ((k.slide and k.melee and (t<(s.slamWindowUntil or 0) or vel.Z<-420))
                or (k.slide and not prev.slide and vel.Z<-780)) then
            s.slamming={start=t}
            W.fx(p,"skim",0.68,0.58,"slam_dive")
        end
        if s.slamming then
            vel=v(vel.X*0.92,vel.Y*0.92,math.min(vel.Z,-1750))
            m.Velocity=vel
        else
            if t<(f.rushUntil or 0) then vel=Flow.carry(f,t,vel,wish,false) end
            vel=Flow.strafe(vel,wish,dt*(f.airStart and 1.65 or 1))
            m.Velocity=vel
        end
    end
    -- Ground braking otherwise consumes the impulse in a handful of frames.
    -- Follow the velocity left by collision resolution, never drive into a wall.
    if s.glide then
        local velocity=W.copy(m.Velocity)
        local speed=math.sqrt(velocity.X^2+velocity.Y^2)
        local age=t-s.glide.start
        if not low or not ground or age>1.04 or speed<90 or f.dash or (active and k.hook) or M.dot(velocity,wish)<-speed*0.2 then
            s.glide=nil
        else
            velocity=Flow.strafe(velocity,wish,dt*math.min(0.82,0.32+age))
            local gain=math.max(1,M.coast(s.glide.speed,age)/speed)
            vel=v(velocity.X*gain,velocity.Y*gain,velocity.Z)
            m.Velocity=vel
        end
    end
    if not ground and t>=s.kickAt and (f.jump or t>=(f.scan or 0)) then
        f.scan=t+0.055
        local n=wall(p,pos,forward,right)
        if n then f.wall=n f.wallUntil=t+0.085 end
    end
    if not k.hook and active then
        if s.grip.latched and s.grip.taut and not s.grip.enemy and not ground then
            vel=M.sling(vel,add(s.grip.anchor,pos,-1),1-(s.grip.reel or 0))
            m.Velocity=vel
        end
        G.release(p,s)
    end
    if boost then
        s.slideAt=t+0.5
        vel=M.slide(vel,M.hlen(vel)>90 and vel or (W.len(wish)>0 and wish or forward))
        W.fx(p,"skim",0.78,0.6)
        s.glide={speed=M.hlen(vel),start=t}
        m.Velocity=vel
    end
    if fired or (f.dash and not s.spent and t>=s.dashAt) or (k.hook and active) then f.plant,f.over,f.lipEnd=nil,nil,nil end
    if fired then
        interrupt(p,s)
        if swimming then G.exitWater(p,s,pos) else m:SetMovementMode(3,0) end
        local blast=M.recoil(vel,aim,ground and not sliding)
        if ground then blast.Z=math.max(blast.Z,115)+rise end
        m.Velocity=blast
        return
    end
    -- A press stays live for a moment, so an edge you are about to sweep onto counts.
    if k.hook and not prev.hook then s.castUntil=t+G.BUFFER end
    if s.castUntil then
        if k.hook and t<(s.hookLock or 0) then s.castUntil=s.hookLock+G.BUFFER   -- held through the lock
        elseif k.hook and t<=s.castUntil then
            G.cast(p,s,eye,aim)
            if s.grip and not s.grip.release then s.castUntil,s.glide,f.airStart=nil,nil,nil end
        else
            s.castUntil=nil
            G.whiff(p,s)
        end
    end
    if f.dash and not s.spent and t>=s.dashAt then
        interrupt(p,s)
        f.dash,f.edge=nil,nil
        f.leap=ground and t+0.16 or nil
        s.spent=true
        s.dashAt=t+0.41
        local d=M.dash(v(vel.X,vel.Y,math.min(0,vel.Z)),W.len(wish)>0 and wish or forward)
        d.Z=math.max(swimming and 460 or (ground and 285 or 230),vel.Z)
        f.thrust=t+0.115
        if f.jump and ground then d.Z=790 f.jump,f.leap=nil,nil end
        if swimming then G.exitWater(p,s,pos) else m:SetMovementMode(3,0) end
        d.Z=d.Z+rise
        m.Velocity=d
        B.dash(p,s,add(d,vel,-1),forward,right,ground)
        return
    end
    if f.thrust and not ground and t<f.thrust and not active and vel.Z>0 then
        vel.Z=math.max(vel.Z,200)
        m.Velocity=vel
    end
    if ground or active then f.thrust=nil end
    if ground then
        f.plant,f.over,f.lipEnd=nil,nil,nil
    end
    local running=ground and not low and not f.jump and M.dot(wish,vel)>(k.shift and 580 or 700)
    if (running or (not ground and not swimming)) and not s.vault and not active then
        if f.plant then
            local push=Flow.climb(f,t,vel,wish,k.jump)
            if f.over then push=v(0,0,push.Z) end
            m.Velocity=push
            if not f.plant then W.sound(p,1.15,true) end
            return
        end
        if f.over then
            local over=f.over
            if t>over.untilTime or vel.Z<=0 or M.dot(wish,f.lipDir)<-0.2 then
                f.over=nil
            elseif pos.Z-p.CapsuleComponent:GetScaledCapsuleHalfHeight()>over.top+2 then
                f.over=nil
                vel=v(over.velocity.X,over.velocity.Y,math.min(vel.Z,over.cap or vel.Z))
                m.Velocity=vel
            elseif over.drift then
                return
            else
                m.Velocity=v(0,0,vel.Z)
                return
            end
        end
        local reach=not ground and k.jump and W.len(wish)>0 and M.dot(wish,vel)>0
        local lift
        if t<=(f.lipEnd or 0) and k.jump then
            lift=Flow.launch(f,vel)
        else
            lift=Flow.lip(p,f,t,pos,vel,wish,reach)
        end
        if lift then
            if ground then m:SetMovementMode(3,0) end
            m.Velocity=lift
            B.push(p,s,"vault",f.plant and 1 or 0.35)
            if f.plant or not f.lipEnd then
                s.spent=false
                if not f.plant then W.sound(p,1.15,true) end
            end
            return
        end
    end
    if f.jump then
        local n=f.wall and t<=f.wallUntil and f.wall
        local line=s.grip and s.grip.latched and not s.grip.release
        -- Hanging from a wall and pushing into it means up, not away.
        if line and n and M.dot(wish,n)<-0.3 then n=nil end
        if not ground and not swimming and n and t>=s.kickAt then
            interrupt(p,s)
            f.jump,f.edge,f.wall,f.leap=nil,nil,nil,nil
            s.spent=false
            s.kickAt=t+0.21
            B.push(p,s,"kick",nil,-M.dot(n,right))
            m.Velocity=M.kick(vel,n,wish)
            W.sound(p,0.87,true)
            return
        elseif ground or t<=(f.edge or 0) or t<=(f.leap or 0) or line then
            local height=t<=(f.leap or 0) and 790 or m.JumpZVelocity
            if line and not s.grip.enemy then vel=G.leap(p,s,pos,vel,wish) height=vel.Z
            elseif line then height=850 end
            interrupt(p,s)
            f.jump,f.edge,f.leap=nil,nil,nil
            B.push(p,s,"leap",nil,M.dot(wish,right))
            -- This custom launch overwrites UE's velocity after switching
            -- to Falling. Carry the deck exactly once on grounded jumps.
            if deckVelocity and ground and not swimming then
                vel.X=vel.X+deckVelocity.X
                vel.Y=vel.Y+deckVelocity.Y
                rise=math.max(0,deckVelocity.Z)
            end
            vel.Z=math.max(vel.Z,height+rise)
            if swimming then G.exitWater(p,s,pos) else m:SetMovementMode(3,0) end
            m.Velocity=vel
            W.sound(p,1.1,true)
            return
        end
    end
    if s.grip then
        G.tick(p,s,dt,eye,aim,right,pos,vel,wish,ground)
    end

end
-- The game ticks the player at most 100 times a second. On a faster screen the line, the
-- arm and the steering would skip frames, so that limit is lifted while the hook is out.
local function pace(p,s)
    local every=p.PrimaryActorTick
    if not every then return end
    if s.grip then
        if every.TickInterval>0 then s.tickEvery=every.TickInterval every.TickInterval=0 end
    elseif s.tickEvery then
        every.TickInterval,s.tickEvery=s.tickEvery,nil
    end
end
local function step(p,s,dt)
    tick(p,s,dt)
    pace(p,s)
    if s.flow then
        if s.arena and s.arena.pack and dt>0 then E.rush(p,s,dt) end
        s.flow.vel=W.copy(p.CharacterMovement.Velocity)
    end
end
local state
local function run(obj,delta,quit,arena)
    local p=obj:get()
    -- One token per run. Pawn addresses can repeat after a world reload.
    if not state or state.quit~=quit then
        C.reset()
        E.forget()
        state={time=0,prev={},dashAt=0,kickAt=0,slideAt=0}
        state.quit=quit
        state.arena=arena
        W.prepare(state,true)
        F.prepare(state)
        print("[OD] player ready\n")
    end
    if state.failed then return end
    local ok,err=pcall(step,p,state,delta:get())
    if not ok then
        state.failed=true
        print("[OD] ERROR ",err,"\n")
        pcall(leave,p,state)
        if state.original then pcall(tune,p,state,false) end
        quit()
    end
end
local api=require("session")(run)
if T then T.init(api,{F=F,E=E,G=G,W=W}) end
