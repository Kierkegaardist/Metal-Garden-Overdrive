-- Pure-Lua kinematics & walking-base math for The Colossus (M3).
-- Zero UE4SS runtime dependency so it runs identically in offline Lua 5.4 tests and in-game.
local Loco={}

local function v(x,y,z) return {X=x,Y=y,Z=z} end
local function add(a,b,k) k=k or 1 return v(a.X+k*b.X,a.Y+k*b.Y,a.Z+k*b.Z) end
local function sub(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
local function scale(a,k) return v(a.X*k,a.Y*k,a.Z*k) end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function cross(a,b) return v(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
local function len(a) return math.sqrt(dot(a,a)) end
local function unit(a)
    local n=len(a)
    if n<1e-6 then return v(0,0,0) end
    return v(a.X/n,a.Y/n,a.Z/n)
end
local function clamp(x,lo,hi) return math.max(lo,math.min(hi,x)) end
local function smoothstep(t) t=clamp(t,0,1) return t*t*(3-2*t) end
local function lerp(a,b,t) return a+(b-a)*t end
local function lerpV(a,b,t) return v(lerp(a.X,b.X,t),lerp(a.Y,b.Y,t),lerp(a.Z,b.Z,t)) end

Loco.v=v
Loco.SEABED_Z=-309.2
Loco.L1=4600 -- SM_Colossus_LegUpper: hip pivot Z=0 to knee Z=-4600
Loco.L2=4400 -- SM_Colossus_LegLower: knee pivot Z=0 to ankle Z=-4400
Loco.FOOT_H=600 -- SM_Colossus_FootPad: ankle pivot Z=0 to sole Z=-600
Loco.HIP_STAND=7600 -- standing hip height above seabed (knee bent cleanly at ~77.8% extension)
Loco.HIP_KNEEL_DROP=3000 -- -30 m drop when kneeling
Loco.HULL_DECK_OFFSET=2800 -- dorsal HullBay roof sits 28 m above hip axis
Loco.CYCLE_TIME=12.0
Loco.DUTY=0.78 -- >= 3 legs firmly planted at every instant
Loco.STEP_LIFT=1400 -- 14 m monumental foot arc
Loco.WALK_SPEED=360 -- 3.6 m/s (symmetric +/-16.8 m stance sweep, ~200 s per full 722 m loop)
Loco.KNEEL_TIME=5.0
Loco.CRASH_TIME=1.65 -- a broken knee does not lower itself
Loco.CRASH_BEAT=0.32 -- the leg gives and the hull hangs on it for this long
Loco.STAND_TIME=4.0
Loco.LEAN_PITCH=6.0 -- degrees the hull ends up tipped toward the broken corner
Loco.LEAN_ROLL=3.6
Loco.SWAT_WIND=1.2 -- a leg lifts out of the walk and cocks back
Loco.SWAT_STRIKE=0.5 -- and comes through
Loco.SWAT_BACK=1.7 -- and is set down where the stride wants it
Loco.SWAT_CATCH=0.8 -- called off while the ship falls: down at once, to catch it
Loco.SWAT_ARC=4600 -- cm the foot travels on either side of the point it is aimed at
Loco.SWAT_NEAR=2800 -- hip to ankle, the closest and the furthest it swings
Loco.SWAT_FAR=8450
Loco.SWAT_EARLY=0.35 -- a step this far gone can still be turned into a swat
Loco.KNEE_REST=650 -- height of a broken knee on the sea floor: half its own thickness
Loco.LIMP_SPEED=0.07 -- each lame leg costs this much of the pace
Loco.LIMP_LIFT=130 -- a lame foot is dragged, not lifted
Loco.LIMP_SHORT=600 -- and set down this far short

-- Locked Breakwater horseshoe bay patrol circuit (cm rel to origin (1000,35000,-4288)).
-- Surveyed in notes/colossus_bay_survey.md: 722 m perimeter, >= 98.3 m centerline clearance, >= 39.9 m foot clearance.
Loco.WAYPOINTS={
    {-17500,  5500, -309.2}, -- W0: NE hero broadside (183 m from beach, 150 m from north viaduct)
    {-24000,  5000, -309.2}, -- W1: North channel past viaduct arches
    {-31000, 10000, -309.2}, -- W2: NW bend
    {-35500, 19500, -309.2}, -- W3: W deep channel (119 m from west viaduct curve)
    {-35000, 29000, -309.2}, -- W4: SW deep basin
    {-29500, 32000, -309.2}, -- W5: South apex
    {-27000, 23000, -309.2}, -- W6: East return clearing headland
    {-22500, 13500, -309.2}, -- W7: NE return bend
}

-- 4-leg hip offsets in hull frame (cm), foot rest offsets, gait phase, and knee bend direction.
Loco.LEGS={
    {id="FL",hip=v( 4800,-4200,0),foot=v( 5200,-4800,0),phase=0.00,bend= 1},
    {id="RR",hip=v(-4800, 4200,0),foot=v(-5200, 4800,0),phase=0.25,bend=-1},
    {id="FR",hip=v( 4800, 4200,0),foot=v( 5200, 4800,0),phase=0.50,bend= 1},
    {id="RL",hip=v(-4800,-4200,0),foot=v(-5200,-4800,0),phase=0.75,bend=-1},
}

-- UE5 FRotator (Pitch, Yaw, Roll in degrees) <-> orthonormal basis (fwd, right, up).
function Loco.rotBasis(rot)
    local p=math.rad(rot and rot.Pitch or 0)
    local y=math.rad(rot and rot.Yaw or 0)
    local r=math.rad(rot and rot.Roll or 0)
    local cp,sp=math.cos(p),math.sin(p)
    local cy,sy=math.cos(y),math.sin(y)
    local cr,sr=math.cos(r),math.sin(r)
    local fwd=v(cp*cy,cp*sy,sp)
    local right=v(sr*sp*cy-cr*sy,sr*sp*sy+cr*cy,-sr*cp)
    local up=v(-(cr*sp*cy+sr*sy),cy*sr-cr*sp*sy,cr*cp)
    return fwd,right,up
end

-- The hull's frame is asked for dozens of times a frame, so keep the last two answers.
-- Only for use in here: the vectors are shared and must not be changed.
local kept,oldest={{},{}},1
local function basis(rot)
    local p,y,r=rot and rot.Pitch or 0,rot and rot.Yaw or 0,rot and rot.Roll or 0
    local k=kept[3-oldest]
    if k.p~=p or k.y~=y or k.r~=r then
        k=kept[oldest]
        oldest=3-oldest
        if k.p~=p or k.y~=y or k.r~=r then
            k.p,k.y,k.r=p,y,r
            k.fwd,k.right,k.up=Loco.rotBasis({Pitch=p,Yaw=y,Roll=r})
        end
    end
    return k.fwd,k.right,k.up
end

function Loco.basisToRot(fwd,right,up)
    fwd=unit(fwd)
    right=unit(add(right,fwd,-dot(right,fwd)))
    if len(right)<1e-6 then
        local ref=math.abs(fwd.Z)<0.9 and v(0,0,1) or v(1,0,0)
        right=unit(cross(ref,fwd))
    end
    up=up and unit(up) or cross(fwd,right)
    local sp=clamp(fwd.Z,-1,1)
    local pitch=math.deg(math.asin(sp))
    local cp=math.sqrt(math.max(0,1-sp*sp))
    local yaw,roll
    if cp>1e-4 then
        yaw=math.deg(math.atan(fwd.Y,fwd.X))
        roll=math.deg(math.atan(-right.Z,up.Z))
    else
        yaw=math.deg(math.atan(-right.X,right.Y))
        roll=0
    end
    return {Pitch=pitch,Yaw=yaw,Roll=roll}
end

function Loco.localToWorld(localPt,origin,rot)
    local fwd,right,up=basis(rot)
    return v(
        origin.X+fwd.X*localPt.X+right.X*localPt.Y+up.X*localPt.Z,
        origin.Y+fwd.Y*localPt.X+right.Y*localPt.Y+up.Y*localPt.Z,
        origin.Z+fwd.Z*localPt.X+right.Z*localPt.Y+up.Z*localPt.Z
    )
end

function Loco.worldToLocal(worldPt,origin,rot)
    local d=sub(worldPt,origin)
    local fwd,right,up=basis(rot)
    return v(dot(d,fwd),dot(d,right),dot(d,up))
end

function Loco.composeRot(parentRot,localRot)
    local pf,pr,pu=basis(parentRot)
    local lf,lr,lu=Loco.rotBasis(localRot)
    local function map(a)
        return v(
            pf.X*a.X+pr.X*a.Y+pu.X*a.Z,
            pf.Y*a.X+pr.Y*a.Y+pu.Y*a.Z,
            pf.Z*a.X+pr.Z*a.Y+pu.Z*a.Z
        )
    end
    local f,r,u=map(lf),map(lr),map(lu)
    return Loco.basisToRot(f,r,u)
end

function Loco.lookAtRot(from,to,upHint)
    local fwd=unit(sub(to,from))
    if len(fwd)<1e-6 then return {Pitch=0,Yaw=0,Roll=0} end
    local upRef=upHint or (math.abs(fwd.Z)<0.95 and v(0,0,1) or v(1,0,0))
    local right=unit(cross(upRef,fwd))
    local up=cross(fwd,right)
    return Loco.basisToRot(fwd,right,up)
end

-- Orient a mesh whose bone runs straight down local -Z along boneDir, keeping trunnion axle near sideAxis (+Y).
function Loco.rotFromDownDir(boneDir,sideAxis)
    local up=unit(scale(boneDir,-1))
    if len(up)<1e-6 then return {Pitch=0,Yaw=0,Roll=0} end
    local ref=sideAxis or v(0,1,0)
    local right=unit(add(ref,up,-dot(ref,up)))
    if len(right)<1e-6 then right=unit(cross(up,v(1,0,0))) end
    local fwd=cross(right,up)
    return Loco.basisToRot(fwd,right,up)
end

-- Analytical 2-bone leg IK in world space. Clamps reach cleanly to <= 0.985 * (L1 + L2).
-- high (0..1): the leg is swung right up. The bend and the axle then turn with the leg, as a hip
-- does. Held level they would have no answer for a leg pointing straight ahead or out sideways.
function Loco.solveLegIK(hip,ankle,fwd,right,L1,L2,bendSign,deflection,high)
    L1=L1 or Loco.L1
    L2=L2 or Loco.L2
    bendSign=bendSign or 1
    local delta=sub(ankle,hip)
    local rawDist=len(delta)
    local maxDist=0.985*(L1+L2)
    local minDist=math.max(800,math.abs(L1-L2)+200)
    local d=clamp(rawDist,minDist,maxDist)
    local dir=rawDist>1e-5 and scale(delta,1/rawDist) or v(0,0,-1)
    local cosA=clamp((L1*L1+d*d-L2*L2)/(2*L1*d),-1,1)
    local sinA=math.sqrt(math.max(0,1-cosA*cosA))
    local pref=scale(fwd,bendSign)
    if deflection then pref=add(pref,right,deflection) end
    if high then
        -- The shortest turn that takes straight down to dir, applied to the bend.
        local a=dot(pref,dir)/math.max(0.05,1-dir.Z)
        local s=v(pref.X-a*dir.X,pref.Y-a*dir.Y,pref.Z-a*(dir.Z-1))
        pref=lerpV(pref,s,high)
    end
    local ortho=add(pref,dir,-dot(pref,dir))
    if len(ortho)<1e-4 then ortho=v(fwd.X,fwd.Y,fwd.Z) end
    ortho=unit(ortho)
    local knee=add(add(hip,dir,L1*cosA),ortho,L1*sinA)
    local upperDir=sub(knee,hip)
    local lowerDir=sub(ankle,knee)
    local axle=high and lerpV(right,scale(cross(ortho,dir),bendSign),high) or right
    local upperRot=Loco.rotFromDownDir(upperDir,axle)
    local lowerRot=Loco.rotFromDownDir(lowerDir,axle)
    local footRot=Loco.basisToRot(fwd,right,v(0,0,1))
    return knee,upperRot,lowerRot,footRot,d,axle
end

-- Closed Catmull-Rom spline with uniform arc-length lookup table.
local function buildSpline(waypoints,samplesPerSeg)
    local n=#waypoints
    local pts={}
    samplesPerSeg=samplesPerSeg or 32
    for i=1,n do
        local p0=waypoints[(i-2)%n+1]
        local p1=waypoints[i]
        local p2=waypoints[i%n+1]
        local p3=waypoints[(i+1)%n+1]
        for j=0,samplesPerSeg-1 do
            local t=j/samplesPerSeg
            local t2,t3=t*t,t*t*t
            local x=0.5*((2*p1[1])+(-p0[1]+p2[1])*t+(2*p0[1]-5*p1[1]+4*p2[1]-p3[1])*t2+(-p0[1]+3*p1[1]-3*p2[1]+p3[1])*t3)
            local y=0.5*((2*p1[2])+(-p0[2]+p2[2])*t+(2*p0[2]-5*p1[2]+4*p2[2]-p3[2])*t2+(-p0[2]+3*p1[2]-3*p2[2]+p3[2])*t3)
            local z=0.5*((2*p1[3])+(-p0[3]+p2[3])*t+(2*p0[3]-5*p1[3]+4*p2[3]-p3[3])*t2+(-p0[3]+3*p1[3]-3*p2[3]+p3[3])*t3)
            pts[#pts+1]=v(x,y,z)
        end
    end
    local cum={0}
    local total=0
    for i=1,#pts do
        local nxt=pts[i%#pts+1]
        total=total+len(sub(nxt,pts[i]))
        cum[i+1]=total
    end
    return {pts=pts,cum=cum,total=total}
end

function Loco.sampleSpline(spline,dist)
    local total=spline.total
    local s=dist%total
    if s<0 then s=s+total end
    local cum,pts=spline.cum,spline.pts
    local lo,hi=1,#pts
    while lo<hi do
        local mid=math.floor((lo+hi)*0.5)
        if cum[mid+1]<s then lo=mid+1 else hi=mid end
    end
    local s0,s1=cum[lo],cum[lo+1]
    local u=s1>s0 and (s-s0)/(s1-s0) or 0
    local a=pts[lo]
    local b=pts[lo%#pts+1]
    local pos=lerpV(a,b,u)
    local tan=unit(sub(pts[(lo+2)%#pts+1],pts[(lo-2)%#pts+1]))
    if len(tan)<1e-5 then tan=unit(sub(b,a)) end
    local yaw=math.deg(math.atan(tan.Y,tan.X))
    return pos,yaw,tan
end

-- Create a full 3D grapple anchor tracker tied to a moving/rotating actor or transform getter.
function Loco.createMount(getTransform,hitWorldPoint)
    local pos0,rot0=getTransform()
    if not pos0 then return nil end
    local localPt=Loco.worldToLocal(hitWorldPoint,pos0,rot0)
    return function()
        local pos,rot=getTransform()
        if not pos then return nil end
        return Loco.localToWorld(localPt,pos,rot)
    end
end

-- Full Colossus locomotion controller (patrol, gait, 2-bone IK, kneeling, bell pendulum).
function Loco.new(waypoints,origin)
    local spline=buildSpline(waypoints or Loco.WAYPOINTS,32)
    local self={
        spline=spline,
        origin=origin and v(origin.X,origin.Y,origin.Z) or v(0,0,0),
        dist=0,
        phase=0,
        mode="stride", -- "stride" | "park"
        kneel=0,
        kneelTarget=0,
        speedScale=1.0,
        listPitch=0,
        listRoll=0,
        listPitchTarget=0,
        listRollTarget=0,
        staggerT=0,
        staggerDur=0,
        staggerPitch=0,
        staggerRoll=0,
        collapseActive=false,
        collapseProgress=0,
        wreckageActive=false,
        wreckageProgress=0,
        bellAngle=0,
        bellVel=0,
        bellRoll=0,
        bellRollVel=0,
        bank=0,
        idle=0,
        clock=0,
        lastVel=v(0,0,0),
        legs={},
        events={},
    }
    -- Seed leg world positions cleanly at s=0 using smoothed initial heading.
    local basePos,yaw=Loco.sampleSpline(spline,0)
    self.yaw=yaw
    local baseRot={Pitch=0,Yaw=yaw,Roll=0}
    for i,spec in ipairs(Loco.LEGS) do
        local restWorld=Loco.localToWorld(v(spec.foot.X,spec.foot.Y,0),basePos,baseRot)
        self.legs[i]={
            id=spec.id,
            spec=spec,
            swinging=false,
            footPos=v(restWorld.X,restWorld.Y,basePos.Z),
            startPos=v(restWorld.X,restWorld.Y,basePos.Z),
            targetPos=v(restWorld.X,restWorld.Y,basePos.Z),
            hipPos=v(0,0,0),
            kneePos=v(0,0,0),
            upperRot={Pitch=0,Yaw=yaw,Roll=0},
            lowerRot={Pitch=0,Yaw=yaw,Roll=0},
            footRot={Pitch=0,Yaw=yaw,Roll=0},
            seabedZ=basePos.Z,
        }
    end
    Loco.step(self,0,nil)
    return self
end

function Loco.setKneel(self,flag)
    self.kneelTarget=flag and 1 or 0
end

-- The plain kneel: straight down, bow a little low.
local function kneelPose(k)
    k=smoothstep(k)
    return Loco.HIP_KNEEL_DROP*k,-6.0*k,0
end

-- self.fall is a broken knee, from the snap until the hull is upright again. Each part
-- of it starts from the pose on screen, so it can be turned round at any moment.
--   crash   the leg gives, the hull tips on it, then thirty metres of ship come down
--   rise    it strains, slips, and heaves itself up on the legs that are left
--   sink    sent back down halfway up
local function fallPose(self)
    local c=self.fall
    if not c then return kneelPose(self.kneel) end
    local s=math.min(1,c.t/c.dur)
    local down,lean
    if c.kind=="crash" then
        local beat=Loco.CRASH_BEAT/c.dur
        local u=math.max(0,(s-beat)/(1-beat))
        local give=smoothstep(s/beat)
        down=0.04*give+0.96*u*u
        lean=0.22*give+0.78*u^1.6+0.25*math.sin(math.pi*u)*u
    elseif c.kind=="rise" then
        -- The good legs lift first, so the broken corner is the last to leave the water.
        down=smoothstep(s)^1.5-0.026*math.sin(math.pi*clamp((s-0.3)/0.22,0,1))^2
        lean=down-0.22*math.sin(math.pi*s)^2*(1-s)
    else
        down=smoothstep(s)
        lean=down
    end
    local a,b=c.from,c.to
    local drop,pitch,roll=lerp(a[1],b[1],down),lerp(a[2],b[2],lean),lerp(a[3],b[3],lean)
    if c.kind=="crash" and s>=1 then
        -- Two hops, each a real throw under a heavy pull, and the hull rocks on the knee.
        local t=c.t-c.dur
        for _,v0 in ipairs({820,300}) do
            local span=2*v0/1900
            if t<span then drop=drop-(v0*t-950*t*t) break end
            t=t-span
        end
        local rock=0.17*math.exp(-2.4*(c.t-c.dur))*math.sin(6.5*(c.t-c.dur))
        pitch,roll=pitch*(1-rock),roll*(1-rock)
    elseif c.kind=="rise" then
        roll=roll+0.14*math.sin(c.t*37)*math.max(0,1-c.t/1.6)*math.min(1,c.t*3)
    end
    return drop,pitch,roll
end

local function turn(self,kind,dur,to)
    local drop,pitch,roll=fallPose(self)
    self.fall={kind=kind,t=0,dur=dur,from={drop,pitch,roll},to=to,k0=self.kneel,k1=kind=="rise" and 0 or 1,
        leg=self.fall and self.fall.leg,walk=self.halt or 0}
    self.kneelTarget=self.fall.k1
    return self.fall
end

-- True from the snap until the hull has landed on it.
function Loco.crashing(self)
    local c=self.fall
    return c~=nil and c.kind=="crash" and c.t<c.dur
end

-- A knee lock breaks: the ship drops on it. The leg stays lame for good.
function Loco.breakKnee(self,index)
    local leg=self.legs[index]
    local flung=leg and leg.swat~=nil
    if leg then leg.lame,leg.swat=true,nil end
    self.poise,self.poiseHeld=nil,nil
    -- A second knee in the same fall changes nothing about the fall.
    if Loco.crashing(self) then return end
    local spec=(leg or self.legs[1]).spec
    local to={Loco.HIP_KNEEL_DROP,-spec.bend*Loco.LEAN_PITCH,(spec.hip.Y<0 and -1 or 1)*Loco.LEAN_ROLL}
    turn(self,"crash",Loco.CRASH_TIME,to).leg=index
    if leg then
        leg.slide={kind="fold",t=0,dur=Loco.CRASH_TIME,from=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z),flung=flung}
    end
end
function Loco.stand(self)
    if self.kneel<=0 and not self.fall then self.kneelTarget=0 return end
    if self.fall and self.fall.kind=="rise" then self.kneelTarget=0 return end
    turn(self,"rise",Loco.STAND_TIME*math.max(0.4,self.kneel),{0,0,0})
    for _,leg in ipairs(self.legs) do
        if leg.folded or leg.slide or leg.caught then
            leg.folded,leg.caught=nil,nil
            leg.slide={kind="gather",t=0,dur=self.fall.dur*0.92,from=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z)}
        end
    end
end

-- Seconds until a foot in the air comes down, at the pace of this moment.
function Loco.landsIn(self,leg)
    if not leg.swinging then return nil end
    local swing=Loco.CYCLE_TIME*(1-Loco.DUTY)
    local lp=(self.phase+leg.spec.phase)%1
    local u=lp<Loco.DUTY and 1 or (lp-Loco.DUTY)/(1-Loco.DUTY)
    local t=(1-(leg.swingU or u))*swing/(Loco.crashing(self) and 2.2 or 0.72)
    if (self.pace or 0)>1e-3 then t=math.min(t,(1-u)*swing/self.pace) end
    return t
end

-- Where the foot of a broken leg ends up: kicked back until the knee lies on the bottom.
local function foldFoot(self,leg,ground,yaw)
    local spec=leg.spec
    local to=self.fall and self.fall.kind=="crash" and self.fall.to or {Loco.HIP_KNEEL_DROP,0,0}
    local hip=Loco.localToWorld(spec.hip,v(0,0,Loco.HIP_STAND-to[1]),{Pitch=to[2],Yaw=0,Roll=to[3]})
    local fall=math.min(Loco.L1-100,hip.Z-Loco.KNEE_REST)
    local ahead=math.sqrt(Loco.L1^2-fall^2)-math.sqrt(Loco.L2^2-(Loco.KNEE_REST-Loco.FOOT_H)^2)
    return Loco.localToWorld(v(spec.hip.X+spec.bend*ahead,spec.foot.Y,0),ground,{Pitch=0,Yaw=yaw,Roll=0})
end
-- Where to set a foot down so the hull is over it `lead` cm further on.
local function plantAhead(self,leg,yaw,lead)
    local futurePos=Loco.sampleSpline(self.spline,self.dist+lead-(leg.lame and Loco.LIMP_SHORT or 0))
    -- Forecast the same look-ahead and steering limit as the
    -- hull through mid-stance, especially at the hairpin.
    local predYaw=yaw
    local turn=3.5*lead/(12*Loco.WALK_SPEED)
    for j=1,12 do
        local _,heading=Loco.sampleSpline(self.spline,self.dist+5000+lead*j/12)
        predYaw=predYaw+clamp((heading-predYaw+180)%360-180,-turn,turn)
    end
    return Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),futurePos,{Pitch=0,Yaw=predYaw,Roll=0}),predYaw
end
-- Where a planted foot belongs at this point of the stride.
local function stanceFoot(self,leg,ground,yaw)
    local stride=Loco.WALK_SPEED*Loco.CYCLE_TIME
    local lp=(self.phase+leg.spec.phase)%1
    -- Too close to its next step to take it: put it down in front as if it just had.
    leg.rest=lp>=Loco.DUTY-0.1 or nil
    if leg.rest then lp=lp-1 end
    if lp<0.5*Loco.DUTY then return (plantAhead(self,leg,yaw,stride*(0.5*Loco.DUTY-lp))) end
    local x=leg.spec.foot.X+stride*(0.5*Loco.DUTY-lp)-(leg.lame and Loco.LIMP_SHORT or 0)
    return Loco.localToWorld(v(x,leg.spec.foot.Y,0),ground,{Pitch=0,Yaw=yaw,Roll=0})
end

-- The swat: one leg leaves the walk, cocks back, sweeps through a point and is set down again.
-- The walk waits for it on the other three. leg.swat={phase="wind|strike|back",t}.
local function toDir(dir,to,k)
    local c=clamp(dot(dir,to),-1,1)
    local a=math.acos(c)
    if a<1e-3 then return to end
    local s=math.sin(a)
    if s<1e-4 then return dir end
    local p,q=math.sin((1-k)*a)/s,math.sin(k*a)/s
    return v(p*dir.X+q*to.X,p*dir.Y+q*to.Y,p*dir.Z+q*to.Z)
end
-- From one point to another round the hip, so the leg is never asked to stretch. pull: cm it is
-- drawn in on the way.
local function roundHip(hip,from,to,k,pull)
    local a,b=sub(from,hip),sub(to,hip)
    local ra,rb=len(a),len(b)
    if ra<1 or rb<1 then return lerpV(from,to,k) end
    return add(hip,toDir(scale(a,1/ra),scale(b,1/rb),k),lerp(ra,rb,k)-(pull or 0)*math.sin(math.pi*k))
end
-- The arc: centre c, e towards the aim, s along the sweep, r out to the ankle, half angle a.
local function arcAt(arc,u)
    local w=u*arc.a
    local r=arc.r*(1-(u<0 and 0.14*u*u or 0.06*u*u))   -- drawn in at the ends, long in the middle
    local c,s=r*math.cos(w),r*math.sin(w)
    local z=arc.c.Z+c*arc.e.Z+s*arc.s.Z
    return v(arc.c.X+c*arc.e.X+s*arc.s.X,arc.c.Y+c*arc.e.Y+s*arc.s.Y,math.max(z,arc.floor))
end
Loco.swatPoint=arcAt
-- May the ankle be here? Clear of the hull, the galleries, the bottom and the next leg.
local function swatRoom(self,leg,hip,p)
    local d=sub(p,hip)
    local fwd,right=basis({Yaw=self.yaw})
    local ahead=dot(d,fwd)*leg.spec.bend
    local out=dot(d,right)*(leg.spec.hip.Y<0 and -1 or 1)
    local n=len(d)
    return n>=Loco.SWAT_NEAR*0.8 and n<=Loco.SWAT_FAR+60 and d.Z<=0.62*n
        and ahead>=-6200 and out>=(d.Z<-4400 and -2300 or ahead>4200 and -1500 or -400)   -- low enough, it passes under the hull
        and (d.Z<-900 or out>=2400 or ahead>=4600)
end
-- An arc through aim (relative to the origin). course: the way the target is going, so that the
-- leg meets it. along: keep to an earlier sweep instead of choosing one. nil: no clean swing.
function Loco.swatArc(self,index,aim,course,along)
    local leg=self.legs[index]
    local hip=leg.hipPos
    local d=sub(aim,hip)
    local n=len(d)
    if n<Loco.SWAT_NEAR or n>Loco.SWAT_FAR+900 then return nil end
    local e=scale(d,1/n)
    local r=math.min(n+350,Loco.SWAT_FAR)   -- the ankle goes a little past it, so shin and foot share the blow
    local flat=v(-e.Y,e.X,0)
    if len(flat)<0.05 then flat=v(1,0,0) end
    flat=unit(flat)
    local up=cross(e,flat)
    local go=course and len(course)>400 and unit(course) or nil
    local best,score
    for i=0,along and 0 or 7 do
        local s
        if along then s=unit(add(along,e,-dot(along,e)))
        else s=add(scale(flat,math.cos(i*math.pi/4)),up,math.sin(i*math.pi/4)) end
        for k=1,along and 1 or 3 do
            local arc={c=v(hip.X,hip.Y,hip.Z),e=e,s=s,r=r,floor=(self.groundPos and self.groundPos.Z or Loco.SEABED_Z)+Loco.FOOT_H+250,
                k=along and along.k or ({1,0.8,0.62})[k]}
            arc.a=math.min(1.05,Loco.SWAT_ARC/r)*arc.k
            local ok=true
            for j=-2,2 do ok=ok and swatRoom(self,leg,hip,arcAt(arc,j/2)) end
            if ok then
                -- Head on, level rather than chopping, and the longer the better.
                local mark=(go and -0.8*dot(s,go) or 0)+1.6*math.sqrt(s.X*s.X+s.Y*s.Y)+arc.k
                if not score or mark>score then best,score=arc,mark end
                break
            end
        end
    end
    if best then best.s.k,best.score=best.k,score end
    return best
end
-- Can this leg leave the walk now? The other three must be standing on the bottom.
function Loco.swatReady(self,index)
    local leg=self.legs[index]
    if self.fall or self.kneelTarget~=0 or self.kneel>0 or self.collapseActive or self.wreckageActive or leg.lame then return false end
    for i,l in ipairs(self.legs) do
        if l.swat or l.slide or l.folded or i~=index and l.swinging then return false end
    end
    return not leg.swinging or (leg.swingU or 1)<Loco.SWAT_EARLY
end
local function swatTurn(self,leg,phase,dt)
    local sw=leg.swat
    local at=leg.anklePos
    sw.phase,sw.t,sw.age,sw.w0,sw.from=phase,0,0,leg.high or 0,v(at.X,at.Y,at.Z)
    local was=leg.wasAt
    sw.v0=was and dt and dt>1e-4 and scale(sub(leg.footPos,was),1/dt) or v(0,0,0)
end
function Loco.swat(self,index,arc)
    local leg=self.legs[index]
    if not arc or not Loco.swatReady(self,index) then return false end
    leg.swat={arc=arc,load=0,yaw0=leg.soleYaw}
    swatTurn(self,leg,"wind",self.lastDt)
    leg.swinging,leg.swingU,leg.skipSwing=false,nil,nil
    return true
end
-- Set it down now, wherever it is. The leg still has to come down, but it strikes at nothing.
function Loco.swatOff(self)
    for _,leg in ipairs(self.legs) do
        local sw=leg.swat
        if sw and sw.phase~="back" then swatTurn(self,leg,"back",self.lastDt) end
    end
end
-- When in the strike the ankle passes the aim, in seconds.
Loco.SWAT_HIT=0.5*Loco.SWAT_STRIKE
-- Moves the ankle. True on the frame the foot is down again.
local function stepSwat(self,leg,dt,hip,ground,yaw,sampleGround)
    local sw=leg.swat
    if sw.phase~="back" and (self.kneelTarget~=0 or self.fall or self.collapseActive or self.wreckageActive) then
        swatTurn(self,leg,"back",dt)
    end
    if self.fall and not sw.caught then
        -- The ship drops: not where the next stride wants it, but under the hull.
        if sw.t>0 then swatTurn(self,leg,"back",dt) end
        sw.caught,sw.to=true,Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),ground,{Pitch=0,Yaw=yaw,Roll=0})
        sw.bed=nil
    end
    leg.wasAt=leg.footPos
    sw.t=sw.t+dt
    if sw.phase=="wind" and sw.t>=Loco.SWAT_WIND then sw.phase,sw.t="strike",sw.t-Loco.SWAT_WIND end
    if sw.phase=="strike" and sw.t>=Loco.SWAT_STRIKE then
        local over=sw.t-Loco.SWAT_STRIKE
        local at=arcAt(sw.arc,1)
        swatTurn(self,leg,"back")
        sw.from,sw.t,sw.w0,sw.v0=at,over,1,v(0,0,0)
    end
    local at
    if sw.phase=="wind" then
        local x=sw.t/Loco.SWAT_WIND
        local k=smoothstep(x/0.88)   -- then it hangs there a moment
        at=roundHip(hip,sw.from,arcAt(sw.arc,-1),k,900)
        at.Z=math.max(at.Z,leg.seabedZ+Loco.FOOT_H+350*smoothstep(4*x))   -- up first, then round
        leg.high=lerp(sw.w0,1,smoothstep(x/0.8))
        sw.load=1.5*smoothstep(x/0.6)
    elseif sw.phase=="strike" then
        local x=sw.t/Loco.SWAT_STRIKE
        at=arcAt(sw.arc,2*smoothstep(x)-1)
        leg.high=1
        sw.load=1.5-3.3*smoothstep(x)     -- the hull goes in after it
    else
        -- A ship on its way down needs this leg at once.
        if self.fall then sw.t=sw.t+dt*(Loco.SWAT_BACK/Loco.SWAT_CATCH-1) end
        if not sw.bed then
            sw.to=sw.to or stanceFoot(self,leg,ground,yaw)
            sw.bed=sampleGround and sampleGround(sw.to.X,sw.to.Y) or ground.Z
            sw.yaw0=leg.soleYaw
            sw.load0=sw.load
        end
        local x=math.min(1,sw.t/Loco.SWAT_BACK)
        local k=smoothstep(x)
        k=lerp(k,x*x*(2-x),0.35*x)        -- a heavier last stretch
        at=roundHip(hip,sw.from,v(sw.to.X,sw.to.Y,sw.bed+Loco.FOOT_H),k,1100)
        at.Z=math.max(at.Z,sw.bed+Loco.FOOT_H+math.min(1,(1-x)*5)*260*math.min(1,sw.t*5))
        leg.high=sw.w0*(1-smoothstep(x/0.85))
        sw.load=sw.load0*(1-smoothstep(x/0.7))
        leg.soleYaw=sw.yaw0+((yaw-sw.yaw0+180)%360-180)*k
        if x>=1 then
            leg.footPos=v(sw.to.X,sw.to.Y,sw.bed)
            leg.seabedZ=sw.bed
            return true
        end
    end
    -- Speed it still had when this began dies away inside a third of a second.
    sw.age=(sw.age or 0)+dt
    local q=sw.age/0.33
    if q<1 then
        at=add(at,sw.v0,sw.age*(1-q)^2)
        local d=sub(at,hip)
        local n=len(d)
        if n>Loco.SWAT_FAR+250 then at=add(hip,d,(Loco.SWAT_FAR+250)/n) end
    end
    at.Z=math.max(at.Z,(sw.bed or leg.seabedZ)+Loco.FOOT_H)
    leg.footPos=v(at.X,at.Y,at.Z-Loco.FOOT_H)
    leg.seabedZ=sw.bed or leg.seabedZ
    return false
end

function Loco.setList(self,pitch,roll)
    self.listPitchTarget=clamp(pitch or 0,-6.0,6.0)
    self.listRollTarget=clamp(roll or 0,-6.5,6.5)
end

function Loco.setSpeedScale(self,scale)
    self.speedScale=clamp(scale or 1.0,0.2,1.5)
end

function Loco.stagger(self,duration,pitchKick,rollKick)
    duration=math.max(0.4,duration or 2.0)
    if duration<1 and (self.staggerT or 0)>0 and self.staggerDur>=1 then return end
    self.staggerDur=duration
    self.staggerT=self.staggerDur
    self.fromPitch=self.kickPitch or 0
    self.fromRoll=self.kickRoll or 0
    self.fromLoad=self.load or 0
    self.staggerPitch=clamp(pitchKick or -2.6,-5.0,5.0)
    self.staggerRoll=clamp(rollKick or 2.8,-5.5,5.5)
end

-- A strike twists the knee about the hip-to-ankle axis, keeping both pins
-- seated. Accumulate velocity, not position, even for simultaneous pellets.
function Loco.strikeLeg(self,index,damage,broken)
    local leg=self.legs[index]
    if not leg then return end
    local side=leg.spec.hip.Y<0 and -1 or 1
    local impulse=broken and 1.65 or clamp(damage/65,0.22,1.05)
    leg.twistRate=clamp((leg.twistRate or 0)-side*impulse,-1.8,1.8)
    if broken then
        Loco.stagger(self,2.2,-leg.spec.bend*2.4,side*2.8)
    end
end

function Loco.setCollapse(self,active,progress)
    self.collapseActive=active==true
    self.collapseProgress=clamp(progress or 0,0,1)
    if self.collapseActive and self.collapseProgress>=0.25 then
        self.kneelTarget=1
    end
end

-- How far over the hull has gone, 0..1. It hangs, gives, and hangs again: one
-- drop for each of the last four beats of the collapse.
Loco.LURCH={{.25,.022,.02,.12},{.44,.022,.17,.34},{.64,.024,.40,.62},{.84,.032,.68,.95}}
function Loco.lurch(u)
    local pu,pf=0,0
    for _,b in ipairs(Loco.LURCH) do
        if u<b[1] then return pf+(b[3]-pf)*(u-pu)/(b[1]-pu) end
        if u<b[1]+b[2] then
            local t=(u-b[1])/b[2]
            return b[3]+(b[4]-b[3])*t*t
        end
        pu,pf=b[1]+b[2],b[4]
    end
    return pf+(1-pf)*math.min(1,(u-pu)/(1-pu))
end

function Loco.setWreckage(self,active,progress)
    -- The wreck settles out of whatever pose the fall had reached.
    if active and not self.wreckageActive then
        local c=self.collapseActive and self.colPose or {0,0,0}
        self.wreckFrom={c[1],c[2],c[3],progress or 0}
    end
    self.wreckageActive=active==true
    self.wreckageProgress=clamp(progress or 0,0,1)
    if self.wreckageActive then
        self.collapseActive=false
        self.kneelTarget=1
    end
end

function Loco.reset(self,mode)
    self.dist=0
    self.phase=0
    self.kneel=0
    self.kneelTarget=0
    self.fall,self.halt,self.pace,self.limp=nil,nil,nil,nil
    for _,leg in ipairs(self.legs) do 
        leg.lame,leg.slide,leg.folded,leg.rest=nil,nil,nil,nil
        leg.swat,leg.high,leg.wasAt,leg.caught=nil,nil,nil,nil
    end
    self.brace,self.poise,self.poiseHeld=nil,nil,nil
    self.speedScale=1.0
    self.listPitch=0
    self.listRoll=0
    self.listPitchTarget=0
    self.listRollTarget=0
    self.suspension=nil
    self.staggerT=0
    self.staggerDur=0
    self.staggerPitch=0
    self.staggerRoll=0
    self.kickPitch,self.kickRoll,self.load=0,0,0
    self.shakeRoll=0
    self.tether=0
    self.collapseActive=false
    self.collapseProgress=0
    self.wreckageActive=false
    self.wreckageProgress=0
    self.bellAngle=0
    self.bellVel=0
    self.bellRoll=0
    self.bellRollVel=0
    self.bank,self.idle,self.clock=0,0,0
    self.lastVel=v(0,0,0)
    self.events={}
    if mode then self.mode=mode end
    local basePos,yaw=Loco.sampleSpline(self.spline,0)
    self.yaw=yaw
    local baseRot={Pitch=0,Yaw=yaw,Roll=0}
    for i,leg in ipairs(self.legs) do
        local restWorld=Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),basePos,baseRot)
        leg.swinging=false
        leg.soleYaw,leg.turnFrom,leg.turnTo=yaw,nil,nil
        leg.twist,leg.twistRate,leg.swingU,leg.skipSwing=0,0,nil,nil
        leg.footPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.startPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.targetPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.seabedZ=basePos.Z
    end
    return Loco.step(self,0,nil)
end

-- Advance locomotion by dt seconds. Optional sampleGround(relX, relY) returns seabed Z relative to origin.
-- Each corner unloads before lift, then takes weight through the strut
-- at contact. Integrate the damped mount about a moving equilibrium.
local function suspensionAxis(x,v,target,dt)
    local d=x-target
    local c,s=math.cos(4*dt),math.sin(4*dt)
    local e=math.exp(-3.2*dt)
    return target+e*(d*c+(v+3.2*d)*s/4),e*(v*c-(26.24*d+3.2*v)*s/4)
end

local function suspension(self,dt,drive)
    local b=self.suspension
    if not b then
        b={p=0,r=0,h=0,pv=0,rv=0,hv=0}
        self.suspension=b
    end
    local p,r,h=0,0,0
    for _,leg in ipairs(self.legs) do
        local spec=leg.spec
        local phase=(self.phase+spec.phase)%1
        local lift=smoothstep((phase-Loco.DUTY+0.055)/0.08)
        local u=leg.swingU or (phase-Loco.DUTY)/(1-Loco.DUTY)
        local w=lift*(1-smoothstep((u-0.53)/0.47))*drive
        if leg.skipSwing or self.kneelTarget==1 then w=0 end
        -- A lame leg gives under the load every time it is its turn to carry.
        if leg.lame and phase<Loco.DUTY and self.kneelTarget==0 then
            w=w-(0.5+2.2*math.sin(math.pi*phase/Loco.DUTY)^2)*drive
        end
        if leg.swat then w=leg.swat.load end
        p=p+spec.bend*w
        r=r-(spec.hip.Y/4200)*w
        h=h+w
    end
    b.p,b.pv=suspensionAxis(b.p,b.pv,0.64*p,dt)
    b.r,b.rv=suspensionAxis(b.r,b.rv,0.82*r,dt)
    b.h,b.hv=suspensionAxis(b.h,b.hv,56*h,dt)
    return b
end

function Loco.step(self,dt,sampleGround)
    self.events={}
    dt=math.max(0,math.min(dt or 0,0.1))

    -- Smooth 5.0 s kneel transition (0 = standing, 1 = kneeling).
    local settled
    local fall=self.fall
    if fall then
        if self.kneelTarget~=fall.k1 then
            if self.kneelTarget==0 then Loco.stand(self)
            else turn(self,"sink",Loco.KNEEL_TIME*math.max(0.2,1-self.kneel),{kneelPose(1)}) end
            fall=self.fall
        end
        local before=fall.t
        fall.t=before+dt
        self.kneel=fall.t>=fall.dur and fall.k1 or lerp(fall.k0,fall.k1,fall.t/fall.dur)
        if fall.t>=fall.dur and before<fall.dur then settled=fall.kind end
    elseif self.kneel~=self.kneelTarget then
        local rate=dt/Loco.KNEEL_TIME
        if self.kneel<self.kneelTarget then
            self.kneel=math.min(self.kneelTarget,self.kneel+rate)
            if self.kneel>=1 then settled="kneel" end
        else
            self.kneel=math.max(self.kneelTarget,self.kneel-rate)
            if self.kneel<=0 then settled="rise" end
        end
    end
    self.clock=(self.clock or 0)+dt
    local drop,kneelPitch,kneelRoll=fallPose(self)
    -- How much of the walk the kneel has taken away.
    local halt=smoothstep(self.kneel)
    if fall then
        if fall.kind=="rise" then halt=math.min(fall.walk,smoothstep(self.kneel/0.4))
        else halt=lerp(fall.walk,1,smoothstep(fall.t/(0.55*fall.dur))) end
        if settled=="rise" or settled=="sink" then self.fall=nil end
    end
    self.halt=halt
    -- Smooth permanent battle-damage listing and transient leg/system stagger.
    local listAlpha=1-math.exp(-dt*1.4)
    self.listPitch=(self.listPitch or 0)+((self.listPitchTarget or 0)-(self.listPitch or 0))*listAlpha
    self.listRoll=(self.listRoll or 0)+((self.listRollTarget or 0)-(self.listRoll or 0))*listAlpha
    local stagW=0
    if (self.staggerT or 0)>0 then
        self.staggerT=math.max(0,self.staggerT-dt)
        local duration=self.staggerDur
        local elapsed=duration-self.staggerT
        local attack=math.min(0.48,duration*0.23)
        local rise=smoothstep(elapsed/attack)
        local weight=rise*(1-smoothstep((elapsed-attack)/(duration-attack)))
        -- Small interruptions barely load the suspension. A new break
        -- blends from the pose actually on screen, even during recovery.
        stagW=self.fromLoad*(1-rise)+weight*math.min(1,duration/2)
        self.kickPitch=self.fromPitch*(1-rise)+self.staggerPitch*weight
        self.kickRoll=self.fromRoll*(1-rise)+self.staggerRoll*weight
    end
    self.load=stagW
    local stagSlow=1-0.65*stagW
    local lame=0
    for _,leg in ipairs(self.legs) do if leg.lame then lame=lame+1 end end
    self.limp=(self.limp or 1)+(1-Loco.LIMP_SPEED*lame-(self.limp or 1))*(1-math.exp(-dt*2))
    local speedScale=(self.speedScale or 1.0)*stagSlow*self.limp
    local moveFactor=(not self.collapseActive and not self.wreckageActive and self.mode=="stride") and (1-halt)*speedScale or 0
    -- It stops to swing a leg, and walks on as the leg comes down.
    local swatter
    for _,leg in ipairs(self.legs) do if leg.swat then swatter=leg end end
    if swatter or self.brace or self.poiseHeld then
        local sw=swatter and swatter.swat
        local want=sw and (sw.phase~="back" or sw.t<0.55*Loco.SWAT_BACK) and 1 or not sw and self.poiseHeld and 1 or 0
        self.brace=(self.brace or 0)+(want-(self.brace or 0))*(1-math.exp(-dt*5))
        if not swatter and self.brace<0.002 then self.brace=nil end
        moveFactor=moveFactor*(1-(self.brace or 0))
    end

    -- Advance arc-length patrol spline and gait phase smoothly.
    local travel=moveFactor
    if self.kneelTarget==1 and self.plantedCount==4 and not Loco.crashing(self) then travel=0 end
    self.pace=travel
    local stepDist=Loco.WALK_SPEED*travel*dt
    self.dist=(self.dist+stepDist)%self.spline.total
    -- A falling hull coasts, but nobody takes a new step: the gait waits where it was.
    if not Loco.crashing(self) then
        local on=(dt/Loco.CYCLE_TIME)*travel
        self.poiseHeld=nil
        if swatter or self.poise then
            -- Nobody else lifts a foot until that one is down. poise: it stands on all four for a
            -- moment, looking for its chance (colossus_swat.lua sets it and takes it away).
            local free=on
            for _,leg in ipairs(self.legs) do
                local lp=(self.phase+leg.spec.phase)%1
                if leg~=swatter and lp<Loco.DUTY then on=math.min(on,math.max(0,Loco.DUTY-1e-4-lp)) end
            end
            self.poiseHeld=not swatter and on<free or nil
        end
        self.phase=(self.phase+on)%1
    end

    local groundPos,pathYaw,tan=Loco.sampleSpline(self.spline,self.dist)
    local _,lookYaw=Loco.sampleSpline(self.spline,self.dist+5000)
    local targetYaw=lookYaw
    local dyaw=(targetYaw-(self.yaw or pathYaw)+180)%360-180
    local maxTurn=3.5*dt*travel -- monumental 3.5 deg/s max turn rate
    local yawFrom=self.yaw or pathYaw
    if math.abs(dyaw)<=maxTurn then self.yaw=targetYaw
    else self.yaw=yawFrom+(dyaw>0 and maxTurn or -maxTurn) end
    local yaw=self.yaw
    -- Lean into the turn: the outside legs carry the hull round, so the
    -- deck banks toward the inside of the curve and eases out of it.
    local turnRate=dt>1e-4 and ((yaw-yawFrom+180)%360-180)/dt or 0
    self.bank=(self.bank or 0)+(clamp(turnRate*0.42,-1.5,1.5)-(self.bank or 0))*(1-math.exp(-dt*0.9))
    local walkScale=moveFactor

    -- Progressive sideways capsize, pitch-down, tremor & sinking into Breakwater bay during Great Collapse,
    -- or settled navigable half-submerged Living Wreckage pose after the player escapes.
    local colPitch,colRoll,colDrop=0,0,0
    if self.wreckageActive then
        local from=self.wreckFrom or {0,0,0,0}
        local wu=smoothstep(((self.wreckageProgress or 0)-from[4])/math.max(.001,1-from[4]))
        if (self.wreckageProgress or 0)>=1 then wu=1 end
        colPitch=from[1]+(-5.0-from[1])*wu -- combines with -6.0 deg kneel for -11.0 deg total settled pitch
        colRoll=from[2]+(22.0-from[2])*wu
        colDrop=from[3]+(2600-from[3])*wu
    elseif self.collapseActive then
        local cu=Loco.lurch(self.collapseProgress or 0)
        local tremor=math.sin((self.collapseProgress or 0)*95)*1.2*(1-0.4*cu)
        colPitch=-14.0*cu+tremor*0.4
        colRoll=32.0*cu+tremor
        colDrop=5500*cu*cu
        self.colPose={colPitch,colRoll,colDrop}
    end

    -- Monumental stride heave, gentle pitch & roll, plus permanent battle-damage list, stagger & collapse.
    local mount=suspension(self,dt,walkScale)
    if settled then
        -- The hull drops the last few centimetres onto its knees and
        -- rocks forward; rising, the struts lock and lift it clear.
        local down=settled~="rise"
        if settled~="crash" then -- a crash has its own bounce
            mount.hv=mount.hv+(down and -520 or 240)
            mount.pv=mount.pv+(down and -1.6 or 0.7)
        end
        self.events[#self.events+1]={kind="settle",kneel=down,pos=v(groundPos.X,groundPos.Y,groundPos.Z)}
    end
    -- At rest the pressure plant keeps cycling: a slow chest-deep breath
    -- that fades in as the stride stops and out as it resumes.
    self.idle=(self.idle or 0)+((1-math.min(1,walkScale))-(self.idle or 0))*(1-math.exp(-dt*0.6))
    local breath=math.sin(self.clock*2*math.pi/7.5)
    -- Tipped onto a knee there is no room left for an old list, and little for a stagger.
    local list=fall and 1-self.kneel or 1
    local loose=fall and 1-0.85*self.kneel or 1
    local heave=mount.h+62*math.sin(self.phase*math.pi*4)*walkScale-260*stagW*loose+46*breath*self.idle
    local pitch=mount.p+0.98*math.sin(self.phase*math.pi*2)*walkScale+kneelPitch
        +0.32*math.sin(self.clock*2*math.pi/7.5-1.1)*self.idle
        +(self.listPitch or 0)*list+(self.kickPitch or 0)*loose+(self.tether or 0)+colPitch
    local roll=mount.r+0.78*math.sin(self.phase*math.pi*2+0.7)*walkScale+self.bank
        +(self.listRoll or 0)*list+(self.kickRoll or 0)*loose+(self.shakeRoll or 0)+colRoll+kneelRoll
    local hipZ=groundPos.Z+Loco.HIP_STAND-drop+heave-colDrop

    local hipOrigin=v(groundPos.X,groundPos.Y,hipZ)
    local hullRot={Pitch=pitch,Yaw=yaw,Roll=roll}
    local fwd,right,up=Loco.rotBasis(hullRot)
    local flatRot={Pitch=0,Yaw=yaw,Roll=0}
    local flatFwd,flatRight=Loco.rotBasis(flatRot)

    -- Hull root (SM_Colossus_HullBay midship roof center sits 28 m above hip plane).
    local hullPos=Loco.localToWorld(v(0,0,Loco.HULL_DECK_OFFSET),hipOrigin,hullRot)

    -- Bell-pendulum damped harmonic oscillator coupled to hull velocity changes.
    local curVel=scale(tan,Loco.WALK_SPEED*travel)
    local acc=dt>1e-4 and scale(sub(curVel,self.lastVel),1/dt) or v(0,0,0)
    self.lastVel=curVel
    local driveP=clamp(dot(acc,flatFwd)/180,-1,1)*6.0+4.5*math.sin(self.phase*math.pi*4)*walkScale
    local driveR=clamp(dot(acc,flatRight)/180,-1,1)*5.0+3.5*math.cos(self.phase*math.pi*2)*walkScale
    if fall then
        -- On a hull tipped over a broken knee the bell hangs plumb, and the landing swings it.
        driveP,driveR=driveP-kneelPitch,driveR-kneelRoll
        if settled=="crash" then
            self.bellVel=self.bellVel+(kneelPitch<0 and 11 or -11)
            self.bellRollVel=self.bellRollVel+(kneelRoll<0 and 8 or -8)
        end
    end
    local w2=2.8
    local damp=0.85
    self.bellVel=self.bellVel+(-w2*(self.bellAngle-driveP)-damp*self.bellVel)*dt
    self.bellAngle=clamp(self.bellAngle+self.bellVel*dt,-9.0,9.0)
    self.bellRollVel=self.bellRollVel+(-w2*(self.bellRoll-driveR)-damp*self.bellRollVel)*dt
    self.bellRoll=clamp(self.bellRoll+self.bellRollVel*dt,-9.0,9.0)
    local bellHinge=Loco.localToWorld(v(0,0,-2750),hullPos,hullRot)
    local bellRot=Loco.composeRot(hullRot,{Pitch=self.bellAngle,Yaw=0,Roll=self.bellRoll})

    -- Advance all 4 legs using diagonal stride gait (duty 0.78 => >= 3 grounded at all times).
    -- Symmetric touchdown target: swingDist + 0.5 * stanceDist ahead of hip at swing start.
    local swingTargetLead=Loco.WALK_SPEED*Loco.CYCLE_TIME*((1-Loco.DUTY)+0.5*Loco.DUTY)
    local swingLen=1-Loco.DUTY
    local plantedCount=0
    for i,leg in ipairs(self.legs) do
        leg.soleYaw=leg.soleYaw or yaw
        local lp=(self.phase+leg.spec.phase)%1
        -- Finish an airborne step on its own clock when the drive stalls.
        -- Never start again halfway through that same window after rising.
        if lp<Loco.DUTY-0.1 then leg.rest=nil end
        if leg.rest then leg.skipSwing=true
        elseif lp<Loco.DUTY then leg.skipSwing=nil end
        local canLift=travel>0 and self.kneelTarget==0
        local slide=leg.slide
        if slide then
            -- A broken leg folds under the hull, and is gathered in again as it stands.
            slide.t=slide.t+dt
            local x=math.min(1,slide.t/slide.dur)
            local bed=sampleGround and sampleGround(leg.footPos.X,leg.footPos.Y) or groundPos.Z
            local goal,k
            if slide.kind=="fold" then
                goal=foldFoot(self,leg,groundPos,yaw)
                local beat=Loco.CRASH_BEAT/slide.dur
                k=0.05*smoothstep(x/beat)+0.95*math.max(0,(x-beat)/(1-beat))^1.5
            else
                slide.to=slide.to or stanceFoot(self,leg,groundPos,yaw)
                goal,k=slide.to,smoothstep(x)
                leg.soleYaw=leg.soleYaw+((yaw-leg.soleYaw+180)%360-180)*(1-math.exp(-dt*1.5))
            end
            leg.footPos=v(lerp(slide.from.X,goal.X,k),lerp(slide.from.Y,goal.Y,k),
                lerp(slide.from.Z,bed,math.min(1,2*x)^2))
            if slide.flung then
                -- Broken in the middle of a swat: it swings in under the hull, still on its pin.
                local up=v(0,0,Loco.FOOT_H)
                local at=roundHip(Loco.localToWorld(leg.spec.hip,hipOrigin,hullRot),add(slide.from,up),
                    v(goal.X,goal.Y,bed+Loco.FOOT_H),smoothstep(x),600)
                leg.footPos=v(at.X,at.Y,math.max(bed,at.Z-Loco.FOOT_H))
            end
            leg.seabedZ=bed
            leg.swinging,leg.swingU=false,nil
            leg.skipSwing=leg.rest or lp>=Loco.DUTY or nil
            if x>=1 then
                leg.slide=nil
                if slide.kind=="fold" then
                    leg.folded=true
                    self.events[#self.events+1]={kind="knee",leg=leg.id,index=i}
                end
            end
        end
        local swatting=leg.swat~=nil
        if swatting then
            if stepSwat(self,leg,dt,Loco.localToWorld(leg.spec.hip,hipOrigin,hullRot),groundPos,yaw,sampleGround) then
                local side=leg.spec.hip.Y/4200
                mount.hv,mount.pv,mount.rv=mount.hv-330,mount.pv-leg.spec.bend*2.7,mount.rv+side*3.4
                leg.caught=leg.swat.caught
                leg.swat,swatting=nil,false
                leg.skipSwing=leg.rest or lp>=Loco.DUTY or nil
                self.events[#self.events+1]={kind="footfall",swat=true,leg=leg.id,
                    pos=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z),impact=1}
            end
        elseif leg.high then
            leg.high=leg.high*math.exp(-dt*4)
            if leg.high<0.002 then leg.high=nil end
        end
        if not leg.swinging and not canLift and lp>=Loco.DUTY then leg.skipSwing=true end
        local inSwing=not swatting and lp>=Loco.DUTY and not leg.skipSwing and (canLift or leg.swinging)

        if inSwing then
            local u=clamp((lp-Loco.DUTY)/swingLen,0,1)
            if not leg.swinging then
                leg.swinging=true
                leg.startPos=v(leg.footPos.X,leg.footPos.Y,leg.seabedZ)
                local target,predYaw=plantAhead(self,leg,yaw,swingTargetLead)
                -- A planted pad cannot pivot with the torso. Steer it
                -- in the air toward its predicted mid-stance heading.
                leg.turnFrom=leg.soleYaw
                leg.turnTo=leg.soleYaw+((predYaw-leg.soleYaw+180)%360-180)
                local gz=sampleGround and sampleGround(target.X,target.Y) or groundPos.Z
                leg.targetPos=v(target.X,target.Y,gz or groundPos.Z)
            end
            if leg.swingU then
                -- When the hull is coming down, a raised foot goes down first.
                u=math.min(1,math.max(u,leg.swingU+dt*(Loco.crashing(self) and 2.2 or 0.72)/(Loco.CYCLE_TIME*swingLen)))
            end
            leg.swingU=u
            leg.wasAt=leg.footPos
            local us=smoothstep((u-0.045)/0.93)
            leg.soleYaw=lerp(leg.turnFrom,leg.turnTo,smoothstep((u-0.09)/0.82))
            -- Ease free of suction, carry the foot high, then let it
            -- fall under load. Keep the final descent fast at contact.
            local arc=math.sin(math.pi*u)*(leg.lame and Loco.LIMP_LIFT or Loco.STEP_LIFT)*(1-(1-math.min(1,u/0.36))^2)
            local pNow=lerpV(leg.startPos,leg.targetPos,us)
            leg.footPos=v(pNow.X,pNow.Y,pNow.Z+arc)
            leg.seabedZ=lerp(leg.startPos.Z,leg.targetPos.Z,us)
            if u>=1 then leg.skipSwing=true end
        end
        if not swatting and (not inSwing or leg.skipSwing) then
            if leg.swinging then
                -- Landing impulse acts at the loaded corner, with a softer
                -- catch when hydraulics finish a step during kneeling.
                local load=leg.lame and 0.15 or 0.45+0.55*math.min(1,moveFactor)
                mount.hv=mount.hv-330*load
                mount.pv=mount.pv-leg.spec.bend*2.7*load
                mount.rv=mount.rv+leg.spec.hip.Y/4200*3.4*load
                leg.swinging=false
                leg.soleYaw=leg.turnTo
                leg.swingU=nil
                leg.footPos=v(leg.targetPos.X,leg.targetPos.Y,leg.targetPos.Z)
                leg.seabedZ=leg.targetPos.Z
                self.events[#self.events+1]={
                    kind=leg.lame and "drag" or "footfall",
                    leg=leg.id,
                    pos=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z),
                    impact=moveFactor,
                }
            end
            plantedCount=plantedCount+1
        end

        leg.hipPos=Loco.localToWorld(leg.spec.hip,hipOrigin,hullRot)
        local ankle=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z+Loco.FOOT_H)
        if leg.twistRate then
            -- Exact damped spring, independent of render rate.
            local x,r=leg.twist or 0,leg.twistRate
            local c,s=math.cos(10*dt),math.sin(10*dt)
            local decay=math.exp(-6*dt)
            leg.twist=decay*(x*c+(r+6*x)*s/10)
            leg.twistRate=decay*(r*c-(136*x+6*r)*s/10)
            if math.abs(leg.twist)+math.abs(leg.twistRate)<0.0001 then
                leg.twist,leg.twistRate=nil,nil
            end
        end
        local knee,uRot,lRot,fRot,_,axle=Loco.solveLegIK(leg.hipPos,ankle,flatFwd,flatRight,Loco.L1,Loco.L2,leg.spec.bend,leg.twist,leg.high)
        leg.kneePos=knee
        leg.upperRot=uRot
        leg.lowerRot=lRot
        leg.levelRot=fRot
        -- Toe trails the ascending ankle, then levels out before contact.
        if leg.swingU then
            local u=leg.swingU
            leg.footRot={Pitch=leg.lame and -5*math.sin(math.pi*u) or -7*math.sin(2*math.pi*u)*math.sin(math.pi*u),Yaw=leg.soleYaw,Roll=0}
        else
            leg.footRot={Pitch=0,Yaw=leg.soleYaw,Roll=0}
        end
        if leg.high then
            -- The sole hangs off the shin once the leg is off the bottom, and lies flat to land.
            local down=lerpV(v(0,0,-1),unit(sub(ankle,knee)),0.8*leg.high)
            local _,flat=Loco.rotBasis({Pitch=0,Yaw=leg.soleYaw,Roll=0})
            leg.footRot=Loco.rotFromDownDir(down,lerpV(flat,axle,leg.high))
        end
        leg.anklePos=ankle
    end

    self.plantedCount=plantedCount
    self.lastDt=dt
    self.groundPos=groundPos
    self.hipOrigin=hipOrigin
    self.hullPos=hullPos
    self.hullRot=hullRot
    self.bellHinge=bellHinge
    self.bellRot=bellRot
    self.worldYaw=yaw
    return self
end

return Loco
