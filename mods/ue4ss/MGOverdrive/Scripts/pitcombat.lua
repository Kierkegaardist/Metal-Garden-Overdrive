-- The arenas have no navmesh. Use CharacterMovement for swept movement and gravity.
local W=require("world")
local add,v,len,unit=W.add,W.v,W.len,W.unit
local Pack=require("pack")
local Records=require("records")
local P={regroup=Pack.reset}
local health="Current Player Health"
function P.start(p,s,layout)
    s.arena=layout
    s.bolts={}
    s.waveAt=0.8
    s.wave=0
    s.damageTaken=0
    s.lastRecord=nil
    s.wave5Recorded=false
    local t=p.BP_PlayerTools
    t["Has acquired Sniper Rifle?"]=true
    t["Has acquired Knife?"]=true
    t["Grenade Amount"]=3
    t["Has ever picked up a grenade?"]=true
    t["Melee Damage Amount"]=110
    t[health]=t["Max Player Health"]
    print("[",layout.name,"] ready hp ",t[health]," pellets ",t["Shotgun Number of Pellets in Shot"],"\n")
end
function P.stop(s)
    for _,b in ipairs(s.bolts) do W.destroy(b.rope) end
    for _,e in ipairs(s.enemies) do W.destroy(e.rope) end
end
function P.spawn(s,e,d)
    local a=e.actor
    e.hound=d.hound
    e.side=d[2]>0 and -1 or 1
    if s.arena.pack then
        e.role=d.role or (e.hound and "runner" or "rifle")
        e.side=d.side or e.side
        e.leap=s.time+0.55+0.12*((s.spawned or 0)%4)
    end
    e.attack=s.time+(e.side==1 and 1.1 or 1.75)
    e.turn=s.time+1
    if e.hound then
        a["Melee Collision"]:SetGenerateOverlapEvents(false)
    else
        a["Weapon"]=e.role=="rifle" and 1 or 0
        a["Equip Weapon"](a)
    end
    local c=a.Controller
    if W.valid(c) then
        c:StopMovement()
        if W.valid(c.BrainComponent) then c.BrainComponent:StopLogic("Pit") end
    end
    a["Total Health"]=e.hound and 95 or 100
    if s.arena.pack then a["Total Health"]=e.hound and 34 or 190 end
    a.CharacterMovement.bRunPhysicsWithNoController=true
    a.CharacterMovement.MaxWalkSpeed=e.hound and (s.arena.pack and 1160 or 880) or 640
end
-- A short forward sweep catches a dash before CharacterMovement brakes on a
-- runner. Only a confirmed native death clears its capsule. Never move the player.
function P.rush(p,s,r,dt)
    if r.vault or (r.grip and not r.grip.release) or p.BP_PlayerTools[health]<=0 then return end
    local m=p.CharacterMovement
    local vel=W.copy(m.Velocity)
    local speed=math.sqrt(vel.X^2+vel.Y^2)
    if speed<(r.glide and 820 or 1280) then return end
    local dir=v(vel.X/speed,vel.Y/speed,0)
    local pos=W.copy(p:K2_GetActorLocation())
    local reach=math.min(100,speed*math.min(dt,0.05)+14)
    local count,side,point=0,0,nil
    for _,e in ipairs(s.enemies) do
        local a=e.actor
        if e.hound and not e.dead and not e.throw and W.valid(a) and not a["Is Dead?"]
                and s.time-e.born>0.35 and s.time>=(e.ramAt or 0) then
            local ep=W.copy(a:K2_GetActorLocation())
            local d=add(ep,pos,-1)
            local along=d.X*dir.X+d.Y*dir.Y
            local lateral=d.Y*dir.X-d.X*dir.Y
            local gap=math.max(0,along-reach)
            if along>=0 and gap*gap+lateral*lateral<=112^2 and math.abs(d.Z)<135
                    and not W.hit(p,pos,ep,a) then
                e.ramAt=s.time+0.3
                a["Take Damage"](a,110,ep,pos,1,a.Mesh,false,false,false)
                if W.valid(a) and a["Is Dead?"] then
                    a.CapsuleComponent:SetCollisionEnabled(0)
                    side=math.abs(lateral)<8 and e.side or (lateral>0 and 1 or -1)
                    local kick=math.min(1950,speed*0.84)
                    local lift=(r.glide and 680 or 395)+kick*0.11
                    e.throw=add(v(dir.X*kick,dir.Y*kick,lift),v(-dir.Y,dir.X,0),side*480)
                    point=ep
                    count=count+1
                end
            end
        end
    end
    if count==0 then return end
    Pack.breakthrough(s,point)
    -- One reward per contact group. Preserve vertical travel and an already faster launch.
    local gain=math.min(155,math.max(0,2250-speed))
    m.Velocity=add(vel,dir,gain)
    if r.glide then
        r.glide.speed=math.max(r.glide.speed,speed+gain)
    elseif r.flow then
        -- Reuse the landing carry so braking cannot eat a breakthrough on contact.
        r.flow.carry,r.flow.untilTime=speed+gain,r.time+0.18
        r.flow.rushUntil=r.flow.untilTime
    end
    r.spent,r.dashAt=false,0
    if s.time>=(s.impactAt or 0) then
        s.impactAt=s.time+0.16
        r.ramAt,r.ramSide=r.time,side
        r.lag=v(-side*2.6,-4.8,2.1)
        r.dip=math.max(r.dip or 0,1.9)
        W.fx(p,"land",0.76,0.25)
        if W.fxAt and point then W.fxAt(p,"impactLarge",point,1.15,0.42,"rush_break") end
        if r.glide then W.dust(p,r,point,0.85) end
    end
end

-- Some death animations hand over to physics several frames after damage.
function P.toss(s,e)
    if s.time-e.diedAt>0.45 or not W.valid(e.actor) then e.throw=nil return end
    local mesh=e.actor.Mesh
    if W.valid(mesh) and mesh:IsAnySimulatingPhysics() then
        mesh:SetAllPhysicsLinearVelocity(e.throw,not e.rammed)
        e.throw=nil
    end
end
function P.kill(p,s,e,pos)
    Pack.clearPose(e)
    W.destroy(e.rope)
    e.rope=nil
    local a=e.actor
    if not W.valid(a) or a["Did Last Damage Come From Another Enemy?"] then return end
    local delta=add(a:K2_GetActorLocation(),pos,-1)
    if s.arena.pack and e.hound then
        e.rammed=e.throw~=nil
        if not e.rammed then
            -- Preserve the weapon's own impulse. Close kills get a stronger follow-through.
            local push=len(delta)<650 and 620 or 260
            e.throw=add(v(0,0,push*0.45),unit(v(delta.X,delta.Y,0)),push)
        end
    end
    if len(delta)>650 then return end
    local t=p.BP_PlayerTools
    if t[health]<=0 then return end
    t[health]=math.min(t["Max Player Health"],t[health]+(s.arena.pack and e.hound and 5 or 20))
    if s.time>=(s.rewardAt or 0) and not e.rammed then
        t["Play Health Flash Animation"](t)
        W.fx(p,"reward",1.16,0.19)
        s.rewardAt=s.time+0.55
    end
end
local function damage(p,pos,source,amount,kind,s)
    local t=p.BP_PlayerTools
    if t[health]>0 then
        -- Bypass campaign injuries and the last-chance pause at 1 HP.
        t[health]=math.max(0,t[health]-amount)
        if s then s.damageTaken=(s.damageTaken or 0)+amount end
        t["Play Damage Visual Effects"](t,pos,source,kind)
    end
end
-- Sweep against the player's vertical capsule, stopping at scenery first.
function P.contact(a,dir,travel,pos,half,radius)
    local rel=add(pos,a,-1)
    local horizontal=rel.X*dir.X+rel.Y*dir.Y
    local h=math.max(0,half-radius)
    local function near(u)
        local d=add(rel,dir,-math.max(0,math.min(travel,u)))
        return d.X^2+d.Y^2+math.max(0,math.abs(d.Z)-h)^2<=(radius+10)^2
    end
    -- Closest point to the cylinder axis or either spherical end.
    return near(horizontal/math.max(1e-9,dir.X^2+dir.Y^2))
        or near(horizontal+(rel.Z-h)*dir.Z) or near(horizontal+(rel.Z+h)*dir.Z)
end
function P.tick(p,s,dt,pos)
    local t=p.BP_PlayerTools
    if s.arena.wave and #s.queue==0 then
        local clear=true
        for _,e in ipairs(s.enemies) do if not e.dead then clear=false break end end
        if clear then
            if s.wave==5 and not s.wave5Recorded and s.arena and s.arena.name then
                s.wave5Recorded=true
                local rec=Records.record(s.arena.name,s.time or 0,{stats={damageTaken=s.damageTaken or 0}})
                s.lastRecord=rec
                if W.fx then W.fx(p,"reward",1.22,0.38,"wave5_clear") end
                print(string.format("[%s] RUN REPORT mode=%s time=%.1fs kills=%d dmg=%d medal=%s pb=%.1fs%s\n",
                    s.arena.name,s.arena.name,s.time or 0,s.kills or 0,math.floor(s.damageTaken or 0),
                    rec.medal,rec.bestTime or 0,rec.isNewBest and "(NEW)" or ""))
                print(string.format("[%s] 5-WAVE CLEAR time=%.1fs medal=%s pb=%.1fs%s\n",
                    s.arena.name,s.time or 0,rec.medal,rec.bestTime or 0,rec.isNewBest and " (NEW PB!)" or ""))
            end
            s.waveAt=s.waveAt or s.time+2.5
            if s.time>=s.waveAt then
                s.waveAt=nil
                s.wave=s.wave+1
                local z={name=s.arena.name,order=s.wave}
                local entries=s.arena.wave(s.wave,add(pos,s.origin,-1),p)
                if #entries==0 then
                    s.wave=s.wave-1
                    s.waveAt=s.time+0.9
                    return
                end
                for _,d in ipairs(entries) do s.queue[#s.queue+1]={z,d} end
                t["Grenade Amount"]=math.max(3,t["Grenade Amount"])
                if s.wave>1 and W.fxAt then W.fxAt(p,"horn",pos,1.06,0.36,"wave_horn") end
                print("[",z.name,"] wave ",s.wave," size ",#entries,"\n")
            end
        end
    end
    for i=#s.bolts,1,-1 do
        local b=s.bolts[i]
        local nextPos=add(b.pos,b.dir,dt*(b.speed or 1650))
        local wall=W.hit(p,b.pos,nextPos,W.valid(b.owner) and b.owner or nil)
        local cap=p.CapsuleComponent
        local hit=P.contact(b.pos,b.dir,len(add(wall or nextPos,b.pos,-1)),pos,
            cap:GetScaledCapsuleHalfHeight(),cap:GetScaledCapsuleRadius())
        if hit then
            damage(p,pos,b.source,b.amount or 9,0,s)
            if b.onHit then b.onHit(p,pos,b) end
        elseif wall and b.onWall then
            b.onWall(p,wall,b)
        end
        if hit or wall or s.time>b.expire then
            W.destroy(b.rope)
            table.remove(s.bolts,i)
        else
            W.line(p,b,add(nextPos,b.dir,-92),nextPos,b.width or 17,b.material or "amber")
            b.pos=nextPos
        end
    end
end
-- Sweep ahead at intervals. Commit to one side of a pier long enough
-- to clear the corner instead of switching direction on every tick.
local function detour(p,e,ep,dir,t)
    if t>=(e.probeAt or 0) then
        local _,normal=W.hit(p,ep,add(ep,dir,390),e.actor)
        e.probeAt=t+0.18
        e.around=nil
        if normal and math.abs(normal.Z)<0.6 then
            local tangent=v(-normal.Y,normal.X,0)
            local dot=tangent.X*dir.X+tangent.Y*dir.Y
            local sign=math.abs(dot)<0.1 and e.side or (dot>0 and 1 or -1)
            e.around=add(v(normal.X*0.1,normal.Y*0.1,0),tangent,sign)
            e.probeAt=t+0.6
        end
    end
    return e.around
end
function P.drive(p,s,e,ep,pos)
    local a,t=e.actor,s.time
    local delta=add(pos,ep,-1)
    local flat=v(delta.X,delta.Y,0)
    local dist,dir=len(flat),unit(flat)
    local m=a.CharacterMovement
    local ground=m.MovementMode==1
    -- Hold the facing during the bite so crossing behind beats the attack.
    local facing=(e.bite or e.windup or t<(e.fly or 0)) and e.aim or dir
    if e.lock and s.arena.pack then
        local aim=add(e.lock,e.cross,e.spacing*e.volley)
        facing=unit(add(aim,ep,-1))
    end
    local rot={Yaw=math.deg(math.atan(facing.Y,facing.X)),Pitch=0,Roll=0}
    -- A turn too small to see waits, but never longer than a tenth of a second.
    local turned=e.yaw and math.abs((rot.Yaw-e.yaw+180)%360-180) or 360
    if turned>.3 or t>=(e.turnAt or 0) then
        e.yaw,e.turnAt=rot.Yaw,t+.1
        a:K2_SetActorRotation(rot,false)
        if W.valid(a.Controller) then a.Controller:SetControlRotation(rot) end
    end
    if t-e.born<0.45 then return end
    if s.arena.crewDrive then
        return s.arena.crewDrive(p,s,e,ep,pos,dir,dist,ground,detour,damage)
    end
    if s.arena.pack then
        Pack.animate(e,t,ground)
        if e.hound then return Pack.runner(p,s,e,ep,pos,dir,dist,ground,detour,damage) end
        return Pack.gunner(p,s,e,ep,pos,facing,dist,ground,detour)
    end
    if e.hound then
        if e.bite then
            if t>=e.bite then
                if len(delta)<245 and not W.hit(p,ep,pos,a) then damage(p,pos,ep,18,1,s) end
                e.bite=nil
                a:LaunchCharacter(v(-dir.X*440,-dir.Y*440,220),true,true)
            end
        elseif t>=e.attack and len(delta)<200 then
            e.bite=t+0.24
            e.attack=t+1.05
            a["Play Melee Anim"](a,false)
            if t>=(s.rushAt or 0) then
                W.fx(p,"skim",0.92,0.18)
                s.rushAt=t+0.42
            end
        elseif ground and dist>100 then
            local around=s.arena.flank and dist>400 and detour(p,e,ep,dir,t)
            if around then
                a:AddMovementInput(around,1,true)
            elseif t>=(e.leap or 0) and (delta.Z>110 or dist>650 or W.hit(p,ep,add(ep,dir,190),a)) then
                local speed=math.min(1400,math.max(0,dist-180)/1.15)
                a:LaunchCharacter(v(dir.X*speed,dir.Y*speed,delta.Z>110 and 1120 or 565),true,true)
                e.leap=t+1.35
            else
                a:AddMovementInput(dir,1,true)
            end
        end
        return
    end
    if t>=e.turn then
        e.side=-e.side
        e.turn=t+1.35
        e.dash=t+0.31
    end
    local side=v(-dir.Y*e.side,dir.X*e.side,0)
    local move=unit(add(side,dir,math.max(-1.6,math.min(1.6,(dist-1550)/480))))
    if ground then
        m.MaxWalkSpeed=t<(e.dash or 0) and 1020 or 465
        if s.arena.flank then
            -- Hold a firing balcony for the first shot, then push in.
            if t-e.born<2.1 and len(delta)<s.arena.shotRange then move=v(0,0,0)
            else move=detour(p,e,ep,move,t) or move end
        end
        a:AddMovementInput(move,1,true)
    end
    local muzzle=add(add(ep,v(0,0,45)),dir,70)
    if e.lock then
        local tip=W.hit(p,muzzle,e.lock,a) or e.lock
        W.line(p,e,muzzle,tip,2,"amber")
    end
    if t>=e.attack then
        W.destroy(e.rope)
        e.rope=nil
        if (s.arena.shotRange and len(delta)>s.arena.shotRange) or W.hit(p,muzzle,pos,a) then
            e.attack=t+0.15
            e.lock=nil
        elseif not e.lock then
            e.lock=add(pos,p.CharacterMovement.Velocity,0.22)
            e.attack=t+0.38
        else
            a["Play Gun Fire Anim"](a)
            table.insert(s.bolts,{pos=muzzle,source=ep,dir=unit(add(e.lock,muzzle,-1)),owner=a,expire=t+3.4})
            e.lock=nil
            e.attack=t+(s.arena.shotGap or 1.28)
            if dist<3500 then W.fx(p,"air",1.35,0.13) end
        end
    end
end
return P
