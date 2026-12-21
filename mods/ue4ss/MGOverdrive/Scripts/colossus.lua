-- Overdrive: The Colossus (M3 Walking Mausoleum Scale Proof & Locomotion Architecture).
-- 168 m tall x 164 m long x 108 m beam quadrupedal mechanical super-giant striding across
-- the surveyed Breakwater horseshoe bay (722 m loop, flat seabed rel Z = -309.2 cm).
local W=require("world")
local coast=require("spillway")
local Boilers=require("colossus_zone2")
local Zone=require("colossus_zone1")
local Hazards=require("colossus_hazards")
local Crew=require("colossus_crew")
local Dismantle=require("colossus_dismantle")
local Collapse=require("colossus_collapse")
local Atmosphere=require("colossus_atmosphere")
local Warden=require("colossus_warden")
local Loco=require("colossus_loco")
local v,add=W.v,W.add

local CONFIGS={
    {name="standard",   power=1.0,  fortified=false, overclocked=false, hpScale=1.0, strideScale=1.0,  collapseTime=55.0},
    {name="fortified",  power=1.0,  fortified=true,  overclocked=false, hpScale=1.4, strideScale=0.92, collapseTime=55.0},
    {name="overclocked",power=1.25, fortified=false, overclocked=true,  hpScale=1.0, strideScale=1.18, collapseTime=45.0},
}

local MUTATORS={
    {name="none",    label="NONE",     dmgDealt=1.0, dmgTaken=1.0, grav=1.0,  strideMult=1.0},
    {name="tempest", label="TEMPEST",  dmgDealt=1.0, dmgTaken=1.0, grav=1.0,  strideMult=1.05},
    {name="lowgrav", label="LOW-GRAV", dmgDealt=1.0, dmgTaken=1.0, grav=0.62, strideMult=1.0},
    {name="glass",   label="GLASS",    dmgDealt=2.0, dmgTaken=2.0, grav=1.0,  strideMult=1.0},
    {name="titan",   label="TITAN",    dmgDealt=1.0, dmgTaken=1.15,grav=1.0,  strideMult=1.22},
}

local FOLDER="/Game/MGOverdrive/Colossus/"
local BP_NAMES={
    foot="BP_Colossus_FootPad",
    lower="BP_Colossus_LegLower",
    upper="BP_Colossus_LegUpper",
    hull="BP_Colossus_HullBay",
    arch="BP_Colossus_RibArch",
    crown="BP_Colossus_CathedralCrown",
    bell="BP_Colossus_BellPendulum",
    chain="BP_Colossus_ChainPipe",
    tower="BP_Colossus_CitadelTower",
    belfry="BP_Colossus_SummitBelfry",
    flywheel="BP_Colossus_Flywheel",
    gantry="BP_Colossus_BoilerGantry",
}
local SLOT_MATERIALS={
    Concrete="MI_Cement_06",
    CementDark="MI_Cement_08",
    CementMoss="MI_Cement+Moss_01",
    DarkIron="MI_Metal_18",
    RustedIron="MI_MetalRusted_01",
    DeckSteel="MI_Metal_Floor_01",
    OxideTrim="MI_Metal_Yellow_01",
    FurnaceEmber="MI_Emissive_Orange",
}
local WARM_FURNACE={R=1.0,G=0.38,B=0.08,A=1}
local COOL_SLIT={R=0.42,G=0.70,B=0.92,A=1}

local C={
    name="Colossus",
    map=coast.map,
    origin=W.copy(coast.origin),
    prepare=coast.prepare,
    checkpoints={{0,0,0,-125}},
    pitch=14,
    industrial=true,
    reach=11500,
    usesCustomPak=true,
    crew=true,
    configs=CONFIGS,
    mutators=MUTATORS,
}

local loadedClasses={}
local loadedMaterials={}

local function worldAt(rel)
    return add(C.origin,rel)
end

local function lookupAsset(path,preload)
    local obj=StaticFindObject(path)
    if preload and not W.valid(obj) then
        local registry=StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        if W.valid(registry) and registry.GetAsset then
            local ok,res=pcall(function()
                return registry:GetAsset({ObjectPath=FName(path,EFindName.FNAME_Add)})
            end)
            if ok and W.valid(res) then obj=res end
        end
    end
    return W.valid(obj) and obj or nil
end

-- Called strictly inside ExecuteInGameThread during F.prepare (never inside ReceiveTick).
function C.preload(s)
    local ready,missing=0,0
    for key,bpName in pairs(BP_NAMES) do
        local path=FOLDER..bpName.."."..bpName.."_C"
        local cls=lookupAsset(path,true)
        loadedClasses[key]=cls
        if cls then W.pin(cls) ready=ready+1 else missing=missing+1 print("[Colossus] missing ",path,"\n") end
    end
    for slot,mi in pairs(SLOT_MATERIALS) do
        local path="/Game/CustomContent/Assets/MaterialInstances/"..mi.."."..mi
        local obj=StaticFindObject(path)
        if not W.valid(obj) and LoadAsset then
            pcall(function() obj=LoadAsset(path) end)
        end
        if W.valid(obj) then W.pin(obj) end
        loadedMaterials[slot]=W.valid(obj) and obj or nil
    end
    W.flushPins()
    Warden.preload()
    s.colossusAssets={ready=ready,missing=missing}
    print(string.format("[Colossus] preloaded %d/%d Blueprints (missing=%d)\n",ready,ready+missing,missing))
end

local function applySlotMaterials(actor)
    if not W.valid(actor) or not actor.StaticMeshComponent then return 0 end
    local c=actor.StaticMeshComponent
    if not c.SetMaterial then return 0 end
    local names
    if c.GetMaterialSlotNames then
        local ok,res=pcall(function() return c:GetMaterialSlotNames() end)
        if ok and res then names=res end
    end
    if not names and c.StaticMesh and W.valid(c.StaticMesh) and c.StaticMesh.GetMaterialSlotNames then
        local ok,res=pcall(function() return c.StaticMesh:GetMaterialSlotNames() end)
        if ok and res then names=res end
    end
    if not names then return 0 end
    local bound=0
    local function bind(idx0,raw)
        local slotName=type(raw)=="userdata" and raw.ToString and raw:ToString() or tostring(raw)
        local mi=loadedMaterials[slotName]
        if W.valid(mi) then
            local setOk=pcall(c.SetMaterial,c,idx0,mi)
            if setOk then bound=bound+1 end
        end
    end
    if type(names)=="userdata" and names.ForEach then
        pcall(function()
            names:ForEach(function(idx,elem)
                local raw=elem and elem.get and elem:get() or elem
                bind(idx-1,raw)
            end)
        end)
    else
        for i=1,#names do bind(i-1,names[i]) end
    end
    if bound==0 and c.GetNumMaterials and c.GetMaterial then
        local ok,cnt=pcall(function() return c:GetNumMaterials() end)
        if ok and type(cnt)=="number" then
            for i=0,cnt-1 do
                local okm,mat=pcall(function() return c:GetMaterial(i) end)
                if okm and W.valid(mat) then
                    local mn=mat:GetFName():ToString()
                    local mi=loadedMaterials[mn]
                    if W.valid(mi) and pcall(c.SetMaterial,c,i,mi) then bound=bound+1 end
                end
            end
        end
    end
    return bound
end

local function placeWorld(actor,pos,rot,teleport)
    if not W.valid(actor) or not actor.K2_SetActorLocationAndRotation then return end
    actor:K2_SetActorLocationAndRotation(pos,rot,false,{},teleport==true)
end

local Colossus={}
Colossus.__index=Colossus

function Colossus:toWorld(rel)
    return worldAt(rel)
end

function Colossus:getHullFrame()
    return self:toWorld(self.loco.hullPos),self.loco.hullRot
end

function Colossus:getDeckPoint(localPt)
    local hp,hr=self:getHullFrame()
    return Loco.localToWorld(localPt,hp,hr)
end

function Colossus:sampleSeabed(relX,relY,p)
    local key=math.floor(relX/1000)..":"..math.floor(relY/1000)
    local cached=self.bedCache[key]
    if cached~=nil then return cached end
    local z=Loco.SEABED_Z
    if p then
        local pt,_,ac=W.hit(p,worldAt(v(relX,relY,400)),worldAt(v(relX,relY,-2500)))
        if pt and not (ac and W.valid(ac) and self.tracked[ac:GetAddress()]) then
            local hz=pt.Z-C.origin.Z
            if hz>=-1200 and hz<=150 then z=hz end
        end
    end
    self.bedCache[key]=z
    return z
end

function Colossus:registerActor(actor,role,isHullChild,localOffset,localRot)
    if not W.valid(actor) then return end
    local id=actor:GetAddress()
    self.tracked[id]={
        actor=actor,
        role=role,
        isHullChild=isHullChild==true,
        localOffset=localOffset,
        localRot=localRot,
    }
    return actor
end

-- Attach child actor to hullRoot with KeepWorld (1) after placing at exact initial transform.
function Colossus:attachToHull(child,localOffset,localRot,scale)
    if not W.valid(child) then return end
    local hp,hr=self:getHullFrame()
    local wp=Loco.localToWorld(localOffset,hp,hr)
    local wr=localRot and Loco.composeRot(hr,localRot) or hr
    placeWorld(child,wp,wr,true)
    if scale and child.SetActorScale3D then child:SetActorScale3D(scale) end
    if self.attachMode=="actor" and W.valid(self.hullRoot) and child.K2_AttachToActor then
        -- EAttachmentRule::KeepWorld = 1
        local ok=pcall(child.K2_AttachToActor,child,self.hullRoot,FName("None"),1,1,1,false)
        if not ok then
            self.hullChildren[#self.hullChildren+1]={actor=child,offset=localOffset,rot=localRot}
        end
    else
        self.hullChildren[#self.hullChildren+1]={actor=child,offset=localOffset,rot=localRot}
    end
end

-- Returns (followFn, fixed) using full 3D Pitch/Yaw/Roll localToWorld tracking.
function Colossus:mount(actor,component,point)
    if not W.valid(actor) then return end
    local id=actor:GetAddress()
    local info=self.tracked[id]
    if not info then return end
    local gen=self.generation
    local rev=info.revision
    local function getTransform()
        if rev~=info.revision or info.hp==0 or gen~=self.generation or not W.valid(actor) then return nil end
        local pos=actor:K2_GetActorLocation()
        local rot=actor.K2_GetActorRotation and actor:K2_GetActorRotation()
            or (W.valid(component) and component.K2_GetComponentRotation and component:K2_GetComponentRotation())
            or {Pitch=0,Yaw=0,Roll=0}
        return W.copy(pos),{Pitch=rot.Pitch or 0,Yaw=rot.Yaw or 0,Roll=rot.Roll or 0}
    end
    local follow=Loco.createMount(getTransform,point)
    if not follow then return end
    return follow,false,Dismantle.pullCallback(self,info)
end

function Colossus:stableFloor(actor)
    if not W.valid(actor) then return true end
    return self.tracked[actor:GetAddress()]==nil
end

-- Returns upward vertical velocity (cm/s) for a standing player on a moving Colossus part.
function Colossus:baseRise(actor,playerPos)
    if not W.valid(actor) then return 0 end
    local info=self.tracked[actor:GetAddress()]
    if not info then return 0 end
    if info.rise then return info.rise end
    if info.isHullChild or info.role=="hull" then
        return self.hullVelZ or 0
    end
    return 0
end

function Colossus:announce(text,duration)
    self.bannerText=text
    self.bannerUntil=(self.time or 0)+(duration or 3.5)
end

function Colossus:applyMutator(mut)
    mut=mut or MUTATORS[1]
    self.mutator=mut.name
    self.mutatorSpec=mut
    self.damageDealtMult=mut.dmgDealt or 1.0
    self.damageTakenMult=mut.dmgTaken or 1.0
    self.gravityScale=mut.grav or 1.0
    local baseStride=(self.config and self.config.strideScale) or 1.0
    if self.loco then
        Loco.setSpeedScale(self.loco,baseStride*(mut.strideMult or 1.0))
    end
end

function Colossus:cycleMutator(p)
    self.mutatorIndex=((self.mutatorIndex or 1)%#MUTATORS)+1
    local mut=MUTATORS[self.mutatorIndex]
    self:applyMutator(mut)
    if mut.name=="tempest" then
        Atmosphere.triggerLightning(p,self)
    elseif mut.name=="titan" and self.warden and not self.warden.spawned and not self.warden.defeated then
        Warden.spawn(p,self)
    end
    self:announce("MUTATOR: "..mut.label,3.2)
    print("[Colossus] mutator -> ",mut.name,"\n")
    return mut.name
end

function Colossus:toggleMusic()
    local on=Atmosphere.toggleMusic(self)
    self:announce(on and "BOSS MUSIC: ON" or "BOSS MUSIC: MUTED",2.5)
    return on
end

-- M9 Kinetic Grapple-Slam: radial deck impact shattering pins/plates/locks, detonating ordnance,
-- launching defenders off the Colossus, and staggering the Iron Warden.
function Colossus:onSlam(p,pos,radius,damage)
    radius=radius or 950
    damage=damage or 110
    if self.stats then self.stats.slams=(self.stats.slams or 0)+1 end
    local hits=Hazards.strikeDefenders(p,self,pos,radius,480,damage*1.4,1350,"slam")
    -- Detonate any volatile ordnance within slam radius.
    for _,ord in ipairs((self.hazards and self.hazards.ordnance) or {}) do
        if not ord.detonated and W.len(add(self:getDeckPoint(ord.off),pos,-1))<=radius then
            Hazards.detonateOrdnance(p,self,ord,"slam",pos)
            hits=hits+1
        end
    end
    -- Crack hull plates within slam radius.
    for _,pl in ipairs((self.hazards and self.hazards.plates) or {}) do
        if not pl.cracked and W.len(add(self:getDeckPoint(pl.off),pos,-1))<=radius then
            Hazards.crackPlate(p,self,pl,"slam",pos)
            hits=hits+1
        end
    end
    -- Shatter leg caps, retaining pins, and open armor covers within slam radius.
    for _,info in pairs(self.tracked) do
        if info.hp and info.hp>0 and W.valid(info.actor) and info.actor.K2_GetActorLocation then
            local ip=W.copy(info.actor:K2_GetActorLocation())
            if W.len(add(ip,pos,-1))<=radius then
                if not info.kind or info.kind=="sys_pin" or info.kind=="sys_cover" or info.kind=="cargo_pin" then
                    self:hit(p,info.actor,damage,"slam",ip,pos,0)
                    hits=hits+1
                end
            end
        end
    end
    if Warden.splash(p,self,pos,radius,damage*1.5,"slam") then
        hits=hits+1
    end
    if hits>0 then
        self:announce(string.format("KINETIC SLAM x%d!",hits),2.4)
    end
    print(string.format("[Colossus] KINETIC SLAM hits=%d\n",hits))
    return hits
end

-- Each leg has two independent sacrificial caps. Both must fail on the same
-- strut to open a boarding window. One window per leg until course reset.
function Colossus:isTarget(actor)
    if not W.valid(actor) then return false end
    if Warden.isActor(self,actor) then return true end
    local id=actor:GetAddress()
    if self.shields and self.shields[id] then return true end
    local part=self.tracked[id]
    return part and part.hp~=nil and part.hp>0 or false
end

function Colossus:hit(p,actor,damage,weapon,point,eye,charge,component)
    if not W.valid(actor) then return false end
    if Warden.isActor(self,actor) then
        return Warden.hit(p,self,actor,damage,weapon,point,eye,charge,component)
    end
    local id=actor:GetAddress()
    if self.shields and self.shields[id] then
        return Crew.hitShield(p,self,actor,damage,weapon,point,eye,charge)
    end
    local part=self.tracked[id]
    if not part or part.hp==nil or part.hp<=0 then return false end
    if part.kind=="garrison" then
        return Crew.damageGarrison(p,self,part.obj,damage,weapon,point,charge)
    elseif part.kind=="cargo_pin" then
        part.hp=math.max(0,part.hp-damage)
        if part.hp==0 then Hazards.dropCargo(p,self,part.obj,weapon) end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="hull_plate" then
        part.hp=math.max(0,part.hp-damage)
        if part.obj then part.obj.hp=part.hp end
        local wp=point or actor:K2_GetActorLocation()
        W.vfx(p,"sparks",wp,0.95)
        W.fxAt(p,"ring",wp,1.1,0.55,"plate_hit")
        if part.hp==0 then Hazards.crackPlate(p,self,part.obj,weapon,wp) end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="ordnance" then
        part.hp=math.max(0,part.hp-damage)
        local wp=point or actor:K2_GetActorLocation()
        if part.hp==0 then Hazards.detonateOrdnance(p,self,part.obj,weapon,wp) end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="boiler_grate" then
        return Boilers.hitGrate(p,self,part,damage,weapon,point,charge)
    elseif part.kind=="sys_pin" or part.kind=="sys_cover" or part.kind=="sys_core" or part.kind=="crown_core" then
        return Dismantle.hit(p,self,part,damage,weapon,point,charge)
    end
    local mult=(weapon=="coil" and (charge or 0)>=0.45) and 1.5 or 1.0
    part.hp=math.max(0,part.hp-damage*mult)
    if part.hp==0 then
        actor:SetActorEnableCollision(false)
        actor:SetActorHiddenInGame(true)
        for _,piece in ipairs(part.shell) do piece:SetActorHiddenInGame(true) end
        part.revision=(part.revision or 0)+1
        local wp=point or actor:K2_GetActorLocation()
        W.vfx(p,"excavate",wp,2.4)
        W.fxAt(p,"impactLarge",wp,0.68,1,"crust_"..part.role)
        local legSpec=Loco.LEGS[part.index]
        local sideSign=(legSpec and legSpec.hip.Y<0) and -1 or 1
        Loco.stagger(self.loco,2.2,-2.4,sideSign*2.8)
        local pair=self.legActors[part.index]
        if pair.ankle.hp==0 and pair.knee.hp==0 then
            if self.loco.kneelTarget==0 or self.boardTime then
                self.boardTime=20
                self:setKneel(true)
            end
            if self.stats then self.stats.legsCrippled=(self.stats.legsCrippled or 0)+1 end
            W.fxAt(p,"horn",wp,0.56,0.9,"cripple")
            W.fxAt(p,"bell",worldAt(self.loco.bellHinge),0.70,0.88,"col_bell_kneel")
            W.fxAt(p,"stoneShake",worldAt(self.loco.hullPos),0.72,0.86,"col_kneel_stone")
            W.fxAt(p,"machineFar",worldAt(self.loco.hullPos),0.76,0.78,"col_kneel_mech")
            self:announce("LEG CRIPPLED — KNEELING 20s",3.6)
        end
    end
    return weapon=="coil" and (charge or 0)>=0.45
end

-- The knee axle follows IK translation but stays level as the bones scissor.
local function kneeFrame(leg)
    local side=leg.spec.hip.Y<0 and -1 or 1
    return Loco.localToWorld(v(0,side*1180,-330),worldAt(leg.kneePos),leg.footRot),leg.footRot
end

function Colossus:toggleKneel()
    self.boardTime=nil
    self.loco.kneelTarget=(self.loco.kneelTarget>0.5) and 0 or 1
    print("[Colossus] kneel target -> ",self.loco.kneelTarget,"\n")
    return self.loco.kneelTarget
end

function Colossus:setKneel(flag)
    Loco.setKneel(self.loco,flag)
end

function Colossus:setMode(mode)
    self.loco.mode=mode
    print("[Colossus] mode -> ",mode,"\n")
end

function Colossus:applyTransforms(teleport)
    local loco=self.loco
    local hp,hr=self:getHullFrame()
    placeWorld(self.hullRoot,hp,hr,teleport)
    local moved=1
    for _,ch in ipairs(self.hullChildren) do
        local wp=Loco.localToWorld(ch.offset,hp,hr)
        local wr=ch.rot and Loco.composeRot(hr,ch.rot) or hr
        placeWorld(ch.actor,wp,wr,teleport)
        moved=moved+1
    end
    for i,legActors in ipairs(self.legActors) do
        local leg=loco.legs[i]
        placeWorld(legActors.upper,worldAt(leg.hipPos),leg.upperRot,teleport)
        placeWorld(legActors.lower,worldAt(leg.kneePos),leg.lowerRot,teleport)
        placeWorld(legActors.foot,worldAt(leg.anklePos),leg.footRot,teleport)
        local kp,kr=kneeFrame(leg)
        local deck=legActors.deck
        deck.rise=not teleport and self.stepDt and self.stepDt>0 and (kp.Z-deck.z)/self.stepDt or 0
        deck.z=kp.Z
        placeWorld(deck.actor,kp,kr,teleport)
        moved=moved+4
    end
    placeWorld(self.bellActor,worldAt(loco.bellHinge),loco.bellRot,teleport)
    moved=moved+1
    self.lastMovingRoots=moved+Boilers.move(self,hp,hr,teleport,placeWorld)+Zone.move(self,hp,hr,teleport,placeWorld)+Hazards.move(self,hp,hr,teleport,placeWorld)
end

function Colossus:reset(cycleConfig)
    if cycleConfig then
        self.configIndex=((self.configIndex or 1)%#CONFIGS)+1
        self.config=CONFIGS[self.configIndex]
        print("[Colossus] modular config: ",self.config.name,"\n")
    end
    local hpScale=(self.config and self.config.hpScale) or 1.0
    self.boardTime=nil
    self.wave=nil
    self.stage="hunt"
    for _,info in pairs(self.tracked) do
        if info.hp~=nil and not info.kind then
            info.hp=math.floor(100*hpScale+0.5)
            info.ripProgress=0
            info.actor:SetActorHiddenInGame(false)
            for _,piece in ipairs(info.shell) do piece:SetActorHiddenInGame(false) end
            info.actor:SetActorEnableCollision(true)
        end
    end
    Boilers.reset(self)
    Hazards.reset(self)
    Crew.resetGarrisons(self)
    Dismantle.reset(self)
    Collapse.reset(self)
    Atmosphere.reset(self)
    Warden.reset(self)
    Loco.reset(self.loco,"stride")
    self:applyMutator(self.mutatorSpec or MUTATORS[1])
    self.bannerText=nil
    self.bannerUntil=0
    self.generation=self.generation+1
    self.time=0
    self.prevHullZ=self.loco.hullPos.Z
    self.hullVelZ=0
    self.footfalls=0
    self.bellTollAt=0
    self.ambientCreakAt=6.0
    self.lastKneelTarget=self.loco.kneelTarget or 0
    if W.resetAudio then W.resetAudio() end
    self:applyTransforms(true)
end

function Colossus:clear()
    Atmosphere.clear(self)
    Warden.clear(self)
    Collapse.clear(self)
    Hazards.clear(self)
    Dismantle.clear(self)
    self.garrisons=nil
    self.shields=nil
    self.furnaceLights=nil
    self.zone3=nil
    self.zone4=nil
    self.boilers=nil
    self.zone=nil
    self.tracked={}
    self.hullChildren={}
    self.legActors={}
    if C.activeMachine==self then C.activeMachine=nil end
end

function Colossus:tick(p,pos,dt,ground,runState)
    self.time=self.time+dt
    self.stepDt=dt
    if self.boardTime then
        self.boardTime=self.boardTime-dt
        if self.boardTime<=0 then
            self.boardTime=nil
            self:setKneel(false)
        end
    end
    -- Stagger concentric dust + coastal spray rings past the 22 m sole, anchored at touchdown.
    local wave=self.wave
    if wave and self.time>=wave.nextAt then
        for i=1,8 do
            local angle=(i+wave.ring*0.5)*math.pi/4
            local radius=1200+(wave.ring-1)*650
            local rp=add(wave.pos,v(radius*math.cos(angle),radius*math.sin(angle),110))
            W.vfx(p,"dustWide",rp,3.2/wave.ring)
            if i%2==0 then W.vfx(p,"steam",add(rp,v(0,0,50)),2.6/wave.ring) end
        end
        wave.nextAt=self.time+0.16
        wave.ring=wave.ring+1
        if wave.ring>2 then self.wave=nil end
    end
    local prevZ=self.loco.hullPos.Z
    local prevBell=self.loco.bellAngle or 0
    local curKneelTarget=self.loco.kneelTarget or 0
    if self.lastKneelTarget~=nil and curKneelTarget~=self.lastKneelTarget then
        local hp=worldAt(self.loco.hullPos)
        W.fxAt(p,"stoneShake",hp,curKneelTarget>0.5 and 0.70 or 0.84,0.84,"col_kneel_shift")
        W.fxAt(p,"machineFar",hp,curKneelTarget>0.5 and 0.74 or 0.88,0.76,"col_kneel_drive")
    end
    self.lastKneelTarget=curKneelTarget
    Loco.step(self.loco,dt,function(rx,ry) return self:sampleSeabed(rx,ry,p) end)
    local curBell=self.loco.bellAngle or 0
    if prevBell*curBell<0 and math.abs(curBell-prevBell)>0.0005 and self.time>=(self.bellTollAt or 0) then
        self.bellTollAt=self.time+6.0
        local bp=worldAt(self.loco.bellHinge)
        W.fxAt(p,"bell",bp,0.72,0.82,"col_bell_toll")
        W.fxAt(p,"ring",bp,0.34,0.42,"col_bell_overtone")
    end
    -- Subtle directional groaning hull steel across alternating superstructure quadrants.
    if self.time>=(self.ambientCreakAt or 6.0) then
        self.ambientCreakAt=self.time+8.5
        local qIdx=(math.floor(self.time/8.5)%3)
        local off=(qIdx==0) and v(3600,0,1600) or ((qIdx==1) and v(-3600,0,1800) or v(0,0,5400))
        local cp=self:getDeckPoint(off)
        if not pos or W.len(add(pos,cp,-1))<24000 then
            local ck=(qIdx==0) and "creak" or ((qIdx==1) and "creak2" or "creak3")
            W.fxAt(p,ck,cp,0.56+qIdx*0.04,0.56,"col_hull_groan")
        end
    end
    self.hullVelZ=dt>1e-4 and (self.loco.hullPos.Z-prevZ)/dt or 0
    self.prevHullZ=self.loco.hullPos.Z
    self:applyTransforms(false)

    Boilers.tick(self,p,pos,dt,runState)
    Hazards.tick(self,p,pos,dt,runState)
    Dismantle.tick(self,p,dt)
    Atmosphere.tick(p,self,pos,dt)
    Warden.tick(p,self,pos,dt)
    Collapse.tick(p,self,pos,ground,dt,runState)
    -- Footfall VFX & attenuated deep coastal bass impacts + bay water splash.
    for _,ev in ipairs(self.loco.events) do
        if ev.kind=="footfall" then
            self.footfalls=self.footfalls+1
            local wp=worldAt(ev.pos)
            self.wave={pos=wp,nextAt=self.time+0.10,ring=1}
            Hazards.onFootfall(p,self,wp,pos,runState)
            W.vfx(p,"dustWide",add(wp,v(0,0,110)),4.8)
            W.vfx(p,"steam",add(wp,v(0,0,150)),3.6)
            W.vfx(p,"excavate",add(wp,v(0,0,70)),3.4)
            W.fxAt(p,"mechStep",wp,0.68,0.95,"col_step_"..ev.leg)
            W.fxAt(p,"waterSplash",wp,0.75,0.82,"col_splash_"..ev.leg)
            W.fxAt(p,"impactLarge",wp,0.52,0.85,"col_impact_"..ev.leg)
            W.fxAt(p,"thunder",wp,0.82,0.72,"col_thunder_"..ev.leg)
            local creakKey=(self.footfalls%3==0) and "creak2" or ((self.footfalls%3==1) and "creak3" or "creak")
            W.fxAt(p,creakKey,add(wp,v(0,0,3500)),0.58,0.68,"col_creak_"..ev.leg)
            if self.footfalls%4==0 then
                local hornKey=(self.footfalls%8==0) and "foghorn2" or "foghorn"
                W.fxAt(p,hornKey,worldAt(self.loco.hullPos),0.74,0.90,"col_horn")
            end
            if runState and pos then
                local dist=W.len(add(pos,wp,-1))
                if dist<25000 then
                    local shake=(1-dist/25000)*3.8
                    runState.dip=math.max(runState.dip or 0,shake)
                end
            end
        end
    end
end

function C.build(p,f)
    local loco=Loco.new(Loco.WAYPOINTS,C.origin)
    local self=setmetatable({
        origin=C.origin,
        loco=loco,
        configIndex=1,
        config=CONFIGS[1],
        mutatorIndex=1,
        mutatorSpec=MUTATORS[1],
        mutator="none",
        damageDealtMult=1.0,
        damageTakenMult=1.0,
        gravityScale=1.0,
        stage="hunt",
        tracked={},
        hullChildren={},
        legActors={},
        bedCache={},
        attachMode="actor", -- native K2_AttachToActor hierarchy; verified live in colossusLoco!
        generation=1,
        time=0,
        prevHullZ=loco.hullPos.Z,
        hullVelZ=0,
        footfalls=0,
        lastMovingRoots=0,
        spawnedActors=0,
        proxyCount=0,
    },Colossus)
    f.machine=self
    C.activeMachine=self

    local function keep(a)
        f.actors[#f.actors+1]=a
        return a
    end

    local boundSlots=0
    local function spawnPart(key,pos,rot,proxySize,proxyMat,solid)
        local isSolid=solid~=false
        local cls=loadedClasses[key]
        if cls and p.GetWorld then
            local ok,a=pcall(function() return p:GetWorld():SpawnActor(cls,pos,rot or {}) end)
            if ok and W.valid(a) then
                local c=a.StaticMeshComponent
                if W.valid(c) then
                    if c.SetMobility then c:SetMobility(2) end
                    if isSolid then
                        if c.SetCollisionProfileName then c:SetCollisionProfileName(FName("BlockAllDynamic"),true) end
                        if c.SetCollisionEnabled then c:SetCollisionEnabled(3) end
                    else
                        if c.SetCollisionEnabled then c:SetCollisionEnabled(0) end
                        if a.SetActorEnableCollision then a:SetActorEnableCollision(false) end
                    end
                    if c.SetGenerateOverlapEvents then c:SetGenerateOverlapEvents(false) end
                end
                boundSlots=boundSlots+applySlotMaterials(a)
                return keep(a)
            end
        end
        self.proxyCount=self.proxyCount+1
        return keep(W.box(p,pos,proxySize or v(1000,1000,1000),proxyMat or "concrete",isSolid,false,rot))
    end
    self.spawnPart=spawnPart

    local hp,hr=self:getHullFrame()

    -- 1. Midship Hull Root (BP_Colossus_HullBay, 44 x 68 x 28 m, roof Z=0)
    self.hullRoot=spawnPart("hull",hp,hr,v(4400,6800,2800),"deck")
    self:registerActor(self.hullRoot,"hull",false,v(0,0,0))

    -- 2. Attached Superstructure (Fore/Aft Hull Bays = 132 m deck, 4 Rib Arches, Crown Cathedral, 8 Chain/Pipes)
    local hullSpecs={
        {key="hull",off=v( 4400,0,0),role="hull_fore",ps=v(4400,6800,2800),mat="deck"},
        {key="hull",off=v(-4400,0,0),role="hull_aft", ps=v(4400,6800,2800),mat="deck"},
        {key="arch",off=v( 5600,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="arch",off=v( 2200,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="arch",off=v(-2200,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="arch",off=v(-5600,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="crown",off=v(-400,0,0),role="crown",    ps=v(4600,4200,5200),mat="concrete",sc=v(1.05,1.05,1.22)},
    }
    for _,hs in ipairs(hullSpecs) do
        local wp=Loco.localToWorld(hs.off,hp,hr)
        local a=spawnPart(hs.key,wp,hr,hs.ps,hs.mat)
        self:attachToHull(a,hs.off,nil,hs.sc)
        self:registerActor(a,hs.role,true,hs.off)
    end

    for _,cx in ipairs({-5000,-1800,1800,5000}) do
        local scZ=(math.abs(cx)>3000) and 0.78 or 1.08
        for _,cy in ipairs({-2850,2850}) do
            local off=v(cx,cy,-1800)
            local localRot={Pitch=0,Yaw=0,Roll=cy<0 and 6 or -6}
            local wp=Loco.localToWorld(off,hp,hr)
            local a=spawnPart("chain",wp,Loco.composeRot(hr,localRot),v(400,400,3600),"iron")
            self:attachToHull(a,off,localRot,v(1,1,scZ))
            self:registerActor(a,"chain",true,off,localRot)
        end
    end

    -- 3. 7 Warm Furnace Interior & Underbelly Lights (rich forge bounce, zero whiteout!)
    local lampSpecs={
        {off=v( 4000,-2400,-900),col=WARM_FURNACE,rad=6200,int=18500},
        {off=v( 4000, 2400,-900),col=WARM_FURNACE,rad=6200,int=18500},
        {off=v(    0,-2400,-900),col=WARM_FURNACE,rad=6200,int=19500},
        {off=v(    0, 2400,-900),col=WARM_FURNACE,rad=6200,int=19500},
        {off=v(-400,     0,2400),col=WARM_FURNACE,rad=7400,int=19500},
        {off=v(    0,    0,-2400),col=WARM_FURNACE,rad=5800,int=16500},
        {off=v( 4400,    0, 650),col=COOL_SLIT,   rad=4800,int=10500},
    }
    self.furnaceLights={}
    for _,ls in ipairs(lampSpecs) do
        local wp=Loco.localToWorld(ls.off,hp,hr)
        local l=keep(W.lamp(p,wp,ls.col,ls.rad,ls.int))
        self:attachToHull(l,ls.off,nil)
        self.furnaceLights[#self.furnaceLights+1]={actor=l,baseInt=ls.int,warm=ls.col==WARM_FURNACE}
    end

    -- 4. 4 Articulated Legs (12 actors updated directly by 2-bone IK)
    for i,leg in ipairs(loco.legs) do
        local upper=spawnPart("upper",worldAt(leg.hipPos),leg.upperRot,v(1200,1400,4600),"iron")
        local lower=spawnPart("lower",worldAt(leg.kneePos),leg.lowerRot,v(1100,1100,4400),"concrete")
        local foot=spawnPart("foot",worldAt(leg.anklePos),leg.footRot,v(1800,2200,600),"iron")
        self:registerActor(upper,"leg_upper_"..leg.id,false)
        self:registerActor(lower,"leg_lower_"..leg.id,false)
        self:registerActor(foot,"leg_foot_"..leg.id,false)
        self.legActors[i]={upper=upper,lower=lower,foot=foot}
    end

    -- Keep native child transforms for the caps and hull galleries. Only
    -- the four level knee landings require additional per-frame moves.
    for i,leg in ipairs(loco.legs) do
        local parts=self.legActors[i]
        local side=leg.spec.hip.Y<0 and -1 or 1
        local kp,kr=kneeFrame(leg)
        local landing=keep(W.box(p,kp,v(1650,1350,95),"grate",true,false,kr))
        self:registerActor(landing,"landing_"..leg.id,false)
        parts.deck=self.tracked[landing:GetAddress()]
        parts.deck.z=kp.Z
        local function cap(name,parent,origin,offset)
            local pos=Loco.localToWorld(offset,origin,kr)
            local rot={Pitch=0,Yaw=kr.Yaw,Roll=90}
            local a=keep(W.box(p,pos,v(520,520,240),"rust1",true,true,rot))
            a:K2_AttachToActor(parent,FName("None"),1,1,1,false)
            self:registerActor(a,name.."_"..leg.id,false)
            local info=self.tracked[a:GetAddress()]
            info.index=i
            info.hp=100
            -- Broken, offset mineral jaws around a narrow furnace-crack seam. Decorative
            -- only, so the whole face resolves to a single weapon trace owner.
            info.shell={}
            local function shard(x,z,w,h,angle,mat)
                local wp=Loco.localToWorld(v(x,side*134,z),pos,kr)
                local piece=keep(W.box(p,wp,v(w,58,h),mat,false,false,{Pitch=angle,Yaw=kr.Yaw,Roll=0}))
                piece:K2_AttachToActor(a,FName("None"),1,1,1,false)
                info.shell[#info.shell+1]=piece
            end
            shard(-18,137,383,165,11,"cementMoss")
            shard(24,-128,365,182,-8,"cementDark")
            shard(0,0,210,20,4,"amber")
            parts[name]=info
        end
        cap("ankle",parts.foot,worldAt(leg.anklePos),v(0,side*1160,-280))
        cap("knee",landing,kp,v(0,-side*300,350))
        for tier,off in ipairs({
            v(leg.spec.hip.X,side*4920,-2180),
            v(leg.spec.hip.X-leg.spec.bend*900,side*3880,-990),
        }) do
            local gallery=keep(W.box(p,Loco.localToWorld(off,hp,hr),v(1580,1300,100),"grate",true,false,hr))
            self:attachToHull(gallery,off)
            self:registerActor(gallery,"gallery_"..leg.id.."_"..tier,true,off)
        end
    end

    -- 5. Swinging Bell-Pendulum under midship keel
    self.bellActor=spawnPart("bell",worldAt(loco.bellHinge),loco.bellRot,v(1600,1600,2600),"iron")
    self:registerActor(self.bellActor,"bell",false)
    local function linked(parent,origin,rot,off,size,mat,role,tilt,cyl)
        local pos=Loco.localToWorld(off,origin,rot)
        local r=tilt and Loco.composeRot(rot,tilt) or rot
        local isCyl=cyl or (mat=="cable" and size.Z>size.X*2 and size.Z>size.Y*2)
        local a=keep(W.box(p,pos,size,mat,role~=nil,isCyl,r))
        -- Reapply after W.box enables mobility. Spawn rotation alone left gaps at ramp toes in game.
        if tilt then placeWorld(a,pos,r,true) end
        a:K2_AttachToActor(parent,FName("None"),1,1,1,false)
        if role then self:registerActor(a,role,parent==self.hullRoot,off,tilt) end
        return a,pos,r
    end
    local function fixed(...)
        return linked(self.hullRoot,hp,hr,...)
    end
    Zone.build(self,p,keep,fixed,linked)
    Boilers.build(self,p,keep,fixed,linked)
    require("colossus_zone3").build(self,p,keep,fixed)
    require("colossus_zone4").build(self,p,keep,fixed)
    Hazards.build(self,p,keep,fixed)
    Crew.buildGarrisons(self,p,fixed)
    Dismantle.build(self,p,fixed)
    Collapse.build(self,p,keep)
    Atmosphere.build(self)
    Warden.build(self)

    self.spawnedActors=#f.actors
    self:applyTransforms(true)
    print(string.format("[Colossus] spawned actors=%d movingRoots=%d proxies=%d boundSlots=%d attachMode=%s\n",
        #f.actors,self.lastMovingRoots,self.proxyCount,boundSlots,self.attachMode))
end

function C.crewStart(p,st) Crew.start(p,st,C.activeMachine) end
function C.crewStop(st) Crew.stop(st) end
function C.crewKill(p,st,e,pos) Crew.kill(p,st,e,pos) end
function C.crewTick(p,st,dt,pos,spawnFn,destroyFn) Crew.tick(p,st,dt,pos,spawnFn,destroyFn) end
function C.crewDrive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
    return Crew.drive(p,st,e,ep,pos,dir,dist,ground,detour,damage)
end

function C.recover(p,f,pos,ground,dt,attached)
    -- Return player to last safe spot or beach spawn if falling deep under the bay.
    return pos.Z<C.origin.Z-1200 or coast.recover(p,f,pos,ground,dt,attached)
end

return C
