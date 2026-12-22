-- The Scrape: what the collapse looks like from the deck and from the shore.
--   lurch   the hull goes down in drops, one for every beat, not on a slope
--   loose   the parts that break away are the parts themselves. They tumble,
--           they hit the sea, and they hit you if you are under them
--   fire    it takes the decks one stretch at a time as the lamps go out, so
--           the way off is lit by what is chasing you. The flame is the hitbox
--   sea     where the hull meets the water the water stands up, then boils
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local v,add,len=W.v,W.add,W.len

local Fall={}
Fall.BURN=230          -- radius seen and radius that burns
Fall.HEAT=5            -- damage, twice a second
-- {hull offset, collapse progress at which it catches, size}
Fall.FIRES={
    {v(-400,-700,7350),0,2.6},
    {v(-1250,-2440,350),.03},{v(1250,2440,350),.05},
    {v(5200,-2500,800),.10},{v(-5200,2500,800),.13},
    {v(1700,-2980,0),.18},{v(-1700,2980,0),.22},
    {v(-3300,-2980,350),.30},{v(3300,2980,350),.36},
    {v(-5800,-2650,0),.46},{v(5800,2650,0),.52},
}
-- Where the hull can meet the water, and where it then boils.
Fall.KEEL={v(8900,-1500,-2300),v(8900,1500,-2300),v(3000,-3400,-2700),v(3000,3400,-2700),v(-4600,-3400,-2700),v(-4600,3400,-2700)}
Fall.CHAIN={v(6200,-1500,700),v(3900,1500,700),v(1500,-1600,900),v(-1300,1600,900),v(-3900,-1500,700),v(-6200,1500,700)}
Fall.LINK=.24          -- seconds between boilers

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end

function Fall.build(m,p)
    local f={fires={},surges={},steam={},blasts={},nextBlast=0,pour=0,wake=0}
    m.fall=f
    if not (m.fxClass and next(m.fxClass)) then return f end
    local hp,hr=m:getHullFrame()
    for i,s in ipairs(Fall.FIRES) do
        local k=s[3] or 1
        local smoke=Fx.make(m,"Plume",{off=s[1],hidden=true,set={Rise=1500*k,Spread=165*k,Size0=150*k,Size1=640*k,Swirl=210*k,
            Opacity=.78,FadePow=1.2,HeatFall=5.2,Heat={8,8,8},Erode=.5,Glow={.4,.14,.025}}})
        if smoke then
            local fire={off=s[1],at=s[2],k=k,smoke=smoke,level=0}
            smoke.clock=i*.29%1
            if i<=5 then fire.spark=Fx.make(m,"Ember",{off=s[1],hidden=true,set={Rise=1900*k,Spread=170*k,Size=9*k,Swirl=240,Density=.55}}) end
            local lamp=W.lamp(p,L.localToWorld(add(s[1],v(0,0,190*k)),hp,hr),{R=1,G=.42,B=.13,A=1},2700*k,0)
            if W.valid(lamp) then
                m.fxActors[#m.fxActors+1]=lamp
                lamp:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
                fire.lamp=lamp.PointLightComponent
            end
            f.fires[#f.fires+1]=fire
        end
    end
    for i in ipairs(Fall.KEEL) do
        f.surges[i]=Fx.make(m,"Fall",{parent=false,hidden=true,wide=3,set={Loop=0,Stagger=.3,Box=1,Extent={2600,420,40},Life=6,Gravity=980,Out=420,
            Up=3000,Drop=150,Size=560,Grow=1.7,Stretch=.0009,Opacity=.8}})
        f.steam[i]=Fx.make(m,"Plume",{parent=false,hidden=true,wide=2,set={Rise=3000,Spread=1500,Size0=420,Size1=1900,Swirl=420,Opacity=.42,FadePow=1.4,Erode=.6}})
    end
    f.ring=Fx.make(m,"Ripple",{parent=false,hidden=true,scale=v(3,3,1),set={Radius=5200,Inner=.3,R0=4,Opacity=.8}})
    for i=1,#Fall.CHAIN do
        f.blasts[i]=Fx.make(m,"Plume",{parent=false,hidden=true,wide=2,set={Loop=0,Stagger=.2,Rise=2600,Spread=430,Size0=420,Size1=1700,Swirl=330,
            Opacity=.92,FadePow=1.2,HeatFall=5.5,Heat={13,13,13},Erode=.5,Glow={.6,.2,.03}}})
    end
    f.air=Fx.make(m,"Ember",{parent=false,hidden=true,set={Rise=2600,Spread=3400,Size=8,Swirl=520,Density=.7}})
    local flash=W.lamp(p,m:toWorld(v(0,0,-6000)),{R=1,G=.55,B=.22,A=1},9000,0)
    if W.valid(flash) then m.fxActors[#m.fxActors+1]=flash f.flash=flash end
    return f
end

function Fall.clear(m) m.fall=nil end
function Fall.reset(m)
    local f=m.fall
    if not f then return end
    f.chain,f.pour,f.flashed,f.wake,f.keel,f.burnAt=nil,0,nil,0,nil,nil
    for _,x in ipairs(f.fires) do
        x.level=0 x.out=nil x.smoke:show(false)
        if x.spark then x.spark:show(false) end
        if x.lamp then x.lamp:SetIntensity(0) end
    end
    for _,set in ipairs({f.surges,f.blasts,f.steam}) do for _,h in pairs(set) do h.left=nil h.wet=0 h:show(false) end end
    if f.ring then f.ring.left=nil f.ring:show(false) end
    if f.air then f.air:show(false) end
    if f.flash then f.flash.PointLightComponent:SetIntensity(0) end
end

-- One fireball with a light in it.
function Fall.blast(m,p,wp,size)
    local f=m.fall
    if not f or #f.blasts==0 then return false end
    f.nextBlast=f.nextBlast%#f.blasts+1
    f.blasts[f.nextBlast]:burst(wp,3.4+size)
    if f.flash then f.flash:K2_SetActorLocation(add(wp,v(0,0,400)),false,{},true) f.flashed=size end
    return true
end
function Fall.chain(m) if m.fall then m.fall.chain=0 end end

-- A real part comes away: a loose copy of it falls, the original is put aside
-- by the caller. parts = other actors that ride on it.
function Fall.copy(p,actor,with)
    local function copy(src)
        local c0=src.StaticMeshComponent
        if not W.valid(c0) or not W.valid(c0.StaticMesh) then return nil end
        local at,rot=W.copy(src:K2_GetActorLocation()),src:K2_GetActorRotation()
        rot={Pitch=rot.Pitch,Yaw=rot.Yaw,Roll=rot.Roll}
        local a=p:GetWorld():SpawnActor(StaticFindObject("/Script/Engine.StaticMeshActor"),at,rot)
        if not W.valid(a) then return nil end
        local c=a.StaticMeshComponent
        c:SetMobility(2)
        c:SetCollisionEnabled(0)
        c:SetStaticMesh(c0.StaticMesh)
        c:SetGenerateOverlapEvents(false)
        for i=0,c0:GetNumMaterials()-1 do c:SetMaterial(i,c0:GetMaterial(i)) end
        local s=src:GetActorScale3D()
        a:SetActorScale3D(v(s.X,s.Y,s.Z))
        return a,at,rot,s,c0.StaticMesh
    end
    local a,at,rot,s,mesh=copy(actor)
    if not a then return nil end
    local riders={}
    for _,src in ipairs(with or {}) do
        local r=copy(src)
        if r then r:K2_AttachToActor(a,FName("None"),1,1,1,false) riders[#riders+1]=r end
    end
    return a,at,rot,s,mesh,riders
end
function Fall.loose(m,p,actor,vel,spin,opt)
    if not (m.fxClass and next(m.fxClass)) or not W.valid(actor) then return nil end
    opt=opt or {}
    local a,at,rot,s,mesh,riders=Fall.copy(p,actor,opt.riders)
    if not a then return nil end
    local b=mesh:GetBounds()
    local com=opt.com or v(b.Origin.X*s.X,b.Origin.Y*s.Y,b.Origin.Z*s.Z)
    local e=v(b.BoxExtent.X*s.X,b.BoxExtent.Y*s.Y,b.BoxExtent.Z*s.Z)
    local d={actor=a,riders=riders,real=true,com=com,rot0=rot,pos=L.localToWorld(com,at,rot),
        rot={Pitch=0,Yaw=0,Roll=0},vel=vel,spin=spin,age=0,ttl=opt.ttl or 14,splashed=false,
        radius=opt.radius or clamp((e.X+e.Y+e.Z)/3*.7,120,900),force=opt.force or clamp(math.max(e.X,e.Y,e.Z)/1600,.25,1)}
    m.collapse.debris[#m.collapse.debris+1]=d
    return d
end

-- Called from the debris loop for the real parts. Returns true once spent.
function Fall.tumble(m,p,d,pos,dt)
    if d.splashed then
        -- Steel in water: it slows, and it goes down.
        local k=math.exp(-dt*1.5)
        d.vel=v(d.vel.X*k,d.vel.Y*k,d.vel.Z*k-650*(1-k))
        for _,n in ipairs({"X","Y","Z"}) do d.spin[n]=d.spin[n]*k end
    else d.vel=add(d.vel,v(0,0,-980*dt)) end
    d.pos=add(d.pos,d.vel,dt)
    d.rot.Pitch,d.rot.Yaw,d.rot.Roll=d.rot.Pitch+d.spin.X*dt,d.rot.Yaw+d.spin.Y*dt,d.rot.Roll+d.spin.Z*dt
    local rot=L.composeRot(d.rot0,d.rot)
    local arm=L.localToWorld(d.com,v(0,0,0),rot)
    d.actor:K2_SetActorLocationAndRotation(add(d.pos,arm,-1),rot,false,{},true)
    local sea=seaZ(m)
    if not d.splashed and d.pos.Z<sea+80 then
        d.splashed=true
        d.vel=v(d.vel.X*.35,d.vel.Y*.35,d.vel.Z*.35)
        Life.splash(m,v(d.pos.X,d.pos.Y,sea),d.force)
        W.fxAt(p,"waterSplash",d.pos,.85-.35*d.force,.95,"fall_splash")
        W.fxAt(p,"distantImpact",d.pos,.8-.25*d.force,.9,"fall_impact")
    end
    if pos and not d.struck and not d.splashed and d.age>.15 and len(add(pos,d.pos,-1))<d.radius then
        d.struck=true
        require("colossus_lantern").hurt(p,m,pos,d.pos,20,v(d.vel.X*.5,d.vel.Y*.5,320))
        W.fxAt(p,"impactLarge",pos,.7,1,"fall_struck")
    end
end
function Fall.destroy(d) for _,r in ipairs(d.riders or {}) do W.destroy(r) end end

function Fall.tick(m,p,pos,dt)
    local f=m.fall
    if not f or dt<=0 then return end
    local co=m.collapse
    local falling=co and co.active or false
    local wreck=m.stage=="escaped" or m.stage=="failed"
    if not falling and not wreck then return end
    local u=m.loco.collapseProgress or 0
    local sea=seaZ(m)
    local air=m.life and m.life.air
    local flash=m.atmosphere and m.atmosphere.flashNow or 0
    if wreck then f.wake=f.wake+dt end
    local cool=wreck and .22+.78*math.exp(-f.wake*.05) or 1

    -- Decks on fire. Water puts them out for good.
    for i,x in ipairs(f.fires) do
        local wp=m:getDeckPoint(x.off)
        if wp.Z<sea+40 and x.level>.05 and not x.out then
            x.out=true
            W.vfx(p,"steam",wp,4)
            W.fxAt(p,"hiss",wp,.7,.8,"fall_quench")
        end
        local want=(x.out or u<x.at and not (wreck and x.level>0)) and 0 or cool
        if want>0 and x.level==0 then
            W.fxAt(p,"explosion",wp,.95,.6,"fall_catch",0)
            W.vfx(p,"mechBoom",wp,1.4*x.k)
        end
        x.level=x.level+clamp(want-x.level,-dt*(x.out and 3 or .3),dt*.7)
        local on=x.level>.02
        x.smoke:show(on)
        if x.spark then x.spark:show(on) end
        if on then
            x.smoke:run(dt,.34)
            x.smoke:set("Density",clamp(x.level*1.1,0,1))
            local h=8*(.45+.55*x.level)
            x.smoke:vec("Heat",h,h,h)
            if air then
                x.smoke:vec("Shade",air.shade[1]*.6,air.shade[2]*.6,air.shade[3]*.6)
                x.smoke:vec("SunCol",air.sun[1]*.5,air.sun[2]*.5,air.sun[3]*.5)
                x.smoke:vec("Wind",air.wind[1]*.12,air.wind[2]*.12,0)
            end
            if x.spark then x.spark:run(dt,.42) if air then x.spark:vec("Wind",air.wind[1]*.2,air.wind[2]*.2,0) end end
        end
        if x.lamp then
            local t=(m.time or 0)*9+i*2.3
            local want2=x.level*x.k*(62000+17000*math.sin(t)*math.sin(t*.37+i)+9000*math.sin(t*2.7))
            if on or (x.sent or 0)>0 then x.sent=on and want2 or 0 x.lamp:SetIntensity(x.sent) end
        end
        if on and x.level>.4 and pos and (m.time or 0)>=(f.burnAt or 0) then
            local d=add(pos,wp,-1)
            if d.X*d.X+d.Y*d.Y<(Fall.BURN*x.k)^2 and d.Z>-60 and d.Z<420*x.k then
                f.burnAt=(m.time or 0)+.5
                local keep=p.CharacterMovement and W.copy(p.CharacterMovement.Velocity)
                require("colossus_lantern").hurt(p,m,pos,wp,Fall.HEAT,keep or v(0,0,0))
                W.fxAt(p,"hiss",pos,1.2,.7,"fall_burn")
            end
        end
    end

    -- Boilers going off one after another down the length of the ship.
    if f.chain then
        local was=f.chain
        f.chain=f.chain+dt
        for i,o in ipairs(Fall.CHAIN) do
            local at=(i-1)*Fall.LINK
            if was<=at and f.chain>at then
                local wp=m:getDeckPoint(o)
                Fall.blast(m,p,wp,2)
                W.vfx(p,"megaBoom",wp,2.2)
                W.fxAt(p,"explosion",wp,.62-.03*i,1,"fall_chain_"..i)
                local b=m.loco.suspension
                if b then b.hv=b.hv+70 b.rv=b.rv+(i%2==0 and .5 or -.5) end
            end
        end
        if f.chain>#Fall.CHAIN*Fall.LINK then f.chain=nil end
    end
    for _,h in pairs(f.blasts) do
        if h:age(dt) and air then
            h:vec("Shade",air.shade[1]*.8,air.shade[2]*.8,air.shade[3]*.8) h:vec("SunCol",air.sun[1]*.6,air.sun[2]*.6,air.sun[3]*.6)
            h:vec("Wind",air.wind[1]*.3,air.wind[2]*.3,0)
        end
    end
    if f.flashed then
        f.flashed=f.flashed*math.exp(-dt*4.5)
        if f.flashed<.02 then f.flashed=nil end
        if f.flash then f.flash.PointLightComponent:SetIntensity((f.flashed or 0)*1100000) end
    end

    -- Hull against sea.
    local first=not f.keel
    f.keel=f.keel or {}
    local rise=0
    for i,o in ipairs(Fall.KEEL) do
        local wp=m:getDeckPoint(o)
        local was=f.keel[i]
        f.keel[i]=wp.Z
        local vz=was and (wp.Z-was)/dt or 0
        rise=rise+vz/#Fall.KEEL
        if was and was>sea and wp.Z<=sea and not first then
            local force=clamp(-vz/1500,.3,1)
            local s=f.surges[i]
            if s then
                s:set("Up",2000+2300*force)
                s:set("Density",.5+.5*force)
                s:burst(v(wp.X,wp.Y,sea+20),6,{Pitch=0,Yaw=m.loco.yaw,Roll=0})
            end
            if f.ring and not f.ring.left then f.ring:burst(v(wp.X,wp.Y,sea+24),8) end
            W.fxAt(p,"waterSplash",wp,.62-.18*force,1,"fall_sea_"..i)
            W.fxAt(p,"stoneShake",wp,.5,.6+.4*force,"fall_sea_shake")
            Life.scare(m,1.4)
        end
        local h=f.steam[i]
        if h then
            local deep=wp.Z<sea+120 and wp.Z>sea-4200
            h.wet=(h.wet or 0)+((deep and cool or 0)-(h.wet or 0))*(1-math.exp(-dt*.8))
            h:show(h.wet>.03)
            if h.on then
                h:move(v(wp.X,wp.Y,sea))
                h:run(dt,.15)
                h:set("Density",clamp(h.wet,0,1))
                if air then
                    local g=1+3*flash
                    h:vec("Shade",air.foam[1]*.62*g,air.foam[2]*.62*g,air.foam[3]*.62*g)
                    h:vec("SunCol",air.sun[1]*.6,air.sun[2]*.6,air.sun[3]*.6)
                    h:vec("Wind",air.wind[1]*.35,air.wind[2]*.35,0)
                end
            end
        end
    end
    for _,s in pairs(f.surges) do if s:age(dt) and air then
        local g=1+2.2*flash
        s:vec("Shade",air.foam[1]*g,air.foam[2]*g,air.foam[3]*g) s:vec("SunCol",air.sun[1]*.4,air.sun[2]*.4,air.sun[3]*.4)
    end end
    if f.ring and f.ring:age(dt) and air then f.ring:vec("Shade",air.foam[1]*.8,air.foam[2]*.8,air.foam[3]*.8) end
    -- A hull coming up sheds the bay over both sides (drawn by the Shake's sheets).
    f.pour=math.max(clamp(rise/700,0,1),(f.pour or 0)-dt*.16)

    -- The air itself is burning by the end.
    if f.air then
        local d=falling and clamp(.15+u*.85,0,1) or math.max(0,.5-f.wake*.08)
        f.air:show(d>.02 and pos~=nil)
        if f.air.on then
            f.air:move(add(pos,v(0,0,-900)))
            f.air:run(dt,.17)
            f.air:set("Density",d*.8)
            if air then f.air:vec("Wind",air.wind[1]*.35,air.wind[2]*.35,0) end
        end
    end
end

return Fall
