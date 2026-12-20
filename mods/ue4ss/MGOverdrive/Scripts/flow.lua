-- One history per uninterrupted stretch of play. Times are simulation seconds.
local M,W=require("motion"),require("world")
local F={}
local v,add=M.vec,W.add
function F.input(f,t,k,prev,ground,vel)
    if k.jump and not prev.jump then f.jump=t+0.15 end
    if k.dash and not prev.dash then f.dash=t+0.12 end
    if t>(f.jump or 0) then f.jump=nil end
    if t>(f.dash or 0) then f.dash=nil end
    f.landed=ground and f.ground==false
    if ground then
        f.edge=t+0.105
        f.wall=nil
        f.leap=nil
        if f.landed then f.carry=M.hlen(f.vel) f.untilTime=t+0.17 end
    else
        -- A native jump already accepted by the game must not buy another jump.
        if f.ground and vel.Z>200 and not f.leap then f.jump=nil f.edge=nil end
    end
    f.ground=ground
end

-- One low stance binding, independent of which physical key is still held.
-- Choose the move on entry, before the native crouch can cancel sprint.
function F.low(f,t,k,prev,ground,vel,wish,forward,sprinting,walk,free)
    local press=k.slide and not prev.slide
    local speed=M.hlen(vel)
    local cancel=f.dash or f.jump
    if not ground then
        if press then
            f.buffer=t+0.2
            if free and not f.airUsed and not f.plant and not f.over then
                f.airUsed=true
                f.airStart=t
                -- A short carve, never a second dash or a change to the jump arc.
                local heading=speed>80 and W.unit(v(vel.X,vel.Y,0))
                    or (M.hlen(wish)>0 and wish or forward)
                local dir=W.unit(add(heading,wish,0.6))
                local burst=math.min(295,math.max(0,1480-speed)*0.55)
                vel=v(dir.X*(speed+burst),dir.Y*(speed+burst),vel.Z)
            end
        end
        if not free or not k.slide or t>(f.airStart or -1)+0.34 then f.airStart=nil end
        return vel,false,false
    end
    local landing=f.landed and (k.slide or t<=(f.buffer or 0))
    local inbound=landing and M.hlen(f.vel) or 0
    local carry=landing and (f.airUsed or inbound>walk*1.12)
    local running=speed>walk*1.12 or (sprinting and speed>walk*0.68)
    local start=free and (press or landing) and (running or carry)
    if start and landing and not k.slide then f.tapEnd=t+0.24 end
    if press or cancel then f.tapEnd=nil end
    f.airStart,f.airUsed,f.buffer=nil,nil,nil
    local low=(k.slide or t<(f.tapEnd or 0)) and not cancel
    return vel,low,start and low
end

function F.carry(f,t,vel,wish,sliding)
    local speed=M.hlen(vel)
    if not f.carry or t>f.untilTime or speed<90 or M.dot(vel,wish)<-0.2*speed
        or M.dot(vel,f.vel)<0.75*speed*M.hlen(f.vel) then
        f.carry=nil
        return vel
    end
    local target=f.carry*(sliding and 1 or 0.94+0.35*(f.untilTime-t))
    local gain=math.max(1,target/speed)
    return v(vel.X*gain,vel.Y*gain,vel.Z)
end

-- Turn the horizontal vector without adding speed. Back input still brakes.
function F.strafe(vel,wish,dt)
    local speed=M.hlen(vel)
    if speed<650 or M.dot(vel,wish)<-0.55*speed then return vel end
    local cross=(vel.X*wish.Y-vel.Y*wish.X)/speed
    local a=cross*math.min(dt,0.05)*2.65
    local c,s=math.cos(a),math.sin(a)
    return v(vel.X*c-vel.Y*s,vel.Y*c+vel.X*s,vel.Z)
end

-- Probe ahead of the feet, verify a walkable top and headroom. Use velocity only. CharacterMovement still sweeps the capsule on every step.
function F.lip(p,f,t,pos,vel,wish,reach)
    local speed=M.hlen(vel)
    if speed<(reach and 140 or 580) or vel.Z < -850 or vel.Z>720 or t<(f.probe or 0)
        or M.dot(wish,vel)<0 then return end
    f.probe=t+0.021
    local h=p.CapsuleComponent:GetScaledCapsuleHalfHeight()
    local dir=v(vel.X/speed,vel.Y/speed,0)
    local foot=add(pos,v(0,0,9-h))
    local ahead=add(foot,dir,52+speed*0.115)
    local face,n=W.hit(p,foot,ahead)
    if not face or not n or n.Z>0.25 or M.dot(n,dir)>-0.55 then return end
    local base=add(face,dir,30)
    local top,normal=W.hit(p,add(base,v(0,0,reach and 158 or 74)),base)
    if not top or not normal or normal.Z<0.72 then return end
    local head=add(pos,v(0,0,h-4))
    local high=add(head,v(0,0,reach and 210 or 120))
    if W.hit(p,head,high) or W.hit(p,high,add(high,dir,M.len(add(base,foot,-1)))) then return end
    local rise=top.Z-foot.Z
    if rise<26 then return end
    f.probe=t+0.26
    f.lipEnd=t+0.19
    f.lipDir=dir
    if reach and rise>74 then
        -- Briefly load the arms at a high edge. Save approach speed before the
        -- capsule meets the wall so the push can carry it over the top.
        f.plant={untilTime=t+0.095,top=top.Z,speed=speed}
        f.jump=nil
        return v(dir.X*math.min(speed,455),dir.Y*math.min(speed,455),620)
    end
    if reach then return F.launch(f,vel) end
    return v(vel.X*1.04,vel.Y*1.04,math.max(vel.Z,370+4.8*rise))
end

function F.climb(f,t,vel,wish,held)
    local plant=f.plant
    if M.dot(wish,f.lipDir)<-0.4 then
        f.plant,f.lipEnd=nil,nil
        return M.kick(vel,M.scale(f.lipDir,-1),wish)
    end
    if t<plant.untilTime then return v(vel.X,vel.Y,620) end
    f.plant=nil
    local out=F.launch(f,M.scale(f.lipDir,plant.speed))
    if not held then out.Z=620 end
    f.over={top=plant.top,untilTime=t+0.3,velocity=out}
    return out
end

function F.launch(f,vel)
    local speed=math.min(2600,math.max(970,M.hlen(vel)+245))
    local out=M.scale(f.lipDir,speed)
    out.Z=math.max(925,vel.Z)
    f.lipEnd,f.jump,f.wall,f.edge=nil,nil,nil,nil
    return out
end
return F
