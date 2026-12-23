-- The Scrape: the surfaces you stand on. The deck slabs are plain cubes, so
-- they wear materials that map in real centimetres in the slab's own frame:
-- the same paving on a two metre step and a fifty metre quay. They also know
-- the weather. In the squall the decks darken, puddle and ring with rain.
local W=require("world")

local Skin={}
-- Which game material each one replaces.
Skin.FOR={Cement_06="SkinQuay",Cement_71="SkinQuay",Cement_127="SkinQuay",
    Metal_Floor_01="SkinDeck",Metal_Floor_02="SkinDeck",["Cement+Moss_01"]="SkinMoss"}
Skin.WET={hunt=.12,dusk=.20,squall=.85,tempest=1,collapse=.8,wreckage=.42}
Skin.DRY=.05       -- per second: decks soak faster than they dry
Skin.SOAK=.16
Skin.NAMES={"SkinQuay","SkinDeck","SkinMoss","SkinIron","Hull","Lamp"}
-- Structural metal: every beam, post and plate that is a stretched cube. The
-- material draws it as a riveted girder of its real size. Paint, rust, metal.
Skin.IRON={
    Metal_18={.085,.088,.092,.35,.45},      Metal_29={.20,.19,.175,.50,.45},
    Metal_30={.23,.215,.19,.65,.40},        Metal_31={.15,.21,.18,.40,.35},
    Pipe_Bunker={.21,.20,.18,.45,.40},      Pipe_Orange_02={.40,.135,.05,.45,.10},
    MetalRusted_01={.20,.14,.10,1,.25},     MetalRusted_02={.17,.125,.095,.9,.30},
    MetalRusted_03={.20,.14,.10,1,.25},     RustedMetal_05={.20,.14,.10,1,.25},
    -- Painted steel strips along the way: worn ochre. The stock hazard stripes smeared along a long slab.
    IndustrialStripes_01={.46,.25,.055,.45,.05},
    MetalSupport={.22,.21,.20,.45,.45},     MetalSupport_02={.22,.21,.20,.45,.45},
}
for name in pairs(Skin.IRON) do Skin.FOR[name]="SkinIron" end
-- The kit's own surfaces share one material. Per slot: brightness, saturation,
-- roughness, metal, then tint, tiling and a map of the game's when the kit has none.
local RUST="TexturesCom_MetalRusted0122_2_seamless_S"
Skin.HULL={
    Concrete       ={.58,.70,.82,0},
    CementWeathered={.62,.45,.86,0},
    CementDark     ={.44,.40,.84,0},
    CementRust     ={.58,.70,.84,0},
    DarkIron       ={.80,.15,.50,.35,tint={1,.92,.84},plate=true},
    SupportSteel   ={.62,.35,.46,.40,plate=true},
    DeckSteel      ={.55,.90,.52,.25,plate=true},
    RustedIron     ={.62,.45,.74,.15,plate=true,tint={1,.86,.76},tex=RUST},
    OxideTrim      ={1.0,.30,.66,.15,plate=true,tint={1,.76,.72},tex=RUST,tiling=1.5},
    GrateSteel     ={.55,.50,.50,.30,plate=true,tex="TexturesCom_MetalFloorsBare0048_1_seamless_S",tiling=10},
}

-- Bronze castings are filed under a concrete slot. They polish like metal.
Skin.FINISH={T_Bronze_D={.42,.55},T_Shutter_D={.48,.35}}

-- These maps are one tall picture of a wall. How level a face has to be before it
-- stops being wall and takes the plain map instead; -1 is every face.
-- HIGH is where the paint and the tide marks end: plain concrete above that needs no
-- picture either, and the picture drew it twice too long. The hips hang from a lower pivot.
Skin.HIGH={T_Belt_D=-850,hip=1550,T_Thigh_D=-480,T_Shin_D=-380}
Skin.TONE={T_Belt_D=.94,T_Thigh_D=.83,T_Shin_D=.57}   -- how dark each picture is up there
Skin.LEVEL={T_Belt_D=.85,T_Thigh_D=.85,T_Shin_D=.85,T_Visor_D=.85,T_Tide_D=.72,T_Cuff_D=.72}

-- Fits the hull material to one mesh slot. Returns nil when it isn't available,
-- so the caller can fall back on the game's own instance.
function Skin.hull(c,i,slot,name,classes,maps,size,tag)
    local h,base,map=Skin.HULL[slot],classes.Hull,maps[name]
    if not h or not W.valid(base) or not W.valid(map) then return end
    local mid=c:CreateDynamicMaterialInstance(i,base,FName("None"))
    if not W.valid(mid) then return end
    local k,t=h[1],h.tint or {1,1,1}
    mid:SetTextureParameterValue(FName("Albedo"),map)
    mid:SetVectorParameterValue(FName("Tint"),{R=k*t[1],G=k*t[2],B=k*t[3],A=1})
    mid:SetScalarParameterValue(FName("Sat"),h[2])
    local finish=Skin.FINISH[name]
    mid:SetScalarParameterValue(FName("Rough"),finish and finish[1] or h[3])
    mid:SetScalarParameterValue(FName("Metal"),finish and finish[2] or h[4])
    -- Steel under bow and stern shares the walls' layout. A rail is a cube: one picture per face.
    local level=Skin.LEVEL[name] or name=="T_Plate_D" and (size and -1 or tag=="keel" and -1)
    if level then
        mid:SetScalarParameterValue(FName("Cap"),level)
        local high=Skin.HIGH[tag] or Skin.HIGH[name]
        mid:SetScalarParameterValue(FName("CapTone"),Skin.TONE[name] or 1)
        if high then mid:SetScalarParameterValue(FName("High"),high) end
        if name=="T_Plate_D" then mid:SetTextureParameterValue(FName("CapMap"),map) end
    end
    if h.tiling then mid:SetScalarParameterValue(FName("Tiling"),h.tiling) end
    if h.plate and W.valid(maps.T_Plate_N) and W.valid(maps.T_Plate_R) then
        mid:SetTextureParameterValue(FName("DetailN"),maps.T_Plate_N)
        mid:SetTextureParameterValue(FName("DetailR"),maps.T_Plate_R)
        mid:SetScalarParameterValue(FName("DMean"),.44)
    end
    if size then mid:SetVectorParameterValue(FName("Size"),{R=size.X*100,G=size.Y*100,B=size.Z*100,A=0}) end
    return mid
end
-- The weather reaches these too.
function Skin.adopt(m,mids)
    local s=m.skins
    if not s then return end
    for id,mid in pairs(mids) do
        if W.valid(mid) and not s.mids["hull "..id] then s.mids["hull "..id]=mid s.count=s.count+1 end
    end
    s.sent=nil
end

-- Dress every cube spawned while this is open.
function Skin.open(m,classes)
    local s={mids={},count=0,wet=Skin.WET.hunt,rain=0}
    m.skins=s
    if not next(classes) then return end
    W.skin=function(c,name,size)
        local mat=classes[Skin.FOR[name] or ""]
        if not W.valid(mat) then return end
        -- Stripes on a solid block mean "shoot this". Only the flat strips are paint.
        if name=="IndustrialStripes_01" and math.min(size.X,size.Y,size.Z)>20 then return end
        local id=string.format("%s_%.0f_%.0f_%.0f",name,size.X,size.Y,size.Z)
        local mid=s.mids[id]
        if not W.valid(mid) then
            mid=c:CreateDynamicMaterialInstance(0,mat,FName("None"))
            if not W.valid(mid) then return end
            mid:SetVectorParameterValue(FName("Size"),{R=size.X,G=size.Y,B=size.Z,A=0})
            mid:SetScalarParameterValue(FName("Wet"),s.wet)
            local iron=Skin.IRON[name]
            if iron then
                mid:SetVectorParameterValue(FName("Tint"),{R=iron[1],G=iron[2],B=iron[3],A=1})
                mid:SetScalarParameterValue(FName("Rust"),iron[4])
                mid:SetScalarParameterValue(FName("MetalWall"),iron[5])
            end
            s.mids[id]=mid
            s.count=s.count+1
        else c:SetMaterial(0,mid) end
    end
end
function Skin.close() W.skin=nil end
function Skin.clear(m) W.skin=nil m.skins=nil end
function Skin.reset(m)
    local s=m.skins
    if s then s.wet,s.rain,s.sent=Skin.WET.hunt,0,nil end
end

function Skin.tick(m,dt)
    local s=m.skins
    if not s or dt<=0 or s.count==0 then return end
    local want=Skin.WET[m.atmosphere and m.atmosphere.phase or "hunt"] or Skin.WET.hunt
    s.wet=want>s.wet and math.min(want,s.wet+Skin.SOAK*dt) or math.max(want,s.wet-Skin.DRY*dt)
    -- No drops land in the puddles under the roof you are standing beneath.
    s.rain=m.life and m.life.air and m.life.air.rain*(1-(m.life.roof or 0)) or 0
    local key=math.floor(s.wet*50+.5)*100+math.floor(s.rain*20+.5)
    if key==s.sent then return end
    s.sent=key
    for id,mid in pairs(s.mids) do
        if W.valid(mid) then
            mid:SetScalarParameterValue(FName("Wet"),s.wet)
            mid:SetScalarParameterValue(FName("Rain"),s.rain)
        else s.mids[id]=nil end
    end
end

return Skin
