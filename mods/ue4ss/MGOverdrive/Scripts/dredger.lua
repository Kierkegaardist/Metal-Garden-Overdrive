-- The Dredger. Distances are centimetres relative to the beach checkpoint.
-- 80 m multi-tier coastal boss anchored to the Breakwater viaduct & east plateau,
-- built with stock Metal Garden industrial meshes, real SpotLight searchlight,
-- restrained sodium/red lighting, independent dismantling, boarding crew & true collapse.
local W=require("world")
local coast=require("spillway")
local Hunt=require("dredger_hunt")
local Crew=require("dredger_crew")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local CONFIGS={
    {name="standard",power=1.0,fortified=false,overclocked=false},
    {name="fortified",power=1.0,fortified=true,overclocked=false},
    {name="overclocked",power=1.18,fortified=false,overclocked=true},
}

local D={
    name="Dredger",map=coast.map,origin=W.copy(coast.origin),prepare=coast.prepare,
    checkpoints={{0,0,0,-90}},pitch=34,industrial=true,reach=8200,crew=true,
    configs=CONFIGS,
}

local Machine={}
Machine.__index=Machine

local function at(x,y,z) return add(D.origin,v(x,y,z)) end
local function rotate(q,a)
    local c,s=math.cos(a),math.sin(a)
    return v(c*q.X-s*q.Y,s*q.X+c*q.Y,q.Z)
end
local function place(actor,pos,a,pitch,roll)
    if not W.valid(actor) or not actor.K2_SetActorLocationAndRotation then return end
    actor:K2_SetActorLocationAndRotation(pos,{Pitch=pitch or 0,Roll=roll or 0,Yaw=math.deg(a or 0)},false,{},false)
end
local function placeDeg(actor,pos,yaw,pitch,roll)
    if not W.valid(actor) or not actor.K2_SetActorLocationAndRotation then return end
    actor:K2_SetActorLocationAndRotation(pos,{Pitch=pitch or 0,Roll=roll or 0,Yaw=yaw or 0},false,{},false)
end
local function hide(actor,flag)
    if W.valid(actor) and actor.SetActorHiddenInGame then actor:SetActorHiddenInGame(flag) end
end

-- Restrained Metal Garden industrial lighting palette (no 100k whiteouts!).
local WARM_LIGHT={R=1.0,G=0.56,B=0.20,A=1}
local COOL_LIGHT={R=0.38,G=0.72,B=0.95,A=1}
local HOT_LIGHT={R=1.0,G=0.32,B=0.08,A=1}
local RED_LIGHT={R=0.95,G=0.05,B=0.02,A=1}
local EXIT_LIGHT={R=0.72,G=0.88,B=1.0,A=1}

function Machine:registerPart(actor,obj,kind)
    if not W.valid(actor) then return end
    self.parts[actor:GetAddress()]={actor=actor,obj=obj,kind=kind}
end

function Machine:isTarget(actor)
    if not W.valid(actor) then return false end
    local id=actor:GetAddress()
    return self.parts[id]~=nil or (self.shields and self.shields[id]~=nil)
end

function Machine:setLamps(color,intensity)
    for _,lamp in ipairs(self.lamps or {}) do
        if W.valid(lamp) and W.valid(lamp.PointLightComponent) then
            lamp.PointLightComponent:SetLightColor(color,false)
            if intensity and lamp.PointLightComponent.SetIntensity then
                lamp.PointLightComponent:SetIntensity(intensity)
            end
        end
    end
end

function Machine:updateIndicators(sub)
    if not sub then return end
    if sub.id=="drive" then self.hp=sub.hp end
    if not sub.indicators then return end
    local n=#sub.indicators
    local step=sub.maxHp/math.max(1,n)
    for i,light in ipairs(sub.indicators) do
        hide(light,sub.hp<=(i-1)*step)
    end
end

function Machine:spawnDebris(p,pos,size,mat,vel,spin,meshKey,meshScale)
    local ok,actor
    if meshKey then
        ok,actor=pcall(W.mesh,p,meshKey,pos,meshScale or 1,nil,false,mat)
    else
        ok,actor=pcall(W.box,p,pos,size,mat or "hullDark",false)
    end
    if not ok or not W.valid(actor) then return end
    self.debris[#self.debris+1]={
        actor=actor,pos=W.copy(pos),vel=vel or v(0,0,0),
        rot={Pitch=0,Yaw=0,Roll=0},spin=spin or v(90,65,40),
        age=0,ttl=7.5,hitFloor=false,
    }
    return self.debris[#self.debris]
end

function Machine:stopLoops()
    for _,comp in ipairs(self.loops or {}) do W.stopVfx(comp) end
    self.loops={}
end

-- All tracked roots are rigid, constant-scale and yaw-only. Store the offset
-- in centimetres so that non-uniform mesh scale never distorts the orbit.
-- Weakened armor covers also return a pull callback so grapple tension rips them free.
function Machine:mount(actor,component,point)
    if not W.valid(actor) or not W.valid(component) then return end
    local id=actor:GetAddress()
    local part=self.parts[id]
    local pin=id==self.pin:GetAddress()
    local cover=part and part.kind=="cover" and part.obj
    local generation=self.generation
    if cover then
        if cover.ripped then return end
        local function validate()
            return generation==self.generation and not cover.ripped and W.valid(actor)
        end
        local function pull(p,dt,tension,reel,playerPos)
            if cover.ripped or generation~=self.generation then return true end
            local activeLoad=math.max(tension or 0,reel or 0)
            if activeLoad<0.12 then return false end
            local rate=cover.pinsBroken>=2 and 4.4 or (cover.weakened and 2.1 or 0.45)
            cover.strain=math.min(1,cover.strain+dt*rate*(0.45+0.9*activeLoad))
            local dir=unit(add(playerPos,cover.basePos,-1))
            local jitter=(math.sin(self.time*48)*3.5)*cover.strain
            local offset=add(cover.basePos,dir,cover.strain*28+jitter)
            place(cover.actor,offset,0,cover.strain*6)
            if cover.visual then
                placeDeg(cover.visual,add(offset,cover.visOffset),cover.visRot.Yaw,cover.visRot.Pitch+cover.strain*6,cover.visRot.Roll)
            end
            if self.time>=(cover.creakAt or 0) then
                cover.creakAt=self.time+0.34
                W.fxAt(p,"creak",cover.basePos,0.9+0.4*cover.strain,0.62,"cover_creak")
                W.vfx(p,"sparks",cover.basePos,0.75)
            end
            if cover.strain>=1 then
                self:ripCover(p,cover,dir)
                return true
            end
            return false
        end
        return validate,true,pull
    end
    if self.stakeActor and W.valid(self.stakeActor) and id==self.stakeActor:GetAddress() then
        return function()
            return generation==self.generation and self.harpoon and self.harpoon.stake~=nil and W.valid(actor)
        end,true
    end
    if not pin and not self.moving[id] then return end
    local function angle() return math.rad(component:K2_GetComponentRotation().Yaw) end
    local offset=rotate(add(point,component:K2_GetComponentLocation(),-1),-angle())
    local ram=id==self.ram:GetAddress()
    local function follow(blocker)
        if ram and self.phase=="strike" then return end
        if pin and self.hp<=0 then return end
        if generation~=self.generation or not W.valid(component) or not W.valid(actor) then return end
        if blocker then return ram and blocker:GetAddress()==id end
        return add(component:K2_GetComponentLocation(),rotate(offset,angle()))
    end
    return follow,pin
end

function Machine:ripCover(p,cover,pullDir)
    if cover.ripped then return end
    cover.ripped=true
    cover.hp=0
    if W.valid(cover.actor) then
        cover.actor:SetActorEnableCollision(false)
        cover.actor:SetActorHiddenInGame(true)
    end
    hide(cover.visual,true)
    for _,pinObj in ipairs(cover.pins or {}) do
        pinObj.hp=0
        if W.valid(pinObj.actor) then
            pinObj.actor:SetActorEnableCollision(false)
            pinObj.actor:SetActorHiddenInGame(true)
        end
    end
    self.report.coversRipped=(self.report.coversRipped or 0)+1
    -- Fling ripped hatch SIDEWAYS off the deck edge, NEVER straight into the player's camera!
    local side=cover.side or 1
    local fling=v(side*540,180,140)
    self:spawnDebris(p,add(cover.basePos,v(side*60,40,0)),cover.size,"hullDark",fling,v(130,170,95),"coreHatch",v(1.4,1.3,1.5))
    W.fxAt(p,"impactLarge",cover.basePos,1.05,0.85,"cover_rip")
    W.fxAt(p,"reward",cover.basePos,1.18,0.55,"cover_reward")
    W.vfx(p,"sparks",cover.basePos,1.5)
    W.vfx(p,"smoke",cover.basePos,1.0)
    print("[Dredger] cover ripped: ",cover.id,"\n")
end

function Machine:stableFloor(actor)
    if not W.valid(actor) then return true end
    local id=actor:GetAddress()
    if self.moving[id] or id==self.pin:GetAddress() then return false end
    for _,td in ipairs(self.tiltDecks or {}) do
        if W.valid(td.actor) and td.actor:GetAddress()==id then return false end
    end
    return true
end

function Machine:dropCargo(p)
    local cargo=self.cargo
    if not cargo or cargo.dropped then return end
    cargo.dropped=true
    cargo.falling=true
    cargo.vel=v(0,0,-120)
    if self.links[4] then W.destroy(self.links[4].rope) self.links[4].rope=nil end
    W.fxAt(p,"creak",cargo.pos,0.75,0.75,"cargo_snap")
    print("[Dredger] cargo dropped\n")
end

function Machine:onPowerShift(p,sub)
    self.brokenCount=self.brokenCount+1
    self.report.subsystemsBroken=self.brokenCount
    self.report.dismantleOrder[#self.report.dismantleOrder+1]=sub.id
    self.power=(self.config and self.config.power or 1)+0.22*self.brokenCount
    W.fxAt(p,"mechDamage",sub.pos,0.92,0.85,"sub_break")
    W.fxAt(p,"horn",at(0,-2000,4200),0.82-0.06*self.brokenCount,0.78,"shift_horn")
    W.vfx(p,"mechDmg",sub.pos,1.5)
    local smoke=W.loopVfx(p,"smoke",add(sub.pos,v(0,0,80)),0.95)
    if smoke then self.loops[#self.loops+1]=smoke end
    if self.brokenCount==1 and self.stage=="hunt" then
        self.stage="overdrive"
        self:setLamps(HOT_LIGHT,16000)
        print("[Dredger] power shift 1 (overdrive ",string.format("%.2f",self.power),")\n")
    elseif self.brokenCount>=2 and (self.stage=="hunt" or self.stage=="overdrive") then
        self.stage="exposed"
        self:setLamps(RED_LIGHT,18000)
        W.fxAt(p,"alarm",at(0,-2180,6580),1.0,0.75,"core_alarm")
        print("[Dredger] engine core exposed\n")
    end
end

function Machine:startCollapse(p)
    if self.stage=="collapse" or self.stage=="escaped" then return end
    self.stage="collapse"
    self.collapse=45.0
    self.collapseElapsed=0
    self.collapseBeat=0
    self.phase="offline"
    self:setLamps(RED_LIGHT,20000)
    W.fxAt(p,"mechDeath",at(0,-2180,6580),0.95,1.0,"collapse_death")
    W.fxAt(p,"alarm",at(0,-2180,6580),1.0,0.88,"collapse_alarm")
    W.fxAt(p,"horn",at(0,-2180,4500),0.68,0.92,"collapse_horn")
    W.vfx(p,"megaBoom",at(0,-2180,6580),2.4)
    W.vfx(p,"mechBoom",at(0,-2180,6580),2.2)
    -- Jam one blast shutter sagging askew and ignite persistent core smoke column!
    if self.shutters[2] then
        placeDeg(self.shutters[2].actor,add(self.shutters[2].closedPos,v(420,0,-40)),0,-14,12)
        if self.shutters[2].vis then
            placeDeg(self.shutters[2].vis,add(self.shutters[2].closedPos,v(595,36,-40)),0,-14,102)
        end
    end
    local plume=W.loopVfx(p,"smoke",at(0,-2180,6640),2.2)
    if plume then self.loops[#self.loops+1]=plume end
    for _,ex in ipairs(self.exits or {}) do
        hide(ex.beacon,false)
        hide(ex.tripod,false)
        hide(ex.lamp,false)
        ex.vfxAt=0
    end
    print("[Dredger] ENGINE DESTROYED - 45s COLLAPSE STARTED\n")
end

function Machine:finishEscape(p,exitName)
    if self.stage=="escaped" then return end
    self.stage="escaped"
    self.report.exitTaken=exitName
    self.report.escapeTimeLeft=math.max(0,self.collapse or 0)
    self.report.duration=self.time
    W.fx(p,"reward",0.92,0.9,"escape_win")
    W.fxAt(p,"mechDeath",at(0,-2200,3200),0.72,0.85,"escape_boom")
    W.vfx(p,"megaBoom",at(0,-2200,3200),3.0)
    self:printReport()
end

function Machine:printReport()
    local r=self.report
    local order=#r.dismantleOrder>0 and table.concat(r.dismantleOrder,"->") or "none"
    print(string.format(
        "[Dredger] RUN REPORT config=%s stage=%s time=%.1fs broken=%d(%s) pins=%d covers=%d pierce=%d kills=%d friendly=%d exit=%s left=%.1fs dmg=%d peakMoving=%d\n",
        r.config or "standard",self.stage or "hunt",r.duration or self.time or 0,
        r.subsystemsBroken or 0,order,r.pinsSnapped or 0,r.coversRipped or 0,
        r.pierceHits or 0,r.defendersKilled or 0,r.machineFriendlyKills or 0,
        r.exitTaken or "none",r.escapeTimeLeft or 0,r.damageTaken or 0,r.peakMovingParts or 0))
end

function Machine:damageSubsystem(p,sub,amount,kind,point,charge)
    if not sub or sub.hp<=0 then return false end
    if sub.id=="drive" then
        if p:K2_GetActorLocation().Z<D.origin.Z+1950 and kind~="ram_self" then return false end
    end
    if sub.id=="core" then
        if self.stage~="exposed" then
            W.fxAt(p,"ring",sub.pos,1.55,0.45,"core_shield")
            return false
        end
        if self.subsystems.cooling and self.subsystems.cooling.hp<=0 then
            amount=amount*1.5
        end
    end
    if sub.cover and not sub.cover.ripped and kind~="coil" then
        amount=amount*0.35
    elseif sub.cover and sub.cover.ripped then
        amount=amount*1.6
    end
    sub.hp=math.max(0,sub.hp-amount)
    if sub.id=="drive" then self.hp=sub.hp end
    self:updateIndicators(sub)
    W.fxAt(p,"ring",point or sub.pos,sub.hp>0 and 1.35 or 0.55,0.7,"dmg_"..sub.id)
    if point then W.vfx(p,"sparks",point,0.85) end
    if sub.hp==0 then
        if W.valid(sub.actor) then
            sub.actor:SetActorEnableCollision(false)
            sub.actor:SetActorHiddenInGame(true)
        end
        hide(sub.visual,true)
        if sub.id=="drive" then
            self.phase,self.age="offline",0
            W.fx(p,"reward",0.86,0.75)
            print("[Dredger] drive disabled\n")
            self:onPowerShift(p,sub)
        elseif sub.id=="reinforce" then
            self:dropCargo(p)
            W.fx(p,"reward",0.94,0.75)
            print("[Dredger] reinforcements cut off\n")
            self:onPowerShift(p,sub)
        elseif sub.id=="tracker" then
            W.fx(p,"reward",1.02,0.75)
            print("[Dredger] tracking disabled\n")
            self:onPowerShift(p,sub)
        elseif sub.id=="cooling" then
            W.fx(p,"reward",1.10,0.75)
            print("[Dredger] cooling ruptured\n")
            self:onPowerShift(p,sub)
        elseif sub.id=="core" then
            self:startCollapse(p)
        elseif sub.id=="beachConduit" then
            W.fxAt(p,"blast",sub.pos,0.85,0.8,"conduit_boom")
            W.vfx(p,"sparks",sub.pos,1.5)
            self:damageSubsystem(p,self.subsystems.drive,40,"ram_self",sub.pos)
        elseif sub.id=="conduit" then
            W.fxAt(p,"blast",sub.pos,1.1,0.65,"cool_conduit")
            self:damageSubsystem(p,self.subsystems.cooling,50,"coil",sub.pos,charge)
        end
    end
    return kind=="coil" and (charge or 0)>=0.45
end

function Machine:hit(p,actor,amount,kind,point,eye,charge)
    if not W.valid(actor) then return false end
    local id=actor:GetAddress()
    if self.shields and self.shields[id] then
        return Crew.hitShield(p,self,actor,amount,kind,point,eye,charge)
    end
    local entry=self.parts[id]
    if not entry then return false end
    kind=kind or "revolver"
    local obj,role=entry.obj,entry.kind
    if role=="subsystem" then
        local pierce=self:damageSubsystem(p,obj,amount,kind,point,charge)
        if pierce then self.report.pierceHits=(self.report.pierceHits or 0)+1 end
        return pierce
    elseif role=="pin" then
        if obj.hp<=0 then return false end
        local mult=kind=="revolver" and 2.5 or 1.0
        obj.hp=math.max(0,obj.hp-amount*mult)
        W.fxAt(p,"ring",point or obj.pos,1.8,0.65,"pin_hit")
        if obj.hp==0 then
            obj.actor:SetActorEnableCollision(false)
            obj.actor:SetActorHiddenInGame(true)
            self.report.pinsSnapped=(self.report.pinsSnapped or 0)+1
            W.vfx(p,"sparks",obj.pos,1.1)
            if obj.cover then
                obj.cover.pinsBroken=obj.cover.pinsBroken+1
                obj.cover.weakened=true
            end
            if obj.parent then
                self:damageSubsystem(p,obj.parent,45,kind,obj.pos,charge)
            end
            print("[Dredger] retaining pin snapped: ",obj.id,"\n")
        end
        return kind=="coil" and (charge or 0)>=0.45
    elseif role=="cover" then
        if obj.ripped then return false end
        local pierce=kind=="coil" and (charge or 0)>=0.45
        obj.hp=math.max(0,obj.hp-amount)
        if obj.hp<=obj.maxHp*0.5 then obj.weakened=true end
        W.fxAt(p,"ring",point or obj.basePos,pierce and 0.95 or 1.35,0.62,"cover_hit")
        if point then W.vfx(p,"sparks",point,0.9) end
        if obj.hp==0 then self:ripCover(p,obj,v(0,1,0.2)) end
        if pierce then
            self.report.pierceHits=(self.report.pierceHits or 0)+1
            return true
        end
        return false
    elseif role=="turret" then
        if obj.hp<=0 then return false end
        obj.hp=math.max(0,obj.hp-amount)
        W.fxAt(p,"ring",point or obj.pos,obj.hp>0 and 1.45 or 0.65,0.62,"turret_hit")
        if obj.hp==0 then
            obj.actor:SetActorEnableCollision(false)
            obj.actor:SetActorHiddenInGame(true)
            hide(obj.lamp,true)
            hide(obj.barrel,true)
            W.vfx(p,"mechDmg",obj.pos,1.2)
            print("[Dredger] turret destroyed: ",obj.id,"\n")
        end
        return kind=="coil" and (charge or 0)>=0.45
    elseif role=="conduit" then
        local pierce=self:damageSubsystem(p,obj,amount,kind,point,charge)
        if pierce then self.report.pierceHits=(self.report.pierceHits or 0)+1 end
        return pierce
    end
    return false
end

function D.build(p,f)
    local m=setmetatable({
        origin=D.origin,moving={},teeth={},links={},parts={},subsystems={},
        pins={},covers={},tiltDecks={},shutters={},lamps={},exits={},debris={},
        shields={},loops={},collapseProps={},configIndex=1,config=CONFIGS[1],generation=0,report={},
    },Machine)
    f.machine=m
    D.activeMachine=m

    local function keep(b)
        f.actors[#f.actors+1]=b
        return b
    end
    local function box(x,y,z,w,d,h,mat,solid,cylinder,pitch)
        return keep(W.box(p,at(x,y,z),v(w,d,h),mat,solid,cylinder,pitch))
    end
    local function mesh(key,x,y,z,scale,rot,solid,mat)
        return keep(W.mesh(p,key,at(x,y,z),scale,rot,solid,mat))
    end
    local function lamp(x,y,z,color,rad,int)
        local l=keep(W.lamp(p,at(x,y,z),color,rad,int))
        m.lamps[#m.lamps+1]=l
        return l
    end
    local function target(b)
        m.moving[b:GetAddress()]=true
        b.StaticMeshComponent:SetCollisionResponseToAllChannels(0)
        b.StaticMeshComponent:SetCollisionResponseToChannel(3,2)
        return b
    end
    local function addPin(id,x,y,z,parent,cover)
        local a=box(x,y,z,34,34,48,"amber",true,true)
        local obj={id=id,actor=a,pos=at(x,y,z),hp=40,maxHp=40,parent=parent,cover=cover}
        m.pins[#m.pins+1]=obj
        m:registerPart(a,obj,"pin")
        if cover then cover.pins[#cover.pins+1]=obj end
        return obj
    end
    local function addCover(id,x,y,z,w,d,h,sub,side)
        local a=box(x,y,z,w,d,h,"hullDark",true)
        -- SM_CoreHatch spans X:[-197..0], Y:[-94..94], Z:[-2..16]. Roll=90 lays it flat facing +Y!
        local visRot={Pitch=0,Yaw=0,Roll=90}
        local visOff=v(140,26,0)
        local vis=mesh("coreHatch",x+140,y+26,z,v(1.45,1.4,1.3),visRot,false)
        local obj={
            id=id,actor=a,visual=vis,visOffset=visOff,visRot=visRot,side=side or 1,
            basePos=at(x,y,z),size=v(w,d,h),hp=110,maxHp=110,
            weakened=false,ripped=false,strain=0,pinsBroken=0,pins={},sub=sub,
        }
        m.covers[#m.covers+1]=obj
        sub.cover=obj
        m:registerPart(a,obj,"cover")
        return obj
    end

    -- =========================================================================
    -- 1. 80 m BRUTALIST MEGASTRUCTURE FRAME (Real SM_Megastructure_Pillar_01 + A-Frame Rakers + Caissons)
    -- =========================================================================
    for _,side in ipairs({-1,1}) do
        local x=side*720
        -- Concrete sea caisson base grounding each leg into the Breakwater sand.
        box(x,-2620,-120,520,760,540,"concrete",true)
        -- Invisible/simple clean column collision core + 4 stacked ribbed SM_Megastructure_Pillar_01 bays (80 m, zero UV smear!).
        local col=box(x,-2620,3760,310,580,8140,"hullDark",true)
        hide(col,true)
        for seg=0,3 do
            mesh("pillar",x,-2620,900+seg*2000,v(1.45,2.55,1.02),nil,false)
        end
        -- Bolted flange collars (dark steel + painted yellow hazard trim, no neon white blobs!).
        for i=0,3 do
            box(x,-2620,640+1800*i,390,650,110,"hullDark",false)
            box(x,-2290,640+1800*i,280,14,22,"stripes",false)
        end
        -- Outer splayed A-frame raker legs (symmetrical brutalist A-frame silhouette rising from ±1220 to ±820).
        mesh("pillar",side*1140,-2920,1450,v(1.05,1.25,1.55),{Pitch=side*9,Yaw=0,Roll=0},false)
        mesh("pillar",side*940,-2800,4350,v(0.95,1.15,1.55),{Pitch=side*9,Yaw=0,Roll=0},false)
        -- Dense industrial pipework manifolds climbing the rear leg faces.
        mesh("pipeComplex",side*560,-2820,400,v(0.32,0.32,1.15),nil,false)
        mesh("pipeComplex",side*560,-2820,2450,v(0.32,0.32,1.15),nil,false)
        mesh("pipeComplex",side*560,-2820,4500,v(0.32,0.32,1.15),nil,false)
        -- Subtle caged crown navigation beacon (SM_Beacon, no giant white block!).
        mesh("beaconMesh",x,-2700,7830,v(3.0,3.0,2.8),nil,false)
    end
    -- Three Crossheads ONLY (Z=3090, 4610, 6130) + rear X-bracing strictly behind Y=-2750!
    -- Floating brace #3 (Z=8410) is GONE.
    for i=0,2 do
        box(0,-2620,3090+i*1520,1820,580,240,"grate",true)
        mesh("beam",0,-2860,3090+i*1520,v(2.6,0.56,2.8),{Pitch=0,Yaw=90,Roll=0},false)
        if i<2 then
            box(0,-2840,3850+i*1520,1780,95,95,"hullDark",false,false,i%2==0 and 42 or -42)
        end
    end

    -- =========================================================================
    -- 2. REAL BREAKWATER BRIDGES & DECKS (Zero Z-fighting, anchored to real viaduct & east plateau!)
    -- =========================================================================
    -- Main Maintenance Apron (Deck 1: preserved exact bounds for ride2 & dredger3!).
    m.apron=box(0,-2090,1980,1940,1350,130,"deck",true)
    box(0,-1412,1995,1910,16,32,"stripes",false)
    -- Underside structural I-beam ribs & diagonal knee braces (kills flat-cardboard look from beach!).
    for _,gx in ipairs({-520,0,520}) do
        mesh("beam",gx,-2020,1860,v(3.2,0.42,4.2),nil,false)
    end
    for _,side in ipairs({-1,1}) do
        mesh("triPillar",side*700,-2250,1260,v(1.6,2.6,1.1),{Pitch=0,Yaw=0,Roll=0},false)
    end
    -- Side deck railings (leaving west lift slide lane & front ram edge wide open!).
    mesh("railing",960,-1820,2130,v(1.0,1.0,0.45),{Pitch=0,Yaw=90,Roll=0},false)
    mesh("railing",-960,-1880,2130,v(1.0,1.0,0.45),{Pitch=0,Yaw=90,Roll=0},false)

    -- East Coastal Tie Bridge (starts cleanly at X=972, zero Apron overlap!) -> curves onto REAL East Plateau (3100,-1100,1945)!
    box(1742,-2520,1950,1540,560,190,"deck",true)
    mesh("bridge",1742,-2520,1940,v(0.68,0.54,0.75),nil,false)
    -- Connecting ramp bridge from East Tie (2510,-2520,2045) to real East Coastal Plateau (3100,-1100,1945)!
    box(2760,-1920,1930,680,1420,140,"deck",true,false,{Pitch=0,Yaw=-24,Roll=0})
    mesh("walkway",2760,-1920,1980,v(1.55,1.25,0.75),{Pitch=0,Yaw=66,Roll=0},false)

    -- North Viaduct Anchor Bridge: Tier 2 Crosshead (0,-2900,3210) -> REAL Breakwater Concrete Viaduct (0,-6000,2801)!
    box(0,-4450,2955,820,3180,140,"grate",true,false,{Pitch=-7.2,Yaw=0,Roll=0})
    mesh("bridge",0,-4450,2900,v(1.38,0.78,0.82),{Pitch=-7.2,Yaw=90,Roll=0},false)

    -- Tier 2 Sponsons (Y=-2290..-1430 -> 40 cm clear in front of legs, zero clipping when tilting!).
    for _,side in ipairs({-1,1}) do
        local td=box(side*820,-1860,3150,420,860,120,"grate",true)
        m.tiltDecks[#m.tiltDecks+1]={actor=td,basePos=at(side*820,-1860,3150),side=side,tier=2}
    end
    -- Tier 3 Static Wing Decks (X=±[452..1010], Y=-2290..-1000) + Center Static Rear + Front Tilting Leaf (ZERO Z-fighting!).
    for _,side in ipairs({-1,1}) do
        box(side*731,-1645,4670,558,1290,120,"deck",true)
        mesh("railing",side*1005,-1645,4815,v(1.5,1.0,0.45),{Pitch=0,Yaw=90,Roll=0},false)
    end
    box(0,-1920,4670,900,740,120,"grate",true) -- Static rear bridge for Harpoon & Conduit!
    local frontFlap=box(0,-1290,4670,900,480,120,"grate",true) -- Tilting front leaf, 20 cm clear!
    m.tiltDecks[#m.tiltDecks+1]={actor=frontFlap,basePos=at(0,-1290,4670),side=1,tier=3}
    -- Tier 4 Crown Deck (Y=-2290..-1640, 40 cm clear in front of legs!).
    box(0,-1965,6185,1720,650,130,"deck",true)
    box(0,-1642,6252,1680,16,20,"stripes",false)

    -- =========================================================================
    -- 3. SUBSYSTEM 1: DRIVE CORE (Tier 1 Apron, SM_LargeEngine + SM_Pump_Base + exact m.pin!)
    -- =========================================================================
    mesh("engine",0,-2380,2045,v(0.62,0.58,0.85),{Pitch=0,Yaw=90,Roll=0},false)
    for _,sx in ipairs({-210,210}) do
        mesh("pump",sx,-2210,2180,v(1.1,1.1,0.38),nil,false)
        box(sx,-2210,2245,82,105,380,"hullDark",true)
    end
    -- Preserved m.pin hitbox at exact (0,-2180,2260) dressed with flat SM_CoreHatch armor + crisp amber gauges!
    m.pin=box(0,-2180,2260,215,115,235,"hullDark",true)
    local pinVis=mesh("coreHatch",100,-2118,2260,v(1.05,1.1,1.1),{Pitch=0,Yaw=0,Roll=90},false)
    m.indicators={}
    for i,x in ipairs({-52,52}) do
        m.indicators[i]=box(x,-2108,2260,12,8,135,"amber",false)
    end
    m.subsystems.drive={
        id="drive",actor=m.pin,visual=pinVis,pos=at(0,-2180,2260),hp=100,maxHp=100,indicators=m.indicators,
    }
    m:registerPart(m.pin,m.subsystems.drive,"subsystem")

    -- Optional beach-level anchor conduit (bait ram strike here to shockwave Drive!).
    local bcActor=box(380,-740,105,140,140,210,"yellowAbs",true,true)
    mesh("chimney",380,-740,0,v(2.8,2.8,2.8),nil,false)
    m.beachConduit={id="beachConduit",actor=bcActor,pos=at(380,-740,105),hp=100,maxHp=100}
    m:registerPart(bcActor,m.beachConduit,"conduit")

    -- =========================================================================
    -- 4. SUBSYSTEM 2: REINFORCEMENT WINCH + REAL CARGO DERRICK JIB + SM_CargoPod
    -- =========================================================================
    box(1850,-2380,2065,280,240,40,"hullDark",true) -- Flush baseplate on Z=2045!
    local reActor=box(1850,-2380,2210,235,180,250,"rust5",true)
    local reVis=mesh("engine",1850,-2380,2045,v(0.42,0.28,0.68),nil,false)
    local reInd={
        box(1795,-2285,2210,12,8,135,"amber",false),
        box(1905,-2285,2210,12,8,135,"amber",false),
    }
    m.subsystems.reinforce={
        id="reinforce",actor=reActor,visual=reVis,pos=at(1850,-2380,2210),hp=120,maxHp=120,indicators=reInd,
    }
    m:registerPart(reActor,m.subsystems.reinforce,"subsystem")
    addPin("pin_r1",1765,-2270,2290,m.subsystems.reinforce)
    addPin("pin_r2",1935,-2270,2130,m.subsystems.reinforce)

    -- Real East Cargo Derrick Jib (cantilevered steel beam + lattice truss locking directly onto pulley at 1480,-1380,3240!)
    m.cargoJib=mesh("beam",1175,-1615,3280,v(4.0,0.28,4.0),{Pitch=0,Yaw=-52,Roll=0},false)
    box(1175,-1615,3315,780,75,65,"hullDark",false,false,{Pitch=0,Yaw=38,Roll=0})
    mesh("gearLarge",1480,-1380,3240,v(0.32,0.32,0.32),nil,false)
    -- Real SM_CargoPod + SM_CargoPod_Claw_01 suspended from the derrick pulley!
    local cargoActor=box(1480,-1380,2260,340,340,240,"hullDark",true)
    hide(cargoActor,true)
    local cargoVis=mesh("cargoPod",1480,-1380,2260,v(2.4,1.35,2.0),{Pitch=0,Yaw=35,Roll=0},false)
    local cargoClaw=mesh("cargoClaw",1480,-1380,2390,v(1.2,1.1,1.2),{Pitch=0,Yaw=35,Roll=0},false)
    m.cargo={
        actor=cargoActor,visual=cargoVis,claw=cargoClaw,
        startPos=at(1480,-1380,2260),pos=at(1480,-1380,2260),
        vel=v(0,0,0),dropped=false,falling=false,
    }

    -- =========================================================================
    -- 5. SUBSYSTEM 3: TRACKING ARRAY (Tier 3 West, SM_BigArray_01 + SM_CoreHatch cover, flush Z=4730)
    -- =========================================================================
    box(-680,-1880,4750,300,220,40,"hullDark",true)
    local trActor=box(-680,-1880,4890,250,170,240,"hullDark",true)
    local trVis=mesh("bigArray",-680,-1920,4730,v(0.24,0.24,0.28),{Pitch=0,Yaw=90,Roll=0},false)
    local trInd={
        box(-735,-1790,4890,12,8,135,"amber",false),
        box(-625,-1790,4890,12,8,135,"amber",false),
    }
    m.subsystems.tracker={
        id="tracker",actor=trActor,visual=trVis,pos=at(-680,-1880,4890),hp=130,maxHp=130,indicators=trInd,
    }
    m:registerPart(trActor,m.subsystems.tracker,"subsystem")
    local trCover=addCover("cover_tracker",-680,-1720,4890,310,48,270,m.subsystems.tracker,-1)
    addPin("pin_t1",-820,-1685,4970,nil,trCover)
    addPin("pin_t2",-540,-1685,4810,nil,trCover)

    -- =========================================================================
    -- 6. SUBSYSTEM 4: COOLING ASSEMBLY (Tier 3 East, SM_VentMachine_Base + spinning SM_VentMachine_Fan!)
    -- =========================================================================
    box(680,-1880,4750,300,220,40,"hullDark",true)
    local coActor=box(680,-1880,4890,250,170,240,"hullDark",true)
    local coVis=mesh("ventBase",680,-1880,4890,v(0.95,0.95,0.95),{Pitch=0,Yaw=180,Roll=0},false)
    m.coolingFan=mesh("ventFan",680,-1778,4890,v(1.25,1.25,1.25),{Pitch=0,Yaw=0,Roll=0},false)
    local coInd={
        box(625,-1790,4890,12,8,135,"amber",false),
        box(735,-1790,4890,12,8,135,"amber",false),
    }
    m.subsystems.cooling={
        id="cooling",actor=coActor,visual=coVis,pos=at(680,-1880,4890),hp=140,maxHp=140,indicators=coInd,
    }
    m:registerPart(coActor,m.subsystems.cooling,"subsystem")
    local coCover=addCover("cover_cooling",680,-1720,4890,310,48,270,m.subsystems.cooling,1)
    addPin("pin_c1",540,-1685,4970,nil,coCover)
    addPin("pin_c2",820,-1685,4810,nil,coCover)
    -- Aligned horizontal coolant conduit on static deck for Coil Gun piercing!
    local condActor=box(430,-1880,4870,115,130,210,"oxide",true,true)
    m.coolConduit={id="conduit",actor=condActor,pos=at(430,-1880,4870),hp=80,maxHp=80}
    m:registerPart(condActor,m.coolConduit,"conduit")

    -- =========================================================================
    -- 7. CENTRAL ENGINE CORE (Tier 4 Crown, SM_LargeEngine + SM_CoreHatch shutters + Twin Smokestacks + Antenna!)
    -- =========================================================================
    box(0,-2120,6285,540,420,70,"hullDark",true) -- Flush reactor plinth on Z=6250!
    local coreActor=box(0,-2120,6540,360,260,440,"oxide",true,true)
    local coreVis=mesh("engine",0,-2120,6320,v(0.85,0.42,1.05),{Pitch=0,Yaw=90,Roll=0},false)
    local coreInd={}
    for i=1,4 do
        coreInd[i]=box(-120+(i-1)*80,-1980,6540,14,10,250,"amber",false)
    end
    m.subsystems.core={
        id="core",actor=coreActor,visual=coreVis,pos=at(0,-2120,6540),hp=260,maxHp=260,indicators=coreInd,
    }
    m:registerPart(coreActor,m.subsystems.core,"subsystem")
    -- C-channel shutter guide rails bolted flush to Crown deck + overhead header!
    box(0,-1880,6262,1260,90,26,"hullDark",true)
    box(0,-1880,6835,1260,90,42,"hullDark",true)
    for _,side in ipairs({-1,1}) do
        local sh=box(side*195,-1880,6545,370,65,520,"hullDark",true)
        local shVis=mesh("coreHatch",side*195+175,-1844,6545,v(1.75,2.4,1.6),{Pitch=0,Yaw=0,Roll=90},false)
        m.shutters[#m.shutters+1]={actor=sh,vis=shVis,side=side,closedPos=at(side*195,-1880,6545)}
    end
    -- Twin Crown Smokestacks (SM_Chimney_01) & Dorsal Antenna Mast (SM_Antenna_Structure)!
    m.stacks={}
    for _,side in ipairs({-1,1}) do
        local stPos=at(side*480,-2520,6250)
        local stMesh=mesh("chimney",side*480,-2520,6250,v(4.2,4.2,17.5),nil,false)
        m.stacks[#m.stacks+1]={actor=stMesh,pos=stPos,top=at(side*480,-2520,7560),side=side}
    end
    m.antenna=mesh("antenna",0,-2620,6250,v(2.1,2.1,2.2),nil,false)

    -- =========================================================================
    -- 8. RESTRAINED INDUSTRIAL FLOODLIGHT FIXTURES (SM_Light_01 + 12k–18k sodium lamps)
    -- =========================================================================
    local lampSpecs={
        {0,-1760,2480,WARM_LIGHT,2100,15000,90},
        {-950,-1010,515,COOL_LIGHT,1750,9000,35},
        {0,-1860,3620,WARM_LIGHT,2100,14000,90},
        {0,-1680,5120,WARM_LIGHT,2200,15000,90},
        {0,-1820,6760,WARM_LIGHT,2300,17000,90},
    }
    for _,ls in ipairs(lampSpecs) do
        mesh("lightHood",ls[1],ls[2],ls[3]+45,v(0.75,0.75,0.75),{Pitch=-25,Yaw=ls[7],Roll=0},false)
        lamp(ls[1],ls[2],ls[3],ls[4],ls[5],ls[6])
    end

    -- =========================================================================
    -- 9. LIFT SHAFT (Real SM_ElevatorFrame!), COUNTERWEIGHT & CANTILEVER GANTRY
    -- =========================================================================
    f.lift=require("lift").spawn(p,at(-690,-1190,-235),"native")
    f.lift.dwell=3
    f.lift.travel,f.lift.cycle=2280,true
    m.lift=f.lift
    m.moving[f.lift.deck:GetAddress()]=true
    -- Real Metal Garden elevator shaft framing!
    mesh("elevFrame",-690,-1190,-235,v(1.28,1.15,1.02),nil,false)
    mesh("elevFrame",-690,-1190,895,v(1.28,1.15,1.02),nil,false)
    for _,x in ipairs({-965,-415}) do
        box(x,-1190,1850,26,26,4030,"hullDark",true)
    end
    -- Cantilevered gantry arm anchoring counterweight pulley back into West Leg!
    box(-890,-1900,4400,140,1040,120,"hullDark",false)
    m.weight=box(-1000,-1460,2900,170,260,650,"rust5",false)
    m.pulley=mesh("gearLarge",-1000,-1460,4400,v(0.45,0.45,0.45),{Pitch=0,Yaw=90,Roll=0},false)

    -- =========================================================================
    -- 10. TURNTABLE (Real SM_Elevator_Ancient_Gear!), HANGER STRUTS & EXCAVATION RAM (SM_Wall_Drill!)
    -- =========================================================================
    -- Vertical steel hanger struts anchoring turntable stator ring up to Tier 3!
    for _,hx in ipairs({-460,460}) do
        box(hx,-1980,4180,95,95,860,"hullDark",false)
    end
    box(0,-1840,3670,1200,1200,190,"hullDark",true,true)
    -- Preserved m.wheel hitbox + real 12 m SM_Elevator_Ancient_Gear laid flat!
    m.wheel=target(box(0,-1840,3480,1100,1100,155,"hullDark",true,true))
    hide(m.wheel,true)
    m.wheelVis=mesh("gearAncient",0,-1840,3480,v(0.85,0.82,0.82),{Pitch=0,Yaw=0,Roll=90},false)
    m.spurGear=mesh("gearLarge",680,-2120,3480,v(1.15,1.15,1.15),{Pitch=90,Yaw=0,Roll=0},false)
    m.gearColumn=mesh("pillar",680,-2120,2760,v(0.35,0.35,0.72),nil,false)
    for i=1,10 do
        m.teeth[i]=box(0,0,3500,140,90,95,"rust5")
        hide(m.teeth[i],true)
    end
    -- Preserved rotating grapple lug (radius 630, Z=3370) painted high-contrast industrial yellow + beacon trim!
    m.lug=target(box(0,0,3400,155,155,210,"yellowAbs",true))
    m.lugTrim=box(0,0,3400,168,168,36,"stripes",false)

    -- Excavation Ram: preserved traceable cylinder + real SM_Wall_Drill nose + flanking hydraulic pumps!
    m.ram=target(box(0,0,3100,225,225,760,"hullDark",true,true))
    m.ramDrill=mesh("drill",0,0,2850,v(0.28,0.28,0.62),{Pitch=0,Yaw=0,Roll=90},false)
    m.band=box(0,0,3100,242,242,76,"stripes",false,true)
    m.crown=box(0,0,3100,310,310,155,"rust5",false,true)
    m.beacons={}
    for i,x in ipairs({-720,720}) do
        m.beacons[i]=mesh("beaconMesh",x,-1415,1935,v(3.2,3.2,2.4),nil,false)
    end
    m.mark=box(0,0,0,520,520,6,"amber",false,true)
    for i=1,4 do m.links[i]={} end

    -- =========================================================================
    -- 11. HUNT MACHINERY (Real SpotLight Searchlight, Lattice Crane, Turrets, Harpoon, Cascade Steam)
    -- =========================================================================
    Hunt.build(p,m,box,keep,target,mesh)

    -- =========================================================================
    -- 12. THREE REAL-TERRAIN PLAYABLE COLLAPSE EXITS (Tasteful flare tripods, ZERO whiteout!)
    -- =========================================================================
    local exitSpecs={
        {name="viaduct",pos=at(0,-5920,2805),radius=850,minZ=2400},      -- Real Breakwater Concrete Viaduct!
        {name="ridge",pos=at(3100,-1100,1945),radius=850,minZ=1500},     -- Real East Coastal Plateau road!
        {name="beach",pos=at(0,2450,20),radius=1100,minY=1850},          -- Real South Beach safe perimeter!
    }
    for _,ex in ipairs(exitSpecs) do
        local lp=add(ex.pos,D.origin,-1)
        local sx=ex.name=="viaduct" and 290 or 0
        ex.flarePos=at(lp.X+sx,lp.Y,lp.Z)
        ex.tripod=box(lp.X+sx,lp.Y,lp.Z+55,75,75,110,"hullDark",false,true)
        ex.beacon=mesh("beaconMesh",lp.X+sx,lp.Y,lp.Z+110,v(3.6,3.6,3.2),nil,false)
        ex.lamp=keep(W.lamp(p,add(ex.flarePos,v(0,0,260)),EXIT_LIGHT,1100,2600))
        m.exits[#m.exits+1]=ex
    end
end

function Machine:clearDebris()
    for _,d in ipairs(self.debris or {}) do W.destroy(d.actor) end
    self.debris={}
end

function Machine:clear()
    self:stopLoops()
    Hunt.clear(self)
    self:clearDebris()
    for _,link in ipairs(self.links or {}) do W.destroy(link.rope) link.rope=nil end
    if W.valid(self.dust) then self.dust:K2_DestroyComponent(self.dust) end
    if D.activeMachine==self then D.activeMachine=nil end
end

function Machine:reset(cycleConfig)
    if cycleConfig then
        self.configIndex=(self.configIndex%#CONFIGS)+1
        self.config=CONFIGS[self.configIndex]
        print("[Dredger] modular config: ",self.config.name,"\n")
    end
    self:stopLoops()
    self:clearDebris()
    if W.valid(self.dust) then self.dust:K2_DestroyComponent(self.dust) end
    self.dust,self.dustEnd=nil,nil
    self.generation=self.generation+1
    self.time,self.phase,self.age,self.angle=0,"scan",0,0
    self.stage="hunt"
    self.brokenCount=0
    self.power=self.config and self.config.power or 1.0
    self.collapse,self.collapseElapsed,self.collapseBeat=nil,0,0
    self.shutterOpen=0
    self.tiltAngle=0
    self.apronPitch=0
    self.report={
        config=self.config and self.config.name or "standard",
        dismantleOrder={},subsystemsBroken=0,pinsSnapped=0,coversRipped=0,
        pierceHits=0,defendersKilled=0,machineFriendlyKills=0,damageTaken=0,peakMovingParts=0,
    }

    hide(self.mark,true)
    for _,light in ipairs(self.beacons) do hide(light,true) end
    self.flash=false
    self.hp,self.x,self.y,self.z=100,0,-500,3200
    self:setLamps(WARM_LIGHT,15000)
    if self.lamps[2] and W.valid(self.lamps[2].PointLightComponent) then
        self.lamps[2].PointLightComponent:SetLightColor(COOL_LIGHT,false)
        if self.lamps[2].PointLightComponent.SetIntensity then
            self.lamps[2].PointLightComponent:SetIntensity(12000)
        end
    end

    local mult=self.config and self.config.fortified and 1.25 or 1.0
    for id,sub in pairs(self.subsystems) do
        local baseHp=id=="drive" and 100 or id=="reinforce" and 120 or id=="tracker" and 130 or id=="cooling" and 140 or 260
        sub.maxHp=id=="drive" and 100 or math.floor(baseHp*mult)
        sub.hp=sub.maxHp
        self:updateIndicators(sub)
        if W.valid(sub.actor) then
            sub.actor:SetActorHiddenInGame(false)
            sub.actor:SetActorEnableCollision(true)
        end
        hide(sub.visual,false)
    end
    for _,extra in ipairs({self.beachConduit,self.coolConduit}) do
        if extra then
            extra.hp=extra.maxHp
            if W.valid(extra.actor) then
                extra.actor:SetActorHiddenInGame(false)
                extra.actor:SetActorEnableCollision(true)
            end
        end
    end
    for _,pinObj in ipairs(self.pins) do
        pinObj.hp=pinObj.maxHp
        if W.valid(pinObj.actor) then
            pinObj.actor:SetActorHiddenInGame(false)
            pinObj.actor:SetActorEnableCollision(true)
        end
    end
    for _,cov in ipairs(self.covers) do
        cov.maxHp=math.floor(110*mult)
        cov.hp,cov.weakened,cov.ripped,cov.strain,cov.pinsBroken,cov.creakAt=cov.maxHp,false,false,0,0,0
        if W.valid(cov.actor) then
            place(cov.actor,cov.basePos,0,0)
            cov.actor:SetActorHiddenInGame(false)
            cov.actor:SetActorEnableCollision(true)
        end
        if cov.visual then
            placeDeg(cov.visual,add(cov.basePos,cov.visOffset),cov.visRot.Yaw,cov.visRot.Pitch,cov.visRot.Roll)
            hide(cov.visual,false)
        end
    end
    for _,sh in ipairs(self.shutters) do
        place(sh.actor,sh.closedPos,0,0)
        if sh.vis then placeDeg(sh.vis,add(sh.closedPos,v(175,36,0)),0,0,90) hide(sh.vis,false) end
    end
    for _,td in ipairs(self.tiltDecks) do place(td.actor,td.basePos,0,0) end
    if W.valid(self.apron) then place(self.apron,at(0,-2090,1980),0,0) end
    for _,st in ipairs(self.stacks or {}) do
        place(st.actor,st.pos,0,0)
        hide(st.actor,false)
    end
    if self.antenna then place(self.antenna,at(0,-2620,6250),0,0) hide(self.antenna,false) end
    if self.cargoJib then hide(self.cargoJib,false) end
    if self.cargo then
        self.cargo.pos=W.copy(self.cargo.startPos)
        self.cargo.vel=v(0,0,0)
        self.cargo.dropped,self.cargo.falling=false,false
        place(self.cargo.actor,self.cargo.pos,0,0)
        placeDeg(self.cargo.visual,self.cargo.pos,35,0,0)
        placeDeg(self.cargo.claw,add(self.cargo.pos,v(0,0,130)),35,0,0)
        hide(self.cargo.claw,false)
    end
    for _,ex in ipairs(self.exits) do
        hide(ex.tripod,true)
        hide(ex.beacon,true)
        hide(ex.lamp,true)
    end
    Hunt.reset(self)
end

-- Update simulated falling debris & dropped cargo pod.
function Machine:tickDebris(p,pos,dt)
    local moved=0
    local cargo=self.cargo
    if cargo and cargo.falling then
        moved=moved+1
        cargo.vel.Z=cargo.vel.Z-1650*dt
        local nextPos=add(cargo.pos,cargo.vel,dt)
        local floor=W.hit(p,cargo.pos,add(nextPos,v(0,0,-130)),cargo.actor)
        if floor or nextPos.Z<=D.origin.Z+130 then
            cargo.pos=floor and add(floor,v(0,0,125)) or at(1480,-1380,125)
            cargo.falling=false
            cargo.vel=v(0,0,0)
            W.fxAt(p,"impactLarge",cargo.pos,0.75,0.88,"cargo_land")
            W.vfx(p,"dustWide",cargo.pos,1.8)
            Hunt.strikeDefenders(p,self,cargo.pos,320,300,300,1100)
        else
            cargo.pos=nextPos
        end
        place(cargo.actor,cargo.pos,0,0)
        placeDeg(cargo.visual,cargo.pos,35,0,0)
        hide(cargo.claw,true)
    elseif cargo and not cargo.dropped then
        W.line(p,self.links[4],at(1480,-1380,3240),add(cargo.pos,v(0,0,130)),10,"cable")
    end

    for i=#self.debris,1,-1 do
        local d=self.debris[i]
        d.age=d.age+dt
        if d.age>=d.ttl or not W.valid(d.actor) then
            W.destroy(d.actor)
            table.remove(self.debris,i)
        else
            moved=moved+1
            if not d.hitFloor then
                d.vel.Z=d.vel.Z-1550*dt
                local np=add(d.pos,d.vel,dt)
                local floor=W.hit(p,d.pos,np,d.actor)
                if d.hazard and len(add(pos,np,-1))<210 then
                    d.hazard=false
                    local tools=p.BP_PlayerTools
                    if tools and tools["Current Player Health"]>0 then
                        tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-24)
                        self.report.damageTaken=(self.report.damageTaken or 0)+24
                        if tools["Play Damage Visual Effects"] then
                            tools["Play Damage Visual Effects"](tools,pos,np,1)
                        end
                    end
                end
                if floor or np.Z<D.origin.Z-400 then
                    d.pos=floor and add(floor,v(0,0,40)) or np
                    d.hitFloor=true
                    d.vel=v(0,0,0)
                    W.fxAt(p,"debris",d.pos,0.95,0.55,"debris_hit")
                    W.vfx(p,"dustWide",d.pos,1.2)
                else
                    d.pos=np
                    d.rot.Pitch=d.rot.Pitch+d.spin.X*dt
                    d.rot.Yaw=d.rot.Yaw+d.spin.Y*dt
                    d.rot.Roll=d.rot.Roll+d.spin.Z*dt
                end
                d.actor:K2_SetActorLocationAndRotation(d.pos,d.rot,false,{},false)
            end
        end
    end
    return moved
end

-- 45-second sequenced REAL structural collapse + 3 real-terrain exits!
function Machine:tickCollapse(p,q,pos,dt,runState)
    if self.stage~="collapse" then return end
    self.collapse=math.max(0,self.collapse-dt)
    self.collapseElapsed=self.collapseElapsed+dt
    -- Moody pulsing arterial emergency red (4k <-> 22k, never washes out!).
    local pulse=0.5+0.5*math.sin(self.collapseElapsed*7.2)
    self:setLamps(RED_LIGHT,4000+18000*pulse)

    -- Subtle rising signal smoke flares above eye height at the 3 exits (readable from 80 m, zero obstruction!).
    for _,ex in ipairs(self.exits) do
        if self.time>=(ex.vfxAt or 0) then
            ex.vfxAt=self.time+1.35
            W.vfx(p,"steam",add(ex.flarePos or ex.pos,v(0,0,420)),0.9)
        end
    end

    local beats={
        {t=5, msg="crown smokestacks & antenna shearing", fn=function()
            for _,st in ipairs(self.stacks or {}) do
                hide(st.actor,true)
                local d=self:spawnDebris(p,st.pos,v(180,180,800),"rust5",v(st.side*320,460,160),v(85,45,65),"chimney",v(3.8,3.8,14))
                if d then d.hazard=true end
                W.vfx(p,"megaBoom",st.pos,1.6)
            end
            if self.antenna then
                hide(self.antenna,true)
                self:spawnDebris(p,at(0,-2620,6650),v(220,100,600),"hullDark",v(-240,520,220),v(110,70,40),"antenna",v(1.8,1.8,1.8))
            end
        end},
        {t=11, msg="tier 3 tracking array & upper rigging failing", fn=function()
            hide(self.subsystems.tracker.visual,true)
            local d=self:spawnDebris(p,at(-680,-1880,4950),v(340,220,220),"hullDark",v(-380,620,180),v(120,85,95),"bigArray",v(0.24,0.24,0.24))
            if d then d.hazard=true end
            W.vfx(p,"megaBoom",at(-680,-1880,4950),1.9)
        end},
        {t=17, msg="east sweeping crane boom snapped loose", fn=function()
            self.sweepDetached=true
            hide(self.sweepJib,true) hide(self.sweepTip,true) hide(self.sweepClaw,true) hide(self.sweepBand,true)
            if self.sweepBoom and W.valid(self.sweepBoom.rope) then W.destroy(self.sweepBoom.rope) self.sweepBoom.rope=nil end
            local d=self:spawnDebris(p,self.sweepPivot,v(260,900,180),"hullDark",v(360,640,140),v(95,60,115),"tower",v(0.55,0.55,1.3))
            if d then d.hazard=true end
            W.vfx(p,"mechBoom",self.sweepPivot,1.8)
        end},
        {t=24, msg="cargo derrick & tier 2 sponsons shearing", fn=function()
            self:dropCargo(p)
            hide(self.cargoJib,true)
            local d=self:spawnDebris(p,at(1180,-1600,3300),v(220,680,180),"hullDark",v(260,520,110),v(115,80,75),"tower",v(0.5,0.5,0.9))
            if d then d.hazard=true end
            W.vfx(p,"megaBoom",at(0,-1900,3200),2.0)
        end},
        {t=31, msg="main apron buckling & turntable failing", fn=function()
            W.vfx(p,"megaBoom",at(0,-2000,2200),2.2)
            local d=self:spawnDebris(p,at(0,-1840,3480),v(420,420,140),"rust5",v(-180,640,160),v(75,140,85),"gearLarge",v(1.1,1.1,1.1))
            if d then d.hazard=true end
        end},
        {t=38, msg="twin support legs detonating", fn=function()
            W.vfx(p,"megaBoom",at(-720,-2620,3000),2.5)
            W.vfx(p,"megaBoom",at(720,-2620,3000),2.5)
            W.fxAt(p,"horn",at(0,-2200,3000),0.62,0.95,"final_horn")
        end},
    }
    local nextBeat=beats[self.collapseBeat+1]
    if nextBeat and self.collapseElapsed>=nextBeat.t then
        self.collapseBeat=self.collapseBeat+1
        nextBeat.fn()
        W.fxAt(p,"explosion",at(0,-2100,3800),0.88,0.85,"col_boom_"..self.collapseBeat)
        W.fxAt(p,"creak",at(0,-2100,3800),0.75,0.75,"col_creak_"..self.collapseBeat)
        if runState then runState.dip=math.max(runState.dip or 0,3.2) end
        print("[Dredger] collapse beat ",self.collapseBeat,": ",nextBeat.msg," (",math.ceil(self.collapse),"s left)\n")
    end

    for _,ex in ipairs(self.exits) do
        local d=add(pos,ex.pos,-1)
        local horiz=math.sqrt(d.X*d.X+d.Y*d.Y)
        local reached=false
        if ex.name=="beach" and q.Y>=(ex.minY or 1850) then
            reached=true
        elseif horiz<=ex.radius and (not ex.minZ or q.Z>=ex.minZ) then
            reached=true
        end
        if reached then
            self:finishEscape(p,ex.name)
            return
        end
    end

    if self.collapse<=0 then
        W.fx(p,"mechDeath",0.65,1.0,"collapse_end")
        W.vfx(p,"megaBoom",at(0,-2000,2500),3.5)
        local tools=p.BP_PlayerTools
        if tools then tools["Current Player Health"]=0 end
        print("[Dredger] collapse timer expired\n")
    end
end

function Machine:tick(p,pos,dt,ground,runState)
    local q=add(pos,D.origin,-1)
    local movingCount=0
    local lift=self.lift
    if self.stage~="collapse" or (self.collapseElapsed or 0)<28 then
        local half=p.CapsuleComponent:GetScaledCapsuleHalfHeight()
        local roof=q.Z+half
        local gap=lift.base.Z+lift.height-D.origin.Z-48-roof
        if lift.running and not lift.up and math.abs(q.X+690)<305 and math.abs(q.Y+1190)<245
            and gap> -2*half and gap<50+(860+math.max(0,p.CharacterMovement.Velocity.Z))*dt then
            lift:call(true)
        end
        lift:tick(dt)
        if lift.running then movingCount=movingCount+1 end
    end

    self.time,self.age=self.time+dt,self.age+dt
    Hunt.tick(p,self,q,pos,dt,ground,runState)

    if self.dustEnd and self.time>self.dustEnd then
        if W.valid(self.dust) then self.dust:K2_DestroyComponent(self.dust) end
        self.dust,self.dustEnd=nil,nil
    end

    -- Turntable ancient gear, meshing spur gear & cooling fan rotation!
    if self.hp>0 and self.stage~="collapse" and self.stage~="escaped" then
        self.angle=self.angle+dt*(self.phase=="haul" and 1.9 or 0.55)*(self.power or 1)
        movingCount=movingCount+6
    end
    local a=self.angle
    local hub=at(0,-1840,3480)
    place(self.wheel,hub,a)
    placeDeg(self.wheelVis,hub,math.deg(a),0,90)
    placeDeg(self.spurGear,at(680,-2120,3480),-math.deg(a)*1.9,90,0)
    if self.subsystems.cooling and self.subsystems.cooling.hp>0 and W.valid(self.coolingFan) then
        placeDeg(self.coolingFan,at(680,-1778,4890),0,(self.time*260)%360,0)
        movingCount=movingCount+1
    end
    local lugPos=add(hub,rotate(v(630,0,-110),a))
    place(self.lug,lugPos,a)
    place(self.lugTrim,lugPos,a)
    place(self.weight,at(-1000,-1460,2900-self.lift.height))
    placeDeg(self.pulley,at(-1000,-1460,4400),90,(self.lift.height*0.45)%360,0)

    local ramPos=at(self.x,self.y,self.z)
    place(self.ram,ramPos)
    placeDeg(self.ramDrill,at(self.x,self.y,self.z-250),(self.time*140)%360,0,90)
    place(self.band,at(self.x,self.y,self.z+85))
    place(self.crown,at(self.x,self.y,self.z+365))

    local warning=self.phase=="lock" or self.phase=="strike"
    hide(self.mark,not warning)
    local flash=warning and (self.phase=="strike" or self.age%0.32<0.20)
    if flash~=self.flash then
        self.flash=flash
        for _,light in ipairs(self.beacons) do hide(light,not flash) end
    end
    place(self.mark,at(self.x,self.y,(self.floor or 0)+12))

    local elbow=at(self.x*0.52,-935+self.y*0.42,4050+self.z*0.38)
    W.line(p,self.links[1],at(0,-2400,4660),elbow,185,"hullDark")
    W.line(p,self.links[2],elbow,at(self.x,self.y,self.z+365),115,"rust5")
    W.line(p,self.links[3],at(-1000,-1460,4400),at(-1000,-1460,2900-self.lift.height),12,"cable")

    -- Subtle smokestack exhaust plumes during live fight!
    if self.stage~="collapse" and self.stage~="escaped" and self.time>=(self.stackSmokeAt or 0) then
        self.stackSmokeAt=self.time+1.8
        for _,st in ipairs(self.stacks or {}) do
            W.vfx(p,"smoke",st.top,1.35)
        end
    end

    -- Core blast shutters slide cleanly along their C-channel rails.
    local targetOpen=(self.stage=="exposed" or self.stage=="collapse" or self.stage=="escaped")
        and (320+math.max(0,self.brokenCount-2)*90) or 0
    if math.abs(self.shutterOpen-targetOpen)>1 then
        self.shutterOpen=self.shutterOpen+(targetOpen-self.shutterOpen)*(1-math.exp(-dt*3.5))
        for _,sh in ipairs(self.shutters) do
            local sp=add(sh.closedPos,v(sh.side*self.shutterOpen,0,0))
            place(sh.actor,sp,0,0)
            if sh.vis then placeDeg(sh.vis,add(sp,v(175,36,0)),0,0,90) end
        end
        movingCount=movingCount+2
    end

    -- Platform tilting during exposure and collapse (zero overlap with adjacent static decks!).
    local targetTilt=self.stage=="collapse" and 28 or (self.stage=="exposed" and 12 or 0)
    if math.abs(self.tiltAngle-targetTilt)>0.1 then
        self.tiltAngle=self.tiltAngle+(targetTilt-self.tiltAngle)*(1-math.exp(-dt*1.8))
        for _,td in ipairs(self.tiltDecks) do
            place(td.actor,td.basePos,0,self.tiltAngle*0.65,td.side*self.tiltAngle*0.45)
        end
        movingCount=movingCount+#self.tiltDecks
    end
    if self.stage=="collapse" and (self.collapseElapsed or 0)>=31 then
        local targetApron=18
        if math.abs(self.apronPitch-targetApron)>0.1 then
            self.apronPitch=self.apronPitch+(targetApron-self.apronPitch)*(1-math.exp(-dt*1.2))
            place(self.apron,at(0,-2090,1980),0,self.apronPitch,0)
            movingCount=movingCount+1
        end
    end

    movingCount=movingCount+self:tickDebris(p,pos,dt)
    self:tickCollapse(p,q,pos,dt,runState)
    if movingCount>(self.report.peakMovingParts or 0) then
        self.report.peakMovingParts=movingCount
    end
end

function D.crewStart(p,st) Crew.start(p,st,D.activeMachine) end
function D.crewStop(st) Crew.stop(st) end
function D.crewKill(p,st,e,pos) Crew.kill(p,st,e,pos) end
function D.crewTick(p,st,dt,pos,spawnFn,destroyFn) Crew.tick(p,st,dt,pos,spawnFn,destroyFn) end
function D.crewDrive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
    return Crew.drive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
end

function D.recover(p,f,pos,ground,dt,attached)
    return pos.Z<D.origin.Z-1200 or coast.recover(p,f,pos,ground,dt,attached)
end

return D
