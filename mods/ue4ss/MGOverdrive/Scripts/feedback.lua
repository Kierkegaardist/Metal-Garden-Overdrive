local W=require("world")
local A=require("arm")
local B={}
local v,add=W.v,W.add
-- Undo only axes still carrying our last write. Native animation can replace
-- individual coordinates between ticks, especially when switching weapons.
local function restore(s)
    for _,a in ipairs(s.offsets or {}) do
        if W.valid(a.c) then
            local r=W.copy(a.c.RelativeLocation)
            for _,axis in ipairs({"X","Y","Z"}) do
                if math.abs(r[axis]-a.written[axis])<0.001 then r[axis]=a.base[axis] end
            end
            a.c:K2_SetRelativeLocation(r,false,{},false)
        end
    end
    s.offsets={}
    local b=s.bankWrite
    if b and W.valid(b.camera) then
        local r=b.camera.RelativeRotation
        if math.abs(r.Roll-b.written)<0.001 then
            b.camera:K2_SetRelativeRotation({Pitch=r.Pitch,Yaw=r.Yaw,Roll=b.base},false,{},false)
        end
    end
    s.bankWrite=nil
end
local function offset(s,c,d)
    if not W.valid(c) or W.len(d)<0.01 then return end
    local base=W.copy(c.RelativeLocation)
    local written=add(base,d)
    c:K2_SetRelativeLocation(written,false,{},false)
    table.insert(s.offsets,{c=c,base=base,written=written})
end
function B.stop(s)
    if W.valid(s.wind) then s.wind:Stop() end
    s.wind=nil
end
function B.reset(s)
    restore(s)
    B.stop(s)
    if s.gesture then A.reset(s.gesture.p) end
    s.gesture,s.pulse,s.stride,s.low=nil,nil,nil,nil
    s.drop,s.settle,s.phase=nil,nil,nil
    s.lag,s.dip,s.bank,s.volume,s.tug=nil,nil,nil,nil,nil
    if W.valid(s.dust) then s.dust:K2_DestroyComponent(s.dust) end
    s.dust=nil
    s.body,s.ramAt,s.ramSide=nil,nil,nil
end
function B.endGesture(s)
    if s.gesture then A.reset(s.gesture.p) s.gesture=nil end
end
local function gesture(p,s,phase,info)
    s.gesture={p=s.armOwner or p,start=s.time,phase=phase,info=info or {}}
end
function B.push(p,s,phase,height,side)
    gesture(p,s,phase,{height=height,side=side})
    if phase=="leap" then return end
    s.lag=v(0,-3,-3)
end
function B.dash(p,s,delta,forward,right,ground)
    local dot=require("motion").dot
    if s.time then
        gesture(p,s,"dash",{side=dot(delta,right)/1660,fwd=dot(delta,forward)/1660,up=delta.Z/790})
        s.pulse=s.time
    end
    s.lag=add(v(-dot(delta,right)/580,dot(delta,forward)/520,-0.6),s.lag or v(0,0,0),0.4)
    W.fx(p,ground and "skim" or "air",ground and 1.15 or 1.42,0.42)
end
-- Pose after moving the camera. Grapple owns its release blend, too.
local function animate(p,s,dt,grounded,speed,side)
    if s.grip and not s.grip.release then return end
    if s.flow and s.time<(s.flow.meleeAt or 0) then
        B.endGesture(s)
        return
    end
    local vz=p.CharacterMovement.Velocity.Z
    local phase=s.glide and grounded and "slide" or not grounded and s.flow and s.flow.airStart and "carve"
        or not grounded and vz < -640 and "fall"
    local g=s.gesture
    -- Give the burst its contact beat before handing off to sustained motion.
    if g and not A.SUSTAINED[g.phase] and g.phase~="recover" then
        local u=(s.time-g.start)/A.LENGTH[g.phase]
        if u<(phase and 0.66 or 1) then
            A.pose(g.p,g.phase,u,dt,g.info)
            return
        end
    end
    if phase then
        if not g or g.phase~=phase then gesture(p,s,phase) end
        g=s.gesture
        g.info.speed,g.info.steer=speed,side/math.max(speed,1)
        g.info.drop=math.min(1,math.max(0,-vz/1700))
        g.info.distance=(g.info.distance or 0)+speed*dt
    elseif g and A.SUSTAINED[g.phase] then
        gesture(p,s,"recover")
    end
    g=s.gesture
    if not g then return end
    local u=(s.time-g.start)/(A.LENGTH[g.phase] or 0.18)
    if u>=1 and not phase then B.endGesture(s)
    else A.pose(g.p,g.phase,math.min(1,u),dt,g.info) end
end
function B.land(p,s,power)
    if not s.grip or s.grip.release then gesture(p,s,"land",{power=power}) end
end
local function smooth(u)
    u=math.max(0,math.min(1,u))
    return u*u*(3-2*u)
end
-- Native crouch takes ~330 ms to lower the eye from 220 to 134 cm.
-- Take up the remaining travel early, handing it back as the capsule shrinks.
function B.slidePose(age,half)
    local fall=smooth(age/0.145)
    local hit=fall*(1-smooth((age-0.145)/0.16))
    local remaining=math.max(0,math.min(42,half-68))
    return fall*(56+1.9*remaining)+13*hit,fall,hit
end
local function limit(x) return math.max(-1,math.min(1,x)) end
local function beat(u,peak)
    if u<=0 or u>=1 then return 0 end
    if u<peak then return smooth(u/peak) end
    return 1-smooth((u-peak)/(1-peak))
end
local weapons={{"Pistol",0.89,0.28},{"Shotgun",1,0.38}}
-- Additive shoulder travel in mesh space, with a separate eye response.
-- Never rotate the controller or write to the gun sockets.
local function body(p,s,dt,vel,grounded,side,view)
    local t,tools=s.time,p.BP_PlayerTools
    local b=s.body or {x=0,y=0,z=0,roll=0}
    s.body=b
    local h=math.max(dt,0.001)
    local yaw=math.rad(view.Yaw)
    local dx,dy=vel.X-(b.vx or vel.X),vel.Y-(b.vy or vel.Y)
    local lateral=limit((dy*math.cos(yaw)-dx*math.sin(yaw))/(h*6200))
    local drive=limit((dx*math.cos(yaw)+dy*math.sin(yaw))/(h*6600))
    local turn=limit(((view.Yaw-(b.yaw or view.Yaw)+180)%360-180)/(h*310))
    local tilt=limit(((view.Pitch-(b.pitch or view.Pitch)+180)%360-180)/(h*240))
    b.vx,b.vy,b.yaw,b.pitch=vel.X,vel.Y,view.Yaw,view.Pitch
    local idle=(1-s.stride)*(1-s.low)*(grounded and 1 or 0)
    local breath=idle*(math.sin(t*1.74)+0.26*math.sin(t*3.48-0.8))
    local rise=grounded and 0 or limit(vel.Z/980)
    local k=1-math.exp(-dt*14)
    b.x=b.x+(-2.6*turn-2.2*lateral-1.1*limit(side/950)-b.x)*k
    b.y=b.y+(2.9*drive+0.9*math.abs(turn)-b.y)*k
    b.z=b.z+(-1.85*tilt-2.9*rise-b.z)*k
    b.roll=b.roll+(1.45*turn+1.6*lateral-b.roll)*k
    local x,y,z,roll=b.x+0.18*breath,b.y,b.z+0.42*breath,b.roll
    local eye=0.11*breath
    local g=s.gesture
    if g then
        local u=(t-g.start)/(A.LENGTH[g.phase] or 0.32)
        local load,follow=beat(u,0.24),beat((u-0.24)/0.76,0.43)
        local dir=g.info.side or 0
        if g.phase=="dash" then
            x,roll=x-4*dir*load,roll-5*dir*load+2*dir*follow
            y=y+3*(g.info.fwd or 0)*load
        elseif g.phase=="vault" then
            roll,z,eye=roll-4*load+2*follow,z-5*load+3*follow,2.1*follow
        elseif g.phase=="kick" then
            roll,x,eye=roll+dir*(5*load-3*follow),x+dir*4*load,-2*load+2*follow
        elseif g.phase=="leap" then
            z,eye,roll=z-3*load+2*follow,-1.7*load+1.4*follow,roll-2*load
        elseif g.phase=="land" then
            eye,roll=3*follow*g.info.power,roll+2.6*load*g.info.power
        elseif g.phase=="slide" then
            roll=roll+2.8*limit(side/850)
            z=z+0.58*math.sin((g.info.distance or 0)*0.024)
        end
    end
    local grip=s.grip
    if grip and not grip.release then
        local cast=beat((t-grip.start)/0.19,0.29)
        local haul=math.sin(2*math.pi*(grip.stroke or 0))*(grip.load or 0)
        if not grip.enemy then haul=haul*(grip.reel or 0) end
        x,y,z,roll=x+2*cast,y+2.8*haul,z-1.6*haul,roll+2*cast-1.4*haul
    end
    local grenades=tools["Grenade Amount"]
    if grenades and b.grenades and grenades<b.grenades then b.throw=t end
    b.grenades=grenades
    local cast=beat((t-(b.throw or -1))/0.37,0.2)
    y,z,roll=y-3*cast,z+2*cast,roll+2.7*cast
    local hp=tools["Current Player Health"]
    if hp and b.hp and hp<b.hp then
        b.hurt,b.damage=t,math.min(1,(b.hp-hp)/19)
        b.flinch=-(b.flinch or 1)
    end
    b.hp=hp
    if b.hurt then
        local hit=beat((t-b.hurt)/0.34,0.16)*b.damage
        x,z,roll=x+2*hit*b.flinch,z-3*hit,roll+3*hit*b.flinch
    end
    local weapon=tools["Current Equipped Weapon"]
    if b.weapon and b.weapon~=weapon then b.equip=t b.shot=nil end
    b.weapon=weapon
    for _,w in ipairs(weapons) do
        local firing=tools["Is "..w[1].." in Recoil Delay?"]==true
        if firing and b[w[1]]==false then b.shot={at=t,power=w[2],duration=w[3]} end
        b[w[1]]=firing
    end
    local charge=s.coilCharge or 0
    if charge>0 then
        y=y+2.2*charge
        z=z+0.32*charge*math.sin(62*t)
        roll=roll-1.6*charge
    end
    if s.coilShot then
        b.shot={at=t,power=0.8+0.9*s.coilShot,duration=0.46}
        s.coilShot=nil
    end
    if b.shot then
        local u=(t-b.shot.at)/b.shot.duration
        local recoil=b.shot.power*(beat(u,0.14)-0.44*beat((u-0.24)/0.76,0.46))
        y,z,roll=y+4.3*recoil,z+2.1*recoil,roll-2*recoil
        if u>=1 then b.shot=nil end
    end
    local reload=tools["Is Reloading?"]==true
    if b.reload and not reload then b.seat=t end
    b.reload=reload
    b.lower=(b.lower or 0)+((reload and 1 or 0)-(b.lower or 0))*k
    local lower=b.lower+beat((t-(b.equip or -1))/0.42,0.26)
    local seat=beat((t-(b.seat or -1))/0.22,0.32)
    local slash=beat((t-((s.flow and s.flow.meleeAt or -1)-0.55))/0.55,0.39)
    local impact=beat((t-(s.ramAt or -1))/0.27,0.19)*(s.ramSide or 0)
    return v(x+2*lower-3*slash,y-2*seat-3*slash,z-3*lower+1.5*seat),
        roll+2*lower-3.8*slash+4*impact,eye
end

function B.tick(p,s,dt)
    restore(s)
    if s.dust and s.time>=s.dustEnd then
        if W.valid(s.dust) then s.dust:K2_DestroyComponent(s.dust) end
        s.dust=nil
    end
    local grip=s.grip
    local load=grip and grip.latched and grip.load or 0
    local bank=grip and grip.bank or 0
    local line=grip and grip.side or 0
    local tug=s.tug
    local snap=0
    if tug then
        local u=math.min(1,(s.time-tug.start)/0.26)
        snap=math.sin(2*math.pi*u)*(1-u)^2*tug.strength
        if u>=1 then s.tug=nil end
    end
    local vel=p.CharacterMovement.Velocity
    local speed=math.sqrt(vel.X^2+vel.Y^2+vel.Z^2)
    local rush=math.min(1,math.max(0,(speed-750)/1950))
    local blend=1-math.exp(-dt*12)
    local target=0.22*rush+0.11*load
    s.volume=(s.volume or 0)+(target-(s.volume or 0))*blend
    if s.volume<0.008 then
        B.stop(s)
    elseif not W.valid(s.wind) and s.time>=(s.windAt or 0) then
        s.wind=W.wind(p)
        s.windAt=s.time+0.45
    end
    if W.valid(s.wind) then s.wind:SetVolumeMultiplier(s.volume) end
    local ads=p.BP_PlayerTools["Is Aiming?"] and 0.12 or 1
    local grounded=p.CharacterMovement.MovementMode==1 or p.CharacterMovement.MovementMode==2
    local stride=grounded and not s.glide and math.min(1,math.max(0,(speed-75)/970)) or 0
    s.stride=(s.stride or 0)+(stride-(s.stride or 0))*blend
    s.phase=((s.phase or 0)+dt*stride^0.25*math.min(15,6+speed/145))%(2*math.pi)
    local sway=math.sin(s.phase)*s.stride
    local step=(-math.cos(2*s.phase)-0.24*math.cos(4*s.phase-0.62))*s.stride
    local swing=math.sin(s.phase-0.64)*s.stride
    local hit=0
    if s.glide and grounded then
        local age=s.time-s.glide.start
        local drop,low,impact=B.slidePose(age,p.CapsuleComponent:GetScaledCapsuleHalfHeight())
        s.drop=math.max(drop,(s.drop or 0)*math.exp(-dt*10))
        s.low=math.max(low,(s.low or 0)*math.exp(-dt*10))
        hit=impact
        if age>=0.105 and not s.glide.contact then
            s.glide.contact=true
            W.fx(p,"land",0.73,0.52)
        end
        s.settle=nil
    else
        if not s.settle and (s.drop or 0)>0 then
            s.settle={start=s.time-dt,drop=s.drop,low=s.low,duration=grounded and 0.26 or 0.15}
        end
        local r=s.settle
        local weight=r and 1-smooth((s.time-r.start)/r.duration) or 0
        s.low,s.drop=weight>0 and r.low*weight or 0,weight>0 and r.drop*weight or 0
        if weight==0 then s.settle=nil end
    end
    local pulse=s.pulse and math.min(1,(s.time-s.pulse)/0.31) or 1
    local thrust=math.sin(2*math.pi*pulse)*(1-pulse)
    local camera=p["Current Camera Ref"]
    local side=0
    local shoulder,lean,eye=v(0,0,0),0,0
    if W.valid(camera) then
        local view=p.Controller.PlayerCameraManager:GetCameraRotation()
        local yaw=math.rad(view.Yaw)
        side=vel.Y*math.cos(yaw)-vel.X*math.sin(yaw)
        shoulder,lean,eye=body(p,s,dt,vel,grounded,side,view)
        local arc=load*(2.4*line-1.6*bank)+snap*(tug and tug.side or 0)*2
        local roll=(math.max(-4,math.min(4,side/870+arc))-4.2*s.low-3*hit+0.63*sway+lean)*ads
        roll=math.max(-10,math.min(10,roll))
        s.bank=(s.bank or 0)+(roll-(s.bank or 0))*blend
        if math.abs(s.bank)>0.025 then
            local r=camera.RelativeRotation
            local written=r.Roll+s.bank
            s.bankWrite={camera=camera,base=r.Roll,written=written}
            camera:K2_SetRelativeRotation({Pitch=r.Pitch,Yaw=r.Yaw,Roll=written},false,{},false)
        end
    end
    local lag=s.lag or v(0,0,0)
    local dip=s.dip or 0
    local d=add(lag,v(1.75*sway+4*s.low-1.6*bank*load,2.1*load+5*thrust-4*hit,-1.3*load-dip+1.25*step-5*s.low-2*thrust+3*hit))
    -- Keep most of the new shoulder movement below the sight line.
    -- Only compensate vertical travel, shared by both local frames.
    d=add(d,add(shoulder,v(0.9*swing,1.4*swing,0.44*swing)))
    -- The camera inherits the arm mesh translation. Carry both through the drop
    -- before adding the smaller hand lag, including while sighted.
    offset(s,p["Current Player Mesh Ref"],v(d.X*ads,d.Y*ads,d.Z*ads-s.drop))
    local head=v(-3.4*thrust+5*hit-4.5*snap,0.42*sway+4*s.low+1.8*line*load,
        0.62*step-0.85*dip-1.6*snap+eye-0.68*shoulder.Z)
    offset(s,camera,v(head.X*ads,head.Y*ads,head.Z*ads))
    animate(p,s,dt,grounded,speed,side)
    s.lag=add(v(0,0,0),lag,math.exp(-dt*17))
    s.dip=dip*math.exp(-dt*20)
end
return B
