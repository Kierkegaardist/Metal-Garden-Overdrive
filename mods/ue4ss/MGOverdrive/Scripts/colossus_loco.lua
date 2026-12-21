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
    local fwd,right,up=Loco.rotBasis(rot)
    return v(
        origin.X+fwd.X*localPt.X+right.X*localPt.Y+up.X*localPt.Z,
        origin.Y+fwd.Y*localPt.X+right.Y*localPt.Y+up.Y*localPt.Z,
        origin.Z+fwd.Z*localPt.X+right.Z*localPt.Y+up.Z*localPt.Z
    )
end

function Loco.worldToLocal(worldPt,origin,rot)
    local d=sub(worldPt,origin)
    local fwd,right,up=Loco.rotBasis(rot)
    return v(dot(d,fwd),dot(d,right),dot(d,up))
end

function Loco.composeRot(parentRot,localRot)
    local pf,pr,pu=Loco.rotBasis(parentRot)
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
function Loco.solveLegIK(hip,ankle,fwd,right,L1,L2,bendSign)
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
    local ortho=add(pref,dir,-dot(pref,dir))
    if len(ortho)<1e-4 then ortho=v(fwd.X,fwd.Y,fwd.Z) end
    ortho=unit(ortho)
    local knee=add(add(hip,dir,L1*cosA),ortho,L1*sinA)
    local upperDir=sub(knee,hip)
    local lowerDir=sub(ankle,knee)
    local upperRot=Loco.rotFromDownDir(upperDir,right)
    local lowerRot=Loco.rotFromDownDir(lowerDir,right)
    local footRot=Loco.basisToRot(fwd,right,v(0,0,1))
    return knee,upperRot,lowerRot,footRot,d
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

function Loco.setList(self,pitch,roll)
    self.listPitchTarget=clamp(pitch or 0,-6.0,6.0)
    self.listRollTarget=clamp(roll or 0,-6.5,6.5)
end

function Loco.setSpeedScale(self,scale)
    self.speedScale=clamp(scale or 1.0,0.2,1.5)
end

function Loco.stagger(self,duration,pitchKick,rollKick)
    self.staggerDur=math.max(0.4,duration or 2.0)
    self.staggerT=self.staggerDur
    self.staggerPitch=clamp(pitchKick or -2.6,-5.0,5.0)
    self.staggerRoll=clamp(rollKick or 2.8,-5.5,5.5)
end

function Loco.setCollapse(self,active,progress)
    self.collapseActive=active==true
    self.collapseProgress=clamp(progress or 0,0,1)
    if self.collapseActive and self.collapseProgress>=0.25 then
        self.kneelTarget=1
    end
end

function Loco.setWreckage(self,active,progress)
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
    self.speedScale=1.0
    self.listPitch=0
    self.listRoll=0
    self.listPitchTarget=0
    self.listRollTarget=0
    self.staggerT=0
    self.staggerDur=0
    self.staggerPitch=0
    self.staggerRoll=0
    self.collapseActive=false
    self.collapseProgress=0
    self.wreckageActive=false
    self.wreckageProgress=0
    self.bellAngle=0
    self.bellVel=0
    self.bellRoll=0
    self.bellRollVel=0
    self.lastVel=v(0,0,0)
    self.events={}
    if mode then self.mode=mode end
    local basePos,yaw=Loco.sampleSpline(self.spline,0)
    self.yaw=yaw
    local baseRot={Pitch=0,Yaw=yaw,Roll=0}
    for i,leg in ipairs(self.legs) do
        local restWorld=Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),basePos,baseRot)
        leg.swinging=false
        leg.footPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.startPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.targetPos=v(restWorld.X,restWorld.Y,basePos.Z)
        leg.seabedZ=basePos.Z
    end
    return Loco.step(self,0,nil)
end

-- Advance locomotion by dt seconds. Optional sampleGround(relX, relY) returns seabed Z relative to origin.
function Loco.step(self,dt,sampleGround)
    self.events={}
    dt=math.max(0,math.min(dt or 0,0.1))

    -- Smooth 5.0 s kneel transition (0 = standing, 1 = kneeling).
    if self.kneel~=self.kneelTarget then
        local rate=dt/Loco.KNEEL_TIME
        if self.kneel<self.kneelTarget then
            self.kneel=math.min(self.kneelTarget,self.kneel+rate)
        else
            self.kneel=math.max(self.kneelTarget,self.kneel-rate)
        end
    end
    local kSmooth=smoothstep(self.kneel)
    -- Smooth permanent battle-damage listing and transient leg/system stagger.
    local listAlpha=1-math.exp(-dt*1.4)
    self.listPitch=(self.listPitch or 0)+((self.listPitchTarget or 0)-(self.listPitch or 0))*listAlpha
    self.listRoll=(self.listRoll or 0)+((self.listRollTarget or 0)-(self.listRoll or 0))*listAlpha
    local stagW=0
    if (self.staggerT or 0)>0 then
        self.staggerT=math.max(0,self.staggerT-dt)
        local u=self.staggerT/math.max(0.1,self.staggerDur or 1)
        stagW=math.sin(u*math.pi)
    end
    local stagSlow=1-0.65*stagW
    local speedScale=(self.speedScale or 1.0)*stagSlow
    local moveFactor=(not self.collapseActive and not self.wreckageActive and self.mode=="stride") and (1-kSmooth)*speedScale or 0

    -- Advance arc-length patrol spline and gait phase smoothly.
    local stepDist=Loco.WALK_SPEED*moveFactor*dt
    self.dist=(self.dist+stepDist)%self.spline.total
    self.phase=(self.phase+(dt/Loco.CYCLE_TIME)*moveFactor)%1

    local groundPos,pathYaw,tan=Loco.sampleSpline(self.spline,self.dist)
    local _,lookYaw=Loco.sampleSpline(self.spline,self.dist+5000)
    local targetYaw=lookYaw
    local dyaw=(targetYaw-(self.yaw or pathYaw)+180)%360-180
    local maxTurn=3.5*dt*moveFactor -- monumental 3.5 deg/s max turn rate
    if math.abs(dyaw)<=maxTurn then self.yaw=targetYaw
    else self.yaw=(self.yaw or pathYaw)+(dyaw>0 and maxTurn or -maxTurn) end
    local yaw=self.yaw
    local walkScale=moveFactor

    -- Progressive sideways capsize, pitch-down, tremor & sinking into Breakwater bay during Great Collapse,
    -- or settled navigable half-submerged Living Wreckage pose after the player escapes.
    local colPitch,colRoll,colDrop=0,0,0
    if self.wreckageActive then
        local wu=smoothstep(self.wreckageProgress or 0)
        colPitch=-5.0*wu -- combines with -6.0 deg kneel for -11.0 deg total settled pitch
        colRoll=22.0*wu
        colDrop=2600*wu
    elseif self.collapseActive then
        local cu=smoothstep(self.collapseProgress or 0)
        local tremor=math.sin((self.collapseProgress or 0)*95)*1.2*(1-0.4*cu)
        colPitch=-14.0*cu+tremor*0.4
        colRoll=32.0*cu+tremor
        colDrop=5500*cu*cu
    end

    -- Monumental stride heave, gentle pitch & roll, plus permanent battle-damage list, stagger & collapse.
    local heave=110*math.sin(self.phase*math.pi*4)*walkScale-260*stagW
    local pitch=1.6*math.sin(self.phase*math.pi*2)*walkScale-6.0*kSmooth
        +(self.listPitch or 0)+(self.staggerPitch or 0)*stagW+colPitch
    local roll=1.4*math.sin(self.phase*math.pi*2+0.7)*walkScale
        +(self.listRoll or 0)+(self.staggerRoll or 0)*stagW+colRoll
    local hipZ=groundPos.Z+Loco.HIP_STAND-Loco.HIP_KNEEL_DROP*kSmooth+heave-colDrop

    local hipOrigin=v(groundPos.X,groundPos.Y,hipZ)
    local hullRot={Pitch=pitch,Yaw=yaw,Roll=roll}
    local fwd,right,up=Loco.rotBasis(hullRot)
    local flatRot={Pitch=0,Yaw=yaw,Roll=0}
    local flatFwd,flatRight=Loco.rotBasis(flatRot)

    -- Hull root (SM_Colossus_HullBay midship roof center sits 28 m above hip plane).
    local hullPos=Loco.localToWorld(v(0,0,Loco.HULL_DECK_OFFSET),hipOrigin,hullRot)

    -- Bell-pendulum damped harmonic oscillator coupled to hull velocity changes.
    local curVel=scale(tan,Loco.WALK_SPEED*moveFactor)
    local acc=dt>1e-4 and scale(sub(curVel,self.lastVel),1/dt) or v(0,0,0)
    self.lastVel=curVel
    local driveP=clamp(dot(acc,flatFwd)/180,-1,1)*6.0+4.5*math.sin(self.phase*math.pi*4)*walkScale
    local driveR=clamp(dot(acc,flatRight)/180,-1,1)*5.0+3.5*math.cos(self.phase*math.pi*2)*walkScale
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
        local lp=(self.phase+leg.spec.phase)%1
        local inSwing=(moveFactor>0.15) and (lp>=Loco.DUTY)
        local idealXY=Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),groundPos,flatRot)

        if inSwing then
            local u=clamp((lp-Loco.DUTY)/swingLen,0,1)
            if not leg.swinging then
                leg.swinging=true
                leg.startPos=v(leg.footPos.X,leg.footPos.Y,leg.seabedZ)
                local futurePos,futureYaw=Loco.sampleSpline(self.spline,self.dist+swingTargetLead)
                local fdy=(futureYaw-yaw+180)%360-180
                local maxSwingTurn=3.5*Loco.CYCLE_TIME*(1-Loco.DUTY)
                local predYaw=yaw+(math.abs(fdy)<=maxSwingTurn and fdy or (fdy>0 and maxSwingTurn or -maxSwingTurn))
                local target=Loco.localToWorld(v(leg.spec.foot.X,leg.spec.foot.Y,0),futurePos,{Pitch=0,Yaw=predYaw,Roll=0})
                local gz=sampleGround and sampleGround(target.X,target.Y) or groundPos.Z
                leg.targetPos=v(target.X,target.Y,gz or groundPos.Z)
            end
            local us=smoothstep(u)
            local arc=math.sin(math.pi*u)*Loco.STEP_LIFT*moveFactor
            local pNow=lerpV(leg.startPos,leg.targetPos,us)
            leg.footPos=v(pNow.X,pNow.Y,pNow.Z+arc)
            leg.seabedZ=lerp(leg.startPos.Z,leg.targetPos.Z,us)
        else
            if leg.swinging then
                leg.swinging=false
                leg.footPos=v(leg.targetPos.X,leg.targetPos.Y,leg.targetPos.Z)
                leg.seabedZ=leg.targetPos.Z
                self.events[#self.events+1]={
                    kind="footfall",
                    leg=leg.id,
                    pos=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z),
                    impact=moveFactor,
                }
            else
                -- Keep planted feet firmly locked to seabed; never teleport during active striding.
                if moveFactor<0.05 then
                    local err=len(sub(v(idealXY.X,idealXY.Y,0),v(leg.footPos.X,leg.footPos.Y,0)))
                    if err>6500 then
                        local gz=sampleGround and sampleGround(idealXY.X,idealXY.Y) or groundPos.Z
                        leg.seabedZ=gz or groundPos.Z
                        leg.footPos=v(idealXY.X,idealXY.Y,leg.seabedZ)
                    end
                end
            end
            plantedCount=plantedCount+1
        end

        leg.hipPos=Loco.localToWorld(leg.spec.hip,hipOrigin,hullRot)
        local ankle=v(leg.footPos.X,leg.footPos.Y,leg.footPos.Z+Loco.FOOT_H)
        local knee,uRot,lRot,fRot=Loco.solveLegIK(leg.hipPos,ankle,flatFwd,flatRight,Loco.L1,Loco.L2,leg.spec.bend)
        leg.kneePos=knee
        leg.upperRot=uRot
        leg.lowerRot=lRot
        leg.footRot=fRot
        leg.anklePos=ankle
    end

    self.plantedCount=plantedCount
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
