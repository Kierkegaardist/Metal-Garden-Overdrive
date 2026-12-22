-- The Scrape: its own grab, used as an anchor against it.
--   ready   a striped brake holds the winch at the head of the bow boom
--   fall    break the brake and forty metres of iron go into the bay
--   pay     the buckets bite the bottom and the ship walks out the cable
--   taut    the cable comes up straight and pulls the bow down with it: the
--           ship is on its knees for as long as the bottom holds
--   reel    it tears loose, and the winch brings the grab all the way back
-- Nothing here is a cutscene. The buckets hurt under them, the cable is where
-- it is drawn, and a hull that collapses leaves the grab where it lies.
local W=require("world")
local L=require("colossus_loco")
local Fall=require("colossus_fall")
local Life=require("colossus_life")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Anchor={}
Anchor.TIP=v(12350,0,2830)
Anchor.HUB=745         -- the hubs either side of the boom head
Anchor.HP=60
Anchor.DEPTH=4750        -- sheave to the lips of the buckets, as the grab hangs
Anchor.PAY=1.9           -- seconds of free cable after the bite
Anchor.HOLD=16
Anchor.REEL=7.5
Anchor.REST=48
Anchor.TILT=-3.4         -- degrees the bow is held down
Anchor.CRUSH=640         -- radius of the buckets, seen and hurting
Anchor.DAMAGE=34

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function ease(x) x=clamp(x,0,1) return x*x*(3-2*x) end
local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end

function Anchor.build(m,p,keep)
    local an={phase="off",age=0,hp=Anchor.HP,maxHp=Anchor.HP}
    m.anchor=an
    if not W.valid(m.grab) or not (m.fxClass and next(m.fxClass)) then return an end
    local hp,hr=m:getHullFrame()
    local at=L.localToWorld(Anchor.TIP,hp,hr)
    -- One hidden drum through the whole boom head, the size of the hubs, and a
    -- striped belt round each hub to show what is worth shooting.
    local lie=L.composeRot(hr,{Pitch=0,Yaw=0,Roll=90})
    local brake=keep(W.box(p,at,v(540,540,1800),"stripes",true,true,lie))
    if not W.valid(brake) then return an end
    an.belts={}
    for i,s in ipairs({1,-1}) do
        local a=m.spawnTransient("RamBelt",L.localToWorld(add(Anchor.TIP,v(0,s*Anchor.HUB,0)),hp,hr),lie,v(520,520,150),"stripes",true)
        if W.valid(a) then
            a:SetActorScale3D(v(1.95,1.95,2.2))
            a:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
            m.fxActors[#m.fxActors+1]=a
            an.belts[i]=a
            m:registerActor(a,"trim",false)
            m:alias(a,function() return true end,function() return an.phase=="ready" and an.brake or nil end)
        end
    end
    brake:SetActorHiddenInGame(true)
    brake:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    m:registerActor(brake,"anchor_brake",true,Anchor.TIP)
    an.brake=brake
    an.info=m.tracked[brake:GetAddress()]
    if m.prow then m:alias(m.prow,function(q)
        local x,z=q.X+6600-Anchor.TIP.X,q.Z-Anchor.TIP.Z
        return math.abs(q.Y)<960 and x*x+z*z<340^2
    end,function() return an.phase=="ready" and brake or nil end) end
    an.info.kind="anchor"
    an.info.hp,an.info.maxHp=Anchor.HP,Anchor.HP
    an.lines={}
    for i=1,2 do
        local c=W.box(p,m:toWorld(v(0,0,-6000)),v(30,30,100),"cable",false,true)
        c:SetActorHiddenInGame(true)
        m.fxActors[#m.fxActors+1]=c
        an.lines[i]=c
    end
    an.phase="ready"
    return an
end

local function showGrab(m,on)
    local list={m.grab}
    for _,j in ipairs(m.jaws or {}) do list[#list+1]=j.actor end
    if m.boss then list[#list+1]=m.boss.grabBand end
    for _,a in ipairs(list) do if W.valid(a) then a:SetActorHiddenInGame(not on) a:SetActorEnableCollision(on) end end
    local mount=m.boss and m.boss.grabMount
    if W.valid(mount) then
        mount:SetActorEnableCollision(on)
        local info=m.tracked[mount:GetAddress()]
        if info then info.revision=(info.revision or 0)+1 end -- lets go of any hook in it
    end
end

-- The grab that is out on its cable: it does not land on itself.
local function own(p,an)
    local list={p}
    for _,a in ipairs({an.copy or false,table.unpack(an.riders or {})}) do if a and W.valid(a) then list[#list+1]=a end end
    return list
end
-- Iron on the bottom of the bay is as solid as iron on the ship.
local function harden(m,an)
    for i,a in ipairs({an.copy,table.unpack(an.riders or {})}) do
        if W.valid(a) then
            local c=a.StaticMeshComponent
            c:SetCollisionProfileName(FName("BlockAllDynamic"),true)
            c:SetCollisionEnabled(3)
            m:registerActor(a,"grab_down_"..i,false)
        end
    end
end
local function arm(an,on)
    an.brake:SetActorEnableCollision(on)
    for _,a in ipairs(an.belts or {}) do if W.valid(a) then a:SetActorHiddenInGame(not on) a:SetActorEnableCollision(on) end end
end

local function scrap(m,an)
    if an.copy then
        for _,a in ipairs({an.copy,table.unpack(an.riders or {})}) do if W.valid(a) and a.GetAddress then m.tracked[a:GetAddress()]=nil end end
        for _,a in ipairs(an.riders or {}) do W.destroy(a) end W.destroy(an.copy)
    end
    an.copy,an.riders=nil,nil
    for _,c in ipairs(an.lines or {}) do c:SetActorHiddenInGame(true) end
    an.shown=nil
end

function Anchor.reset(m)
    local an=m.anchor
    if not an or not an.brake then return end
    if an.copy then showGrab(m,true) end
    scrap(m,an)
    an.phase,an.age="ready",0
    an.maxHp=math.floor(Anchor.HP*((m.config and m.config.hpScale) or 1)+.5)
    an.hp=an.maxHp
    an.info.hp,an.info.maxHp=an.hp,an.maxHp
    an.tilt=0
    m.loco.tether=0
    arm(an,true)
end
function Anchor.clear(m)
    if m.anchor then scrap(m,m.anchor) end
    m.anchor=nil
end
-- True while the grab is anywhere but on its hook.
function Anchor.out(m) local a=m.anchor return a~=nil and a.copy~=nil end

-- Where the sheave end of the grab goes when its lips are at `lip` and the
-- cable runs up to `tip`: the falls always point at the boom.
function Anchor.pose(lip,tip,yaw)
    local up=unit(add(tip,lip,-1))
    local fwd=v(math.cos(yaw),math.sin(yaw),0)
    local d=fwd.X*up.X+fwd.Y*up.Y+fwd.Z*up.Z
    fwd=unit(add(fwd,up,-d))
    local right=v(up.Y*fwd.Z-up.Z*fwd.Y,up.Z*fwd.X-up.X*fwd.Z,up.X*fwd.Y-up.Y*fwd.X)
    return add(lip,up,math.min(Anchor.DEPTH,len(add(tip,lip,-1)))),L.basisToRot(fwd,right,up)
end

function Anchor.hit(p,m,damage,weapon,point,charge)
    local an=m.anchor
    if not an or an.phase~="ready" then return false end
    local wp=point or m:getDeckPoint(Anchor.TIP)
    W.vfx(p,"sparks",wp,1.6)
    W.fxAt(p,"ring",wp,.7,.8,"anchor_hit")
    if m.stage~="hunt" or m.wake then return false end
    an.hp=math.max(0,an.hp-damage)
    an.info.hp=an.hp
    m:feedbackHit(p,wp,"WINCH BRAKE",an.hp,an.maxHp,an.hp==0)
    if an.hp==0 then Anchor.drop(p,m) end
    return weapon=="coil" and (charge or 0)>=.45
end

function Anchor.drop(p,m)
    local an=m.anchor
    if not an or an.phase~="ready" then return false end
    local riders={}
    for _,j in ipairs(m.jaws or {}) do riders[#riders+1]=j.actor end
    if m.boss and W.valid(m.boss.grabBand) then riders[#riders+1]=m.boss.grabBand end
    local copy,at,rot,_,_,on=Fall.copy(p,m.grab,riders)
    if not copy then return false end
    an.copy,an.riders=copy,on
    an.yaw=math.rad(rot.Yaw)
    local tip=m:getDeckPoint(Anchor.TIP)
    local up=L.localToWorld(v(0,0,1),v(0,0,0),rot)
    an.lip=add(at,up,-Anchor.DEPTH)
    an.vel=v(0,0,-120)
    an.phase,an.age,an.struck="fall",0,false
    showGrab(m,false)
    for i,a in ipairs(an.belts or {}) do
        local out=add(m:getDeckPoint(add(Anchor.TIP,v(0,i==1 and 900 or -900,0))),tip,-1)
        Fall.loose(m,p,a,add(v(0,0,380),out,.55),v(60,20,140),{force=.25,radius=1})
    end
    arm(an,false)
    W.vfx(p,"mechBoom",tip,2.2)
    W.vfx(p,"sparks",tip,5)
    W.fxAt(p,"impactLarge",tip,.55,1,"anchor_snap")
    W.fxAt(p,"metalScreech",tip,.62,1,"anchor_run")
    W.fxAt(p,"hoist",tip,1.7,1,"anchor_whir")
    local b=m.loco.suspension
    if b then b.pv=b.pv+3.2 end        -- the bow springs up without the load
    Life.scare(m,1)
    if m.stats then m.stats.anchored=(m.stats.anchored or 0)+1 end
    if m.rewardSiphon then m:rewardSiphon(p,20,"anchor") end
    m:announce("BRAKE GONE — THE GRAB IS FALLING",2.4)
    return true
end

local function draw(m,an,tip)
    local head,rot=Anchor.pose(an.lip,tip,an.yaw)
    an.copy:K2_SetActorLocationAndRotation(head,rot,false,{},true)
    local d=add(tip,head,-1)
    local far=len(d)
    local r=math.rad(rot.Yaw)
    for i,c in ipairs(an.lines) do
        local on=far>120
        if an.shown~=on then c:SetActorHiddenInGame(not on) end
        if on then
            local side=(i==1 and 1 or -1)*420
            local o=v(-math.sin(r)*side,math.cos(r)*side,0)
            -- A loaded cable sings: the middle of it never quite stands still.
            local mid=add(add(head,d,.5),o)
            local dir=unit(d)
            local pr={Yaw=math.deg(math.atan(dir.Y,dir.X)),Pitch=math.deg(math.asin(clamp(dir.Z,-1,1)))-90,Roll=0}
            c:K2_SetActorLocationAndRotation(mid,pr,false,{},true)
            c:SetActorScale3D(v(.30,.30,far/100))
        end
    end
    an.shown=far>120
end

local function jaws(an,open)
    if an.open and math.abs(an.open-open)<.2 then return end
    an.open=open
    for i,a in ipairs(an.riders or {}) do
        if i<=2 and W.valid(a) then a.StaticMeshComponent:K2_SetRelativeRotation({Pitch=0,Yaw=(i-1)*180,Roll=-open},false,{},true) end
    end
end

function Anchor.tick(m,p,pos,dt,runState)
    local an=m.anchor
    if not an or not an.brake or dt<=0 then return end
    an.age=an.age+dt
    local tip=m:getDeckPoint(Anchor.TIP)
    local sea=seaZ(m)
    local want=0
    local lost=m.stage~="hunt"
    if an.phase=="ready" then
        -- The band drags on its drum: that is what gives it away.
        if not lost and not m.impervious and not m.wake and m.time>=(an.sparkAt or 0) then
            an.sparkAt=m.time+1.7
            local s=an.sparkSide==1 and -1 or 1
            an.sparkSide=s
            W.vfx(p,"sparks",m:getDeckPoint(add(Anchor.TIP,v(0,s*(Anchor.HUB+90),-230))),1.8)
        end
        return
    elseif an.phase=="fall" then
        an.vel.Z=an.vel.Z-980*dt
        an.lip=add(an.lip,an.vel,dt)
        jaws(an,math.min(34,6+an.age*22))
        if pos and not an.struck then
            local d=add(pos,an.lip,-1)
            if d.X*d.X+d.Y*d.Y<Anchor.CRUSH^2 and d.Z>-200 and d.Z<1300 then
                an.struck=true
                local away=unit(v(d.X,d.Y,0))
                if len(away)<.1 then away=v(1,0,0) end
                require("colossus_lantern").hurt(p,m,pos,an.lip,Anchor.DAMAGE,add(v(0,0,300),away,1300))
            end
        end
        if not an.floor then
            local hit=W.hit(p,an.lip,add(an.lip,v(0,0,-20000)),nil,own(p,an))
            an.floor=math.max(sea-420,hit and hit.Z or sea-420)
        end
        if an.lip.Z<=an.floor then
            an.lip.Z=an.floor
            an.phase,an.age="pay",0
            harden(m,an)
            local wet=an.floor<sea+60
            if wet then Life.splash(m,v(an.lip.X,an.lip.Y,sea),1) end
            W.vfx(p,"excavate",v(an.lip.X,an.lip.Y,math.max(sea,an.floor)+60),5)
            W.fxAt(p,wet and "waterSplash" or "explosion",an.lip,.5,1,"anchor_bite")
            W.fxAt(p,"stoneShake",an.lip,.55,1,"anchor_shake")
            if pos and runState then runState.dip=math.max(runState.dip or 0,3*(1-clamp(len(add(pos,an.lip,-1))/22000,0,1))) end
        end
    elseif an.phase=="pay" then
        jaws(an,34*(1-ease(an.age/.5)))
        if math.floor(an.age/.3)~=math.floor((an.age-dt)/.3) then W.vfx(p,"sparks",tip,2.6) end
        if lost then an.phase,an.age="lost",0
        elseif an.age>=Anchor.PAY then
            an.phase,an.age="taut",0
            local hull=m:toWorld(m.loco.hullPos)
            W.fxAt(p,"metalScreech",tip,.46,1,"anchor_taut")
            W.fxAt(p,"foghorn2",hull,.7,1,"anchor_cry")
            W.fxAt(p,"impactLarge",tip,.42,1,"anchor_jerk")
            W.vfx(p,"mechBoom",tip,1.8)
            local b=m.loco.suspension
            if b then b.pv=b.pv-7 b.hv=b.hv-420 end
            if m.loco.kneelTarget==0 or m.boardTime then
                m.boardTime=math.max(m.boardTime or 0,Anchor.HOLD)
                m:setKneel(true)
            end
            if runState then runState.dip=math.max(runState.dip or 0,2.4) end
            m:announce("ANCHORED BY ITS OWN GRAB — BOARD IT NOW",3.4)
        end
    elseif an.phase=="taut" then
        want=Anchor.TILT+.18*math.sin(m.time*23)*math.sin(m.time*3.1)
        if math.floor(an.age/1.3)~=math.floor((an.age-dt)/1.3) then
            W.fxAt(p,({"creak","creak2","creak3"})[math.floor(an.age/1.3)%3+1],tip,.62,.8,"anchor_strain",0)
            W.vfx(p,"sparks",tip,2)
            W.vfx(p,"dust",v(an.lip.X,an.lip.Y,math.max(sea,an.floor)+40),2.4)
        end
        if lost then an.phase,an.age="lost",0
        elseif not m.boardTime or m.loco.kneelTarget==0 or an.age>40 then
            an.phase,an.age="reel",0
            an.from=W.copy(an.lip)
            if an.floor<sea+60 then Life.splash(m,v(an.lip.X,an.lip.Y,sea),.7) end
            W.vfx(p,"excavate",v(an.lip.X,an.lip.Y,math.max(sea,an.floor)+60),5)
            W.fxAt(p,"stoneShake",an.lip,.7,.9,"anchor_tear")
            W.fxAt(p,"hoist",tip,.7,.95,"anchor_reel")
            local b=m.loco.suspension
            if b then b.pv=b.pv+6 end
            m:announce("IT TORE LOOSE",1.8)
        end
    elseif an.phase=="reel" then
        if lost then an.phase,an.age="lost",0
        else
            -- Out of the mud, then home along the cable with the swing dying in it.
            local u=ease(an.age/Anchor.REEL)
            local rot=m.grab:K2_GetActorRotation()
            local up=L.localToWorld(v(0,0,1),v(0,0,0),{Pitch=rot.Pitch,Yaw=rot.Yaw,Roll=rot.Roll})
            local home=add(W.copy(m.grab:K2_GetActorLocation()),up,-Anchor.DEPTH)
            local swing=700*math.sin(an.age*1.5)*(1-u)*math.min(1,an.age)
            an.lip=add(add(an.from,add(home,an.from,-1),u),v(math.cos(an.yaw)*swing,math.sin(an.yaw)*swing,0))
            jaws(an,3)
            if math.floor(an.age/.9)~=math.floor((an.age-dt)/.9) then W.fxAt(p,"hoist",tip,.8+.05*an.age,.7,"anchor_winch",0) end
            if an.age>=Anchor.REEL then
                scrap(m,an)
                an.floor=nil
                showGrab(m,true)
                W.fxAt(p,"heavyDoor",tip,.6,1,"anchor_home")
                an.phase,an.age="rest",0
            end
        end
    elseif an.phase=="lost" then
        -- The ship is going down without it. The cable parts, the grab stays.
        if an.shown then for _,c in ipairs(an.lines) do c:SetActorHiddenInGame(true) end an.shown=nil end
        if an.age<=dt then an.vel=v(0,0,0) end
        if an.lip.Z>(an.floor or sea-420) then
            an.vel.Z=an.vel.Z-980*dt
            local fall=an.vel.Z*dt
            an.lip.Z=an.lip.Z+fall
            an.copy:K2_SetActorLocationAndRotation(add(W.copy(an.copy:K2_GetActorLocation()),v(0,0,fall)),an.copy:K2_GetActorRotation(),false,{},true)
            if an.lip.Z<=(an.floor or sea-420) then Life.splash(m,v(an.lip.X,an.lip.Y,sea),1) end
        end
    elseif an.phase=="rest" then
        if an.age>=Anchor.REST and not lost then
            an.phase,an.age="ready",0
            an.hp=an.maxHp
            an.info.hp=an.hp
            arm(an,true)
            W.fxAt(p,"gear",tip,.7,.8,"anchor_brake_on")
        end
    end
    an.tilt=(an.tilt or 0)+(want-(an.tilt or 0))*(1-math.exp(-dt*1.8))
    if math.abs(an.tilt)<.01 then an.tilt=0 end
    m.loco.tether=an.tilt
    if an.copy and an.phase~="lost" then draw(m,an,tip) end
end

return Anchor
