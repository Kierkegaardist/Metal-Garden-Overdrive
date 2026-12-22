local W,M,A=require("world"),require("motion"),require("arm")
local E=require("encounters")
local G={}
local v,add=W.v,W.add
local CAST,RELEASE=A.launch,A.releaseTime
local function clamp(x) return math.max(0,math.min(1,x)) end
local function blend(x,target,dt,rate)
    return (x or 0)+(target-(x or 0))*(1-math.exp(-dt*rate))
end
local function clear(g)
    for _,piece in ipairs(g.parts) do W.destroy(piece.rope) end
    g.parts={}
end
function G.isWaterSurface(actor,component)
    local function match(obj)
        if not W.valid(obj) or not obj.GetFullName then return false end
        local ok,name=pcall(obj.GetFullName,obj)
        if not ok or type(name)~="string" then return false end
        local low=name:lower()
        return low:find("waterplane",1,true)~=nil
            or low:find("water_plane",1,true)~=nil
            or low:find("watersurface",1,true)~=nil
            or low:find("water_surface",1,true)~=nil
            or low:find("watervolume",1,true)~=nil
    end
    return match(actor) or match(component)
end
function G.isSwimming(p)
    local m=p and p.CharacterMovement
    local mode=m and m.MovementMode
    return mode==4 or (p and p["Is Player Swimming?"]==true)
end
function G.exitWater(p,s,pos)
    if s.swimRestore==nil then
        s.swimRestore={
            canSwim=p["Can Player Swim in Current Water Volume?"]==true,
            overlap=p["Is Player Overlapping Water Surface"]==true,
            waterTop=p["Z Location of Current Water Volume Top"],
        }
    end
    if p["Can Player Swim in Current Water Volume?"]~=nil then
        p["Can Player Swim in Current Water Volume?"]=false
    end
    if p["Is Player Swimming?"]~=nil then p["Is Player Swimming?"]=false end
    if p["Is Player Overlapping Water Surface"]~=nil then p["Is Player Overlapping Water Surface"]=false end
    if p["Stop Swimming"] then pcall(p["Stop Swimming"],p) end
    if p["Player is no longer Overlapping Water Surface"] then pcall(p["Player is no longer Overlapping Water Surface"],p) end
    if p["Enable Gravity"] then pcall(p["Enable Gravity"],p) end
    p.CharacterMovement:SetMovementMode(3,0)
    local now=s.time or 0
    s.waterBreachUntil=math.max(s.waterBreachUntil or 0,now+0.45)
    s.waterLift=true
    if now>=(s.waterFxAt or 0) then
        s.waterFxAt=now+0.55
        W.fx(p,"skim",0.96,0.42,"water_breach_whoosh",0.4)
        if pos then
            W.fxAt(p,"waterSplash",pos,1.22,0.58,"water_breach_splash",0.45)
            W.vfx(p,"steam",add(pos,v(0,0,-35)),0.85)
        end
        s.lag=add(s.lag or v(0,0,0),v(0,-1.8,2.2),0.65)
    end
end
function G.restoreWater(p,s)
    local r=s.swimRestore
    if r then
        if W.valid(p) then
            if p["Can Player Swim in Current Water Volume?"]~=nil and r.canSwim then
                p["Can Player Swim in Current Water Volume?"]=true
            end
            -- If the player stayed submerged after releasing, re-enable water overlap
            -- so native swimming resumes smoothly.
            local pos=p.K2_GetActorLocation and p:K2_GetActorLocation()
            if r.overlap and r.waterTop and pos and pos.Z<r.waterTop then
                if p["Player is Overlapping Water Surface"] then
                    pcall(p["Player is Overlapping Water Surface"],p,r.canSwim,r.waterTop)
                elseif p["Is Player Overlapping Water Surface"]~=nil then
                    p["Is Player Overlapping Water Surface"]=true
                end
            end
        end
        s.swimRestore=nil
    end
    s.waterBreachUntil=nil
end
-- Ignore water-surface planes/volumes so casting from or dipping into water
-- never latches onto the bay surface or falsely breaks line of sight.
local function trace(p,a,b,ignore)
    local pt,n,actor,comp=W.hit(p,a,b,ignore)
    if not pt or not G.isWaterSurface(actor,comp) then return pt,n,actor,comp end
    local ignored={p}
    if ignore then ignored[#ignored+1]=ignore end
    for _=1,3 do
        if W.valid(actor) then ignored[#ignored+1]=actor end
        pt,n,actor,comp=W.hit(p,a,b,nil,ignored)
        if not pt or not G.isWaterSurface(actor,comp) then return pt,n,actor,comp end
    end
    return nil
end
function G.updateVault(p,s,force)
    if s.vault and (force or s.time>=s.vault.untilTime) then
        if W.valid(s.vault.actor) then p.CapsuleComponent:IgnoreActorWhenMoving(s.vault.actor,false) end
        s.vault=nil
    end
end
-- A movement gesture already posing the same arm keeps it: its owner resets it.
local function handedOff(s,g)
    return s.gesture and s.gesture.p==g.player
end
function G.reset(p,s)
    if s.grip then
        if s.grip.resume then s.grip.resume() end
        clear(s.grip)
        if not handedOff(s,s.grip) then A.reset(s.grip.player) end
        s.grip=nil
    end
end
function G.release(p,s)
    local g=s.grip
    if not g or g.release then return end
    if g.resume then g.resume() g.resume=nil end
    g.release=s.time
    g.from=g.tip
    g.returnShape=g.shape
    if g.latched then
        local load=g.load or 0
        s.lag=add(s.lag or v(0,0,0),v(1.6*(g.side or 0),-2.4,1.3),load)
        s.slamWindowUntil=math.max(s.slamWindowUntil or 0,(s.time or 0)+1.65)
        -- Kinetic Slingshot Boost off hero Colossus moving/aerial mounts (bow grab, keel bell, perches, cranes).
        local role=g.mountRole
        if role and load>0.2 and (role=="grab_mount" or role=="bell" or role:find("^z3perch") or role:find("^z3cranebeam") or role:find("^stirrup")) then
            local cm=p and p.CharacterMovement
            if cm and cm.Velocity then
                local vel=W.copy(cm.Velocity)
                local dir=W.unit(add(g.anchor,p:K2_GetActorLocation(),-1))
                vel=add(vel,dir,320*load)
                vel.Z=math.max(vel.Z+260*load,620)
                cm:SetMovementMode(3,0)
                cm.Velocity=vel
                local pp=p.K2_GetActorLocation and p:K2_GetActorLocation() or nil
                local m=s.course and s.course.machine
                if role=="grab_mount" and m and m.grabPVel then
                    -- The bucket kicks back against the pull and sheds its water.
                    m.grabPVel=m.grabPVel-5*load*(dir.X>=0 and 1 or -1)
                    m.grabRVel=m.grabRVel+3*load
                    for i=-1,1 do W.vfx(p,"vapor",add(g.anchor,v(i*130,-i*90,-420)),0.9) end
                elseif pp then
                    W.vfx(p,"steam",pp,1.5)
                    W.vfx(p,"sparks",pp,1.2)
                end
                W.fx(p,"skim",1.28,0.48,"col_slingshot",0.35)
            end
        end
    end
    g.latched=false
end
function G.cast(p,s,eye,aim)
    local reach=s.arena and s.arena.reach or M.cfg.PULL_RANGE
    local anchor,_,actor,component=trace(p,eye,add(eye,aim,reach))
    local enemy=E.resolve(actor)
    -- The trace already excludes cosmetic lights, trim and cable. Only living
    -- encounter pawns can be tracked. A corpse must not become a fixed point.
    if not anchor or (not enemy and E.member(actor)) or W.len(add(anchor,eye,-1))<130 then
        return
    end
    local flight=0.032+W.len(add(anchor,eye,-1))/31500
    local owner=s.armOwner or p
    s.gesture=nil -- only transfer ownership once the cast has a valid target
    if s.grip then owner=s.grip.player G.release(p,s) clear(s.grip) end
    s.grip={reach=reach,enemy=enemy,player=owner,anchor=anchor,start=s.time,flight=flight,parts={},traceAt=0,stroke=0,load=0}
    local machine=s.course and s.course.machine
    if machine then
        local follow,fixed,pull=machine:mount(actor,component,anchor)
        if fixed then s.grip.validate=follow else s.grip.mount=follow end
        s.grip.pull=pull
        if follow and machine.zone then s.grip.mountRole=machine.tracked[actor:GetAddress()].role end
    end
    -- A long rising cast can catch the underside of an overhanging road.
    -- Sample beyond its rim once. Never infer a landing from a vertical face.
    if s.arena and s.arena.reach and not enemy and not s.grip.mount and anchor.Z>eye.Z+450 then
        local dir=W.unit(v(anchor.X-eye.X,anchor.Y-eye.Y,0))
        for _,step in ipairs({400,900,1350}) do
            local inside=add(anchor,dir,step)
            local top,n=W.hit(p,add(inside,v(0,0,1800)),add(inside,v(0,0,-300)))
            if top and n.Z>0.82 and top.Z>=anchor.Z-60 and top.Z-anchor.Z<950 then
                -- A hit under a deck may be well behind the near edge.
                for back=200,2400,200 do
                    local test=add(anchor,dir,-back)
                    local lip,normal=W.hit(p,add(test,v(0,0,1250)),add(test,v(0,0,-200)))
                    if not lip or normal.Z<0.7 or math.abs(lip.Z-top.Z)>350 then break end
                    top=lip
                end
                s.grip.rim=top
                break
            end
        end
    end

end
-- A traveling bow follows the cast, closes at the anchor and runs back
-- toward the wrist. The endpoints stay fixed even in a tight turn.
local function cable(p,g,a,b,slack,right,wave,sweep,open)
    local d=add(b,a,-1)
    local dir=W.unit(d)
    -- Transport the hook orientation along the cable. Camera yaw must
    -- never spin the prongs or reverse the bow at the side of a swing.
    local ref=g.cross or right
    local axis=add(ref,dir,-M.dot(dir,ref))
    if W.len(axis)<0.05 then
        ref=math.abs(dir.Z)<0.85 and v(0,0,1) or v(1,0,0)
        axis=add(ref,dir,-M.dot(dir,ref))
    end
    axis=W.unit(axis)
    g.cross=axis
    g.shape={sag=slack,wave=wave,sweep=sweep,open=open}
    local size=clamp(W.len(d)/31)
    local down=add(v(0,0,-1),dir,dir.Z)
    local prev=a
    local function segment(i,x,y,width,mat)
        g.parts[i]=g.parts[i] or {}
        W.line(p,g.parts[i],x,y,width,mat)
    end
    for i=1,8 do
        local u=i/8
        local arc=4*u*(1-u)
        local q=add(a,d,u)
        q=add(q,down,slack*arc)
        q=add(q,axis,arc*sweep*math.sin(5.2*u-wave))
        segment(i,prev,q,0.82,"amber")
        prev=q
    end
    segment(9,add(b,dir,-31*size),b,5*size,"brace")
    for i=10,11 do
        local tine=add(add(b,dir,(-22+10*open)*size),axis,(i==10 and -1 or 1)*(4+10*open)*size)
        segment(i,b,tine,3*size,"brace")
    end
end
function G.contact(prev,delta)
    prev=prev or delta
    local step=add(delta,prev,-1)
    local t=math.max(0,math.min(1,-M.dot(prev,step)/math.max(0.001,M.dot(step,step))))
    return W.len(add(prev,step,t))<=188
end
function G.tick(p,s,dt,eye,aim,right,pos,vel,wish,ground)
    local g=s.grip
    if not g then return end
    local age=s.time-g.start
    if g.resume and s.time>=g.resumeAt then g.resume() g.resume=nil end
    if g.enemy and not g.release then
        local actor=g.enemy.actor
        if E.resolve(actor)~=g.enemy then G.release(p,s)
        else g.anchor=add(actor:K2_GetActorLocation(),v(0,0,38)) end
    end
    if g.validate and not g.release and not g.validate() then G.release(p,s) end
    local baseVelocity
    if g.mount and not g.release then
        local point=g.mount()
        if not point then G.release(p,s)
        else
            baseVelocity=M.scale(add(point,g.anchor,-1),1/math.max(dt,0.001))
            g.anchor=point
            -- An anchor that jumps has been reset. A ship shaking itself is meant
            -- to be held on to, however fast it takes the anchor with it.
            local machine=s.course and s.course.machine
            local rolling=machine and machine.loco and math.abs(machine.loco.shakeRoll or 0)>.05
            if W.len(baseVelocity)>(rolling and 14000 or 3600) then G.release(p,s) return end
            -- Solve in the contact frame. World velocity already includes
            -- the impulse on release, including a rotating rim's tangent.
            vel=add(vel,baseVelocity,-1)
        end
    end
    local delta=add(g.anchor,pos,-1)
    local dist=W.len(delta)
    local catch=age-CAST-g.flight
    if (not g.enemy and dist<((g.mount or g.pull) and 35 or 155)) or dist>(g.reach or M.cfg.PULL_RANGE)+180 then G.release(p,s) end
    if not g.release and catch>=0 and (g.enemy or s.time>=g.traceAt) then
        g.traceAt=s.time+0.075
        local obstruction,_,blocker=trace(p,eye,g.anchor,g.enemy and g.enemy.actor)
        if obstruction and not (g.mount and blocker and g.mount(blocker)) and W.len(add(obstruction,g.anchor,-1))>(g.enemy and 2 or 65) then G.release(p,s) end
    end
    local axis=W.unit(delta)
    local along=M.dot(vel,axis)
    local lateral=M.dot(vel,right)-along*M.dot(axis,right)
    local side=M.dot(axis,right)
    g.side=blend(g.side,side,dt,16)
    g.bank=blend(g.bank,math.max(-1,math.min(1,lateral/1750)),dt,12)
    -- Sight the anchor to shorten the line. Turning through the arc and
    -- driving across it pay out the motor while the cable still takes load.
    local sight=M.dot(aim,W.unit(add(g.anchor,eye,-1)))
    local facing=clamp((sight-0.84)/0.15)
    local toward=M.dot(wish,W.unit(v(axis.X,axis.Y,0)))
    local across=math.abs(wish.X*axis.Y-wish.Y*axis.X)/math.max(0.25,M.hlen(axis))
    local tangent=W.len(add(vel,axis,-along))
    local coast=clamp(tangent/1750)
    local intent=clamp(0.78*facing+0.29*toward-0.62*across-0.32*coast+0.08)
    if g.enemy then intent=1 end
    g.reel=blend(g.reel or intent,intent,dt,10)
    local swing=not g.enemy
    local bite=catch>=0 and math.exp(-catch*12) or 0
    local released=g.release and s.time-g.release
    if released and released>=RELEASE then G.reset(p,s) return end
    local phase,u=A.grapplePhase(age,g.flight,released)
    if not g.release and catch>=0 then
        local hit=0.48+0.52*clamp(-along/1700+dist/6400)
        g.load=blend(g.load,math.max(bite*hit,g.force or 0),dt,21)
        -- The hand takes a stroke per length of line, slowing down with it.
        local rate=swing and (g.intake or 0) or math.max(0,along)
        g.stroke=g.stroke+math.min(dt,catch)*math.min(2.3,rate/1050)
    end
    local fallback=add(add(add(eye,aim,48),right,-21),v(0,0,-15))
    local hand
    if g.release and handedOff(s,g) then
        -- A dash, kick or vault took the arm mid-release: the line follows that hand.
        hand=A.hand(g.player) or fallback
    else
        hand=A.pose(g.player,phase,u,dt,{dir=delta,age=age,flight=g.flight,released=released,enemy=g.enemy,swing=swing,reel=g.reel,
            tension=g.load,bank=g.bank,side=g.side,stroke=g.stroke}) or fallback
    end
    if g.release then
        if g.from and u<0.7 then
            local f=u/0.7
            local tip=add(g.from,add(hand,g.from,-1),f*f*(3-2*f))
            local bow=math.min(1,W.len(add(tip,hand,-1))/350)*math.sin(math.pi*f)
            local old=g.returnShape
            local fade=(1-f)^3
            tip=add(tip,g.cross or right,-bow*38)
            cable(p,g,hand,tip,old.sag*fade+bow*65,right,old.wave-f*8,
                old.sweep*fade+bow*52,old.open*(1-f))
        elseif #g.parts>0 then clear(g) end
        return
    end
    if age>=CAST and not g.thrown then
        g.thrown=true
        if s.time>=(s.castAudio or 0) then
            W.fx(p,"skim",1.08,0.17)
            s.castAudio=s.time+0.42
        end
    end
    local seated=add(hand,aim,19)
    local last=g.seated
    g.seated=seated
    if age<CAST then
        g.tip=seated
        cable(p,g,hand,seated,1,right,0,0,0)
        return
    end
    -- Interpolate the actual launch point between palm samples.
    if not g.origin then
        g.origin=last and add(seated,add(last,seated,-1),clamp((age-CAST)/math.max(dt,0.001))) or seated
        g.throwRight=right
    end
    local f=clamp((age-CAST)/g.flight)
    local arc=4*f*(1-f)*math.min(1,dist/1100)
    g.tip=add(g.origin,add(g.anchor,g.origin,-1),f*(1.3-0.3*f))
    g.tip=add(g.tip,g.throwRight,-32*arc)
    g.tip.Z=g.tip.Z+42*arc
    local slack=swing and g.rope and math.max(0,g.rope-dist) or 0
    -- Let the belly fall under gravity and straighten faster under load.
    local sag=math.min(155,math.sqrt(slack*dist*0.36))
    g.sag=blend(g.sag,sag,dt,sag>(g.sag or 0) and 9 or 24)
    local snap=catch<0 and f or math.exp(-catch*26)
    local bow=math.min(1,dist/900,W.len(add(g.tip,hand,-1))/320)
    -- Only the launch pulse travels. Once seated, loose line trails the
    -- lateral motion instead of oscillating continuously at a fixed rate.
    local sweep=bow*(48*snap+(14+g.sag*0.30)*g.bank*(1-g.load))
    local wave=catch<0 and f*5 or 5+1.6*(1-math.exp(-catch*20))
    cable(p,g,hand,g.tip,g.sag+bow*(72*snap+6*(1-g.load)),right,
        wave,sweep,clamp(f*1.6))
    if catch<0 then return end
    if not g.latched then
        g.latched=true
        local biteStrength=0.52+0.48*clamp((dist-along)/3200)
        s.lag=add(s.lag or v(0,0,0),v(-3.2*side,3.8,-1.7-2*axis.Z),biteStrength)
        s.tug={start=s.time,side=side,strength=biteStrength}
        if s.time>=(s.catchAudio or 0) then
            W.fx(p,"land",0.86,0.16)
            s.catchAudio=s.time+0.45
        end
        if g.enemy then
            local actor=g.enemy.actor
            local rate=actor.CustomTimeDilation
            if actor["Play Stagger"] then actor["Play Stagger"](actor,0) end
            actor.CustomTimeDilation=0.28
            g.resumeAt=s.time+0.29
            g.resume=function() if W.valid(actor) then actor.CustomTimeDilation=rate end end
        end
    end
    if g.enemy then
        if G.contact(g.previous,delta) then
            local actor=g.enemy.actor
            local eObj=g.enemy
            G.release(p,s)
            -- M9 Kinetic Reel-Kick + Momentum Siphon: blunt impact, riot-shield strip,
            -- knockback off Colossus decks, dash refresh, and +15 HP on aerial kick kills.
            if W.valid(actor) and not actor["Is Dead?"] then
                local ep=actor.K2_GetActorLocation and W.copy(actor:K2_GetActorLocation()) or pos
                local machine=s.course and s.course.machine
                local dmgMult=(machine and machine.damageDealtMult) or 1.0
                if eObj.shield and W.valid(eObj.shield) then
                    if machine and machine.shields then machine.shields[eObj.shield:GetAddress()]=nil end
                    W.destroy(eObj.shield)
                    eObj.shield=nil
                    W.vfx(p,"wallBreak",ep,1.1)
                end
                if actor["Take Damage"] then
                    pcall(actor["Take Damage"],actor,75*dmgMult,ep,pos,1,actor.Mesh,false,false,false)
                end
                local kickDir=W.unit(v(aim.X,aim.Y,0))
                if W.len(kickDir)<0.1 then kickDir=W.unit(v(delta.X,delta.Y,0)) end
                if W.valid(actor) and not actor["Is Dead?"] and actor.LaunchCharacter then
                    pcall(actor.LaunchCharacter,actor,v(kickDir.X*1180,kickDir.Y*1180,480),true,true)
                end
                W.vfx(p,"sparks",ep,1.35)
                W.fxAt(p,"impactLarge",ep,1.05,0.72,"reel_kick")
                s.dip=math.max(s.dip or 0,2.6)
                s.spent=false
                s.dashAt=0
                s.slamWindowUntil=math.max(s.slamWindowUntil or 0,(s.time or 0)+1.65)
                if machine and machine.stats then
                    machine.stats.reelKicks=(machine.stats.reelKicks or 0)+1
                end
                local killed=W.valid(actor) and actor["Is Dead?"]==true
                if killed and p.BP_PlayerTools and p.BP_PlayerTools["Current Player Health"]~=nil then
                    p.BP_PlayerTools["Current Player Health"]=math.min(100,p.BP_PlayerTools["Current Player Health"]+15)
                    W.fx(p,"reward",1.38,0.52,"siphon_heal")
                end
            end
            local head=add(pos,v(0,0,p.CapsuleComponent:GetScaledCapsuleHalfHeight()-5))
            if W.hit(p,head,add(head,v(0,0,220)),actor) then return end
            G.updateVault(p,s,true)
            p.CapsuleComponent:IgnoreActorWhenMoving(actor,true)
            s.vault={actor=actor,untilTime=s.time+0.34}
            local d=W.unit(v(aim.X,aim.Y,0))
            local exit=W.unit(add(d,wish,1.35))
            if G.isSwimming(p) then G.exitWater(p,s,pos) else p.CharacterMovement:SetMovementMode(3,0) end
            local speed=math.max(1050,math.min(1950,M.hlen(vel)))
            p.CharacterMovement.Velocity=v(exit.X*speed,exit.Y*speed,865)
            return
        end
        g.previous=delta
    end
    -- Reel over a lip on a ballistic arc. Leave the line early
    -- enough to clear the underside, retaining air steering and collision.
    if g.rim and g.reel>0.68 and not ground and M.hlen(add(g.rim,pos,-1))<1850 then
        local rise=g.rim.Z-pos.Z
        local dir=W.unit(v(delta.X,delta.Y,0))
        local roof=W.hit(p,pos,add(pos,v(0,0,rise+680)))
        if rise>0 and rise<2650 and M.dot(dir,wish)>0.25 and
            not roof then
            local up=math.sqrt(2*1225*(rise+630))
            local speed=math.min(1150,M.hlen(add(g.rim,pos,-1))*1020/up)
            G.release(p,s)
            if G.isSwimming(p) then G.exitWater(p,s,pos) end
            p.CharacterMovement.Velocity=v(dir.X*speed,dir.Y*speed,up)
            return
        end
    end
    if g.pull and g.latched and not g.release then
        if g.pull(p,dt,g.load or 0,g.reel or 0,pos,s) then
            s.lag=add(s.lag or v(0,0,0),v(0,-3.6,2.1),1)
            G.release(p,s)
            return
        end
    end
    -- Integrate only time under tension. A short hard bite gives way to steady reel.
    local load=catch-0.014
    if load<=0 then return end
    local step=math.min(dt,load)
    local force=M.tension(load)-M.tension(load-step)
    local nextV
    local reach=math.min(dist,(g.reach or M.cfg.PULL_RANGE)-1)
    -- Colossus casts outgrow the standard winch. Beyond its acceleration
    -- range only the direction matters, so keep the force solver in range.
    local colossus=s.course and s.course.machine and s.course.machine.zone
    if colossus then
        reach=math.min(reach,M.cfg.PULL_RANGE-1)
    end
    local hauled=M.pull(vel,M.scale(axis,reach),wish,force,not g.enemy)
    if g.enemy then
        nextV=hauled
    else
        if not g.rope then
            g.rope=dist
            if ground then vel.Z=math.max(vel.Z,520*(1-g.reel)) end
        end
        -- Take up slack only under motor power. Never reset rope length on
        -- a change of heading. The pendulum retains the transverse velocity.
        local motor=g.reel*g.reel*(3-2*g.reel)
        if g.mount then motor=motor*clamp((dist-190)/260) end
        local slack=math.max(0,g.rope-dist)
        -- Match a fast closing player without dragging a free swing.
        -- The clutch winds up under power and disengages as the sight turns.
        local spool=math.min(3000,math.max(1350,along)+slack*8)
        local engage=clamp(load/0.095)
        local reel=math.min(spool*motor*engage,math.max(0,g.rope-180)/step)
        g.intake=reel
        g.rope=g.rope-reel*step
        -- A slack cable exerts no force until the winch takes it up.
        -- In particular, never cap a free fall in the anchor's frame.
        if g.rope>dist+W.len(vel)*step then
            g.force=0
            return
        end
        local arc,tension=M.pendulum(vel,delta,wish,step,g.rope,reel)
        nextV=add(arc,add(hauled,arc,-1),motor)
        g.force=tension*(1-motor)
    end
    local accel=W.len(add(nextV,vel,-1))/math.max(0.001,step)
    g.force=clamp((g.enemy and 0 or g.force)+g.reel*(0.23+accel/12500+math.max(0,along)/6300))
    -- Keep a climbing chest line clear of stair lips without changing surface pulls.
    if g.enemy and delta.Z>0 then
        nextV.Z=math.max(nextV.Z,math.min(660,delta.Z*3,2200*delta.Z/dist+205))
    end
    if baseVelocity then
        -- Holding forward straight down a sighted cable engages the
        -- climbing brake. Looking or steering away keeps the free swing.
        if colossus then
            local brake=facing*clamp((toward-0.7)/0.28)
            local tangent=add(nextV,axis,-M.dot(nextV,axis))
            nextV=add(nextV,tangent,math.exp(-9*brake*step)-1)
        end
        -- Brake the winch before the hook passes the player's chest.
        local closing=M.dot(nextV,axis)
        local limit=math.max(0,dist-245)*4
        if closing>limit then nextV=add(nextV,axis,limit-closing) end
        nextV=add(nextV,baseVelocity)
        local speed=W.len(nextV)
        if speed>3600 then nextV=M.scale(nextV,3600/speed) end
    end
    local swimming=G.isSwimming(p)
    if ground or swimming or s.waterLift then
        if swimming then G.exitWater(p,s,pos) end
        if swimming or s.waterLift then
            s.waterLift=nil
            nextV.Z=math.max(nextV.Z,delta.Z>-80 and 420 or 200)
        else
            p.CharacterMovement:SetMovementMode(3,0)
            nextV.Z=math.max(nextV.Z,165+(s.flow and s.flow.rise or 0))
        end
    end
    p.CharacterMovement.Velocity=nextV
end
return G
