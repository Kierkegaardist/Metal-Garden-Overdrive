-- The Scrape: effect kit. Thin handles over the cooked swarm meshes (BP_Fx_*):
-- one actor and one draw call each, thrown by the vertex shader, no collision
-- and no simulation. They live outside the course's actor budget because
-- nothing in the fight can touch or stand on them.
local W=require("world")
local L=require("colossus_loco")

local Fx={}
Fx.BUDGET=164      -- swarms. Lamps and soot shells share the list below but not this count
Fx.NAMES={"Plume","Fall","Ember","Gull","Rain","Beam","Ripple"}

local Handle={}
Handle.__index=Handle

function Handle:set(name,value)
    local old=self.sent[name]
    if old and math.abs(old-value)<1e-4*(1+math.abs(value)) then return end
    self.sent[name]=value
    if W.valid(self.mid) then self.mid:SetScalarParameterValue(FName(name),value) end
end
function Handle:vec(name,x,y,z)
    local o=self.sent[name]
    if o then
        local d=math.abs(o[1]-x)+math.abs(o[2]-y)+math.abs(o[3]-z)
        if d<2e-3*(math.abs(x)+math.abs(y)+math.abs(z)+1e-3) then return end
        o[1],o[2],o[3]=x,y,z
    else
        self.sent[name]={x,y,z}
    end
    if W.valid(self.mid) then self.mid:SetVectorParameterValue(FName(name),{R=x,G=y,B=z,A=1}) end
end
function Handle:show(on)
    on=on==true
    if self.on==on then return end
    self.on=on
    if W.valid(self.actor) then self.actor:SetActorHiddenInGame(not on) end
end
-- A phase in cycles, so a changing rate never makes the swarm jump.
function Handle:run(dt,rate)
    self.clock=(self.clock+dt*rate)%1
    self:set("Clock",self.clock)
end
function Handle:move(pos,rot)
    W.place(self.actor,pos,rot or {Pitch=0,Yaw=0,Roll=0},not self.loose)
end
-- One throw. The swarm hides itself again once it has landed.
function Handle:burst(pos,seconds,rot)
    if pos then self:move(pos,rot) end
    self.left,self.span=seconds,seconds
    self:set("Clock",0)
    self:show(true)
end
function Handle:age(dt)
    if not self.left then return false end
    self.left=self.left-dt
    if self.left<=0 then self.left=nil self:show(false) return false end
    self:set("Clock",1-self.left/self.span)
    return true
end

-- off/rot are in the frame of parent (hull by default). parent=false stays loose.
-- upright: rides its parent but keeps its own heading and size, whatever that one does.
function Fx.make(m,kind,opt)
    local cls=m.fxClass and m.fxClass[kind]
    if not cls then return nil end
    opt=opt or {}
    m.fxActors=m.fxActors or {}
    if (m.fxMade or 0)>=Fx.BUDGET then return nil end
    local pos,rot
    if opt.parent==false then pos,rot=m:toWorld(W.v(0,0,-6000)),{}
    else
        local hp,hr=m:getHullFrame()
        if opt.pos then pos,rot=opt.pos,opt.rot or {}
        else pos,rot=L.localToWorld(opt.off or W.v(0,0,0),hp,hr),opt.rot and L.composeRot(hr,opt.rot) or hr end
    end
    local ok,a=pcall(function() return m.fxWorld:GetWorld():SpawnActor(cls,pos,rot) end)
    if not ok or not W.valid(a) then return nil end
    m.fxActors[#m.fxActors+1]=a
    m.fxMade=(m.fxMade or 0)+1
    local c=a.StaticMeshComponent
    W.overWater(c)
    local mid=c:CreateDynamicMaterialInstance(0,c:GetMaterial(0),FName("None"))
    local h=setmetatable({actor=a,mid=mid,sent={},clock=0,on=true,loose=opt.parent==false},Handle)
    if opt.parent~=false then
        local to=opt.parent or m.hullRoot
        if W.valid(to) then
            a:K2_AttachToActor(to,FName("None"),1,1,1,false)
            -- Smoke rises straight up however far the ship has rolled.
            if opt.upright and c.SetAbsolute then
                c:SetAbsolute(false,true,true)
                c:K2_SetWorldRotation(opt.rot or {Pitch=0,Yaw=0,Roll=0},false,{},true)
                a:SetActorScale3D(opt.scale or W.v(1,1,1))
            elseif (kind=="Plume" or kind=="Ember" or kind=="Gull") and c.SetAbsolute then
                c:SetAbsolute(false,true,false)
                c:K2_SetWorldRotation({Pitch=0,Yaw=0,Roll=0},false,{},true)
            end
        end
    end
    for k,x in pairs(opt.set or {}) do
        if type(x)=="table" then h:vec(k,x[1],x[2],x[3]) else h:set(k,x) end
    end
    if opt.wide then c:SetBoundsScale(opt.wide) end
    if opt.scale then a:SetActorScale3D(opt.scale) end
    if opt.hidden then h:show(false) end
    return h
end

function Fx.clear(m)
    for _,a in ipairs(m.fxActors or {}) do W.destroy(a) end
    m.fxActors,m.fxMade=nil,nil
end

return Fx
