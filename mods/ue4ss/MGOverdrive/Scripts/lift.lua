-- One moving collision root. All distances in cm, origin at boarding height.
local W=require("world")
local v=W.v
local Lift={}
Lift.__index=Lift
local folder="/Game/MGOverdrive/Lift/"
local function lookup(name,suffix,preload)
    local path=folder..name.."."..name..(suffix or "")
    local obj=StaticFindObject(path)
    -- Synchronous registry loads can stall inside ReceiveTick. Only the
    -- queued preparation callback may load a package.
    if preload and not W.valid(obj) then
        print("[OD] loading ",path,"\n")
        local registry=StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        obj=registry:GetAsset({ObjectPath=FName(path,EFindName.FNAME_Add)})
    end
    assert(W.valid(obj),"missing lift asset "..path)
    return obj
end
function Lift.prepare(backend)
    if backend=="mesh" then return lookup("SM_CageDeck",nil,true) end
    if backend=="blueprint" then return lookup("BP_CageLift","_C",true) end
end

function Lift:destroy()
    for _,part in ipairs(self.parts) do W.destroy(part.actor) end
    self.parts={}
    self.deck=nil
end

function Lift:place(z,teleport)
    for _,part in ipairs(self.parts) do
        if not W.valid(part.actor) then self:destroy() return false end
        local pos=W.add(self.base,part.offset)
        pos.Z=pos.Z+z
        part.actor:K2_SetActorLocation(pos,false,{},teleport)
    end
    self.height=z
    return true
end

function Lift:reset()
    self.phase,self.hold,self.running=0,self.dwell or 2,false
    self.speed=0
    self:place(0,true)
end

-- Park at either stop. A call in transit reverses without snapping.
function Lift:call(up)
    self.up,self.running,self.hold=up,true,0
end

function Lift:tick(dt)
    self.speed=0
    if not self.deck then return end
    local elapsed=dt
    if not self.running then
        if not self.cycle then return end
        self.hold=self.hold-dt
        if self.hold>0 then return end
        dt=-self.hold
        self:call(self.phase==0)
    end
    local t=math.max(0,math.min(1,self.phase+(self.up and dt or -dt)/4))
    self.phase=t
    local height=(self.travel or 900)*t*t*(3-2*t)
    if elapsed>0 then self.speed=(height-self.height)/elapsed end
    self:place(height,false)
    if t==0 or t==1 then self.running,self.hold=false,self.dwell or 2 end
end

function Lift.spawn(p,base,backend)
    local self=setmetatable({parts={},base=W.copy(base)},Lift)
    local function record(a,offset)
        assert(W.valid(a),"lift spawn failed")
        self.parts[#self.parts+1]={actor=a,offset=offset}
        return a
    end
    local function box(offset,size,material,solid)
        return record(W.box(p,W.add(base,offset),size,material,solid),offset)
    end
    local ok,err=pcall(function()
        if backend=="native" then
            self.deck=box(v(0,0,-24),v(480,360,48),"deck",true)
            for _,side in ipairs({-1,1}) do
                box(v(side*210,0,-61),v(40,350,28),"brace",false)
                box(v(side*239,0,-18),v(6,332,9),"amber",false)
                box(v(0,side*179,-28),v(420,6,14),"oxide",false)
            end
        else
            local cls,mesh
            if backend=="mesh" then
                mesh=lookup("SM_CageDeck")
                cls=StaticFindObject("/Script/Engine.StaticMeshActor")
            else
                assert(backend=="blueprint","unknown lift backend")
                cls=lookup("BP_CageLift","_C")
            end
            assert(W.valid(cls),"missing lift class")
            self.deck=record(p:GetWorld():SpawnActor(cls,base,{}),v(0,0,0))
            local c=self.deck.StaticMeshComponent
            c:SetMobility(2)
            if mesh then c:SetStaticMesh(mesh) end
            assert(W.valid(c.StaticMesh),"missing deck mesh")
            c:SetCollisionProfileName(FName("BlockAllDynamic"),true)
            c:SetCollisionEnabled(3)
            c:SetGenerateOverlapEvents(false)
        end
        self:reset()
    end)
    if not ok then self:destroy() error(err) end
    return self
end
return Lift
