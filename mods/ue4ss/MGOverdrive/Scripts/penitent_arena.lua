-- Overdrive: The Penitent (Unit 84744), staged in the flooded basin under the dam.
-- Session layout + the machine that stands in it. The face, saw and attempt counter live in
-- penitent.lua; the radio in radio*.lua. This file places, joins and moves the body.
--
-- Rig space is the space the meshes were modelled and previewed in: +X forward, +Y left, +Z up,
-- right-handed, centimetres, origin on the lake bed under the pelvis. Unreal is left-handed, so
-- everything crosses over once, in P.rotator and P.point (mirror Y), and nowhere else.
local W=require("world")
local coast=require("spillway")
local Loco=require("colossus_loco")
local Penitent=require("penitent")
local Fight=require("penitent_fight")
local Radio=require("radio")
local RadioUI=require("radio_ui")
local Triggers=require("radio_triggers")
local v,add=W.v,W.add

local P={name="The Penitent",map=coast.map,
    origin=v(71000,100000,-2976),      -- replaced by the ground really found there
    checkpoints={{0,0,0,0}},pitch=8,
    industrial=true,reach=11500}

P.BED=-4220                           -- the lake bed. The sheet of water has no thickness
P.WATER=-3642
P.AT=v(82600,98600,P.BED)
P.FOLDER="/Game/MGOverdrive/Penitent/BP_Penitent_"
P.PING="G"                            -- R reloads and T hides the HUD in the stock game
local LEVELS={"Sublevel_04","Sublevel_04-05","Sublevel_04-05_Dam","Sublevel_05","Vista_01","Vista_02","ScriptingAndFoliage"}

-- Rotations as rows of a 3x3 matrix -------------------------------------------------------
local function mul(a,b)
    local o={}
    for i=1,3 do o[i]={} for j=1,3 do o[i][j]=a[i][1]*b[1][j]+a[i][2]*b[2][j]+a[i][3]*b[3][j] end end
    return o
end
local function apply(m,p)
    return v(m[1][1]*p.X+m[1][2]*p.Y+m[1][3]*p.Z,m[2][1]*p.X+m[2][2]*p.Y+m[2][3]*p.Z,m[3][1]*p.X+m[3][2]*p.Y+m[3][3]*p.Z)
end
-- Same order as the preview's Euler "XYZ", degrees.
local function euler(x,y,z)
    x,y,z=math.rad(x),math.rad(y),math.rad(z)
    local a,b,c,d,e,f=math.cos(x),math.sin(x),math.cos(y),math.sin(y),math.cos(z),math.sin(z)
    return {{c*e,b*d*e-a*f,a*d*e+b*f},{c*f,b*d*f+a*e,a*d*f-b*e},{-d,b*c,a*c}}
end
-- Part of the way from one pose to another, square again.
local function mix(a,b,k)
    if k<=0 then return a elseif k>=1 then return b end
    local function col(j) return v(a[1][j]+(b[1][j]-a[1][j])*k,a[2][j]+(b[2][j]-a[2][j])*k,a[3][j]+(b[3][j]-a[3][j])*k) end
    local z=W.unit(col(3))
    local x=col(1)
    x=W.unit(add(x,z,-(x.X*z.X+x.Y*z.Y+x.Z*z.Z)))
    local y=v(z.Y*x.Z-z.Z*x.Y,z.Z*x.X-z.X*x.Z,z.X*x.Y-z.Y*x.X)
    return {{x.X,y.X,z.X},{x.Y,y.Y,z.Y},{x.Z,y.Z,z.Z}}
end
-- A limb that hangs along -Z, turned to point down dir, its X as near hint as it can be.
local function limb(dir,hint)
    local z=W.unit(v(-dir.X,-dir.Y,-dir.Z))
    local x=W.unit(add(hint,z,-(hint.X*z.X+hint.Y*z.Y+hint.Z*z.Z)))
    local y=v(z.Y*x.Z-z.Z*x.Y,z.Z*x.X-z.X*x.Z,z.X*x.Y-z.Y*x.X)
    return {{x.X,y.X,z.X},{x.Y,y.Y,z.Y},{x.Z,y.Z,z.Z}}
end
function P.point(p) return v(p.X,-p.Y,p.Z) end
function P.rotator(m)
    -- Mirrored: forward is (m11,-m21,m31), right is (-m12,m22,-m32).
    return {Pitch=math.deg(math.atan(m[3][1],math.sqrt(m[1][1]^2+m[2][1]^2))),
        Yaw=math.deg(math.atan(-m[2][1],m[1][1])),Roll=math.deg(math.atan(m[3][2],m[3][3]))}
end
P.math={mul=mul,apply=apply,euler=euler,mix=mix,limb=limb}

-- The body --------------------------------------------------------------------------------
local TORSO=v(750,0,2050)             -- from the pelvis
local HEAD=v(1020,0,980)
local SHL,SHR=v(240,-1920,420),v(-60,1880,980)
local ELBOW,AXLE=v(150,0,-2400),v(0,0,-2550)
local REST={upL=euler(-16,-14,-8),foL=euler(-10,-26,12),upR=euler(24,-22,10),foR=euler(32,-58,-32)}
-- The saw brought round to its own chest. Two bones, the elbow held out to the side.
local function reachFor(target)
    local a,b=W.len(ELBOW),W.len(AXLE)
    local to=add(target,SHR,-1)
    local d=math.min(W.len(to),a+b-10)
    local dir=W.unit(to)
    local along=(a*a-b*b+d*d)/(2*d)
    local up=v(.35,1,-.55)
    up=W.unit(add(up,dir,-(up.X*dir.X+up.Y*dir.Y+up.Z*dir.Z)))
    local elbow=add(add(SHR,dir,along),up,math.sqrt(math.max(0,a*a-along*along)))
    -- The elbow socket sits 150 ahead of the bone's own line, so lean the bone back by that much.
    local lean=euler(0,math.deg(math.atan(ELBOW.X,-ELBOW.Z)),0)
    return {upR=mul(limb(add(elbow,SHR,-1),v(1,0,.2)),lean),foR=limb(add(target,elbow,-1),v(1,0,.8))}
end
P.CUT=v(1950,560,-120)                -- where the middle of the blade goes, from the torso
local CUTTING=reachFor(P.CUT)
P.CORE=v(1420,60,-60)                 -- and where it goes when nothing holds it back: in
local MERCIFUL=reachFor(P.CORE)
P.pose={merciful=MERCIFUL,rest=REST,cutting=CUTTING,SHR=SHR,ELBOW=ELBOW,AXLE=AXLE}

local CLAMPS={
    top={at=v(1080,0,460),rot=euler(0,-18,0)},
    left={at=v(1020,-500,-280),rot=euler(26,0,-24)},
    right={at=v(1020,500,-280),rot=euler(-26,0,24)},
}
P.CLAMP_HP=750

-- Around it: {part, x, y, turn, scale}. Everything stands on the bed and has to clear 5.8 m of water.
local PROPS={
    {"DampenerPylon",4400,-3100,35},{"DampenerPylon",4400,3100,-35},
    {"DampenerPylon",8300,-1900,20},{"DampenerPylon",7600,2700,-15},
    {"RadioBeacon",-3200,-4900,18},{"RadioBeacon",-3200,4900,-18},
    {"TetherAnchor",1650,-3400,55,1.25},{"TetherAnchor",1550,3500,-55,1.25},{"TetherAnchor",-3800,-900,165,1.25},
    {"ScrapDebris",3300,-700,24,1.9},{"ScrapDebris",5900,900,-48,1.9},{"ScrapDebris",6400,-3300,80,1.7},
}
P.PROPS=PROPS

-- Loading --------------------------------------------------------------------------------
local classes={}
local function class(part)
    local path=P.FOLDER..part..".BP_Penitent_"..part.."_C"
    local c=StaticFindObject(path)
    if not W.valid(c) then
        pcall(function()
            c=StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers"):GetAsset({ObjectPath=FName(path,EFindName.FNAME_Add)})
        end)
    end
    if W.valid(c) then W.pin(c) return c end
end
-- The row is only on the menu when the package is in the game.
local there
function P.installed()
    if there==nil then there=class("RepairDrone")~=nil end
    return there
end
function P.preload(s)
    local n=0
    for _,part in ipairs(Penitent.PARTS) do
        classes[part]=class(part)
        if classes[part] then n=n+1 else print("[Penitent] missing ",part,"\n") end
    end
    local tex=RadioUI.prepare()
    W.flushPins()
    s.penitentAssets={ready=n,textures=tex}
    print(string.format("[Penitent] preloaded %d/%d parts, %d radio textures\n",n,#Penitent.PARTS,tex))
end

function P.prepare(p,s)
    if s.time<.7 then return false end
    local gs=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local ready=true
    for _,name in ipairs(LEVELS) do
        local level=gs:GetStreamingLevel(p,FName(name))
        if level:IsValid() and not level:IsLevelVisible() then
            level:SetShouldBeLoaded(true)
            level:SetShouldBeVisible(true)
            ready=false
        end
    end
    if not ready then return false end
    -- Story overlaps only, and only in this guarded copy of the world.
    for _,cls in ipairs({"InvisibleWall_C","InvisibleWall_Enemy_C","Trigger_C","EncounterActor_C","EnemySpawner_C",
        -- This lake is where the story's last boss wakes up: his triggers, his spawner and his music.
        "Boss_Trigger_C","Boss_ToggleFightTrigger_C","Destroy_BossTriggers_C","Boss_Spawner_C","BP_FinalBossMusic_C",
        "Trigger_SpawnDebris_C","Trigger_ChangeAISenses_C","Trigger_SetUpAmbushEncounter_01_C","Trigger_SetUpAmbushEncounter_02_C",
        "Trigger_SetUpMountainEncounter_01_C","Trigger_SetUpMountainEncounter_02_C"}) do
        for _,a in ipairs(FindAllOf(cls) or {}) do if W.valid(a) then a:SetActorEnableCollision(false) end end
    end
    local o=P.origin
    local ground,n=W.hit(p,v(o.X,o.Y,o.Z+900),v(o.X,o.Y,o.Z-900))
    if not ground or n.Z<.7 then return false end
    P.origin=ground
    P.checkpoints[1][4]=math.deg(math.atan(P.AT.Y-ground.Y,P.AT.X-ground.X))
    return true
end

-- The machine -----------------------------------------------------------------------------
local M={}
M.__index=M

function P.build(p,f)
    local to=add(P.origin,P.AT,-1)
    local yaw=math.deg(math.atan(to.Y,to.X))
    local m=setmetatable({p=p,origin=P.AT,yaw=yaw,tracked={},parts={},joints={},drones={},lamps={},falling={},
        generation=0,time=0,damageDealtMult=1,damageTakenMult=1,gravityScale=1},M)
    f.machine=m
    P.activeMachine=m
    m.radio=Radio.new()
    m.triggers=Triggers.new(m.radio)
    m.ui=RadioUI.new()
    m.waterZ=P.WATER
    m.turn=euler(0,0,-yaw)             -- rig space is mirrored, so the turn is too
    local function spawn(part,pos,rot,solid)
        local c=assert(classes[part],"Penitent part missing: "..part)
        local a=p:GetWorld():SpawnActor(c,pos,rot)
        assert(W.valid(a),"Penitent spawn failed: "..part)
        f.actors[#f.actors+1]=a
        a.StaticMeshComponent:SetMobility(2)
        a:SetActorEnableCollision(solid~=false)
        m.tracked[a:GetAddress()]={actor=a,role=part}
        return a
    end
    m.spawn=spawn
    -- Props and craters first: their ground rays must not meet the body.
    local function bed(at)
        local ignored={p}
        for _=1,6 do
            local h,_,a,c=W.hit(p,v(at.X,at.Y,P.WATER+400),v(at.X,at.Y,P.BED-600),nil,ignored)
            if not h then break end
            if math.abs(h.Z-P.WATER)>3 and not m.tracked[a:GetAddress()] then return h.Z end
            ignored[#ignored+1]=a
        end
        return P.BED
    end
    local function stand(part,x,y,turn,scale)
        local at=m:world(v(x,y,0))
        at.Z=math.min(bed(at),P.BED+150)
        local a=spawn(part,at,P.rotator(mul(m.turn,euler(0,0,turn))))
        if scale then a:SetActorScale3D(type(scale)=="table" and scale or v(scale,scale,scale)) end
        m.tracked[a:GetAddress()].fixed=true
        -- Wreckage has gone cold: only what is still running may glow.
        if part=="ScrapDebris" then
            local c=a.StaticMeshComponent
            for i=0,c:GetNumMaterials()-1 do
                if c:GetMaterial(i):GetFName():ToString():find("Ember") then c:SetMaterial(i,c:GetMaterial(0)) end
            end
        end
        return a
    end
    local function target(a,kind,id,hp)
        local t=m.tracked[a:GetAddress()]
        t.kind,t.id,t.hp,t.maxHp=kind,id,hp,hp
        return t
    end
    for i,o in ipairs(PROPS) do
        local a=stand(o[1],o[2],o[3],o[4],o[5])
        if o[1]=="DampenerPylon" then target(a,"pylon","pylon"..i,Fight.PYLON_HP) end
    end

    -- name, part, parent, place in the parent, turn in the parent
    local function join(name,part,parent,at,rot)
        local up=parent and m.joints[parent]
        local j={at=at,rot=rot,wp=up and add(up.wp,apply(up.wr,at)) or at,wr=up and mul(up.wr,rot) or rot}
        local a=spawn(part,m:world(j.wp),P.rotator(mul(m.turn,j.wr)))
        if up then
            a:K2_AttachToActor(up.actor,FName("None"),1,1,1,false)
            -- Say the place outright. Left to the attachment alone, the blade ended up 8 m off its axle.
            local was=W.copy(a.RootComponent.RelativeLocation)
            local off=W.len(add(was,P.point(at),-1))
            if off>5 then print(string.format("[Penitent] joint %s was %.0f cm out\n",name,off)) end
            W.pose(a,P.point(at),P.rotator(rot))
        end
        j.actor=a
        m.joints[name]=j
        return a
    end
    local rig=Penitent.RIG
    local same=euler(0,0,0)
    join("pelvis","Pelvis",nil,v(0,0,rig.pelvisZ),same)
    for _,leg in ipairs(rig.legs) do
        local r=euler(0,0,leg.yaw)
        local knee=add(leg.hip,apply(r,rig.kneeLocal))
        join("thigh"..leg.id,"Thigh","pelvis",leg.hip,r)
        join("shin"..leg.id,"ShinFoot","pelvis",knee,r)
        local foot=add(knee,apply(r,rig.footLocal))
        -- Tall enough for the broken slabs to stand out of the water around each foot.
        stand("FootCrater",foot.X,foot.Y,leg.yaw+15,v(1.25,1.25,2.7))
        m.feet=m.feet or {}
        m.feet[#m.feet+1]=m:world(v(foot.X,foot.Y,P.WATER-P.BED))
    end
    join("torso","TorsoHull","pelvis",TORSO,same)
    join("core","CoreCage","torso",v(180,0,-40),same)
    for id,c in pairs(CLAMPS) do
        local a=join("clamp_"..id,"InterlockClamp","torso",c.at,c.rot)
        target(a,"clamp",id,P.CLAMP_HP)
    end
    join("head","HeadArray","torso",HEAD,euler(0,12,0))
    join("brow","BrowBaffle","head",rig.browOffset,same)
    join("jaw","JawBaffle","head",rig.jawOffset,same)
    for id,y in pairs({turretL=-1080,turretR=1080}) do
        target(join(id,"PreservationTurret","torso",v(300,y,1265),euler(0,0,y/43)),"turret",id,Fight.TURRET_HP).joint=id
    end
    join("upL","UpperArm","torso",SHL,REST.upL)
    join("foL","ForearmCrusher","torso",add(SHL,apply(REST.upL,ELBOW)),REST.foL)
    join("upR","UpperArm","torso",SHR,REST.upR):SetActorScale3D(v(1,-1,1))
    join("foR","ThermalCutterArm","torso",add(SHR,apply(REST.upR,ELBOW)),REST.foR)
    join("saw","SawBlade","foR",AXLE,same)
    for i=1,2 do
        m.drones[i]={actor=spawn("RepairDrone",m:world(v(3000,i==1 and -1500 or 1500,6200)),{Pitch=0,Yaw=0,Roll=0}),phase=i*math.pi}
        local t=target(m.drones[i].actor,"drone","drone"..i,Fight.DRONE_HP)
        t.fixed,t.drone,m.drones[i].t=true,m.drones[i],t
    end
    -- Light that belongs to it: the core, the blade, and the pits under the brow.
    local function lamp(parent,at,color,radius,power)
        local j=m.joints[parent]
        local l=W.lamp(p,m:world(add(j.wp,apply(j.wr,at))),color,radius,power)
        l:K2_AttachToActor(j.actor,FName("None"),1,1,1,false)
        f.actors[#f.actors+1]=l
        m.lamps[#m.lamps+1]=l
        return l.PointLightComponent
    end
    m.coreLamp=lamp("torso",v(700,0,-80),{R=1,G=.10,B=.06,A=1},1500,60000)
    m.sawLamp=lamp("foR",v(300,0,-2600),{R=1,G=.42,B=.10,A=1},2200,60000)
    m.eyeLamp=lamp("head",v(420,0,330),{R=1,G=.22,B=.14,A=1},420,2600)
    Fight.attach(m)
    m:reset()
    print(string.format("[Penitent] built %d actors at %.0f,%.0f,%.0f yaw %.1f\n",#f.actors,P.AT.X,P.AT.Y,P.AT.Z,yaw))
end

-- Rig space to the world.
function M:world(q) return add(self.origin,P.point(apply(self.turn,q))) end
-- A place on a joint, wherever it is right now.
function M:on(name,q)
    local a=self.joints[name].actor
    local r=a:K2_GetActorRotation()
    return Loco.localToWorld(P.point(q),W.copy(a:K2_GetActorLocation()),{Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll})
end

function M:reset()
    self.generation=self.generation+1
    self.time,self.saidHello,self.near=0,nil,nil
    self.attempt,self.nextAttempt=nil,14
    self.cut,self.headYaw,self.headPitch=0,0,-12
    for _,d in ipairs(self.falling) do W.destroy(d.actor) end
    self.falling={}
    self.radio:reset()
    self.triggers:reset()
    self.boss=nil                      -- the guns read machine.boss; ours has another name
    self.soul=Penitent.new(self.origin,self.yaw,{radio=self.radio,triggers=self.triggers,signalOnly=true})
    self.soul.actors={BrowBaffle=self.joints.brow.actor,JawBaffle=self.joints.jaw.actor,SawBlade=self.joints.saw.actor}
    self.triggers:startSignalBleed({slotId="penitent_bleed_loop",interval=1e9,initialDelay=1e9,startCounter=self.soul.attemptCount,allowEmpty=true})
    self.grinding,self.charging,self.spitAt,self.hurtUntil=nil,nil,nil,nil
    -- The clock is back at nought, so nothing may still be waiting for a time from the last run.
    self.lampAt,self.wetAt,self.pingAt,self.immuneAt,self.cordAt,self.inhaled,self.pinged=nil,nil,nil,nil,nil,nil,nil
    for _,t in pairs(self.tracked) do
        if t.maxHp then
            t.hp,t.revision,t.lostAt=t.maxHp,(t.revision or 0)+1,nil
            t.actor:SetActorHiddenInGame(false)
            t.actor:SetActorEnableCollision(true)
        end
    end
    Fight.reset(self)
end

function M:clear()
    self.ui:unmount()
    Fight.clear(self)
    for _,d in ipairs(self.falling) do W.destroy(d.actor) end
    self.falling,self.tracked,self.joints={}, {}, {}
    if P.activeMachine==self then P.activeMachine=nil end
end

function M:hudText()
    return Fight.line(self)
end

-- What the hook, the boots and the guns ask --------------------------------------------------
function M:mount(actor,_,point)
    local t=W.valid(actor) and self.tracked[actor:GetAddress()]
    if not t then return end
    local gen,rev=self.generation,t.revision
    return Loco.createMount(function()
        if gen~=self.generation or rev~=t.revision or not W.valid(actor) then return end
        local r=actor:K2_GetActorRotation()
        return W.copy(actor:K2_GetActorLocation()),{Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll}
    end,point),false
end
function M:stableFloor(actor)
    local t=W.valid(actor) and self.tracked[actor:GetAddress()]
    return not t or t.fixed==true
end
function M:isTarget(actor)
    local t=W.valid(actor) and self.tracked[actor:GetAddress()]
    return t and (t.hp or 0)>0 or false
end
function M:hit(p,actor,damage,_,point)
    local t=W.valid(actor) and self.tracked[actor:GetAddress()]
    if not t then return false end
    local at=point or W.copy(actor:K2_GetActorLocation())
    local mult=(t.hp or 0)>0 and Fight.multiplier(self,t) or 0
    -- A shut clamp gives a little, but it must not sound as if this were the way.
    if mult<.5 then
        if self.time>=(self.pingAt or 0) then
            self.pingAt=self.time+.12
            W.vfx(p,"sparks",at,.65)
            W.fxAt(p,"ring",at,.72,.34,"pen_armor")
        end
        -- One missed shell is one mistake, however many plates it touched.
        if not t.fixed and self.time>=(self.immuneAt or 0) then
            self.immuneAt=self.time+.4
            self.triggers:noteImmuneHit(1)
        end
        if mult<=0 then return false end
    end
    t.hp=math.max(0,t.hp-damage*mult)
    self.struck={t=t,at=self.time}
    if mult>=.5 then
        W.vfx(p,"sparks",at,1.3)
        W.fxAt(p,"mechDamage",at,1.05,.7,"pen_clamp",.06)
        W.fx(p,"ring",1.6,.3,"pen_tick",.05)
    end
    if t.hp==0 then if t.kind=="clamp" then self:shear(p,t) else Fight.down(self,p,t,at) end end
    return false
end

-- A clamp lets go and drops into the lake.
function M:shear(p,t)
    local a=t.actor
    local at=W.copy(a:K2_GetActorLocation())
    local r=a:K2_GetActorRotation()
    t.revision=(t.revision or 0)+1
    a:SetActorHiddenInGame(true)
    a:SetActorEnableCollision(false)
    local c=p:GetWorld():SpawnActor(classes.InterlockClamp,at,{Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll})
    if W.valid(c) then
        c:SetActorEnableCollision(false)
        local out=P.point(apply(self.turn,v(1,0,0)))
        self.falling[#self.falling+1]={actor=c,from=at,out=out,rot={Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll},age=0}
    end
    W.vfx(p,"mechBoom",at,1.1)
    W.vfx(p,"sparks",at,2.4)
    W.fxAt(p,"impactLarge",at,.66,1,"pen_shear")
    W.fxAt(p,"roar",at,.62,.9,"pen_hurt",.5)
    self.soul:breakClamp(t.id,p)
    self.hurtUntil=self.time+4
    -- The one that is running goes on: another clamp may still go in the same window.
    if self.soul:clampsRemaining()==0 then self.attempt=nil end
    if self.soul:clampsRemaining()==0 then self.grinding,self.charging=nil,nil end
    if self.soul:clampsRemaining()==0 then self.triggers:completeObjective("clamp") end
    Fight.sheared(self,p,t)
end

local function ease(x) x=math.max(0,math.min(1,x)) return x*x*(3-2*x) end

-- One try at ending itself: the blade comes round to its own chest, and the firmware shuts it down.
local RAISE,GRIND,HELD,DONE=2.4,5.2,7.6,10
local MERCY=11                          -- with nothing left to stop it
local function attempt(m,p,dist,pos,ground)
    local soul=m.soul
    local a=m.attempt
    if not a then
        if m.time<m.nextAttempt then
            local hurt=m.time<(m.hurtUntil or 0) or soul:clampsRemaining()==0
            soul:setExpression(hurt and "agony" or dist<6500 and "dread" or "dormant")
            soul:setSawRpm(hurt and 120 or 30)
            return 0
        end
        a={at=m.time,clamps=soul:clampsRemaining()}
        m.attempt=a
        soul:triggerTerminationAttempt(p)
        m.radio:transmit("penitent_hijack_intro",nil,p)
        soul:setExpression("dread")
        W.fxAt(p,"gear",m:on("saw",v(0,0,0)),1.3,.9,"pen_spin")
    end
    local t=m.time-a.at
    if t<RAISE then return ease(t/RAISE) end
    if t<(m.finale and MERCY or GRIND) then
        m.grinding=true
        if not m.finale and t>GRIND-Fight.SURGE.tell then Fight.charge(m,p) end
        if not a.bit then
            a.bit=true
            soul:setExpression("scream_loop")
            W.fxAt(p,"roar",m:on("head",v(700,0,300)),.7,1,"pen_scream")
        end
        if m.time>=(a.spark or 0) then
            a.spark=m.time+.16
            local deep=m.finale and t>GRIND
            local at=m:on("torso",v((deep and 900 or 1450)+60*math.sin(m.time*31),deep and 60 or 430,-160+90*math.sin(m.time*17)))
            W.vfx(p,"sparks",at,1.7)
            W.fxAt(p,"metalScreech",at,.8,.8,"pen_grind",.9)
        end
        return 1+.03*math.sin(m.time*38)
    end
    if m.finale then
        Fight.finish(m,p)
        return 1
    end
    if not a.shut then
        a.shut=true
        m.grinding,m.charging=nil,nil
        Fight.surge(m,p,pos,ground)
        soul:setExpression("muzzled")
        soul:setSawRpm(0)
        local at=m:on("torso",v(1300,200,-100))
        W.vfx(p,"steam",at,1.3)
        W.fxAt(p,"impactLarge",at,.5,1,"pen_shut")
        m.radio:transmit("firmware_interlock_lock",{allowEmpty=true},p)
        if Fight.pylonsLeft(m)==0 and soul:clampsRemaining()>=a.clamps then m.triggers:noteFailedAttempt() end
    end
    if t<HELD then return 1 end
    if t<DONE then
        soul:setExpression("agony")
        return 1-ease((t-HELD)/(DONE-HELD))
    end
    m.attempt,m.nextAttempt=nil,m.time+(Fight.pylonsLeft(m)>0 and 24 or Fight.CYCLE)
    return 0
end

local function near(a,b,k) return a+(b-a)*k end

local function m_in(m,t)
    if m.fellAt then return 1 end
    return m.finale and m.attempt and ease((t-m.attempt.at-GRIND+1.5)/4) or 0
end

function M:tick(p,pos,dt,ground,run)
    self.time=self.time+dt
    self.lastRunState=run
    local t=self.time
    local J=self.joints
    local dist=W.len(add(add(self.origin,v(0,0,5000)),pos,-1))
    local cut=self.fellAt and 1 or attempt(self,p,dist,pos,ground)
    -- With the clamps gone it goes on in, all the way to the core.
    local inward=m_in(self,t)
    local upC,foC=mix(CUTTING.upR,MERCIFUL.upR,inward),mix(CUTTING.foR,MERCIFUL.foR,inward)
    -- At rest: the arm lets go, the chest goes down over the knees, and nothing breathes.
    local rest=self.fellAt and ease((t-self.fellAt)/7) or 0
    if self.fellAt then cut=1-ease((t-self.fellAt-1.2)/5) end
    -- Every breath is an effort: it heaves up quickly and sags for a long time.
    local b=(t*.19)%1
    local breath=(b<.3 and ease(b/.3) or 1-ease((b-.3)/.7))*(1-rest)
    local shiver=self.soul.expression=="scream_loop" and math.sin(t*41)*.35 or 0
    local lean=euler(.7*math.sin(t*.31)*(1-rest)+shiver+3*rest,1.6-2.4*breath+2.5*cut+15*rest,.8*math.sin(t*.23)*(1-rest))
    W.pose(J.torso.actor,P.point(add(TORSO,v(0,0,16*breath-8-140*rest))),P.rotator(lean))
    -- The arms hang and drag behind the breath.
    local drag=math.sin(t*.19*2*math.pi-1.1)*(1-rest)
    local upL=mul(euler(.8*drag,1.8*drag,0),REST.upL)
    W.pose(J.upL.actor,nil,P.rotator(upL))
    W.pose(J.foL.actor,P.point(add(SHL,apply(upL,ELBOW))),P.rotator(mul(euler(0,2.6*math.sin(t*.19*2*math.pi-1.7),0),REST.foL)))
    local upR=mul(euler(-.8*drag*(1-cut),1.5*drag*(1-cut),0),mix(REST.upR,upC,cut))
    W.pose(J.upR.actor,nil,P.rotator(upR))
    W.pose(J.foR.actor,P.point(add(SHR,apply(upR,ELBOW))),P.rotator(mix(REST.foR,foC,cut)))
    -- It looks at you, as far as a neck like that can turn. Not while it is busy.
    local rel=add(pos,self:world(add(add(v(0,0,Penitent.RIG.pelvisZ),TORSO),HEAD)),-1)
    local yaw=(math.deg(math.atan(rel.Y,rel.X))-self.yaw+180)%360-180
    local pitch=math.deg(math.atan(rel.Z,math.sqrt(rel.X^2+rel.Y^2)))
    local busy=cut>.2 or rest>0 or math.abs(yaw)>110
    if rest>0 then pitch=-30 end
    local k=1-math.exp(-dt*(busy and 2.2 or .9))
    self.headYaw=near(self.headYaw,busy and 0 or math.max(-24,math.min(24,yaw)),k)
    self.headPitch=near(self.headPitch,busy and (rest>0 and -30 or cut>.2 and 3 or -14) or math.max(-30,math.min(4,pitch)),k)
    W.pose(J.head.actor,nil,{Pitch=self.headPitch+shiver*4,Yaw=self.headYaw,Roll=5*math.sin(t*.27)*(1-rest)+shiver*5+9*rest})
    self.soul:tick(dt)
    -- Light follows life.
    if t>=(self.lampAt or 0) then
        self.lampAt=t+.05
        self.coreLamp:SetIntensity((34000+36000*breath+(cut>.9 and 60000*math.abs(math.sin(t*23)) or 0))*(1-rest))
        self.sawLamp:SetIntensity((25000+650*self.soul.sawRpm)*(1-rest))
        self.eyeLamp:SetIntensity((self.soul.expression=="muzzled" and 300 or 1800+1600*breath)*(1-rest))
    end
    for i,d in ipairs(self.drones) do
        local a=t*.16+d.phase
        local q=v(1500+2100*math.cos(a),2900*math.sin(a),6500+260*math.sin(t*.8+d.phase)+(i-1)*500)
        local goal=Fight.drone(self,p,d,dt)
        local rot=P.rotator(mul(self.turn,euler(5*math.sin(t*1.3+i),6,math.deg(a)+90)))
        goal=goal or self:world(q)
        d.pos=d.pos or goal
        local way=add(goal,d.pos,-1)
        local far=W.len(way)
        d.pos=far>1 and add(d.pos,way,math.min(1,dt*math.min(2.5,Fight.DRONE.speed/far))) or goal
        if d.clamp then
            local face=add(W.copy(d.clamp.actor:K2_GetActorLocation()),d.pos,-1)
            rot={Pitch=0,Yaw=math.deg(math.atan(face.Y,face.X)),Roll=0}
        end
        W.place(d.actor,d.pos,rot)
    end
    -- Water never quite lies still around the feet, and it leaks.
    if t>=(self.wetAt or 0) then
        self.wetAt=t+.9
        self.foot=(self.foot or 0)%3+1
        local at=self.feet[self.foot]
        W.vfx(p,"vapor",add(at,v(math.random(-500,500),math.random(-500,500),20)),1.5)
        if self.foot==1 then W.vfx(p,"steam",self:on("torso",v(700,-500,-900)),.9) end
    end
    Fight.tick(self,p,pos,dt,ground,cut)
    if b<.3 and not self.inhaled and rest==0 then
        self.inhaled=true
        W.fxAt(p,"creak2",self:on("torso",v(0,0,0)),.52,.7,"pen_breath",2)
    elseif b>=.3 then self.inhaled=nil end
    for i=#self.falling,1,-1 do
        local d=self.falling[i]
        d.age=d.age+dt
        local z=d.from.Z+260*d.age-490*d.age^2
        if z<P.WATER then
            local at=v(d.from.X+d.out.X*520*d.age,d.from.Y+d.out.Y*520*d.age,P.WATER)
            W.vfx(p,"dustWide",at,2.4)
            W.fxAt(p,"waterSplash",at,.6,.9,"pen_drop")
            W.destroy(d.actor)
            table.remove(self.falling,i)
        else
            d.actor:K2_SetActorLocationAndRotation(v(d.from.X+d.out.X*520*d.age,d.from.Y+d.out.Y*520*d.age,z),
                {Pitch=d.rot.Pitch+70*d.age,Yaw=d.rot.Yaw+30*d.age,Roll=d.rot.Roll+110*d.age},false,{},true)
        end
    end
    self:comms(p,dt,dist,run)
end

-- The radio. Every slot is still empty. Those sent with allowEmpty play as signal only until the
-- lines are written; the rest stay silent until then.
function M:comms(p,dt,dist,run)
    local r=self.radio
    if self.time>2 and not self.saidHello then
        self.saidHello=true
        r:transmit("op_sector_entry",{allowEmpty=true},p)
    end
    if dist<8500 and not self.near then
        self.near=true
        r:transmit("op_boss_approach",{allowEmpty=true},p)
    end
    local pc=p.Controller
    self.pingKey=self.pingKey or {KeyName=FName(P.PING)}
    local down=W.valid(pc) and pc:IsInputKeyDown(self.pingKey)
    if down and not self.pinged then self.triggers:pingOperator(p) end
    self.pinged=down
    self.triggers:tick(dt,p,dist)
    self.ui:apply(r:tick(dt,p),run and (run.hudHidden or run.noWords))
end

function P.recover(p,f,pos,ground,dt,attached)
    -- Most of the lake carries you. Past its edges the water is real, and it drowns people: a
    -- moment under and you are back where you last stood, with the fight still running.
    if ground and pos.Z>P.WATER+20 and not attached then
        if f.clock and f.clock>=(f.dryAt or 0) then
            f.dryAt=f.clock+.5
            local at,n,on=W.hit(p,pos,add(pos,v(0,0,-240)))
            if at and n.Z>.82 and (not f.machine or f.machine:stableFloor(on)) then
                f.dryWas,f.dry=f.dry or W.copy(pos),W.copy(pos)       -- the one before: never the very brink
            end
        end
        f.under=nil
    -- A swimmer floats 36 under, and in the holes round its feet can even find a floor down there.
    elseif not attached and pos.Z<P.WATER-20 then
        f.under=(f.under or 0)+dt
        if f.under>.7 then
            f.under=nil
            if f.dryWas then f.safe=add(f.dryWas,v(0,0,12)) f.dry=f.dryWas end
            return f.dryWas~=nil or f.safe~=nil
        end
    else f.under=nil end
    return pos.Z<P.BED-500 or coast.recover(p,f,pos,ground,dt,attached)
end
return P
