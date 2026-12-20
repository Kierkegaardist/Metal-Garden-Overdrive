-- Breakwater tactics. All decisions use encounter time and the existing swept
-- movement, traces and projectiles. No navigation mesh or per-actor timers.
local W=require("world")
local v,add,len,unit=W.v,W.add,W.len,W.unit
local Pack={}

-- Offsets are relative to the capsule. Leave navigation and facing alone.
-- If native animation replaces an axis, accept the new base on that axis.
local function basePose(mesh,last)
    local pos=W.copy(mesh.RelativeLocation)
    if last then
        for _,axis in ipairs({"X","Y","Z"}) do
            if math.abs(pos[axis]-last.written[axis])<0.001 then pos[axis]=last.base[axis] end
        end
    end
    return pos
end
function Pack.clearPose(e)
    local last=e.pose
    e.pose=nil
    if last and W.valid(e.actor) then
        local mesh=e.actor.Mesh
        if W.valid(mesh) and not mesh:IsAnySimulatingPhysics() then
            mesh:K2_SetRelativeLocation(basePose(mesh,last),false,{},false)
        end
    end
end
local function ease(t)
    t=math.max(0,math.min(1,t))
    return t*t*(3-2*t)
end
function Pack.animate(e,t,ground)
    local x,y,z=0,0,0
    if e.bite then
        local age=0.30-(e.bite-t)
        local load=ease(age/0.14)
        local strike=ease((age-0.15)/0.13)
        x,y,z=-8*load+21*strike,4*e.side*(load-strike),-6*load+7*strike
    elseif e.windup then
        local coil=ease(1-(e.windup-t)/0.23)
        x,z=-9*coil,-11*coil
    elseif not ground and t<(e.fly or 0) then
        local u=1-(e.fly-t)/0.4
        x,z=11*(1-u),5*math.sin(math.pi*u)
    elseif t<(e.recover or 0) then
        local back=ease((e.recover-t)/0.29)
        x,y,z=-5*back,4*back*e.side,-3*back
    elseif e.lock then
        local brace=ease((t-e.braceAt)/0.26)
        x,y,z=4*brace,3*brace*e.side,-5*brace
    end
    if e.shotAt then
        local u=(t-e.shotAt)/0.21
        local recoil=ease(u/0.17)*(1-ease((u-0.17)/0.83))
        x,z=x-recoil*(e.role=="rifle" and 10 or 7),z+3*recoil
    end
    if e.hitAt then
        local recoil=1-ease((t-e.hitAt)/0.28)
        x,y,z=x-9*recoil,y+6*e.side*recoil,z-4*recoil
    end
    local last=e.pose
    if not last and x==0 and y==0 and z==0 then return end
    local mesh=e.actor.Mesh
    if not W.valid(mesh) or mesh:IsAnySimulatingPhysics() then e.pose=nil return end
    local delta=v(x,y,z)
    if last then delta=add(delta,add(last.delta,delta,-1),math.exp(-32*(t-last.at))) end
    if len(delta)<0.06 then Pack.clearPose(e) return end
    local base=basePose(mesh,last)
    local written=add(base,delta)
    mesh:K2_SetRelativeLocation(written,false,{},false)
    e.pose={at=t,base=base,written=written,delta=delta}
end

function Pack.reset(e)
    Pack.clearPose(e)
    e.hitAt,e.shotAt,e.braceAt=nil,nil,nil
    W.destroy(e.rope)
    e.rope,e.lock,e.volley,e.bite,e.aim=nil,nil,nil,nil,nil
    e.windup,e.recover,e.around,e.probeAt,e.relocate=nil,nil,nil,nil,nil
    e.lane,e.sample,e.lastPos,e.jam=nil,nil,nil,nil
    e.fly,e.sightAt,e.edgeAt,e.outside=nil,nil,nil,nil
end

-- Losing the front rank opens a brief gap through the rest of the pack.
function Pack.breakthrough(s,point)
    if s.time<(s.scatterAt or 0) then return end
    s.scatterAt=s.time+0.52
    for _,e in ipairs(s.enemies) do
        if e.hound and not e.dead and not e.throw and e.lastPos then
            local d=add(e.lastPos,point,-1)
            if len(d)<465 then
                e.bite,e.windup,e.aim=nil,nil,nil
                e.recover=s.time+0.32
                e.away=unit(v(d.X,d.Y,0))
                e.attack=math.max(e.attack,s.time+0.55)
            end
        end
    end
end

-- Recalculate approach lanes at 7 Hz. Keep partners close enough for a
-- single slide while avoiding a single-file queue behind the leader.
local function approach(p,s,e,ep,dir,dist)
    if e.sample and s.time<e.sample then return e.lane end
    e.sample=s.time+0.145
    local cross=v(-dir.Y,dir.X,0)
    local bias=e.side*math.min(0.42,115/math.max(150,dist))
    local lane=add(dir,cross,bias)
    if e.role=="cutter" and dist>480 then
        local vel=p.CharacterMovement.Velocity
        local drift=math.max(-0.75,math.min(0.75,(vel.X*cross.X+vel.Y*cross.Y)/1300))
        lane=add(dir,cross,drift+e.side*math.min(0.85,(dist-480)/1100))
    end
    for _,other in ipairs(s.enemies) do
        if other~=e and other.lastPos and not other.dead then
            local d=add(ep,other.lastPos,-1)
            local gap=len(d)
            if gap<175 then lane=add(lane,v(d.X,d.Y,0),(175-gap)/math.max(1,gap)/190) end
        end
    end
    if e.lastPos and dist>480 and len(add(ep,e.lastPos,-1))<19 then
        e.jam=(e.jam or 0)+1
        if e.jam>=4 then
            e.side=-e.side
            e.around=add(dir,cross,1.9*e.side)
            e.probeAt=s.time+0.43
            e.jam=0
        end
    else e.jam=0 end
    e.lastPos,e.lane=ep,unit(lane)
    return e.lane
end

function Pack.runner(p,s,e,ep,pos,dir,dist,ground,detour,damage)
    local a,t=e.actor,s.time
    local m=a.CharacterMovement
    local height=pos.Z-ep.Z
    local range=len(add(pos,ep,-1))
    local jumper=e.role=="leaper"
    if e.bite then
        if t<e.bite then return end
        local hit=range<240 and dir.X*e.aim.X+dir.Y*e.aim.Y>0.42
            and t>=(s.biteAt or 0) and not W.hit(p,ep,pos,a)
        if hit then
            damage(p,pos,ep,7,1)
            s.biteAt=t+0.38
        end
        e.bite=nil
        e.recover=t+(hit and 0.35 or 0.57)
        e.away=v(-e.aim.Y*e.side,e.aim.X*e.side,0)
        if hit then a:LaunchCharacter(v(-dir.X*390,-dir.Y*390,180),true,true) end
        return
    end
    if e.windup then
        if t>=e.windup then
            e.windup=nil
            if ground and not W.hit(p,ep,add(ep,e.aim,240),a) then
                a:LaunchCharacter(v(e.aim.X*e.launch,e.aim.Y*e.launch,310),true,true)
                e.fly=t+0.4
            end
        end
        return
    end
    if t<(e.recover or 0) then
        if ground then m.MaxWalkSpeed=520 a:AddMovementInput(e.away,1,true) end
        return
    end
    if range<205 and t>=e.attack and t>=(s.nextBite or 0) then
        e.aim=dir
        e.bite=t+0.30
        e.attack=t+1.12
        s.nextBite=t+0.23
        a["Play Melee Anim"](a,false)
        if t>=(s.rushAt or 0) then
            W.fx(p,"skim",0.92,0.16)
            s.rushAt=t+0.48
        end
        return
    end
    if not ground then return end
    local lane=approach(p,s,e,ep,dir,dist)
    m.MaxWalkSpeed=e.role=="cutter" and 1370 or jumper and 990 or 1180
    if dist<285 and math.abs(height)<150 then
        -- Orbit occupied attack space instead of pinning the player.
        if range<205 or t<(s.nextBite or 0) then
            m.MaxWalkSpeed=610
            lane=unit(add(v(-dir.Y*e.side,dir.X*e.side,0),dir,-0.36))
        end
    elseif jumper and dist>610 and dist<1450 and math.abs(height)<185 and t>=e.leap
            and t>=(s.nextLeap or 0) and not W.hit(p,ep,pos,a) then
        -- Plant and show the launch direction. Never retarget during the charge.
        m:StopMovementImmediately()
        e.aim=dir
        e.windup=t+0.27
        e.launch=math.min(2150,dist*1.65)
        e.leap=t+2.35
        s.nextLeap=t+0.71
        return
    elseif height>120 and t>=e.leap and dist<1650 then
        local speed=math.min(1320,dist*0.91)
        a:LaunchCharacter(v(dir.X*speed,dir.Y*speed,1070),true,true)
        e.leap=t+1.45
        return
    elseif dist>380 then
        lane=detour(p,e,ep,lane,t) or lane
    end
    a:AddMovementInput(lane,1,true)
end

local function cancel(e)
    W.destroy(e.rope)
    e.rope,e.lock,e.volley=nil,nil,nil
end

-- Riflemen mark a fixed point. The closer heavy walks a three-shot burst
-- across a fixed lane. Both attacks leave a recovery window for a counter.
function Pack.gunner(p,s,e,ep,pos,dir,dist,ground,detour)
    local a,t=e.actor,s.time
    local rifle=e.role=="rifle"
    local m=a.CharacterMovement
    local hp=a["Total Health"]
    if hp<(e.hp or hp) and (e.lock or t>=(e.flinchAt or 0)) then
        cancel(e)
        e.attack=math.max(e.attack,t+0.94)
        e.relocate=t+0.82
        e.hitAt=t
        e.flinchAt=t+1.45
        e.side=-e.side
    end
    e.hp=hp
    if a["Is in Heavy Stagger State?"] then
        if e.lock then cancel(e) end
        e.attack=math.max(e.attack,t+0.35)
        return
    end
    local muzzle=add(add(ep,v(0,0,45)),dir,70)
    local distance=len(add(pos,ep,-1))
    local limit=rifle and s.arena.shotRange or 4400
    -- A sweep gunner stranded across a gorge can switch to a distant
    -- suppressing burst after trying to close for four seconds.
    if distance>limit then
        e.outside=e.outside or t
        if t-e.outside>4 then limit=math.min(s.arena.shotRange,5450) end
    else e.outside=nil end
    if e.lock then
        m.MaxWalkSpeed=0
        local target=add(e.lock,e.cross,e.volley*e.spacing)
        local wall=W.hit(p,muzzle,target,a)
        W.line(p,e,muzzle,wall or target,t>e.attack-0.18 and 4 or 1.7,rifle and "white" or "amber")
        if t<e.attack then return end
        if not wall then
            e.shotAt=t
            a["Play Gun Fire Anim"](a)
            local speed=rifle and 3500 or 2300
            s.bolts[#s.bolts+1]={pos=muzzle,source=ep,owner=a,dir=unit(add(target,muzzle,-1)),
                speed=speed,amount=rifle and 19 or 8,material=rifle and "white" or "amber",expire=t+2.5}
            if dist<3500 and e.volley<=0 and t>=(s.reportAt or 0) then
                W.fx(p,"air",1.24,0.14)
                s.reportAt=t+0.65
            end
        end
        if not rifle and e.volley<1 then
            e.volley=e.volley+1
            e.attack=t+0.19
        else
            cancel(e)
            e.side=-e.side
            e.relocate=t+0.94
            e.attack=t+(rifle and 2.45 or 2.85)
        end
        return
    end
    if t>=(e.sightAt or 0) then
        e.blocked=W.hit(p,muzzle,pos,a)~=nil
        e.sightAt=t+0.21
    end
    if ground then
        local moving=t<(e.relocate or 0)
        local stand=rifle and 3500 or 1780
        local push=math.max(-1.5,math.min(1.7,(dist-stand)/550))
        if e.blocked or distance>limit then push=1.8 end
        local move=unit(add(v(-dir.Y*e.side,dir.X*e.side,0),dir,push))
        move=detour(p,e,ep,move,t) or move
        m.MaxWalkSpeed=moving and 690 or rifle and 255 or 440
        if t>=(e.edgeAt or 0) then
            local nextFoot=add(ep,move,235)
            e.edge=not W.hit(p,nextFoot,add(nextFoot,v(0,0,-430)),a)
            if e.edge then e.side=-e.side end
            e.edgeAt=t+0.19
        end
        if not e.edge then a:AddMovementInput(move,1,true) end
    end
    if not ground or t<e.attack or t<(s.nextAim or 0) or distance>limit or e.blocked
            or W.hit(p,muzzle,pos,a) then return end
    m:StopMovementImmediately()
    local vel=p.CharacterMovement.Velocity
    local lead=unit(v(vel.X,vel.Y,0))
    e.braceAt=t
    e.lock=add(pos,lead,math.min(215,len(v(vel.X,vel.Y,0))*0.16))
    e.cross=v(-dir.Y*e.side,dir.X*e.side,0)
    e.spacing=math.min(315,dist*0.14)
    e.volley=rifle and 0 or -1
    e.attack=t+(rifle and 0.88 or 0.64)
    s.nextAim=t+1.42
end
return Pack
