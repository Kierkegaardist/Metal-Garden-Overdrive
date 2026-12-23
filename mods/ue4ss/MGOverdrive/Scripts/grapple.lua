local W,M,A=require("world"),require("motion"),require("arm")
local E=require("encounters")
local Threat=require("colossus_threat")
local G={}
local v,add=W.v,W.add
-- Tunables --------------------------------------------------------------
G.cfg={
    SPEED=52000,                -- hook flight, cm/s
    RINGS={1.3,2.6,4.0},        -- degrees of aim help when the exact ray finds nothing
    REEL_IN=0.88,REEL_OUT=0.80, -- cos of the look angle that starts and ends the haul (28, 37 deg)
    REST=190,REST_MOVING=245,   -- where the haul stops short of the anchor
    GRACE=0.13,                 -- s a corner may cross the line before it lets go
    LIP=170,                    -- a hook under a slab this near its rim catches the rim
    LEDGE=420,                  -- an edge this far above the hook is climbed for you
    GRAVITY=1225,
}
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
-- The ship knocked you off (s.knock, set by Threat.hit). The line is cut, not let go: no
-- slingshot, no slam window, and not one thing that may still steer the throw.
-- Safe to call with no line out, which only tumbles you.
function G.cut(p,s)
    local g,now=s.grip,s.time or 0
    if g and not g.release then
        if g.resume then g.resume() g.resume=nil end
        g.release,g.from,g.returnShape=now,g.tip,g.shape
        g.snapped=g.latched
        g.latched=false
        W.fx(p,"ring",1.95,0.42,"line_cut",0.1)
        W.fx(p,"spark",1.35,0.5,"line_cut_spark",0.1)
        if g.tip then W.vfx(p,"sparks",g.tip,0.7) end
        s.lag=add(s.lag or v(0,0,0),v(2.4*(g.side or 0),-4.2,2.6))
    end
    -- Held through the hit, the hook is thrown again the moment the lock ends.
    if s.prev and s.prev.hook then s.castUntil=now+G.BUFFER s.rethrow=true end
    s.aimSeen,s.aimReady,s.aimAt=nil,false,nil
    s.tug=nil
    s.tumble={start=now,power=s.knock and s.knock.kind=="toll" and 1.25 or 1}
    -- Wall climbs, lips, landings and dash floors all rewrite velocity a little later in
    -- the frame. The throw is the ship's, whole.
    local f=s.flow
    if f then
        f.plant,f.over,f.lipEnd,f.thrust,f.leap=nil,nil,nil,nil,nil
        f.carry,f.rushUntil,f.pace,f.edge,f.wall=nil,nil,nil,nil,nil
    end
    s.hullLandDampUntil=nil
end
function G.release(p,s)
    local g=s.grip
    if not g or g.release then return end
    if s.knock then return G.cut(p,s) end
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
-- What the hook would catch from here. The exact ray always wins. Only when it
-- finds nothing do rings around the crosshair look for an edge just missed.
-- only: 0 for the exact ray alone, or the one ring to look at.
function G.find(p,s,eye,aim,only)
    local reach=s.arena and s.arena.reach or M.cfg.PULL_RANGE
    local function try(dir)
        local anchor,n,actor,component=trace(p,eye,add(eye,dir,reach))
        if not anchor then return end
        local enemy=E.resolve(actor)
        -- The trace already excludes cosmetic lights, trim and cable. Only living
        -- encounter pawns can be tracked. A corpse must not become a fixed point.
        if (not enemy and E.member(actor)) or W.len(add(anchor,eye,-1))<130 then return nil,true end
        return {anchor=anchor,n=n,actor=actor,component=component,enemy=enemy,reach=reach}
    end
    local hit,blocked
    if not only or only==0 then hit,blocked=try(aim) end
    if hit or blocked or only==0 then return hit end
    local right=W.unit(v(-aim.Y,aim.X,0))
    if W.len(right)<0.5 then right=v(0,1,0) end
    local up=v(aim.Y*right.Z-aim.Z*right.Y,aim.Z*right.X-aim.X*right.Z,aim.X*right.Y-aim.Y*right.X)
    for j,ring in ipairs(G.cfg.RINGS) do
        local best,near
        local k=math.tan(math.rad(ring))
        for i=0,(not only or only==j) and 7 or -1 do
            local a=i*math.pi/4
            hit=try(W.unit(add(add(aim,right,k*math.cos(a)),up,k*math.sin(a))))
            local far=hit and W.len(add(hit.anchor,eye,-1))
            if hit and (not near or far<near) then best,near=hit,far end
        end
        if best then best.assisted=true return best end
    end
end
G.BUFFER=0.16
-- Would a hook thrown now catch? Spread over ticks: the exact ray each time, one
-- ring of the aim help at a time when that finds nothing.
function G.ready(p,s,eye,aim)
    if s.time<(s.hookLock or 0) then return false end      -- knocked off: nothing would catch
    if s.time<(s.aimAt or 0) then return s.aimReady end
    s.aimAt=s.time+0.05
    if G.find(p,s,eye,aim,0) then s.aimReady,s.aimRing=true,nil return true end
    s.aimRing=(s.aimRing or 0)%#G.cfg.RINGS+1
    if G.find(p,s,eye,aim,s.aimRing) then s.aimSeen=s.time end
    s.aimReady=s.time-(s.aimSeen or -1)<0.05*#G.cfg.RINGS+0.03
    return s.aimReady
end
-- Nothing in reach. Say so, briefly, instead of ignoring the button.
function G.whiff(p,s)
    -- Letting go of the key while the lock runs is not a throw.
    local held=s.rethrow
    s.rethrow=nil
    if held and s.time<(s.hookLock or 0) then return end
    W.fx(p,"skim",1.5,0.10,"whiff",0.25)
    W.sound(p,0.62)
    s.lag=add(s.lag or v(0,0,0),v(-1.2,1.6,-0.8))
end
-- The top of a wall just above the hook, as an offset from it.
local function edge(p,anchor,into)
    local base=add(anchor,into,45)
    local top,tn=W.hit(p,add(base,v(0,0,G.cfg.LEDGE)),add(base,v(0,0,-10)))
    if not top or not tn or tn.Z<=0.72 or top.Z>=anchor.Z+G.cfg.LEDGE-8 then return end
    -- Standing room, or it is a slot and not a ledge.
    if W.hit(p,add(top,v(0,0,12)),add(top,v(0,0,205))) then return end
    return top.Z-anchor.Z
end
-- A hook under a slab, just inside its rim, catches the rim: that is what you meant,
-- and from there you can climb over instead of dangling underneath.
local function lip(p,s,eye,found)
    local n=found.n
    if found.enemy or not n or n.Z>-0.7 or s.course and s.course.machine then return end
    local into=W.unit(v(found.anchor.X-eye.X,found.anchor.Y-eye.Y,0))
    if W.len(into)<0.5 then return end
    local base=add(found.anchor,v(0,0,24))
    local from=add(base,into,-G.cfg.LIP)
    local face,fn=W.hit(p,from,base)
    -- A hit where the trace starts means it began inside the slab: no rim near.
    if not face or not fn or W.len(add(face,from,-1))<2 or math.abs(fn.Z)>0.3 or M.dot(fn,into)>-0.35 then return end
    if not edge(p,face,W.unit(v(-fn.X,-fn.Y,0))) then return end
    local block=trace(p,eye,face)
    if block and W.len(add(block,face,-1))>30 then return end
    found.anchor,found.n=face,fn
end
function G.cast(p,s,eye,aim)
    local found=G.find(p,s,eye,aim)
    if not found then return end
    lip(p,s,eye,found)
    local reach,anchor,actor,component,enemy=found.reach,found.anchor,found.actor,found.component,found.enemy
    local flight=0.02+W.len(add(anchor,eye,-1))/G.cfg.SPEED
    local owner=s.armOwner or p
    s.rethrow=nil
    s.gesture=nil -- only transfer ownership once the cast has a valid target
    if s.grip then owner=s.grip.player G.release(p,s) clear(s.grip) end
    s.grip={reach=reach,enemy=enemy,player=owner,anchor=anchor,start=s.time,flight=flight,parts={},traceAt=0,stroke=0,load=0,
        actor=actor,floor=not enemy and found.n and found.n.Z>0.7,hauling=true}
    local n=found.n
    if n and not enemy and math.abs(n.Z)<0.5 then
        local into=W.unit(v(-n.X,-n.Y,0))
        if W.len(into)>0.5 then s.grip.into,s.grip.ledge=into,edge(p,anchor,into) end
    end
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
local function machineRolling(s)
    local machine=s.course and s.course.machine
    return machine and machine.loco and math.abs(machine.loco.shakeRoll or 0)>.05
end
-- Where the haul flies to, as an offset from the hook. On a wall that is the spot you
-- will hang from. With an edge just above and forward held, it is over that edge.
local function over(p,g,wish)
    if not g.ledge or g.pull or M.dot(wish,g.into)<0.25 then return end
    return add(M.scale(g.into,-95),v(0,0,g.ledge+p.CapsuleComponent:GetScaledCapsuleHalfHeight()+50))
end
local function hang(p,g)
    -- A floor is reached feet first, clear of its near edge.
    if g.floor then return not g.pull and v(0,0,p.CapsuleComponent:GetScaledCapsuleHalfHeight()+120) or nil end
    return g.into and not g.pull and add(M.scale(g.into,g.mount and -90 or -62),v(0,0,-125)) or nil
end
-- End of the haul. True when it let go of the line for the player.
function G.arrive(p,s,g,vel,delta,lift,base)
    local speed=W.len(vel)
    if g.floor then
        if W.len(delta)>330+speed*0.05 then return end
        G.release(p,s)
        return true
    end
    if not lift then return end
    local left=add(delta,lift)
    -- Over the top, or close enough that the next step is.
    local above=left.Z<30
    if not above or M.dot(left,g.into)>60+speed*0.05 then return end
    G.release(p,s)
    p.CharacterMovement:SetMovementMode(3,0)
    local pace=math.min(1400,math.max(820,M.dot(vel,g.into)))
    local out=v(g.into.X*pace,g.into.Y*pace,math.max(160,math.min(360,vel.Z)))
    p.CharacterMovement.Velocity=base and add(out,base) or out
    s.spent=false
    s.lag=add(s.lag or v(0,0,0),v(0,-2.6,-2.4))
    W.sound(p,1.15,true)
    return true
end
-- Jump on the line: spring off it, keeping your speed. Into a wall it climbs,
-- far enough to make an edge just above the hook.
function G.leap(p,s,pos,vel,wish)
    local g=s.grip
    local out=add(vel,wish,math.max(0,math.min(420,900-M.dot(vel,wish))))
    out.Z=math.max(850,math.min(1250,vel.Z*0.6+620))
    if g.ledge and g.into and M.dot(wish,g.into)>0.25 then
        local half=p.CapsuleComponent:GetScaledCapsuleHalfHeight()
        local top=g.anchor.Z+g.ledge
        local rise=top+half+75-pos.Z
        if rise>0 and rise<850 then
            local need=math.sqrt(2*G.cfg.GRAVITY*rise)
            out.Z=math.max(need,math.min(out.Z,math.max(600,need*1.15)))
            -- Up first, then in: too fast and you meet the underside of a slab.
            local lift=(out.Z-math.sqrt(math.max(0,out.Z*out.Z-2*G.cfg.GRAVITY*(rise-70))))/G.cfg.GRAVITY
            local room=M.dot(add(g.anchor,pos,-1),g.into)-50
            local run=M.dot(out,g.into)
            local most=math.max(-160,math.min(1050,room/math.max(0.1,lift)))
            if run>most then out=add(out,g.into,most-run) end
            s.flow.lipDir=g.into
            s.flow.over={top=top,untilTime=s.time+1.1,velocity=M.scale(g.into,700),drift=true}
        end
    end
    return out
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
    if dist>(g.reach or M.cfg.PULL_RANGE)+180 then G.release(p,s) end
    if not g.release and catch>=0 and (g.enemy or s.time>=g.traceAt) then
        g.traceAt=s.time+0.05
        local obstruction,_,blocker=trace(p,eye,g.anchor,g.enemy and g.enemy.actor)
        local gap=obstruction and W.len(add(obstruction,g.anchor,-1)) or 0
        -- Swinging under the beam you hang from puts its own edge across the line.
        local own=blocker and W.valid(g.actor) and W.valid(blocker) and blocker.GetAddress and g.actor.GetAddress
            and blocker:GetAddress()==g.actor:GetAddress() and gap<1100
        if obstruction and not own and not (g.mount and blocker and g.mount(blocker)) and gap>(g.enemy and 2 or 65) then
            g.blocked=g.blocked or s.time
            if g.enemy or s.time-g.blocked>=G.cfg.GRACE then G.release(p,s) end
        else g.blocked=nil end
    end
    local axis=W.unit(delta)
    local along=M.dot(vel,axis)
    local lateral=M.dot(vel,right)-along*M.dot(axis,right)
    local side=M.dot(axis,right)
    g.side=blend(g.side,side,dt,16)
    g.bank=blend(g.bank,math.max(-1,math.min(1,lateral/1750)),dt,12)
    -- Look at the anchor and the line hauls you in. Look away along the arc and it
    -- holds its length: you swing. Pull back while facing it to let line out.
    local sight=M.dot(aim,W.unit(add(g.anchor,eye,-1)))
    local toward=M.dot(wish,W.unit(v(axis.X,axis.Y,0)))
    if sight>G.cfg.REEL_IN then g.hauling=true elseif sight<G.cfg.REEL_OUT
        -- The hook drops out of view as you top the edge. Finish the climb.
        and not (g.hauling and dist<700 and over(p,g,wish)) then g.hauling=false end
    local pay=g.hauling and toward<-0.4 and not g.enemy and not g.pull
    local intent=(g.enemy or (g.hauling and not pay)) and 1 or 0
    if g.latched and g.mode and g.mode~=intent then W.sound(p,intent==1 and 1.5 or 1.15) end
    g.mode=intent
    g.reel=blend(g.reel or intent,intent,dt,intent==1 and 22 or 13)
    if math.abs(g.reel-intent)<0.02 then g.reel=intent end
    g.pay=blend(g.pay,pay and 1 or 0,dt,12)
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
        -- Winch pawl: two clicks a stroke, higher the faster it winds.
        local click=math.floor(g.stroke*2)
        if click>(g.click or 0) then W.sound(p,1.75+math.min(0.5,rate/5000)) end
        g.click=click
    end
    local fallback=add(add(add(eye,aim,48),right,-21),v(0,0,-15))
    local hand
    local knife=s.flow and s.time<(s.flow.meleeAt or 0)
    if g.release and handedOff(s,g) then
        -- A dash, kick or vault took the arm mid-release: the line follows that hand.
        hand=A.hand(g.player) or fallback
    else
        hand=A.pose(g.player,phase,u,dt,{dir=delta,age=age,flight=g.flight,released=released,enemy=g.enemy,swing=swing,reel=g.reel,
            tension=g.load,bank=g.bank,side=g.side,stroke=g.stroke,knife=knife}) or fallback
    end
    if g.release then
        if g.snapped and g.from and u<0.7 then
            -- Cut through: the near end whips back past you and up, slack behind it.
            local f=u/0.7
            local line=add(g.from,hand,-1)
            local reach=math.min(W.len(line),700)*(1-f)^1.5
            local side=(g.side or 0)<0 and 1 or -1
            local tip=add(hand,W.unit(line),reach)
            tip=add(tip,g.cross or right,side*260*math.sin(math.pi*math.min(1,f*1.15))*(1-0.4*f))
            tip.Z=tip.Z+190*math.sin(math.pi*f)-120*f*f
            cable(p,g,hand,tip,40*(1-f),right,5-f*16,120*(1-f),1)
        elseif g.from and u<0.7 then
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
            -- You hear it bite where it bites.
            W.fxAt(p,"impactLarge",g.anchor,1.9,0.25,"hook_bite")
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
                if killed and machine and machine.hunt then
                    -- The Scrape: a kick kill gives 10, a cut 20, and nothing else heals.
                    Threat.heal(p,machine,10)
                elseif killed and p.BP_PlayerTools and p.BP_PlayerTools["Current Player Health"]~=nil then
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
    -- Only time after the hook has bitten counts, however long the frame.
    local step=math.min(dt,catch)
    if step<=0 then return end
    local nextV
    if g.enemy then
        nextV=M.pull(vel,M.scale(axis,math.min(dist,(g.reach or M.cfg.PULL_RANGE)-1,M.cfg.PULL_RANGE-1)),wish,step*1.35,false)
        g.force=clamp(0.23+W.len(add(nextV,vel,-1))/step/12500+math.max(0,along)/6300)
        g.intake=math.max(0,along)
        -- Keep a climbing chest line clear of stair lips without changing surface pulls.
        if delta.Z>0 then
            nextV.Z=math.max(nextV.Z,math.min(660,delta.Z*3,2200*delta.Z/dist+205))
        end
    else
        local rolling=machineRolling(s)
        g.rope=g.rope or dist
        -- Over the edge or onto the floor: hand the speed to the landing.
        local lift=g.reel>0.5 and over(p,g,wish)
        if g.reel>0.5 and not g.pull and not rolling and G.arrive(p,s,g,vel,delta,lift,baseVelocity) then return end
        if g.reel<0.5 and not ground and s.time>=(g.floorAt or 0) then
            g.floorAt=s.time+0.08
            local under=add(pos,v(vel.X*0.25,vel.Y*0.25,0))
            local floor=vel.Z<-60 and W.hit(p,under,add(under,v(0,0,-1600)))
            -- Room for the capsule and a little air at the bottom of the arc.
            g.low=floor and g.anchor.Z-floor.Z-175 or nil
        elseif ground or g.reel>=0.5 then g.low=nil end
        local hoist=g.low and g.low>500 and g.rope>g.low and vel.Z<0 and 1500 or nil
        local spot=lift or g.reel>0.5 and not rolling and hang(p,g)
        local target=spot and add(delta,spot) or delta
        -- Steer by where you look, relative to the hook, not to that spot.
        local lead=add(add(aim,W.unit(target)),axis,-1)
        local exit=lift and 1400-750*clamp(W.unit(target).Z) or g.floor and not g.pull and not rolling and 1500 or nil
        nextV,g.rope,g.force,g.taut=M.line(vel,target,{exit=exit,reel=g.reel,pay=g.pay,rope=spot and W.len(target) or g.rope,
            rest=lift and 1 or spot and (g.floor and 360 or 22) or g.mount and G.cfg.REST_MOVING or G.cfg.REST,
            aim=lift and W.unit(target) or spot and dist<700 and W.unit(target) or lead,wish=wish,toward=lift and 1 or clamp(toward),gravity=ground and 0 or G.cfg.GRAVITY,hoist=hoist},step)
        g.intake=g.reel*math.max(0,M.dot(nextV,axis))
        -- Walking on a loose line: leave the player alone.
        if ground and not g.taut and g.reel<0.1 then return end
        if spot then g.rope=dist end
    end
    if baseVelocity then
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
            -- One clean lift off the floor, then skim it.
            nextV.Z=math.max(nextV.Z,(g.lifted and 90 or 300)+(s.flow and s.flow.rise or 0))
            g.lifted=true
        end
    end
    p.CharacterMovement.Velocity=nextV
end
return G
