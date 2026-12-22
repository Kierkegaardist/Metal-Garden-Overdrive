-- Overdrive: The Colossus (M3 Walking Mausoleum Scale Proof & Locomotion Architecture).
-- 168 m tall x 164 m long x 108 m beam quadrupedal mechanical super-giant striding across
-- the surveyed Breakwater horseshoe bay (722 m loop, flat seabed rel Z = -309.2 cm).
local W=require("world")
local coast=require("spillway")
local Boilers=require("colossus_zone2")
local Shafts=require("colossus_shafts")
local Zone=require("colossus_zone1")
local Hazards=require("colossus_hazards")
local Crew=require("colossus_crew")
local Dismantle=require("colossus_dismantle")
local Collapse=require("colossus_collapse")
local Fall=require("colossus_fall")
local Anchor=require("colossus_anchor")
local Skin=require("colossus_skin")
local Atmosphere=require("colossus_atmosphere")
local Warden=require("colossus_warden")
local Boss=require("colossus_boss")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local Lantern=require("colossus_lantern")
local Power=require("colossus_power")
local Shake=require("colossus_shake")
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
    hullShafts="BP_Colossus_HullShafts",
    keelCross="BP_Colossus_KeelCross",
    keelStair="BP_Colossus_KeelStair",
    hopperDeck="BP_Colossus_HopperDeck",
    flap="BP_Colossus_ShaftFlap",
    craneArch="BP_Colossus_CraneArch",
    arch="BP_Colossus_RibArch",
    crown="BP_Colossus_CathedralCrown",
    shutter="BP_Colossus_CrownShutter",
    vessel="BP_Colossus_CrownCore",
    bell="BP_Colossus_BellPendulum",
    chain="BP_Colossus_ChainPipe",
    tower="BP_Colossus_CitadelTower",
    belfry="BP_Colossus_SummitBelfry",
    LockPlate="BP_Colossus_LockPlate",
    SteamDoor="BP_Colossus_SteamDoor",
    RamBelt="BP_Colossus_RamBelt",
    JibSeat="BP_Colossus_JibSeat",
    CatchBand="BP_Colossus_CatchBand",
    StrikeDogs="BP_Colossus_StrikeDogs",
    GlassTooth="BP_Colossus_GlassTooth",
    lens="BP_Colossus_HarborLens",
    flywheel="BP_Colossus_Flywheel",
    gantry="BP_Colossus_BoilerGantry",
    prow="BP_Colossus_Prow",
    grab="BP_Colossus_DredgeGrab",
    jaw="BP_Colossus_GrabJaw",
    stern="BP_Colossus_Stern",
    fan="BP_Colossus_ExhaustFan",
    hip="BP_Colossus_HipSponson",
    kneeDeck="BP_Colossus_KneeDeck",
    bridgeMesh="BP_Colossus_CatwalkBridge",
    hoistMesh="BP_Colossus_HoistCar",
    oreChute="BP_Colossus_OreChute",
    craneGantry="BP_Colossus_CraneGantry",
    sniperTower="BP_Colossus_SniperTower",
    terraceFrame="BP_Colossus_TerraceFrame",
    riotShield="BP_Colossus_RiotShield",
    legLock="BP_Colossus_LegLock",
    sweep="BP_Colossus_SweepArm",
    frame="BP_Colossus_DrumCradle",
    fuse="BP_Colossus_ShearPin",
    bottle="BP_Colossus_FuelBottle",
    leaf="BP_Colossus_SounderLeaf",
    hatch="BP_Colossus_ServiceHatch",
    drum="BP_Colossus_Accumulator",
    dressFore="BP_Fx_DressFore",
    dressMid="BP_Fx_DressMid",
    dressAft="BP_Fx_DressAft",
    dressCrown="BP_Fx_DressCrown",
    dressKeel="BP_Fx_DressKeel",
    dressKnee="BP_Fx_DressKnee",
    dressBridge="BP_Fx_DressBridge",
    dressHoist="BP_Fx_DressHoist",
    dressPit="BP_Fx_DressPit",
}
local SLOT_MATERIALS={
    Concrete="MI_Cement_06",
    CementWeathered="MI_Cement_71",
    CementDark="MI_Cement_127",
    CementMoss="MI_Cement+Moss_01",
    CementRust="MI_Cement_143",
    DarkIron="MI_Metal_18",
    RustedIron="MI_MetalRusted_01",
    DeckSteel="MI_Metal_Floor_01",
    GrateSteel="MI_Metal_Floor_02",
    SupportSteel="MI_Metal_29",
    OxideTrim="MI_RustedMetal_05",
    CatchPaint="MI_Metal_Yellow_01",
    RamPaint="MI_IndustrialStripes_01",
    FurnaceEmber="MI_Emissive_Orange",
}
-- Painted marks lie flat on a deck. Everything else that is drawn is solid.
local WAYS={hullShafts=true,keelCross=true,keelStair=true,hopperDeck=true,flap=true,bridgeMesh=true,hoistMesh=true,oreChute=true}
local PAINT={oxide=true,stripes=true,amber=true}
local WARM_FURNACE={R=1.0,G=0.38,B=0.08,A=1}
local WORK_SODIUM={R=1.0,G=0.34,B=0.03,A=1}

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
local fxClasses={}
local skinMats={}
local loadedMaterials={}
local bayMaps,bayMats={},{}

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
    for _,kind in ipairs(Fx.NAMES) do
        local name="BP_Fx_"..kind
        local cls=lookupAsset(FOLDER..name.."."..name.."_C",true)
        fxClasses[kind]=cls
        if cls then W.pin(cls) end
    end
    for _,kind in ipairs(Skin.NAMES) do
        local path=FOLDER.."M_Fx_"..kind..".M_Fx_"..kind
        local mat=lookupAsset(path,true)
        if not W.valid(mat) and LoadAsset then pcall(function() mat=LoadAsset(path) end) end
        skinMats[kind]=W.valid(mat) and mat or nil
        if skinMats[kind] then W.pin(mat) end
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
    for _,key in ipairs({"T_Cast_D","T_Plate_D","T_Cuff_D","T_Walk_D","T_Tide_D",
                         "T_Belt_D","T_Thigh_D","T_Shin_D","T_Bronze_D","T_Visor_D","T_Lichen_D",
                         "T_Summit_D","T_Stair_D","T_Shutter_D","T_Plate_N","T_Plate_R"}) do
        local tex=lookupAsset(FOLDER..key.."."..key,true)
        if not W.valid(tex) and LoadAsset then
            pcall(function() tex=LoadAsset(FOLDER..key.."."..key) end)
        end
        bayMaps[key]=W.valid(tex) and tex or nil
        if bayMaps[key] then W.pin(tex) end
    end
    for slot,h in pairs(Skin.HULL) do
        if h.tex then
            local tex=StaticFindObject("/Game/CustomContent/Assets/Textures/"..h.tex.."."..h.tex)
            bayMaps[slot]=W.valid(tex) and tex or nil
            if bayMaps[slot] then W.pin(tex) end
        end
    end
    W.flushPins()
    Warden.preload()
    s.colossusAssets={ready=ready,missing=missing}
    print(string.format("[Colossus] preloaded %d/%d Blueprints (missing=%d)\n",ready,ready+missing,missing))
end

local coastalSlots=0
local shellMaps={hull="T_Belt_D",hip="T_Belt_D",prow="T_Belt_D",stern="T_Belt_D",
                 upper="T_Thigh_D",lower="T_Shin_D"}
local function bindBayMap(c,i,slot,map,size)
    if not W.valid(bayMaps[map]) then return end
    local id=slot..map..(size and string.format("_%.1f_%.1f_%.1f",size.X,size.Y,size.Z) or "")
    local mid=bayMats[id]
    if W.valid(mid) then c:SetMaterial(i,mid) return mid end
    mid=Skin.hull(c,i,slot,map,skinMats,bayMaps,size)
    if mid then bayMats[id]=mid return mid end
    if W.valid(loadedMaterials[slot]) then
        mid=c:CreateDynamicMaterialInstance(i,loadedMaterials[slot],FName("None"))
        if W.valid(mid) then
            mid:SetTextureParameterValue(FName("Albedo"),bayMaps[map])
            mid:SetScalarParameterValue(FName("Tiling"),1)
            bayMats[id]=mid
            print("[Colossus] bay layer ",id,"\n")
        end
    end
    return mid
end

-- Keep the existing collision slabs. The cube top spans one UV square.
local function dressCitadelSlab(actor,role)
    local c=actor.StaticMeshComponent
    local size=actor.GetActorScale3D and actor:GetActorScale3D()
    if role=="summit" then
        bindBayMap(c,0,"Concrete","T_Summit_D",size)
    elseif role:find("^z4_flight") then
        bindBayMap(c,0,"DeckSteel","T_Stair_D",size)
    elseif role:find("^z4_bridge") or role:find("^z4_pad") or role:find("^z4_entry") then
        bindBayMap(c,0,"DeckSteel","T_Walk_D",size)
    elseif role:find("^z4_rail") then
        bindBayMap(c,0,"DarkIron","T_Plate_D",size)
    end
end

-- Ordered from the steady pilot glass to the last pressure ring.
local dialOrder={SightGlass=0,DialOuter=1,DialMiddle=2,DialInner=3}
local function applySlotMaterials(actor,key,m)
    if not W.valid(actor) or not actor.StaticMeshComponent then return 0 end
    local c=actor.StaticMeshComponent
    if not c.SetMaterial then return 0 end
    -- Resolve the imported material itself. UE4SS slot-name wrappers vary
    -- between builds and a mixed kit needs both shader families on one mesh.
    local bound=0
    for i=0,c:GetNumMaterials()-1 do
        local mat=c:GetMaterial(i)
        if W.valid(mat) then
            local name=mat:GetFName():ToString()
            local cooked=name:sub(1,6)=="M_Bay_"
            local slot=cooked and name:sub(7) or name
            local map
            if key=="prow" and dialOrder[slot] then
                m.dial=m.dial or {component=c,slots={}}
                m.dial.slots[dialOrder[slot]]=i
            elseif key=="sweep" and dialOrder[slot] then
                m.sweepSlots=m.sweepSlots or {}
                m.sweepSlots[dialOrder[slot]]=i
            elseif key=="legLock" and dialOrder[slot] then
                m.lockSlots=m.lockSlots or {}
                m.lockSlots[dialOrder[slot]]=i
            elseif slot=="GrateSteel" and (key=="LockPlate" or key=="SteamDoor") then
                map="T_Walk_D"
                slot="DeckSteel"
            elseif slot=="GrateSteel" and (key=="CatchBand" or key=="RamBelt") then
                name=key=="CatchBand" and "CatchPaint" or "RamPaint"
            elseif slot=="GrabNickel" and key=="StrikeDogs" then
                name="CatchPaint"
            elseif slot=="GrabNickel" and key=="GlassTooth" then
                map="T_Cast_D"
                slot="Concrete"
            elseif slot=="GrabNickel" then
                map="T_Cast_D"
                slot="SupportSteel"
            elseif slot=="ShutterPlate" then
                map="T_Shutter_D"
                slot="DeckSteel"
            elseif slot=="DryCast" then
                map="T_Cast_D"
                slot="CementWeathered"
            elseif slot=="CementMoss" then
                map="T_Lichen_D"
                slot="Concrete"
            elseif key=="tower" and slot=="CementWeathered" then
                map="T_Visor_D"
            elseif slot=="BellBronze" then
                map="T_Bronze_D"
                slot="Concrete"
            elseif key=="foot" and (slot=="Concrete" or slot=="CementDark") then
                map="T_Tide_D"
            elseif key=="lower" and slot=="CementRust" then
                map="T_Cuff_D"
                slot="Concrete"
            elseif key=="bridgeMesh" and slot=="GrateSteel" then
                map="T_Walk_D"
                slot="DeckSteel"
            elseif (key=="prow" or key=="stern") and slot=="CementDark" then
                -- The forefoot under bow and stern is plated for the ice and the mud.
                map="T_Plate_D"
                slot="SupportSteel"
            elseif cooked then
                local plate=slot=="DarkIron" or slot=="SupportSteel" or slot=="DeckSteel"
                map=plate and "T_Plate_D" or shellMaps[key] or "T_Cast_D"
            end
            -- Bare iron and rust keep the game's own texture under the ship's finish.
            if not map and W.valid(skinMats.Hull) and W.valid(bayMaps[name]) then map,slot=name,name end
            if map and W.valid(bayMaps[map]) and W.valid(loadedMaterials[slot]) then
                local mid=bindBayMap(c,i,slot,map)
                if W.valid(mid) then
                    coastalSlots=coastalSlots+1
                    bound=bound+1
                end
            elseif W.valid(loadedMaterials[name]) then
                -- Pale ochre enamel stays readable in the shadow of the bell
                -- and jib. Keep the paint non-emissive and local to the fitting.
                local paint=loadedMaterials[name]
                if key=="StrikeDogs" or (key=="RamBelt" and name=="RamPaint") then
                    local mid=c:CreateDynamicMaterialInstance(i,paint,FName("None"))
                    if W.valid(mid) then
                        mid:SetVectorParameterValue(FName("Color Tint"),{R=4,G=3.65,B=2.6,A=1})
                        paint=mid
                    end
                elseif name=="CatchPaint" and WAYS[key] then
                    -- Worn ochre, one shared material: this colour only ever marks a way through.
                    if not W.valid(m.wayPaint) then
                        m.wayPaint=c:CreateDynamicMaterialInstance(i,paint,FName("None"))
                        if W.valid(m.wayPaint) then m.wayPaint:SetVectorParameterValue(FName("Color Tint"),{R=.92,G=.50,B=.11,A=1}) end
                    end
                    if W.valid(m.wayPaint) then paint=m.wayPaint end
                end
                if not (name=="FurnaceEmber" and Power.bind(m,actor,c,i,key,paint)) then c:SetMaterial(i,paint) end
                bound=bound+1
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

-- Armoured leaves rotate around the sounder's inclined axle. Only
-- the glass is masked. Charge rings and the hit volume stay exposed.
local function shutterPose(m,b,reset)
    if not m.leaves then return end
    local hit=b and b.eyeRecoil
    local age=hit and m.time-hit.at or 1
    local blink=0
    if age>=0 and age<0.44 then
        local u=math.max(0,math.min(1,age<0.10 and age/0.1 or (0.44-age)/0.28))
        blink=(0.45+0.55*hit.strength)*u*u*(3-2*u)
    end
    for _,leaf in ipairs(m.leaves) do
        local angle=78-76*blink
        if not reset and b and b.eyeBlinded then
            leaf.brokeAt=leaf.brokeAt or m.time
            local t=m.time-leaf.brokeAt
            local target=leaf.sign==1 and 13 or 48
            angle=target+(78-target)*math.exp(-5*t)*math.cos(9*t)
        else
            leaf.brokeAt=nil
        end
        if reset then angle=78 end
        if angle~=leaf.angle and W.valid(leaf.actor) then
            leaf.angle=angle
            local rot=Loco.composeRot(leaf.rest,{Pitch=angle,Yaw=0,Roll=0})
            leaf.actor.StaticMeshComponent:K2_SetRelativeRotation(rot,false,{},true)
        end
    end
end

function Colossus:showSweep(cr,level)
    if not self.sweepSlots or cr.level==level or not W.valid(cr.actor) then return end
    for ring,index in pairs(self.sweepSlots) do
        local mat=loadedMaterials[ring<=level and "FurnaceEmber" or "DarkIron"]
        if W.valid(mat) then cr.actor.StaticMeshComponent:SetMaterial(index,mat) end
    end
    cr.level=level
end

-- The stock ember is a hundred times white and clips to a flat disc. Tint our
-- own copies so the rings stay amber and the glass brightens as it focuses.
local function ember(d,name)
    d.tint=d.tint or {}
    local mid=d.tint[name]
    if W.valid(mid) then return mid end
    local base=loadedMaterials.FurnaceEmber
    if W.valid(base) and d.component.CreateDynamicMaterialInstance then
        mid=d.component:CreateDynamicMaterialInstance(d.slots[0],base,FName("None"))
    end
    if W.valid(mid) then d.tint[name]=mid return mid end
    return base
end
local function tint(mid,k)
    if W.valid(mid) and mid.SetVectorParameterValue then
        mid:SetVectorParameterValue(FName("Color Tint"),{R=k,G=0.36*k,B=0.09*k,A=1})
    end
end
function Colossus:showDial(level,heat)
    local d=self.dial
    if not d or not W.valid(d.component) then return end
    if level~=d.level then
        d.level=level
        local lit,glass=ember(d,"ring"),ember(d,"glass")
        tint(lit,7)
        for ring,index in pairs(d.slots) do
            local mat=ring==0 and glass or ring<=level and lit or loadedMaterials.DarkIron
            if W.valid(mat) then d.component:SetMaterial(index,mat) end
        end
        d.heat=nil
    end
    -- Out for good: a black socket, not a dim lamp.
    local k=level<0 and 0.004 or 0.6+26*math.min(1.2,heat or 0.2)^2
    if not d.heat or math.abs(k-d.heat)>0.04*d.heat then
        d.heat=k
        tint(ember(d,"glass"),k)
    end
end

-- Each lock owns its material overrides. Update only on a pressure change,
-- never once per frame or on neighbouring legs that share the same mesh.
local function showPressure(m,part)
    if not m.lockSlots or not W.valid(part.actor) then return end
    local level=math.ceil(3*part.hp/part.maxHp)
    if part.pressure==level then return end
    local c=part.actor.StaticMeshComponent
    if not W.valid(c) then return end
    for row,index in pairs(m.lockSlots) do
        local mat=loadedMaterials[row<=level and "FurnaceEmber" or "DarkIron"]
        if W.valid(mat) then c:SetMaterial(index,mat) end
    end
    part.pressure=level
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

-- World velocity of the material point under the boots, including
-- rotation about the hull centre. Only the rigid deck shares this frame.
function Colossus:deckVelocity(actor,pos)
    local dt=self.stepDt
    if not self.lastDeckOrigin or not dt or dt<0.001 or dt>0.1 then return end
    local info=self.tracked[actor:GetAddress()]
    if not info or not (info.isHullChild or info.role=="hull") then return end
    local q=Loco.worldToLocal(pos,self:getHullFrame())
    local prev=Loco.localToWorld(q,self.lastDeckOrigin,self.lastDeckRot)
    local delta=add(pos,prev,-1)
    if W.len(delta)>dt*2100 then return end
    return v(delta.X/dt,delta.Y/dt,delta.Z/dt)
end

function Colossus:announce(text,duration)
    self.bannerText=text
    self.bannerUntil=(self.time or 0)+(duration or 3.5)
end

-- Crisp tactile hit-confirmation chime + live target HP readout for every damaging blow.
function Colossus:feedbackHit(p,wp,label,hp,maxHp,heavy)
    W.fx(p,"ring",heavy and 1.28 or 1.68,heavy and 0.44 or 0.30,"col_hit_tick",0.05)
    if heavy and self.lastRunState then
        self.lastRunState.dip=math.max(self.lastRunState.dip or 0,1.6)
    end
    if label then
        if hp and maxHp and maxHp>0 then
            local pct=math.floor(math.max(0,math.min(1,hp/maxHp))*100+0.5)
            self.targetText=string.format("%s %d%%",label,pct)
        else
            self.targetText=label
        end
        self.targetUntil=(self.time or 0)+2.5
    end
end

-- Momentum Siphon: breaking weakpoints, covers, pins, or systems restores health to reward aggression.
function Colossus:rewardSiphon(p,amount,reason)
    local tools=p and p.BP_PlayerTools
    if tools and tools["Current Player Health"] then
        local cur=tools["Current Player Health"]
        if cur>0 and cur<100 then
            tools["Current Player Health"]=math.min(100,cur+(amount or 15))
        end
    end
    W.fx(p,"reward",1.08,0.42,"col_siphon_"..(reason or "hit"),0.25)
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

-- Impervious: The Scrape only walks the bay. Nothing on it can be hurt and
-- nothing on it attacks; you watch it, climb it and ride it.
local TOUR_BANNER="THE SCRAPE (IMPERVIOUS) — CLIMB ABOARD AND RIDE. K TO MAKE IT KNEEL."
function Colossus:openingBanner()
    return self.impervious and TOUR_BANNER or "THE SCRAPE — BREAK 2 LOCKS ON A LEG TO KNEEL, OR GRAPPLE UNDERBELLY!"
end

function Colossus:setImpervious(flag)
    self.impervious=flag==true
    self.bannerText=self:openingBanner()
    self.bannerUntil=(self.time or 0)+6.5
end

function Colossus:cycleMutator(p)
    self.mutatorIndex=((self.mutatorIndex or 1)%#MUTATORS)+1
    local mut=MUTATORS[self.mutatorIndex]
    self:applyMutator(mut)
    if mut.name=="tempest" then
        Atmosphere.triggerLightning(p,self)
    elseif mut.name=="titan" and not self.impervious and self.warden and not self.warden.spawned and not self.warden.defeated then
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

-- Summit Great Bell Resonance: shooting the hanging bronze bell (or slamming on the summit dais)
-- sends a shockwave across the sanctuary, launching defenders, staggering the Colossus, and
-- fracturing the exposed Crown Core for heavy bonus damage (8s cooldown).
function Colossus:ringSummitBell(p,wp,source)
    local now=self.time or 0
    if now<(self.summitBellAt or 0) then
        local rem=math.ceil((self.summitBellAt or 0)-now)
        self:feedbackHit(p,wp,string.format("SUMMIT BELL RECOVERING (%ds)",rem),nil,nil,false)
        return false
    end
    self.summitBellAt=now+8.0
    local daisWp=self:getDeckPoint(v(-400,-700,6850))
    local bellWp=wp or self:getDeckPoint(v(-400,-700,8250))
    W.vfx(p,"sparks",bellWp,2.4)
    W.vfx(p,"dustWide",daisWp,3.2)
    -- High and short, with no countdown. The keel bell is the low one.
    W.fxAt(p,"ring",bellWp,1.32,0.95,"summit_bell_toll")
    W.fxAt(p,"bell",bellWp,1.45,0.55,"summit_bell_overtone")
    if self.lastRunState then
        self.lastRunState.dip=math.max(self.lastRunState.dip or 0,3.2)
    end
    Loco.stagger(self.loco,2.2,-2.5,2.5)
    local stunned=Hazards.strikeDefenders(p,self,daisWp,2200,1200,180,1600,"summit_bell")
    if self.stats then self.stats.bellTolls=(self.stats.bellTolls or 0)+1 end
    local dm=self.dismantle
    if dm and dm.crownExposed and dm.crownCore and not dm.crownCore.destroyed and dm.crownCore.info then
        self.zone4.coreKick=now
        Dismantle.hit(p,self,dm.crownCore.info,75*((self.damageDealtMult) or 1.0),"bell",self:getDeckPoint(dm.crownCore.off),0)
        self:announce("SUMMIT BELL TOLLED — CROWN CORE SHAKEN!",3.6)
    else
        self:announce(string.format("SUMMIT BELL TOLLED — SUMMIT SHOCKWAVE (%d HIT)!",stunned),3.2)
    end
    self:rewardSiphon(p,15,"summit_bell")
    print(string.format("[Colossus] SUMMIT BELL tolled via %s (defenders=%d)\n",source or "weapon",stunned))
    return true
end

-- M9 Kinetic Grapple-Slam: radial deck impact shattering pins/plates/locks, detonating ordnance,
-- launching defenders off the Colossus, and staggering the Iron Warden.
function Colossus:onSlam(p,pos,radius,damage)
    if self.impervious then return 0 end
    radius=radius or 950
    damage=damage or 110
    if self.stats then self.stats.slams=(self.stats.slams or 0)+1 end
    local hits=Hazards.strikeDefenders(p,self,pos,radius,480,damage*1.4,1350,"slam")
    -- Slamming on the Summit Sanctuary dais tolls the hanging Great Bell!
    if pos and W.len(add(self:getDeckPoint(v(-400,-700,6850)),pos,-1))<=1800 then
        if self:ringSummitBell(p,pos,"slam") then hits=hits+1 end
    end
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

-- Weak points are cast into bigger meshes. A shot that lands on the drawn lens,
-- brake or bell counts for the part it belongs to, whichever skin stopped it.
function Colossus:alias(actor,inside,target)
    if not W.valid(actor) then return end
    local id=actor:GetAddress()
    self.aliases=self.aliases or {}
    self.aliases[id]=self.aliases[id] or {}
    table.insert(self.aliases[id],{inside=inside,target=target})
end
function Colossus:resolve(actor,point)
    local list=point and self.aliases and W.valid(actor) and self.aliases[actor:GetAddress()]
    if not list then return actor end
    local r=actor:K2_GetActorRotation()
    local q=Loco.worldToLocal(point,W.copy(actor:K2_GetActorLocation()),{Pitch=r.Pitch,Yaw=r.Yaw,Roll=r.Roll})
    for _,a in ipairs(list) do
        if a.inside(q) then
            local t=a.target()
            if W.valid(t) then return t end
        end
    end
    return actor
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

-- The far corner of the fore landing is about 55 m from the striker.
function Colossus:traceBell(p,eye,dir)
    if self.impervious or not self.zone4 then return end
    local point,_,actor,comp=W.hit(p,eye,W.add(eye,dir,5600))
    actor=self:resolve(actor,point)
    local part=W.valid(actor) and self.tracked[actor:GetAddress()]
    if part and part.kind=="summit_bell" then return point,actor,comp end
end

-- Keep the actual casting in flight. Its native parent still owns it,
-- so recycling a run needs no spawned debris or extra physics bodies.
local function shearLock(m,part,weapon)
    local a=part.actor
    local c=a.StaticMeshComponent
    if not W.valid(c) or not c.RelativeLocation or not c.RelativeRotation or not part.index or not m.loco.legs then
        a:SetActorHiddenInGame(true)
        return
    end
    local leg=m.loco.legs[part.index]
    local side=leg.spec.hip.Y/4200
    local _,right=Loco.rotBasis(m.loco.hullRot)
    local speed=weapon=="grapple" and 1340 or 1100
    local origin=a:K2_GetActorLocation()
    local rot=a:K2_GetActorRotation()
    local rel,rr=c.RelativeLocation,c.RelativeRotation
    part.socket={pos=v(rel.X,rel.Y,rel.Z),rot={Pitch=rr.Pitch,Yaw=rr.Yaw,Roll=rr.Roll}}
    m.castings=m.castings or {}
    m.castings[#m.castings+1]={part=part,age=0,origin=v(origin.X,origin.Y,origin.Z),
        vx=right.X*speed*side,vy=right.Y*speed*side,side=side,
        rot={Pitch=rot.Pitch,Yaw=rot.Yaw,Roll=rot.Roll},
        floor=worldAt(v(0,0,leg.seabedZ+260)).Z}
end

local function fallLocks(m,p,dt)
    local list=m.castings
    if not list then return end
    for i=#list,1,-1 do
        local d=list[i]
        local t=d.age+dt
        local a=d.part.actor
        local z=d.origin.Z+520*t-490*t*t
        local pt=v(d.origin.X+d.vx*t,d.origin.Y+d.vy*t,math.max(z,d.floor))
        if not W.valid(a) or z<=d.floor or t>4.5 then
            if W.valid(a) then a:SetActorHiddenInGame(true) end
            if z<=d.floor then
                W.vfx(p,"dustWide",pt,2.1)
                W.fxAt(p,"waterSplash",pt,0.63,0.55,"cap_drop_"..d.part.role)
            end
            table.remove(list,i)
        else
            local rot=Loco.composeRot(d.rot,{Pitch=71*t,Yaw=35*t*d.side,Roll=146*t*d.side})
            placeWorld(a,pt,rot,true)
            if d.age<0.24 and t>=0.24 then W.vfx(p,"sparks",pt,1.05) end
            d.age=t
        end
    end
    if #list==0 then m.castings=nil end
end

-- The Lantern and the winch brake are fought from the water, further off than a
-- bullet normally carries. A shot aimed true at either one goes the distance.
function Colossus:reach(eye,dir,range)
    if self.impervious or self.stage~="hunt" then return range end
    local la,an=self.lantern,self.anchor
    for _,t in ipairs({
        la and la.info and la.phase~="dark" and {Lantern.OFF,430} or false,
        an and an.brake and an.phase=="ready" and {Anchor.TIP,900} or false,
    }) do
        if t then
            local d=W.add(self:getDeckPoint(t[1]),eye,-1)
            local along=d.X*dir.X+d.Y*dir.Y+d.Z*dir.Z
            if along>range and along<Lantern.RANGE and W.len(W.add(d,dir,-along))<t[2] then range=along+1200 end
        end
    end
    return range
end

function Colossus:hit(p,actor,damage,weapon,point,eye,charge,component)
    Power.shoot(self,p,eye,point,weapon)
    if self.impervious or not W.valid(actor) then return false end
    if Warden.isActor(self,actor) then
        return Warden.hit(p,self,actor,damage,weapon,point,eye,charge,component)
    end
    actor=self:resolve(actor,point)
    local id=actor:GetAddress()
    if self.shields and self.shields[id] then
        return Crew.hitShield(p,self,actor,damage,weapon,point,eye,charge)
    end
    local part=self.tracked[id]
    if not part then return false end
    -- Summit Great Bell resonance strike: shooting the hanging bronze bell tolls across the sanctuary!
    if part.kind=="summit_bell" then
        return self:ringSummitBell(p,point or actor:K2_GetActorLocation(),weapon)
    end
    -- Armored non-weakpoint hit: emit crisp ricochet sparks + metallic clang + occasional hint.
    if part.hp==nil or part.hp<=0 then
        local wp=point or (actor.K2_GetActorLocation and actor:K2_GetActorLocation())
        if wp and (self.time or 0)>=(self.armorFxAt or 0) then
            self.armorFxAt=(self.time or 0)+0.12
            W.vfx(p,"sparks",wp,0.65)
            W.fxAt(p,"ring",wp,0.72,0.34,"col_armor_ping")
        end
        if (self.time or 0)>=(self.armorHintAt or 0) then
            self.armorHintAt=(self.time or 0)+9.0
            local hint=(self.dismantle and self.dismantle.crownExposed)
                and "ARMORED — CLIMB SUMMIT & STRIKE CROWN CORE!"
                or (((self.stats and self.stats.legsCrippled or 0)==0)
                    and "ARMORED — BREAK LEG LOCKS TO KNEEL OR GRAPPLE UNDERBELLY"
                    or "ARMORED — TARGET GLOWING SYSTEM COVERS, PINS & BOILER GRATES")
            self:feedbackHit(p,wp,hint,nil,nil,false)
        end
        return false
    end
    if part.kind=="garrison" then
        return Crew.damageGarrison(p,self,part.obj,damage,weapon,point,charge)
    elseif part.kind=="cargo_pin" then
        part.hp=math.max(0,part.hp-damage)
        local wp=point or actor:K2_GetActorLocation()
        W.vfx(p,"sparks",wp,1.15)
        self:feedbackHit(p,wp,"CARGO PIN",part.hp,part.maxHp,part.hp==0)
        if part.hp==0 then
            Hazards.dropCargo(p,self,part.obj,weapon)
            self:rewardSiphon(p,12,"cargo_pin")
        end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="hull_plate" then
        part.hp=math.max(0,part.hp-damage)
        if part.obj then part.obj.hp=part.hp end
        local wp=point or actor:K2_GetActorLocation()
        W.vfx(p,"sparks",wp,0.95)
        W.fxAt(p,"ring",wp,1.1,0.55,"plate_hit")
        self:feedbackHit(p,wp,"HULL PLATE",part.hp,part.maxHp,part.hp==0)
        if part.hp==0 then
            Hazards.crackPlate(p,self,part.obj,weapon,wp)
            self:rewardSiphon(p,12,"plate")
        end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="ordnance" then
        part.hp=math.max(0,part.hp-damage)
        local wp=point or actor:K2_GetActorLocation()
        self:feedbackHit(p,wp,"FUEL CANISTER",part.hp,part.maxHp,part.hp==0)
        if part.hp==0 then Hazards.detonateOrdnance(p,self,part.obj,weapon,wp) end
        return weapon=="coil" and (charge or 0)>=0.45
    elseif part.kind=="boiler_grate" then
        return Boilers.hitGrate(p,self,part,damage,weapon,point,charge)
    elseif part.kind=="boiler_valve" then
        return Boilers.hitValve(p,self,part,damage,weapon,point,charge)
    elseif part.kind=="anchor" then
        return Anchor.hit(p,self,damage,weapon,point,charge)
    elseif part.kind=="lantern" then
        return Lantern.hit(p,self,damage,weapon,point,charge)
    elseif part.kind=="bow_eye" then
        return Boss.hitBowEye(p,self,part,damage,weapon,point,charge)
    elseif part.kind=="sys_pin" or part.kind=="sys_cover" or part.kind=="sys_core" or part.kind=="crown_core" then
        return Dismantle.hit(p,self,part,damage,weapon,point,charge)
    end
    local mult=(weapon=="coil" and (charge or 0)>=0.45) and 1.5 or 1.0
    local maxHp=part.maxHp or 100
    part.hp=math.max(0,part.hp-damage*mult)
    local wp=point or actor:K2_GetActorLocation()
    local legSpec=Loco.LEGS[part.index]
    Loco.strikeLeg(self.loco,part.index,damage*mult,part.hp==0)
    showPressure(self,part)
    local legTag=legSpec and string.upper(legSpec.id) or "LEG"
    if part.hp>0 then
        -- Immediate visceral hit feedback on wounded leg lock + arm defensive steam blowout!
        if self.time>=(part.hitFxAt or 0) then
            part.hitFxAt=self.time+0.065
            W.vfx(p,"sparks",wp,1.45)
            W.vfx(p,"mechDmg",wp,1.1)
            W.fxAt(p,"mechDamage",wp,0.95,0.75,"lock_hit_"..part.role)
        end
        self:feedbackHit(p,wp,"LEG LOCK "..legTag,part.hp,maxHp,mult>1)
        if not self.legVent and part.index then
            self.legVent={legIndex=part.index,wp=wp,fuse=1.35,age=0,warned=false}
            W.fxAt(p,"hiss",wp,0.72,0.78,"leg_vent_warn")
            W.fxAt(p,"steamValve",wp,0.85,0.68,"leg_vent_valve")
        end
    else
        actor:SetActorEnableCollision(false)
        shearLock(self,part,weapon)
        if self.legVent and self.legVent.legIndex==part.index then
            self.legVent=nil
            W.vfx(p,"steam",wp,1.7)
        end

        part.revision=(part.revision or 0)+1
        W.vfx(p,"excavate",wp,1.1)
        W.vfx(p,"sparks",wp,2.0)
        W.fxAt(p,"impactLarge",wp,0.68,1,"crust_"..part.role)
        local pair=self.legActors[part.index]
        if pair.ankle.hp==0 and pair.knee.hp==0 then
            if self.loco.kneelTarget==0 or self.boardTime then
                self.boardTime=20
                self:setKneel(true)
            end
            if self.stats then self.stats.legsCrippled=(self.stats.legsCrippled or 0)+1 end
            W.fxAt(p,"horn",wp,0.56,0.9,"cripple")
            if not Boss.phrase(self) then W.fxAt(p,"bell",worldAt(self.loco.bellHinge),0.70,0.88,"col_bell_kneel") end
            W.fxAt(p,"stoneShake",worldAt(self.loco.hullPos),0.72,0.86,"col_kneel_stone")
            W.fxAt(p,"machineFar",worldAt(self.loco.hullPos),0.76,0.78,"col_kneel_mech")
            self:rewardSiphon(p,25,"leg_cripple")
            self:feedbackHit(p,wp,"LEG "..legTag.." CRIPPLED!",0,maxHp,true)
            self:announce("LEG CRIPPLED — KNEELING 20s! BOARD KNEE OR BELLY!",4.0)
        else
            self:rewardSiphon(p,15,"leg_lock")
            self:feedbackHit(p,wp,"1/2 LOCKS ON "..legTag.." — BREAK PAIR TO KNEEL!",0,maxHp,true)
            self:announce("LEG LOCK SHATTERED (1/2) — BREAK OTHER LOCK ON "..legTag.." TO KNEEL!",3.2)
        end
    end
    return weapon=="coil" and (charge or 0)>=0.45
end

-- The knee axle follows IK translation but stays level as the bones scissor.
local function kneeFrame(leg)
    local side=leg.spec.hip.Y<0 and -1 or 1
    return Loco.localToWorld(v(0,side*1180,-330),worldAt(leg.kneePos),leg.levelRot),leg.levelRot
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

-- Damped rotation about the Crown's fixed lower bearing.
local function rockAxis(angle,velocity,dt)
    local decay=math.exp(-5*dt)
    local c,s=math.cos(13*dt),math.sin(13*dt)/13
    return decay*(angle*c+(velocity+5*angle)*s),
        decay*(velocity*c-(194*angle+5*velocity)*s)
end

function Colossus:applyTransforms(teleport)
    local loco=self.loco
    local hp,hr=self:getHullFrame()
    placeWorld(self.hullRoot,hp,hr,teleport)
    local z=self.zone4
    if z and W.valid(z.summitBell) then
        local gone=self.collapse and (self.collapse.beat or 0)>=1 or false
        if gone~=z.bellGone then
            z.bellGone=gone
            for _,a in ipairs({z.summitBell,z.bow,z.waist}) do
                if a.SetActorEnableCollision then a:SetActorEnableCollision(not gone) end
            end
            z.summitBell:SetActorHiddenInGame(gone)
            for _,a in ipairs(z.collars) do a:SetActorHiddenInGame(gone) a:SetActorEnableCollision(not gone) end
        end
        local left=math.max(0,(self.summitBellAt or 0)-self.time)
        local lit=left==0 and not gone and not self.impervious
        if lit~=z.bandLit or teleport then
            z.readyBand:SetActorHiddenInGame(not lit)
            z.readyBand:SetActorEnableCollision(lit)
            z.bandLit=lit
        end
        if left>0 or z.swinging or teleport then
            local age=8-left
            local angle=48*math.sin(5.6*age)*math.exp(-0.39*age)*(left/8)
            local rot=Loco.composeRot(hr,{Pitch=angle,Yaw=0,Roll=0})
            local pivot=Loco.localToWorld(v(-400,-700,8700),hp,hr)
            placeWorld(z.summitBell,Loco.localToWorld(v(0,0,-450),pivot,rot),rot,true)
            z.swinging=left>0
        end
        -- Rock the exposed vessel about its foot. Its collision follows the
        -- casting, then returns to the native hull attachment at rest.
        if z.coreKick or z.coreRock then
            local core=self.dismantle.crownCore
            local age=self.time-(z.coreKick or self.time)
            if gone or core.destroyed or teleport then z.coreKick,z.coreRock=nil,nil end
            if age<0 or age>=1.8 or left==0 then z.coreKick=nil end
            local pitch=z.coreKick and 11*math.sin(10*age)*math.exp(-2.8*age) or 0
            local roll=0
            local rock=z.coreRock
            if rock then
                local dt=self.stepDt or 0
                rock.pitch,rock.pv=rockAxis(rock.pitch,rock.pv,dt)
                rock.roll,rock.rv=rockAxis(rock.roll,rock.rv,dt)
                if math.abs(rock.pitch)+math.abs(rock.roll)+math.abs(rock.pv)+math.abs(rock.rv)<0.05 then
                    z.coreRock=nil
                else
                    pitch,roll=pitch+rock.pitch,rock.roll
                end
            end
            local rot=Loco.composeRot(hr,{Pitch=pitch,Yaw=0,Roll=roll})
            local foot=Loco.localToWorld(W.add(core.off,v(0,0,-650)),hp,hr)
            placeWorld(core.actor,Loco.localToWorld(v(0,0,650),foot,rot),rot,true)
        end
        local light=W.valid(z.summitLamp) and z.summitLamp.PointLightComponent
        if W.valid(light) and light.SetIntensity then
            local flash=math.max(0,1-(8-left)/0.28)
            light:SetIntensity(gone and 0 or 3200+18800*(1-left/8)^3+120000*flash)
        end
    end
    if self.lensRot and W.valid(self.lens) then
        -- The crown is torn away at the first collapse beat.
        local gone=self.collapse and (self.collapse.beat or 0)>=1 or false
        if gone~=self.lensHidden then
            self.lens:SetActorHiddenInGame(gone)
            self.lens:SetActorEnableCollision(not gone)
            self.lensHidden=gone
        end
        if not gone then
            if not self.lantern then self.lensRot.Yaw=((self.time or 0)*24)%360 end
            self.lens.StaticMeshComponent:K2_SetRelativeRotation(self.lensRot,false,{},teleport)
        end
    end
    -- Independent shafts coast to a halt as the engine room loses power.
    if self.fans then
        local dt=teleport and 0 or math.min(self.stepDt or 0,0.08)
        local power=self.collapse and self.collapse.active and 0 or 1
        self.fanDrive=teleport and power or power+((self.fanDrive or 1)-power)*math.exp(-dt/3)
        for _,fan in ipairs(self.fans) do
            fan.rot.Roll=teleport and 0 or (fan.rot.Roll+fan.rate*self.fanDrive*dt)%360
            local c=W.valid(fan.actor) and fan.actor.StaticMeshComponent
            if W.valid(c) then c:K2_SetRelativeRotation(fan.rot,false,{},teleport) end
        end
    end
    -- The 42 m hanging load lags the hull. Small-angle pendulum in world
    -- pitch/roll, driven by the same acceleration and footfalls as the keel bell.
    if self.grabRot and W.valid(self.grab) then
        local dt=math.min(self.stepDt or 0,0.08)
        if teleport then
            self.grabPitch,self.grabRoll,self.grabPVel,self.grabRVel=0,0,0,0
        else
            local w2=981/4200
            self.grabPVel=self.grabPVel+dt*(w2*(loco.bellAngle-self.grabPitch)-0.32*self.grabPVel)
            self.grabRVel=self.grabRVel+dt*(w2*(loco.bellRoll-self.grabRoll)-0.32*self.grabRVel)
            self.grabPitch=self.grabPitch+dt*self.grabPVel
            self.grabRoll=self.grabRoll+dt*self.grabRVel
        end
        self.grabRot.Pitch=self.grabPitch-hr.Pitch
        self.grabRot.Roll=self.grabRoll-hr.Roll
        -- Both buckets share the traveling block axle. The half-turn on
        -- the second bucket mirrors the same local roll across the throat.
        local k=loco.kneel or 0
        local opening=3+32*k*k*(3-2*k)
        for _,jaw in ipairs(self.jaws) do
            if teleport or jaw.rot.Roll~=-opening then
                jaw.rot.Roll=-opening
                if W.valid(jaw.actor) then
                    jaw.actor.StaticMeshComponent:K2_SetRelativeRotation(jaw.rot,false,{},teleport)
                end
            end
        end
        local c=self.grab.StaticMeshComponent
        if W.valid(c) and c.K2_SetRelativeRotation and self.attachMode=="actor" then
            c:K2_SetRelativeRotation(self.grabRot,false,{},teleport)
        end
    end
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

local function clearSpray(m)
    for _,fx in ipairs(m.spray or {}) do W.stopVfx(fx) end
    m.spray=nil
end

function Colossus:reset(cycleConfig)
    clearSpray(self)
    if cycleConfig then
        self.configIndex=((self.configIndex or 1)%#CONFIGS)+1
        self.config=CONFIGS[self.configIndex]
        print("[Colossus] modular config: ",self.config.name,"\n")
    end
    local hpScale=(self.config and self.config.hpScale) or 1.0
    self.boardTime=nil
    self.wave=nil
    self.castings=nil
    self.stepEcho=nil
    self.stage="hunt"
    for _,info in pairs(self.tracked) do
        if info.hp~=nil and not info.kind then
            info.hp=math.floor(100*hpScale+0.5)
            info.maxHp=info.hp
            showPressure(self,info)
            if info.socket then
                local c=info.actor.StaticMeshComponent
                c:K2_SetRelativeLocation(info.socket.pos,false,{},true)
                c:K2_SetRelativeRotation(info.socket.rot,false,{},true)
                info.socket=nil
            end
            info.ripProgress=0
            info.hitFxAt=nil
            info.actor:SetActorHiddenInGame(false)
            for _,piece in ipairs(info.shell) do piece:SetActorHiddenInGame(false) end
            info.actor:SetActorEnableCollision(true)
        end
    end
    Boilers.reset(self)
    Shafts.reset(self)
    Hazards.reset(self)
    Crew.resetGarrisons(self)
    Dismantle.reset(self)
    Collapse.reset(self)
    Atmosphere.reset(self)
    Warden.reset(self)
    Boss.reset(self)
    Life.reset(self)
    Lantern.reset(self)
    Shake.reset(self)
    Fall.reset(self)
    Skin.reset(self)
    Anchor.reset(self)
    shutterPose(self,nil,true)
    Loco.reset(self.loco,"stride")
    self:applyMutator(self.mutatorSpec or MUTATORS[1])
    Power.reset(self)
    self.bannerText=self:openingBanner()
    self.bannerUntil=6.5
    self.targetText=nil
    self.targetUntil=0
    self.legVent=nil
    self.summitBellAt=0
    self.bellPull=nil
    self.armorFxAt=0
    self.armorHintAt=0
    self.lockFlareAt=1.5
    self.lastPlayerPos=nil
    self.generation=self.generation+1
    self.time=0
    self.burstAt=nil
    if W.scrapeBursts then W.scrapeBursts(self,false) W.scrapeBursts(self,true) end
    self.lastDeckOrigin,self.lastDeckRot=nil,nil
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
    if W.scrapeBursts then W.scrapeBursts(self,false) end
    clearSpray(self)
    Lantern.clear(self)
    Shake.clear(self)
    Anchor.clear(self)
    Skin.clear(self)
    Fall.clear(self)
    Life.clear(self)
    Fx.clear(self)
    Atmosphere.clear(self)
    Warden.clear(self)
    Boss.clear(self)
    Collapse.clear(self)
    Hazards.clear(self)
    Dismantle.clear(self)
    self.garrisons=nil
    self.shields=nil
    self.furnaceLights=nil
    self.zone3=nil
    self.zone4=nil
    self.boilers=nil
    self.shafts=nil
    self.zone=nil
    self.tracked={}
    self.aliases=nil
    self.hullChildren={}
    self.legActors={}
    self.circuits=nil
    if C.activeMachine==self then C.activeMachine=nil end
end

function Colossus:tick(p,pos,dt,ground,runState)
    self.time=self.time+dt
    if W.ageBursts then W.ageBursts(self) end
    self.stepDt=dt
    self.lastPlayerPos=pos
    self.lastRunState=runState
    -- Defensive leg steam blowout: triggered shortly after player wounds a leg lock.
    if self.impervious or self.stage=="collapse" or self.stage=="escaped" or self.stage=="failed" then
        self.legVent=nil
    end
    if self.legVent then
        local lv=self.legVent
        lv.age=lv.age+dt
        local leg=self.loco and self.loco.legs and self.loco.legs[lv.legIndex]
        local wp=(leg and worldAt(leg.anklePos)) or lv.wp
        if lv.age<lv.fuse then
            if not lv.warned or math.floor((lv.age-dt)/0.28)<math.floor(lv.age/0.28) then
                lv.warned=true
                -- Mark the actual blast perimeter from the first frame.
                local u=lv.age/lv.fuse
                W.vfx(p,"steam",add(wp,v(0,0,180)),1.1+u)
                for i=1,4 do
                    local a=i*math.pi/2+lv.age*1.2
                    W.vfx(p,"sparks",add(wp,v(1150*math.cos(a),1150*math.sin(a),40)),1+0.6*u)
                end
            end
        else
            self.legVent=nil
            W.vfx(p,"steam",add(wp,v(0,0,220)),3.8)
            W.vfx(p,"sparks",add(wp,v(0,0,160)),2.2)
            for i=1,6 do
                local a=i*math.pi/3
                W.vfx(p,"steam",add(wp,v(820*math.cos(a),820*math.sin(a),160)),2.4)
            end
            W.fxAt(p,"blast",wp,0.72,0.88,"leg_vent_boom")
            W.fxAt(p,"hiss",wp,0.62,0.82,"leg_vent_hiss")
            if pos and W.len(add(pos,wp,-1))<1150 then
                local away=W.unit(add(pos,wp,-1))
                if W.len(away)<0.1 then away=v(1,0,0) end
                local tools=p and p.BP_PlayerTools
                if tools and (tools["Current Player Health"] or 0)>0 then
                    local dmg=14*(self.damageTakenMult or 1.0)
                    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-dmg)
                    if self.stats then self.stats.damageTaken=(self.stats.damageTaken or 0)+dmg end
                end
                if p and p.CharacterMovement then
                    p.CharacterMovement:SetMovementMode(3,0)
                    p.CharacterMovement.Velocity=add(v(0,0,540),away,880)
                end
                if runState then runState.dip=math.max(runState.dip or 0,2.2) end
            end
        end
    end
    -- Diegetic spark flares on intact leg locks so weakpoints are readable through coastal fog.
    if self.stage=="hunt" and not self.impervious and self.time>=(self.lockFlareAt or 1.5) then
        self.lockFlareAt=self.time+2.2
        for _,pair in ipairs(self.legActors or {}) do
            for _,k in ipairs({"ankle","knee"}) do
                local cap=pair[k]
                if cap and cap.hp and cap.hp>0 and W.valid(cap.actor) and cap.actor.K2_GetActorLocation then
                    local cp=cap.actor:K2_GetActorLocation()
                    if not pos or W.len(add(pos,cp,-1))<18000 then
                        W.vfx(p,"sparks",cp,1.15)
                    end
                end
            end
        end
    end
    if self.boardTime then
        self.boardTime=self.boardTime-dt
        if self.boardTime<=0 then
            self.boardTime=nil
            self:setKneel(false)
        end
    end
    -- Stagger concentric dust + coastal spray rings past the 22 m sole, anchored at touchdown.
    if self.spray and self.time>=self.sprayEnd then clearSpray(self) end
    local echo=self.stepEcho
    if echo and self.time>=echo.at then
        self.stepEcho=nil
        W.fxAt(p,"thunder",echo.pos,0.75+0.07*echo.force,0.4+0.25*echo.force,"col_thunder_"..echo.leg)
        if pos and runState then
            local d=W.len(add(pos,echo.pos,-1))
            local rumble=math.max(0,1-d/26000)*(0.55+0.75*echo.force)
            runState.dip=math.max(runState.dip or 0,rumble)
        end
    end
    local wave=self.wave
    if wave and self.time>=wave.nextAt then
        for i=1,8 do
            local angle=(i+wave.ring*0.5)*math.pi/4
            local radius=1460+(wave.ring-1)*550
            local rp=add(wave.pos,v(radius*math.cos(angle),radius*math.sin(angle),290))
            if wave.ring==1 then
                local mist=W.vfx(p,"bayMist",rp,3.8,{Pitch=0,Yaw=angle*180/math.pi,Roll=0})
                if W.valid(mist) then self.spray[#self.spray+1]=mist end
            end
            W.vfx(p,"dustWide",rp,4.7/wave.ring)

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
    self.lastDeckOrigin,self.lastDeckRot=self:getHullFrame()
    Loco.step(self.loco,dt,function(rx,ry) return self:sampleSeabed(rx,ry,p) end)
    local curBell=self.loco.bellAngle or 0
    local phrase=Boss.phrase(self)
    if not phrase and prevBell*curBell<0 and math.abs(curBell-prevBell)>0.0005 and self.time>=(self.bellTollAt or 0) then
        self.bellTollAt=self.time+6.0
        local bp=worldAt(self.loco.bellHinge)
        W.fxAt(p,"bell",bp,0.72,0.82,"col_bell_toll")
        W.fxAt(p,"ring",bp,0.34,0.42,"col_bell_overtone")
    end
    -- Subtle directional groaning hull steel across alternating superstructure quadrants.
    if not phrase and self.time>=(self.ambientCreakAt or 6.0) then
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
    -- Bias the shared hinge before placing both the bronze and its boarding stirrups.
    local toll=self.boss
    if toll and toll.bellPhase=="windup" then
        local pose=Boss.toll(toll.bellAge+dt)
        self.bellPull=not pose.strike and pose.pull or nil
    elseif self.bellPull then
        -- Sabotage or losing the deck releases the chain without a hit.
        self.bellPull=self.bellPull*math.exp(-dt*5.5)
        if self.bellPull<0.015 then self.bellPull=nil end
    end
    if self.bellPull then
        self.loco.bellRot=Loco.composeRot(self.loco.bellRot,{Pitch=self.bellPull,Yaw=0,Roll=0})
    end
    -- The keel chains draw straight as the striker winds back.
    local strain=(self.bellPull or 0)/14
    if self.keelChains and strain~=(self.chainStrain or 0) then
        self.chainStrain=strain
        for _,ch in ipairs(self.keelChains) do
            local c=W.valid(ch.actor) and ch.actor.StaticMeshComponent
            if W.valid(c) and c.K2_SetRelativeRotation then
                c:K2_SetRelativeRotation({Pitch=0,Yaw=0,Roll=ch.roll*(1-0.8*strain)},false,{},true)
            end
        end
    end
    self:applyTransforms(false)

    Atmosphere.tick(p,self,pos,dt)
    Boilers.tick(self,p,pos,dt,runState)
    Shafts.tick(self,p,pos,dt,runState)
    if self.impervious then
        Hazards.tickScenery(self,p,pos,dt)
    else
        Dismantle.tick(self,p,dt)
        Boss.tick(self,p,pos,ground,dt,runState)
        Hazards.tick(self,p,pos,dt,runState)
        Warden.tick(p,self,pos,dt)
        local b=self.boss
        if b then
            local level=b.eyeBlinded and -1 or b.eyePhase=="fire" and 3
                or b.eyePhase=="charge" and math.min(3,1+math.floor(b.eyeAge/0.7)) or 0
            self:showDial(level,b.eyeHeat)
            shutterPose(self,b,false)
        end
        Collapse.tick(p,self,pos,ground,dt,runState)
    end
    Power.tick(self,p,dt,pos)
    Lantern.tick(self,p,pos,dt,runState)
    Shake.tick(self,p,pos,ground,dt,runState)
    Anchor.tick(self,p,pos,dt,runState)
    Fall.tick(self,p,pos,dt)
    Skin.tick(self,dt)
    Life.tick(self,p,pos,dt)
    fallLocks(self,p,dt)
    -- Footfall VFX & attenuated deep coastal bass impacts + bay water splash.
    for _,ev in ipairs(self.loco.events) do
        if ev.kind=="footfall" then
            self.footfalls=self.footfalls+1
            local wp=worldAt(ev.pos)
            clearSpray(self)
            self.spray={}
            self.sprayEnd=self.time+1.6
            -- The sole displaces water first. The shock then travels
            -- through the strut and the low report reaches shore last.
            self.wave={pos=wp,nextAt=self.time+0.04,ring=1}
            local dist=pos and W.len(add(pos,wp,-1)) or 0
            self.stepEcho={pos=wp,leg=ev.leg,at=self.time+0.18+math.min(0.65,dist/34300),
                force=math.min(1,ev.impact or 1)}
            if not self.impervious then Hazards.onFootfall(p,self,wp,pos,runState) end
            Life.splash(self,wp,math.min(1,ev.impact or 1))
            W.vfx(p,"dustWide",add(wp,v(0,0,110)),4.8)
            W.vfx(p,"steam",add(wp,v(0,0,150)),3.6)
            W.vfx(p,"excavate",add(wp,v(0,0,70)),3.4)
            W.fxAt(p,"mechStep",wp,0.68,0.95,"col_step_"..ev.leg)
            W.fxAt(p,"waterSplash",wp,0.75,0.82,"col_splash_"..ev.leg)
            W.fxAt(p,"impactLarge",wp,0.52,0.85,"col_impact_"..ev.leg)
            local creakKey=(self.footfalls%3==0) and "creak2" or ((self.footfalls%3==1) and "creak3" or "creak")
            W.fxAt(p,creakKey,add(wp,v(0,0,3500)),0.58,0.68,"col_creak_"..ev.leg)
            if self.footfalls%4==0 and not Boss.phrase(self) then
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
        elseif ev.kind=="settle" then
            -- All four struts take the hull's weight at once: water and silt
            -- burst from every pad and the frame groans from the keel up.
            local hull=worldAt(self.loco.hullPos)
            for _,leg in ipairs(self.loco.legs) do
                local wp=worldAt(leg.footPos)
                if ev.kneel then Life.splash(self,wp,.6) end
                W.vfx(p,"dustWide",add(wp,v(0,0,110)),ev.kneel and 4.2 or 2.6)
                if ev.kneel then W.vfx(p,"steam",add(wp,v(0,0,160)),3.0) end
            end
            W.fxAt(p,ev.kneel and "impactLarge" or "mechStep",hull,ev.kneel and 0.42 or 0.6,0.9,"col_settle")
            W.fxAt(p,"creak2",add(hull,v(0,0,-1800)),ev.kneel and 0.5 or 0.64,0.8,"col_settle_creak")
            if runState and pos and ev.kneel then
                local dist=W.len(add(pos,hull,-1))
                if dist<20000 then runState.dip=math.max(runState.dip or 0,(1-dist/20000)*2.6) end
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
    if W.scrapeBursts then W.scrapeBursts(self,true) end

    local function keep(a)
        f.actors[#f.actors+1]=a
        return a
    end

    self.dial=nil
    coastalSlots=0
    bayMats={}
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
                boundSlots=boundSlots+applySlotMaterials(a,key,self)
                return keep(a)
            end
        end
        self.proxyCount=self.proxyCount+1
        return keep(W.box(p,pos,proxySize or v(1000,1000,1000),proxyMat or "concrete",isSolid,false,rot))
    end
    self.serviceKit=loadedClasses.hatch and loadedClasses.drum and true or false
    self.sweepKit=loadedClasses.sweep and true or false
    self.frameKit=loadedClasses.frame and true or false
    self.spawnPart=spawnPart
    self.lockPlate=loadedClasses.LockPlate~=nil
    self.pitGrate=loadedClasses.dressPit~=nil
    self.dressHatch=function(a,mat)
        if W.valid(a) and a.StaticMeshComponent then
            local c=a.StaticMeshComponent
            if mat=="deck" then bindBayMap(c,0,"DeckSteel","T_Walk_D") return end
            -- Soot-dark, so a lifted hatch reads as an opening.
            if W.valid(loadedMaterials.DarkIron) then
                local mid=c:CreateDynamicMaterialInstance(0,loadedMaterials.DarkIron,FName("None"))
                if W.valid(mid) then mid:SetVectorParameterValue(FName("Color Tint"),{R=0.012,G=0.011,B=0.010,A=1}) end
            end
        end
    end
    -- The same bronze as the leg locks: bare metal means it can be struck.
    self.dressBronze=function(a)
        if W.valid(a) and a.StaticMeshComponent then bindBayMap(a.StaticMeshComponent,0,"Concrete","T_Bronze_D") end
    end
    self.spawnTransient=function(key,pos,rot,proxySize,proxyMat,solid)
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
                applySlotMaterials(a,key,self)
                return a
            end
        end
        return W.box(p,pos,proxySize or v(118,22,168),proxyMat or "hullDark",isSolid,false,rot)
    end

    Skin.open(self,skinMats)
    local hp,hr=self:getHullFrame()

    -- 1. Midship Hull Root (BP_Colossus_HullBay, 44 x 68 x 28 m, roof Z=0)
    self.hullRoot=spawnPart("hull",hp,hr,v(4400,6800,2800),"deck")
    self:registerActor(self.hullRoot,"hull",false,v(0,0,0))

    -- 2. Attached Superstructure (Fore/Aft Hull Bays = 132 m deck, Sculpted Prow & Stern,
    --    4 Armored Hip Sponsons, 4 Swept Rib Arches, Crown Cathedral, 8 Anchor Chains)
    local hullSpecs={
        {key="hullShafts",off=v( 4400,0,0),role="hull_fore",ps=v(4400,6800,2800),mat="deck"},
        {key="hullShafts",off=v(-4400,0,0),role="hull_aft", ps=v(4400,6800,2800),mat="deck",rot={Pitch=0,Yaw=180,Roll=0}},
        {key="prow",off=v( 6600,0,0),role="hull_prow",ps=v(1840,3400,2200),mat="concrete"},
        {key="stern",off=v(-6600,0,0),role="hull_stern",ps=v(1760,3600,2100),mat="concrete"},
        {key="arch",off=v( 5600,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="craneArch",off=v( 2200,0,0),role="arch",ps=v(1400,7400,3800),mat="concrete"},
        {key="craneArch",off=v(-2200,0,0),role="arch",ps=v(1400,7400,3800),mat="concrete",rot={Pitch=0,Yaw=180,Roll=0}},
        {key="arch",off=v(-5600,0,0),role="arch",     ps=v(1400,7400,3800),mat="concrete"},
        {key="crown",off=v(-400,0,0),role="crown",    ps=v(4600,4200,5200),mat="concrete",sc=v(1.05,1.05,1.22)},
    }
    for _,hs in ipairs(hullSpecs) do
        local wp=Loco.localToWorld(hs.off,hp,hr)
        local a=spawnPart(hs.key,wp,hs.rot and Loco.composeRot(hr,hs.rot) or hr,hs.ps,hs.mat)
        self:attachToHull(a,hs.off,hs.rot,hs.sc)
        self:registerActor(a,hs.role,true,hs.off,hs.rot)
        if hs.key=="prow" then self.prow=a end
    end

    self:showDial(0)
    -- Keep the sheave pivot on the bow even during collapse and replay resets.
    if loadedClasses.grab then
        local pivot=v(12350,0,2830)
        self.grabRot={Pitch=0,Yaw=0,Roll=0}
        self.grab=spawnPart("grab",Loco.localToWorld(pivot,hp,hr),hr,nil,"iron")
        self:attachToHull(self.grab,pivot,self.grabRot)
        self:registerActor(self.grab,"dredge_grab",true,pivot,self.grabRot)
        self.jaws={}
        if loadedClasses.jaw and W.valid(self.grab) then
            local axle=v(0,0,-3650)
            for i,yaw in ipairs({0,180}) do
                local rot={Pitch=0,Yaw=yaw,Roll=0}
                local jaw=spawnPart("jaw",self.grab:K2_GetActorLocation(),hr,nil,"iron")
                if W.valid(jaw) then
                    jaw:K2_AttachToActor(self.grab,FName("None"),1,1,1,false)
                    jaw.StaticMeshComponent:K2_SetRelativeLocation(axle,false,{},true)
                    jaw.StaticMeshComponent:K2_SetRelativeRotation(rot,false,{},true)
                    self.jaws[i]={actor=jaw,rot=rot}
                    self:registerActor(jaw,"grab_jaw_"..i,false)
                end
            end
        end
    end

    self.fans={}
    if loadedClasses.fan then
        for i,y in ipairs({-1320,0,1320}) do
            local pivot=v(-9480,y,-800)
            local rot={Pitch=0,Yaw=0,Roll=0}
            local actor=spawnPart("fan",Loco.localToWorld(pivot,hp,hr),hr,nil,"iron")
            self:attachToHull(actor,pivot,rot)
            self:registerActor(actor,"stern_fan_"..i,true,pivot,rot)
            self.fans[i]={actor=actor,pivot=pivot,rot=rot,rate=({113,-137,109})[i]}
        end
    end

    -- 4 Armored Hip Sponsons visually welding the colossal leg trunnions into the hull flanks (0 extra movers).
    for _,leg in ipairs(loco.legs) do
        local side=leg.spec.hip.Y<0 and -1 or 1
        local off=v(leg.spec.hip.X,side*3350,-2400)
        local lRot=side<0 and {Pitch=0,Yaw=180,Roll=0} or nil
        local wp=Loco.localToWorld(off,hp,hr)
        local wr=lRot and Loco.composeRot(hr,lRot) or hr
        local a=spawnPart("hip",wp,wr,v(1800,1100,1400),"concrete")
        self:attachToHull(a,off,lRot)
        self:registerActor(a,"hip_sponson_"..leg.id,true,off,lRot)
    end

    for _,cx in ipairs({-4600,-1800,1800,4600}) do
        local scZ=(math.abs(cx)>3000) and 0.68 or 0.96
        for _,cy in ipairs({-2520,2520}) do
            local off=v(cx,cy,-1820)
            local localRot={Pitch=0,Yaw=0,Roll=cy<0 and 8 or -8}
            local wp=Loco.localToWorld(off,hp,hr)
            local a=spawnPart("chain",wp,Loco.composeRot(hr,localRot),v(400,400,3600),"iron")
            self:attachToHull(a,off,localRot,v(1,1,scZ))
            self:registerActor(a,"chain",true,off,localRot)
            self.keelChains=self.keelChains or {}
            table.insert(self.keelChains,{actor=a,roll=localRot.Roll})
        end
    end

    -- 3. 10 Warm Furnace, Underbelly, Open Belfry & Iron Warden Crane-Yard Lights (cinematic bounce, zero whiteout!)
    local lampSpecs={
        {off=v( 4000,-2400,-900),col=WARM_FURNACE,rad=6400,int=19000},
        {off=v( 4000, 2400,-900),col=WARM_FURNACE,rad=6400,int=19000},
        {off=v(    0,-2400,-900),col=WARM_FURNACE,rad=6400,int=20500},
        {off=v(    0, 2400,-900),col=WARM_FURNACE,rad=6400,int=20500},
        {off=v(-400,     0,2400),col=WARM_FURNACE,rad=7800,int=23500},
        {off=v(-400,  -700,11400),col=WARM_FURNACE,rad=5800,int=18500},
        {off=v(    0,    0,-2400),col=WARM_FURNACE,rad=6200,int=17500},
        {off=v( 4400,    0, 650),col=WORK_SODIUM, rad=3600,int=7500},
        -- Diegetic warm industrial sodium crane floodlights illuminating the Iron Warden courtyard & crane yards!
        {off=v( 3850, 1450,1850),col=WORK_SODIUM, rad=4200,int=14500},
        {off=v(-3850,-1450,1850),col=WORK_SODIUM, rad=4200,int=14000},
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
        local baseRot=leg.footRot
        local landing=spawnPart("kneeDeck",kp,kr,v(1650,1350,95),"grate",true)
        self:registerActor(landing,"landing_"..leg.id,false)
        parts.deck=self.tracked[landing:GetAddress()]
        parts.deck.z=kp.Z
        local function cap(name,parent,origin,offset)
            local pos=Loco.localToWorld(offset,origin,baseRot)
            local rot={Pitch=0,Yaw=baseRot.Yaw,Roll=0}
            local a=spawnPart("legLock",pos,rot,v(520,240,520),"rust1",true)
            if W.valid(a) and a.K2_AttachToActor then
                a:K2_AttachToActor(parent,FName("None"),1,1,1,false)
            end
            self:registerActor(a,name.."_"..leg.id,false)
            local info=self.tracked[a:GetAddress()]
            info.index=i
            info.hp=100
            info.maxHp=info.hp
            showPressure(self,info)
            info.shell={a}
            parts[name]=info
        end
        cap("ankle",parts.foot,worldAt(leg.anklePos),v(0,side*1040,0))
        cap("knee",landing,kp,v(0,-side*90,350))
        for tier,off in ipairs({
            v(leg.spec.hip.X,side*4920,-2180),
            v(leg.spec.hip.X-leg.spec.bend*900,side*4820,-840),
        }) do
            local wp=Loco.localToWorld(off,hp,hr)
            -- The upper one carries a refuse hopper with its back to the ship.
            local turn=tier==2 and side<0 and {Pitch=0,Yaw=180,Roll=0} or nil
            local gallery=spawnPart(tier==2 and "hopperDeck" or "kneeDeck",wp,turn and Loco.composeRot(hr,turn) or hr,v(1580,1300,100),"grate",true)
            self:attachToHull(gallery,off,turn)
            self:registerActor(gallery,"gallery_"..leg.id.."_"..tier,true,off,turn)
        end
    end

    -- 5. Swinging Bell-Pendulum under midship keel
    self.bellActor=spawnPart("bell",worldAt(loco.bellHinge),loco.bellRot,v(1600,1600,2600),"iron")
    self:registerActor(self.bellActor,"bell",false)
    local function linked(parent,origin,rot,off,size,mat,role,tilt,cyl,fitting)
        local pos=Loco.localToWorld(off,origin,rot)
        local r=tilt and Loco.composeRot(rot,tilt) or rot
        local isCyl=cyl or (mat=="cable" and size.Z>size.X*2 and size.Z>size.Y*2)
        local a
        local service=role and (role:match("^cover_") and "hatch" or role:match("^sys_") and "drum")
        local boiler=role and (role:match("^boiler_grate_") and "hatch" or role:match("^boiler_valve_") and "drum")
        service=service or boiler
        if fitting and loadedClasses[fitting] and not role then
            a=spawnPart(fitting,pos,r,size,mat)
        elseif role and role:match("^ord_") and loadedClasses.bottle then
            a=spawnPart("bottle",pos,r,size,mat,true)
        elseif role and (role:match("^pin_") or role:match("^cargo_pin_")) and loadedClasses.fuse then
            local facing=role:match("^cargo_pin_") and -1 or 1
            r=Loco.composeRot(rot,{Yaw=(off.Y<0 and 90 or -90)*facing})
            a=spawnPart("fuse",pos,r,size,mat,true)
        elseif service and loadedClasses[service] then
            local turn={Yaw=(off.Y<0 and 90 or -90)*(boiler and -1 or 1),Pitch=0,Roll=0}
            r=Loco.composeRot(rot,turn)
            a=spawnPart(service,pos,r,size,mat,true)
            local native=service=="hatch" and v(65,380,420) or v(340,340,380)
            a:SetActorScale3D(v(size.Y/native.X,size.X/native.Y,size.Z/native.Z))
        elseif role=="crown_core" and loadedClasses.vessel then
            a=spawnPart("vessel",pos,r,size,mat,true)
        elseif role and role:find("^crown_shutter") and loadedClasses.shutter then
            local facing=role=="crown_shutter_aft" and Loco.composeRot(r,{Yaw=180,Pitch=0,Roll=0}) or r
            a=spawnPart("shutter",pos,facing,size,mat,true)
        else
            a=keep(W.box(p,pos,size,mat,role~=nil or not PAINT[mat],isCyl,r))
        end
        if role and (role=="summit" or role:sub(1,3)=="z4_") then
            dressCitadelSlab(a,role)
        end
        -- Reapply after W.box enables mobility. Spawn rotation alone left gaps at ramp toes in game.
        if tilt then placeWorld(a,pos,r,true) end
        a:K2_AttachToActor(parent,FName("None"),1,1,1,false)
        -- Whatever blocks is part of the ship: it carries a rider and holds a hook.
        if role or fitting or not PAINT[mat] then self:registerActor(a,role or "trim",parent==self.hullRoot,off,tilt) end
        return a,pos,r
    end
    local function fixed(...)
        return linked(self.hullRoot,hp,hr,...)
    end
    Zone.build(self,p,keep,fixed,linked)
    Boilers.build(self,p,keep,fixed,linked)
    Shafts.build(self)
    require("colossus_zone3").build(self,p,keep,fixed)
    local citadel=require("colossus_zone4")
    citadel.build(self,p,keep,fixed)
    if loadedClasses.lens then
        -- FBX reverses Blender Y. Lens center is 80.6 m above the summit deck.
        local off=v(citadel.SUMMIT.x-520,citadel.SUMMIT.y+680,citadel.SUMMIT_Z+8060)
        self.lensRot={Pitch=0,Yaw=0,Roll=0}
        self.lens=spawnPart("lens",Loco.localToWorld(off,hp,hr),hr,nil,"iron")
        self:attachToHull(self.lens,off,self.lensRot)
        self:registerActor(self.lens,"harbor_lens",true,off,self.lensRot)
    end
    Hazards.build(self,p,keep,fixed)
    Crew.buildGarrisons(self,p,fixed)
    Dismantle.build(self,p,fixed)
    Collapse.build(self,p,keep)
    Atmosphere.build(self)
    Warden.build(self)
    Boss.build(self,p,fixed,linked,keep)
    self.fxClass=fxClasses
    self.fresh=true
    Life.build(self,p)
    Fall.build(self,p)
    Anchor.build(self,p,keep)
    Skin.close()
    Skin.adopt(self,bayMats)
    Lantern.build(self,p,keep)
    Shake.build(self)
    Power.build(self,p,loadedClasses)
    if loadedClasses.leaf and loadedClasses.prow then
        local pivot=v(10070,0,-656)
        self.leaves={}
        for _,sign in ipairs({1,-1}) do
            local rest={Pitch=-18.335,Yaw=0,Roll=sign==1 and 0 or 180}
            local rot=Loco.composeRot(rest,{Pitch=78,Yaw=0,Roll=0})
            local leaf=spawnPart("leaf",Loco.localToWorld(pivot,hp,hr),Loco.composeRot(hr,rot),nil,"iron")
            self:attachToHull(leaf,pivot,rot)
            self:registerActor(leaf,"eye_leaf",true,pivot,rot)
            self.leaves[#self.leaves+1]={actor=leaf,rest=rest,sign=sign}
        end
    end

    -- Authentic Metal Garden living coastal overgrowth rooted deeply into broad mossy concrete terraces
    -- (zero floating roof pinwheels or edge-perched trees; 0 extra movers).
    if W.mesh then
        local exteriorFlora={
            -- Grounded hanging ivy curtains draping cleanly DOWN vertical Breakwater concrete flanks
            {key="ivy1",off=v( 8760,    0, -180),sc=v(3.4,3.4,3.8),rot={Pitch=0,Yaw=90,Roll=0}},
            {key="ivy3",off=v( 5600,-3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy5",off=v( 2200,-3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy5",off=v(-2200,-3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy3",off=v(-5600,-3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy5",off=v( 5600, 3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=180,Roll=0}},
            {key="ivy5",off=v(-2200, 3800,  460),sc=v(3.8,3.8,4.2),rot={Pitch=0,Yaw=180,Roll=0}},
            {key="ivy3",off=v( 3900,-2720, 2950),sc=v(3.4,3.4,3.8),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy5",off=v(-3900,-2720, 2950),sc=v(3.4,3.4,3.8),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy1",off=v( -400,-2200, 3300),sc=v(3.6,3.6,4.0),rot={Pitch=0,Yaw=0,Roll=0}},
            -- Lush overhanging ivy drapes crowning the BoilerGantry hoods (draping cleanly down concrete, zero sky-flags!)
            {key="ivy5",off=v( 1900,-5560,  780),sc=v(3.2,3.2,3.4),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="ivy3",off=v(-1900, 5560,  780),sc=v(3.2,3.2,3.4),rot={Pitch=0,Yaw=180,Roll=0}},
            -- Grounded multi-height coastal roof-garden clusters nestled INSIDE broad mossy terraces (zero lonely cliff twigs!)
            {key="cypress1",off=v( 5180,-2340,2760),sc=v(2.6,2.6,2.7),rot={Pitch=0,Yaw=25,Roll=3}},
            {key="cypress5",off=v( 5420,-2260,2760),sc=v(1.9,1.9,2.0),rot={Pitch=0,Yaw=145,Roll=-2}},
            {key="shrub1",  off=v( 5220,-2360,2750),sc=v(4.4,4.4,3.4),rot={Pitch=0,Yaw=60,Roll=0}},
            {key="moss1",   off=v( 5300,-2340,2790),sc=v(4.0,4.0,2.5),rot={Pitch=0,Yaw=15,Roll=0}},
            {key="cypress7",off=v(-5180,-2340,2760),sc=v(2.7,2.7,2.8),rot={Pitch=0,Yaw=210,Roll=-3}},
            {key="cypress5",off=v(-5420,-2260,2760),sc=v(1.8,1.8,1.9),rot={Pitch=0,Yaw=80,Roll=2}},
            {key="shrub4",  off=v(-5220,-2360,2750),sc=v(4.4,4.4,3.4),rot={Pitch=0,Yaw=150,Roll=0}},
            {key="moss1",   off=v(-5300,-2340,2790),sc=v(4.0,4.0,2.5),rot={Pitch=0,Yaw=105,Roll=0}},
            {key="cypress1",off=v(-5180, 2340,2760),sc=v(2.6,2.6,2.7),rot={Pitch=0,Yaw=115,Roll=3}},
            {key="shrub1",  off=v(-5280, 2340,2750),sc=v(4.2,4.2,3.4),rot={Pitch=0,Yaw=35,Roll=0}},
            {key="shrub1",  off=v( 8780,  420, 760),sc=v(4.2,4.2,3.4),rot={Pitch=0,Yaw=40,Roll=0}},
            {key="shrub4",  off=v( 8650, -640, 760),sc=v(4.2,4.2,3.4),rot={Pitch=0,Yaw=130,Roll=0}},
            {key="moss1",   off=v( 8780,    0, 770),sc=v(4.4,4.4,2.6),rot={Pitch=0,Yaw=0,Roll=0}},
            {key="shrub4",  off=v(-7750,-2260, 940),sc=v(4.0,4.0,3.2),rot={Pitch=0,Yaw=200,Roll=0}},
        }
        for _,iv in ipairs(exteriorFlora) do
            local wp=Loco.localToWorld(iv.off,hp,hr)
            local wr=Loco.composeRot(hr,iv.rot)
            local a=keep(W.mesh(p,iv.key,wp,iv.sc,wr,false))
            if W.valid(a) and a.K2_AttachToActor then
                a:K2_AttachToActor(self.hullRoot,FName("None"),1,1,1,false)
            end
        end
    end

    self.coastalSlots=coastalSlots
    print("[Colossus] coastal slots ",coastalSlots,"\n")
    self.spawnedActors=#f.actors
    self.bannerText=self:openingBanner()
    self.bannerUntil=6.5
    self.lockFlareAt=1.5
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
