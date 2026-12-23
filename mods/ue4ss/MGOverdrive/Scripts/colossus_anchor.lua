-- The Scrape: its own grab, used as an anchor against it.
--   ready   a striped brake holds the winch at the head of the bow boom
--   fall    break the brake and forty metres of iron go into the bay
--   pay     the buckets bite the bottom and the ship walks out the cable
--   taut    the cable comes up straight and pulls the bow down with it: the
--           ship is on its knees for as long as the bottom holds
--   reel    it tears loose, and the winch brings the grab all the way back
-- Nothing here is a cutscene. The buckets hurt under them, the cable is where
-- it is drawn, and a hull that collapses leaves the grab where it lies.
-- All of that is asleep now (m.hunt.all wakes it). In Act 2 the grab is the ship's own hook:
--   rear    it swings back on its cable, jaws shut, and looks at where your course leads
--   throw   out round the bow, then a straight run through that point. The aim no longer moves
--   stuck   it missed you and bit the hull, or a leg
--   home    the winch takes it back the way it came, with a rib door in its teeth if it got one
--   limp    its heart is dead: it hangs there and swings
-- This is the grab itself, not a copy: hooks and boots on it are on the real thing.
local W=require("world")
local L=require("colossus_loco")
local Fall=require("colossus_fall")
local Life=require("colossus_life")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local Boss=require("colossus_boss")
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
-- The throw.
Anchor.REAR={2.2,1.3,1.0}    -- warning: the first of the act, the others, once it is angry
Anchor.FIRST=1.0             -- seconds after the act has turned
Anchor.LOOK=5                -- the first one waits this long for you to look at the bow
Anchor.WAIT={6,8}           -- from one landing to the next warning
Anchor.WAIT_ANGRY={4.5,6}
Anchor.SPEED=23000           -- cm/s along its way
Anchor.FLIGHT={.55,.9}       -- shortest and longest time to the point it aims at
Anchor.SLOW=1.35             -- the first one takes this much longer
Anchor.REACH=17500           -- boom head to the point it aims at
Anchor.BEYOND=7000           -- how far past that point it still flies true
Anchor.TURN=1100             -- cm/s the aim can still be moved while it rears back
Anchor.SETTLE=.4             -- but quickly at first, before anybody can have answered it
Anchor.QUICK=2400
Anchor.STEADY=.65            -- seconds over which it judges your course: a weave is not a course
Anchor.BEND=.7               -- and longer still over how it curves
Anchor.JAWS=1100             -- how close to the middle of the jaws is a hit
Anchor.BODY=600              -- and to the block above them
Anchor.DOOR=2600             -- a door this close to where you will be draws it
Anchor.DOOR_OUT=3600
Anchor.HURT=60
Anchor.STUCK=1.5
Anchor.HOME={2.4,1.3}        -- seconds to winch it back; when another throw follows
Anchor.COCK=52               -- degrees it swings back
local HANG=v(Anchor.TIP.X,Anchor.TIP.Y,Anchor.TIP.Z-Anchor.DEPTH)
local PAWN=2                 -- ECC_Pawn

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
    if not an then return end
    an.fresh=true
    if not an.brake then Anchor.stow(m) an.phase,an.age="off",0 return end
    if an.copy then showGrab(m,true) end
    scrap(m,an)
    Anchor.stow(m)
    an.phase,an.age="ready",0
    an.maxHp=math.floor(Anchor.HP*((m.config and m.config.hpScale) or 1)+.5)
    an.hp=an.maxHp
    an.info.hp,an.info.maxHp=an.hp,an.maxHp
    an.tilt=0
    m.loco.tether=0
    arm(an,true)
end
function Anchor.clear(m)
    if m.anchor then scrap(m,m.anchor) Anchor.stow(m) end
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
    if m.stage~="hunt" or m.wake or not (m.hunt and m.hunt.all) then return false end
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

---------------------------------------------------------------- the throw
-- The ship as the throw sees it, in hull space: {x,x,y,y,z,z}, a little fat. Measured from the solid parts.
-- It only plans the way round. What the grab really meets is asked of the world as it flies.
local SHIP={
    {-6600,6600,-3700,3700,-3215,700},{-6290,6290,-4120,4120,-2000,3110},          -- hull, ribs over it
    {6600,9500,-3480,3480,-2985,1050},{9500,10100,-1500,1500,-1600,520},          -- bow, its brow
    {10100,10950,-820,820,-1500,250},                                             -- sounding lens
    {7400,9100,-1450,1450,1000,4700},{9100,11300,-700,700,2900,4400},             -- frame and boom
    {-3109,2309,-3653,2534,0,9906},{-10029,-6400,-3480,3480,-2971,6840},          -- crown, stern
    {-7050,7050,-2533,2533,-4400,-2985},                                         -- under the keel
    {4219,7049,1267,2533,-6235,-2985},{-7049,-4219,-2533,-1267,-6235,-2985},      -- ore chutes
    {-3830,560,2800,6120,-3855,2392},{-560,3830,-6120,-2800,-3855,2392},          -- boiler gantries
    {-3300,-1577,2400,5477,-4189,-2700},{1577,3300,-5477,-2400,-4189,-2700},      -- keel stairs
}
for _,x in ipairs({1,-1}) do for _,y in ipairs({1,-1}) do                         -- hips
    local x0,x1,y0,y1=3028*x,6200*x,2750*y,5642*y
    SHIP[#SHIP+1]={math.min(x0,x1),math.max(x0,x1),math.min(y0,y1),math.max(y0,y1),-3080,160}
end end
local THIGH,SHIN=1000,850

-- Where a to b first enters a box made r fatter: 0..1, or nil.
local function enters(s,a,b,r)
    local lo,hi=0,1
    local o,d=a.X,b.X-a.X
    for k=1,5,2 do
        if k==3 then o,d=a.Y,b.Y-a.Y elseif k==5 then o,d=a.Z,b.Z-a.Z end
        local x0,x1=s[k]-r,s[k+1]+r
        if d>-1e-6 and d<1e-6 then if o<x0 or o>x1 then return nil end
        else
            local t0,t1=(x0-o)/d,(x1-o)/d
            if t0>t1 then t0,t1=t1,t0 end
            if t0>lo then lo=t0 end
            if t1<hi then hi=t1 end
            if lo>hi then return nil end
        end
    end
    return lo
end
local function between(a,b,k) return v(a.X+(b.X-a.X)*k,a.Y+(b.Y-a.Y)*k,a.Z+(b.Z-a.Z)*k) end
-- From a point to a stretch.
local function gapTo(p,a,b)
    local dx,dy,dz=b.X-a.X,b.Y-a.Y,b.Z-a.Z
    local n=dx*dx+dy*dy+dz*dz
    local k=n>1 and clamp(((p.X-a.X)*dx+(p.Y-a.Y)*dy+(p.Z-a.Z)*dz)/n,0,1) or 0
    dx,dy,dz=p.X-a.X-dx*k,p.Y-a.Y-dy*k,p.Z-a.Z-dz*k
    return math.sqrt(dx*dx+dy*dy+dz*dz)
end
local function free(legs,a,b,r)
    for _,s in ipairs(SHIP) do if enters(s,a,b,r) then return false end end
    if legs then
        local n=math.ceil(len(add(b,a,-1))/700)
        for i=0,n do
            local q=between(a,b,i/n)
            for _,g in ipairs(legs) do if gapTo(q,g[1],g[2])<g[3]+r then return false end end
        end
    end
    return true
end
local function legsOf(m)
    local list={}
    local hp,hr=m:getHullFrame()
    for _,l in ipairs(m.loco.legs) do
        local knee=L.worldToLocal(m:toWorld(l.kneePos),hp,hr)
        list[#list+1]={L.worldToLocal(m:toWorld(l.hipPos),hp,hr),knee,THIGH}
        list[#list+1]={knee,L.worldToLocal(m:toWorld(l.anklePos or l.footPos),hp,hr),SHIN}
    end
    return list
end

-- Its way: from a to the corner c, round it, and straight on through g.
function Anchor.way(a,c,g)
    local d1,d2=add(a,c,-1),add(g,c,-1)
    local n1,n2=len(d1),len(d2)
    local r=math.min(3600,n1*.55,n2*.45)
    local p1,p2=add(c,unit(d1),r),add(c,unit(d2),r)
    local pts={a,p1}
    for i=1,7 do local k=i/8 pts[#pts+1]=between(between(p1,c,k),between(c,p2,k),k) end
    pts[#pts+1]=p2 pts[#pts+1]=g
    local w={pts=pts,at={0},c=c,run=p2,dir=unit(add(g,c,-1))}
    for i=2,#pts do w.at[i]=w.at[i-1]+len(add(pts[i],pts[i-1],-1)) end
    w.long=w.at[#pts] w.on=w.at[2] w.off=w.at[#pts-1]
    return w
end
-- d cm along it: the point, and the corner of the cable there. Past the end it flies straight on.
function Anchor.along(w,d)
    local pts,at=w.pts,w.at
    local bend=between(Anchor.TIP,w.c,ease((d-w.on*.5)/math.max(1,w.off-w.on*.5)))
    if d>=w.long then return add(pts[#pts],w.dir,d-w.long),bend end
    for i=2,#pts do
        if d<=at[i] then return between(pts[i-1],pts[i],math.max(0,d-at[i-1])/math.max(1,at[i]-at[i-1])),bend end
    end
end
-- Does it go clear of the ship all the way to the last fifteen metres, cable and all?
local function clear(w,legs)
    local start=add(Anchor.TIP,unit(add(w.c,Anchor.TIP,-1)),1400)
    if not free(nil,start,w.c,150) then return false end
    local stop=w.long-1500
    local last=Anchor.along(w,0)
    local n=math.max(4,math.ceil(stop/1800))
    for i=1,n do
        local d=stop*i/n
        local q,bend=Anchor.along(w,d)
        if not free(legs,last,q,stop-d>2500 and 700 or 300) then return false end
        if i>1 and not free(nil,q,bend,200) then return false end
        last=q
    end
    return true
end

-- Ways to come at a point, seen from it: degrees off the bow toward the open side, degrees up, how far.
-- Close to the hull it comes in steeply from outside, so a miss goes into the plate behind you.
local HOOKS={{52,4,8000},{66,6,8000},{80,8,8000},{38,4,8000},{95,10,8500},{60,28,8000},{85,35,8500},{25,0,8500},{55,-18,8000},
    {80,-20,8000},{25,-22,8000},{10,-12,9000},{10,40,8000}}
-- A door that is still shut near this point, in hull space.
local function doorBy(m,g)
    for _,r in ipairs(m.ribs or {}) do
        if r.at and r.door~="open" and not r.done then
            local d=L.worldToLocal(r.at,m:getHullFrame())
            if d.Y*g.Y>0 and math.abs(d.X-g.X)<Anchor.DOOR and math.abs(d.Z-g.Z)<Anchor.DOOR and math.abs(g.Y-d.Y)<Anchor.DOOR_OUT then return d end
        end
    end
end
function Anchor.aim(m,g,back,keep,legs)
    if len(add(g,Anchor.TIP,-1))>Anchor.REACH then return nil end
    local s=g.Y>=0 and 1 or -1
    local far=math.abs(g.Y)>9500 or g.X>9500
    local function try(i,side)
        local c
        if i==0 then c=add(between(Anchor.TIP,g,.5),v(0,0,300))
        else
            local h=HOOKS[i]
            local a,e=math.rad(h[1]),math.rad(h[2])
            c=add(g,v(math.cos(a)*math.cos(e),side*math.sin(a)*math.cos(e),math.sin(e)),h[3])
        end
        -- The corner stays over the water.
        if c.Z<m.anchor.sea+1200 then return end
        local w=Anchor.way(back(c),c,g)
        w.hook,w.side=i,side
        if clear(w,legs) then return w end
    end
    -- Beside a door it takes the way in that would end nearest to it. That is its mistake to make.
    local door=doorBy(m,g)
    if door then
        local best,gap
        for i=1,5 do
            local w=try(i,s)
            local miss=w and math.abs(g.X-w.dir.X/math.min(-.05,w.dir.Y*s)*math.max(0,math.abs(g.Y)-math.abs(door.Y))-door.X)
            if w and keep and keep.hook==i then miss=miss-250 end
            if w and (not gap or miss<gap) then best,gap=w,miss end
        end
        if best then return best end
    end
    if keep then local w=try(keep.hook,keep.side) if w then return w end end
    if far then local w=try(0,s) if w then return w end end
    for i=1,#HOOKS do local w=try(i,s) if w then return w end end
    if not far then local w=try(0,s) if w then return w end end
    for i=1,#HOOKS do local w=try(i,-s) if w then return w end end
end
-- Swung back, away from where it will go. Never into its own bow.
function Anchor.cocked(c,deg)
    local x,y=Anchor.TIP.X-c.X,Anchor.TIP.Y-c.Y
    local n=math.max(1,math.sqrt(x*x+y*y))
    x,y=x/n,y/n
    if x<.85 then x,y=.85,(c.Y>=0 and 1 or -1)*.527 end   -- out ahead, and a little to your side: clear of the lens
    local a=math.rad(deg)
    return add(Anchor.TIP,v(math.sin(a)*x,math.sin(a)*y,-math.cos(a)),Anchor.DEPTH)
end
local function cocked(c) return Anchor.cocked(c,Anchor.COCK) end

local function parts(m,fn)
    if m.grab then fn(m.grab) end
    for _,j in ipairs(m.jaws or {}) do if j.actor then fn(j.actor) end end
    local b=m.boss
    if b and b.grabMount then fn(b.grabMount) end
    if b and b.grabBand then fn(b.grabBand) end
end
-- Hooks in any of it let go.
local function letgo(m)
    parts(m,function(a)
        local info=W.valid(a) and m.tracked[a:GetAddress()]
        if info then info.revision=(info.revision or 0)+1 end
    end)
end
-- Steel this fast must not carry a body along or bat it away. Shots and hooks still meet it.
local function body(m,an,on)
    if an.soft==not on then return end
    an.soft=not on
    parts(m,function(a)
        local c=W.valid(a) and a.StaticMeshComponent
        if W.valid(c) and c.SetCollisionResponseToChannel then c:SetCollisionResponseToChannel(PAWN,on and 2 or 0) end
    end)
end
-- Takes the grab over from colossus.lua, which swings it as long as m.grabRot is there.
local function take(m,an)
    if an.held then return end
    local rot=m.grabRot or {Pitch=0,Yaw=0,Roll=0}
    an.held=rot
    local up=L.localToWorld(v(0,0,1),v(0,0,0),rot)
    an.q=add(Anchor.TIP,up,-Anchor.DEPTH)
    an.fwd=L.localToWorld(v(1,0,0),v(0,0,0),rot)
    an.up=up
    an.gape=3
    m.grabRot=nil
end
local function lines(an,on)
    for i,c in ipairs(an.lines or {}) do
        if (an.drawn and an.drawn[i] or false)~=on then c:SetActorHiddenInGame(not on) end
        if an.drawn then an.drawn[i]=on end
    end
end
function Anchor.stow(m)
    local an=m.anchor
    if not an then return end
    if an.warn and not an.warn.landed then an.warn.over=true end
    an.look=nil
    if an.held then
        m.grabRot=an.held
        m.grabPitch,m.grabRoll,m.grabPVel,m.grabRVel=0,0,0,0
        W.pose(m.grab or nil,Anchor.TIP,m.grabRot,true)
        letgo(m)
    end
    lines(an,false)
    body(m,an,true)
    if m.boss and m.boss.threat and m.boss.threat.kind=="hand" then m.boss.threat=nil end
    an.held,an.warn,an.way,an.frame,an.vel,an.live,an.slack,an.follow,an.rib,an.quiet=nil,nil,nil,nil,nil,nil,nil,nil,nil,nil
    an.lip,an.from,an.to,an.at,an.lands,an.q,an.fwd,an.up,an.was,an.pos=nil,nil,nil,nil,nil,nil,nil,nil,nil,nil
    an.clock,an.due,an.n,an.thrown,an.twice,an.swing=0,nil,0,0,nil,nil
    an.vel,an.bent,an.stood,an.sunk,an.back,an.back1,an.told,an.wants,an.bendq,an.bend0,an.sway,an.stiff=nil,nil,nil,0,nil,nil,nil,nil,nil,nil,nil,nil
    an.floor=nil
end

local function stretch(m,c,a,b,width,hp,hr)
    a,b=L.localToWorld(a,hp,hr),L.localToWorld(b,hp,hr)
    local d=add(b,a,-1)
    local far=len(d)
    local dir=unit(d)
    c:K2_SetActorLocationAndRotation(add(a,d,.5),{Yaw=math.deg(math.atan(dir.Y,dir.X)),Pitch=math.deg(math.asin(clamp(dir.Z,-1,1)))-90,Roll=0},false,{},true)
    c:SetActorScale3D(v(width,width,far/100))
end
-- Puts the grab with its lips at an.q, hanging from `to`, and draws the cable: boom, corner, grab.
local function place(m,an,to,bend,dt)
    local up=unit(add(to,an.q,-1))
    -- Ninety tons do not whip round a corner at once.
    if an.up and an.stiff then up=unit(between(an.up,up,1-math.exp(-an.stiff*dt))) end
    local f=an.fwd
    -- Its broad side turns back to where it hangs at home.
    if an.phase=="home" or an.phase=="ready" or an.phase=="limp" then f=add(f,v(1,0,0),3*dt) end
    f=add(f,up,-(f.X*up.X+f.Y*up.Y+f.Z*up.Z))
    if len(f)<.05 then f=v(up.Z,0,-up.X) end
    f=unit(f)
    an.fwd,an.up=f,up
    local right=v(up.Y*f.Z-up.Z*f.Y,up.Z*f.X-up.X*f.Z,up.X*f.Y-up.Y*f.X)
    local head=add(an.q,up,Anchor.DEPTH)
    W.pose(m.grab or nil,head,L.basisToRot(f,right,up))
    for _,j in ipairs(m.jaws or {}) do
        if j.rot.Roll~=-an.gape then j.rot.Roll=-an.gape W.pose(j.actor,nil,j.rot) end
    end
    local hp,hr=m:getHullFrame()
    an.lip=L.localToWorld(an.q,hp,hr)
    an.drawn=an.drawn or {false,false}
    bend=bend or Anchor.TIP
    an.bendq=bend
    for i,c in ipairs(an.lines or {}) do
        local a,b=i==1 and Anchor.TIP or bend,i==1 and bend or head
        local on=len(add(b,a,-1))>150
        if an.drawn[i]~=on then an.drawn[i]=on c:SetActorHiddenInGame(not on) end
        if on then stretch(m,c,a,b,.42,hp,hr) end
    end
end

local function wait(m,an)
    an.n=(an.n or 0)+1
    local r=m.hunt.angry and Anchor.WAIT_ANGRY or Anchor.WAIT
    return r[1]+(r[2]-r[1])*((an.n*.618)%1)
end
local function alive(p)
    local tools=p and p.BP_PlayerTools
    return tools and (tools["Current Player Health"] or 0)>0
end
local function may(m,p,pos)
    return m.stage=="hunt" and not m.wake and not m.impervious and m.hunt.phase=="hunt2" and Hunt.has(m,"hand") and pos and alive(p)
end
-- Everything of its own that a ray must not meet.
local function mine(m,p)
    local list={p}
    parts(m,function(a) if W.valid(a) then list[#list+1]=a end end)
    return list
end

-- Where you will be in sec seconds, for somebody who weaves as well as for somebody who does not.
local function ahead(an,pos,sec)
    -- A ring always bends the same way. A weave bends both ways, and that is no curve to follow.
    local o,w=an.vel or v(0,0,0),an.bent or 0
    w=w*math.min(1,math.abs(w)/math.max(.05,an.sway or 0))^3
    -- The smoothing lags behind a curve and shortens it. Both are known, so both are put right.
    local lag=w*Anchor.STEADY
    local s=math.sqrt(o.X*o.X+o.Y*o.Y)*math.sqrt(1+lag*lag)
    local yaw=math.atan(o.Y,o.X)+math.atan(lag)
    -- Somebody in a tight ring is, near enough, in the middle of it.
    local ring=clamp((math.abs(w)-1.25)/.3,0,1)
    if ring>0 then
        local far=v(pos.X+s/w*(math.sin(yaw+w*sec)-math.sin(yaw)),pos.Y-s/w*(math.cos(yaw+w*sec)-math.cos(yaw)),pos.Z+o.Z*sec)
        return between(far,v(pos.X-s/w*math.sin(yaw),pos.Y+s/w*math.cos(yaw),pos.Z),ring)
    end
    if math.abs(w)<.05 then return add(pos,v(s*math.cos(yaw),s*math.sin(yaw),o.Z),sec) end
    return v(pos.X+s/w*(math.sin(yaw+w*sec)-math.sin(yaw)),pos.Y-s/w*(math.cos(yaw+w*sec)-math.cos(yaw)),pos.Z+o.Z*sec)
end
-- Where it bites if it misses: the first steel on the straight run.
local function bite(m,an,p,w,hp,hr)
    local far=add(w.pts[#w.pts],w.dir,Anchor.BEYOND)
    local a,b=L.localToWorld(w.run,hp,hr),L.localToWorld(far,hp,hr)
    local hit=W.hit(p,a,b,nil,an.own or mine(m,p))
    return hit and W.copy(hit) or b
end

local function goHome(m,an,fast)
    an.phase,an.age="home",0
    an.take=Anchor.HOME[fast and 2 or 1]
    -- Straight back if it never got far, else round the corner it went out by.
    local c=an.way and len(add(an.q,HANG,-1))>6500 and an.way.c or between(an.q,HANG,.5)
    an.bend0=an.bendq
    an.back=Anchor.way(HANG,c,an.q)
    an.follow,an.frame,an.slack,an.live=nil,nil,nil,nil
    an.from,an.to,an.at,an.lands=nil,nil,nil,nil
end
local function callOff(m,an)
    if an.warn and not an.warn.landed then an.warn.over=true end
    an.warn=nil
end
local function release(m,an)       -- the turn is over: another set piece may have it
    local t=m.boss and m.boss.threat
    if t and t.kind=="hand" then m.boss.threat=nil m.boss.recoverUntil=math.max(m.boss.recoverUntil or 0,(m.time or 0)+.85) end
end

local function rear(m,an,p,pos,first)
    local hp,hr=m:getHullFrame()
    local warn=Anchor.REAR[first and 1 or m.hunt.angry and 3 or 2]
    local at=ahead(an,pos,warn+.75)
    local w=Anchor.aim(m,L.worldToLocal(at,hp,hr),cocked,nil,legsOf(m))
    if not w then return false end
    if not Boss.claim(m,"hand",an) then return false end
    take(m,an)
    body(m,an,false)
    an.own=mine(m,p)
    an.phase,an.age,an.first="rear",0,first
    an.rears,an.at,an.way=warn,at,w
    an.start=unit(add(an.q,Anchor.TIP,-1))
    an.lands=warn+Anchor.flight(w,first)
    an.to=bite(m,an,p,w,hp,hr)
    an.from=L.localToWorld(w.run,hp,hr)
    an.hit,an.rib,an.look=false,nil,0
    an.warn=Threat.warn(m,{kind="hand",answer="turn",lands=an.lands,radius=Anchor.JAWS,power=1,at=function() return an.at or at end})
    local tip=m:getDeckPoint(Anchor.TIP)
    W.fxAt(p,"creak2",tip,.5,1,"hand_groan",0,"tell")
    W.fxAt(p,"hoist",tip,.75,.9,"hand_winch",0)
    W.vfx(p,"sparks",tip,2.5)
    return true
end
function Anchor.flight(w,first)
    return clamp(w.long/Anchor.SPEED,Anchor.FLIGHT[1],Anchor.FLIGHT[2])*(first and Anchor.SLOW or 1)
end

local function throw(m,an,p)
    local hp,hr=m:getHullFrame()
    an.frame={W.copy(hp),{Pitch=hr.Pitch,Yaw=hr.Yaw,Roll=hr.Roll}}
    -- From where it really hangs now.
    local w=Anchor.way(an.q,an.way.c,an.way.pts[#an.way.pts])
    w.hook,w.side=an.way.hook,an.way.side
    local t=Anchor.flight(w,an.first)
    an.way,an.speed,an.gone=w,w.long/t,0
    an.at=L.localToWorld(w.pts[#w.pts],hp,hr)
    an.to=bite(m,an,p,w,hp,hr)
    an.from=L.localToWorld(w.run,hp,hr)
    an.phase,an.age,an.lands="throw",0,t
    if an.warn then an.warn.lands=an.warn.age+t end
    an.live,an.slack,an.stiff=true,nil,13
    an.thrown=(an.thrown or 0)+1
    letgo(m)
    local tip=m:getDeckPoint(Anchor.TIP)
    W.fxAt(p,"air",an.lip,.45,1,"hand_air",0,"tell")
    W.fxAt(p,"metalScreech",tip,.6,.9,"hand_go",0,"tell")
    W.vfx(p,"mechBoom",tip,1.4)
    W.jet(p,"plume",an.lip,4,2)
    local b=m.loco.suspension
    if b then b.pv=b.pv-2.2 end       -- the bow dips after it
end

-- Nearest the jaws and the block came to you this frame, taken in small steps.
function Anchor.sweep(p0,p1,lip0,lip1,up0,up1)
    local n=math.max(1,math.ceil(math.max(len(add(lip1,lip0,-1)),len(add(p1,p0,-1)))/400))
    local best,at=1e9,nil
    for i=0,n do
        local k=i/n
        local q,lip,up=between(p0,p1,k),between(lip0,lip1,k),between(up0,up1,k)
        local mid=add(lip,up,550)
        local g=math.min(len(add(q,mid,-1))-Anchor.JAWS,gapTo(q,mid,add(lip,up,1750))-Anchor.BODY)
        if g<best then best,at=g,mid end
    end
    return best,at
end

local function strike(m,an,p,pos,up,runState)
    if not (an.live and an.was and an.pos and pos) or an.hit then return end
    local gap,at=Anchor.sweep(an.pos,pos,an.was,an.lip,an.wasUp,up)
    if gap>0 then return end
    -- Not through a wall, a leg or the hull.
    if W.hit(p,at,pos,nil,an.own or mine(m,p)) then return end
    local hp,hr=m:getHullFrame()
    local d=L.worldToLocal(add(hp,unit(add(an.lip,an.was,-1))),hp,hr)
    -- The way it flies, but off the hull and never into it.
    local q=L.worldToLocal(pos,hp,hr)
    if math.abs(q.Y)<9000 and q.Y*d.Y<0 then d.Y=-d.Y*.6 end
    local out=unit(v(d.X,d.Y,0))
    out=add(L.localToWorld(out,hp,hr),hp,-1)
    if Threat.hit(p,m,pos,{kind="hand",damage=Anchor.HURT,source=at,impulse=add(v(0,0,650),out,3200)}) then
        an.hit=true
        if an.warn then an.warn.hit=true end
        W.vfx(p,"dustWide",pos,3)
        W.fxAt(p,"impactLarge",pos,.65,1,"hand_hit",0)
        if runState then runState.dip=math.max(runState.dip or 0,5) end
    end
end
local function landed(m,an)
    if an.warn and not an.warn.landed then Threat.land(an.warn,an.hit) end
    if not an.told then an.told=true release(m,an) end
end

local function clang(m,an,p,at,actor)
    local hp,hr=m:getHullFrame()
    an.q=L.worldToLocal(at,hp,hr)
    an.phase,an.age,an.live="stuck",0,nil
    an.to=W.copy(at)
    -- In a leg it goes with the leg.
    local info=W.valid(actor) and actor.GetAddress and m.tracked[actor:GetAddress()]
    an.follow=info and not info.isHullChild and info.role~="hull" and m:mount(actor,actor.StaticMeshComponent,at) or nil
    if not an.hit then an.rib=require("colossus_ribs").bite(p,m,at) end
    W.vfx(p,"wallBreak",at,4)
    W.vfx(p,"sparks",at,5)
    W.fxAt(p,"impactLarge",at,.42,1,"hand_bite",0)
    W.fxAt(p,"heavyDoor",at,.5,1,"hand_shut",0)
    local b=m.loco.suspension
    if b then b.rv=b.rv+(an.q.Y>0 and -1.6 or 1.6) b.hv=b.hv-60 end
    if m.lastRunState and m.lastPlayerPos then
        m.lastRunState.dip=math.max(m.lastRunState.dip or 0,3*(1-clamp(len(add(m.lastPlayerPos,at,-1))/16000,0,1)))
    end
end

local function fly(m,an,p,pos,dt,runState)
    local f=an.frame
    local before=an.was or an.lip
    local q,bend,now
    if an.slack then
        -- Past the end of its run the cable takes the speed out of it, and it drops.
        local s=an.slack
        local k=math.exp(-3.5*dt)
        s.X,s.Y,s.Z=s.X*k,s.Y*k,s.Z-2600*dt
        now=add(before,s,dt)
        bend=an.way.c
    else
        an.gone=an.gone+an.speed*dt
        q,bend=Anchor.along(an.way,an.gone)
        now=L.localToWorld(q,f[1],f[2])
    end
    local hp,hr=m:getHullFrame()
    local seaAt=seaZ(m)
    local hit,_,actor=W.hit(p,before,now,nil,an.own or mine(m,p))
    if not hit and not an.slack and an.gone>an.way.long-1500 then
        -- It is wide. A corner it only half meets stops it as well.
        local d=add(now,before,-1)
        local n=math.sqrt(d.X*d.X+d.Y*d.Y)
        if n>1 then for s=-1,1,2 do
            local o=v(-d.Y/n*s*520,d.X/n*s*520,0)
            local at,_,on=W.hit(p,add(before,o),add(now,o),nil,an.own or mine(m,p))
            if at then hit,actor=add(at,o,-1),on break end
        end end
    end
    if hit and hit.Z<=seaAt+60 then hit=nil end
    if hit then now=W.copy(hit) end
    an.q=L.worldToLocal(now,hp,hr)
    an.lip=now
    an.gape=an.slack and 20 or math.min(30,an.age*110)
    if hit and not an.slack then an.gape=0 end
    local up=add(L.localToWorld(add(an.q,an.up),hp,hr),now,-1)
    strike(m,an,p,pos,up,runState)
    an.was,an.wasUp=now,up
    if an.age>=an.lands or hit then landed(m,an) end
    if hit and not an.slack then clang(m,an,p,now,actor)
    elseif now.Z<=seaAt then
        local wet=v(now.X,now.Y,seaAt)
        Life.splash(m,wet,1)
        W.vfx(p,"excavate",add(wet,v(0,0,60)),5)
        W.vfx(p,"dustWide",add(wet,v(0,0,80)),6)
        W.fxAt(p,"waterSplash",wet,.5,1,"hand_sea",0)
        an.sunk=.45
        goHome(m,an,an.twice)
    elseif hit then
        W.vfx(p,"sparks",now,3)
        W.fxAt(p,"impactLarge",now,.8,.7,"hand_knock",0)
        goHome(m,an,an.twice)
    elseif an.slack then
        if an.age>an.slackAt+2.2 then goHome(m,an,an.twice) end
    elseif an.gone>=an.way.long+Anchor.BEYOND then
        an.live=nil
        landed(m,an)
        local d=unit(add(now,before,-1))
        an.slack=v(d.X*an.speed*.45,d.Y*an.speed*.45,math.min(0,d.Z*an.speed*.45))
        an.slackAt=an.age
        local tip=m:getDeckPoint(Anchor.TIP)
        W.fxAt(p,"metalScreech",tip,.8,.8,"hand_taut",0)
        W.vfx(p,"sparks",tip,3)
    end
    place(m,an,bend,bend,dt)
end

function Anchor.kill(m,an,p,quiet)     -- its heart is dead. quiet: it died in an act before this one
    callOff(m,an) release(m,an)
    an.twice,an.due=nil,nil
    take(m,an)
    body(m,an,false)
    if an.phase~="home" and an.phase~="ready" then goHome(m,an,false) end
    an.swing=nil
    if an.phase=="ready" then an.back=nil end
    an.phase,an.quiet="limp",true
    an.to,an.from,an.at,an.lands,an.follow,an.live=nil,nil,nil,nil,nil,nil
    if quiet then return end
    local tip=m:getDeckPoint(Anchor.TIP)
    W.vfx(p,"mechBoom",tip,2)
    W.vfx(p,"sparks",tip,4)
    W.fxAt(p,"metalScreech",tip,.45,1,"hand_dead",0)
end

-- One step of the winch. True once it is home.
local function reel(m,an,dt)
    if an.sunk then an.sunk=an.sunk-dt if an.sunk>0 then an.age=0 else an.sunk=nil end end
    local w=an.back
    local u=clamp(an.age/an.take,0,1)
    local k=u*u*(3-2*u)
    local q,bend=Anchor.along(w,w.long*(1-k))
    -- Along() bends the cable from the boom, so near home it is straight again by itself.
    if an.bend0 then bend=between(an.bend0,bend,ease((k>0 and an.age or 0)/.5)) end
    an.q=q
    an.stiff=8+60*k*k*k
    an.gape=an.gape+((an.quiet and 26 or 3)-an.gape)*(1-math.exp(-6*dt))
    place(m,an,bend,bend,dt)
    if u>=1 then an.stiff=nil end
    return u>=1
end
local function hang(m,an,dt)
    local s=an.swing
    if not s then
        -- Whatever way it already leans is where the swing starts.
        local d=unit(add(an.q,Anchor.TIP,-1))
        s={x=d.X,y=d.Y,vx=-.10,vy=.16,t=0}
        an.swing=s
    end
    s.t=s.t+dt
    local w2=981/4200
    local lean=math.rad(m.loco.bellAngle or 0)
    local roll=math.rad(m.loco.bellRoll or 0)
    -- A dead weight: it never quite comes to rest.
    s.vx=s.vx+dt*(w2*(-lean-s.x)-.10*s.vx+.012*math.sin(s.t*.48))
    s.vy=s.vy+dt*(w2*(roll-s.y)-.10*s.vy+.018*math.sin(s.t*.43+1))
    s.x,s.y=clamp(s.x+s.vx*dt,-.35,.5),clamp(s.y+s.vy*dt,-.5,.5)
    an.q=add(Anchor.TIP,v(s.x,s.y,-math.sqrt(1-s.x*s.x-s.y*s.y)),Anchor.DEPTH)
    an.gape=an.gape+(26-an.gape)*(1-math.exp(-2*dt))
    place(m,an,Anchor.TIP,nil,dt)
end
-- Solid to a body again once that body is out of the way.
local function settle(m,an,pos)
    if an.soft and an.lip and (not pos or gapTo(pos,an.lip,m:getDeckPoint(Anchor.TIP))>1900) then body(m,an,true) end
end

local function hand(m,an,p,pos,dt,runState)
    local h=m.hunt
    an.age=an.age+dt
    an.sea=L.SEABED_Z-m.loco.hullPos.Z
    m.loco.tether=0
    if not pos then an.vel,an.bent=nil,nil
    else
        local now=Threat.velocity(m)
        local k=an.vel and 1-math.exp(-dt/Anchor.STEADY) or 1
        local o=an.vel or v(0,0,0)
        local turn=m.path and m.path.turn or 0
        local slow=1-math.exp(-dt/Anchor.BEND)
        an.bent=(an.bent or 0)+(turn-(an.bent or 0))*slow
        an.sway=(an.sway or 0)+(math.abs(turn)-(an.sway or 0))*slow
        an.vel=v(o.X+(now.X-o.X)*k,o.Y+(now.Y-o.Y)*k,o.Z+(now.Z-o.Z)*k)
    end
    if h.dead.hand and an.phase~="limp" then Anchor.kill(m,an,p,an.fresh) end
    an.fresh=nil
    local ok=may(m,p,pos)
    local ph=an.phase
    if ph=="off" then ph="ready" an.phase=ph end
    if ph=="limp" then
        if not h.dead.hand then an.quiet=nil goHome(m,an,false) return end
        if an.back then if reel(m,an,dt) then an.back=nil an.swing=nil end
        else hang(m,an,dt) settle(m,an,pos) end
    elseif ph=="rear" then
        if not ok then callOff(m,an) release(m,an) an.twice,an.clock,an.due=nil,0,4 goHome(m,an,true) return end
        local hp,hr=m:getHullFrame()
        local left=an.rears-an.age
        local fl=Anchor.flight(an.way,an.first)
        local want=ahead(an,pos,left+fl)
        local d=add(want,an.at,-1)
        local n=len(d)
        if n>1 then an.at=add(an.at,d,math.min(1,(an.age<Anchor.SETTLE and Anchor.QUICK or Anchor.TURN)*dt/n)) end
        -- Its way is worked out again a few times a second, the aim every frame.
        an.look=an.look+1
        if an.look%5==0 or left<=0 then
            local g=L.worldToLocal(an.at,hp,hr)
            local w=Anchor.aim(m,g,cocked,an.way,an.look%15==0 and legsOf(m) or nil)
            if w then
                an.way=w
                an.to,an.from=bite(m,an,p,w,hp,hr),L.localToWorld(w.run,hp,hr)
            else an.at=L.localToWorld(an.way.pts[#an.way.pts],hp,hr) end   -- as far as it can get
        end
        if an.warn then an.warn.lands=an.warn.age+math.max(0,left)+fl end
        an.lands=math.max(0,left)+an.age+fl
        -- Back, and up, then a breath of stillness at the top.
        local u=ease(an.age/(an.rears*.85))
        local top=unit(add(cocked(an.way.c),Anchor.TIP,-1))
        an.back1=an.back1 and unit(between(an.back1,top,1-math.exp(-8*dt))) or top
        local dir=unit(between(an.start,an.back1,u))
        an.q=add(Anchor.TIP,dir,Anchor.DEPTH)
        an.gape=an.gape*math.exp(-9*dt)
        place(m,an,Anchor.TIP,nil,dt)
        if math.floor(an.age/.34)~=math.floor((an.age-dt)/.34) then
            W.vfx(p,"sparks",m:getDeckPoint(Anchor.TIP),1.8)
        end
        if left<=0 then
            an.back1,an.told,an.was=nil,nil,an.lip
            an.wasUp=unit(add(m:getDeckPoint(Anchor.TIP),an.lip,-1))
            throw(m,an,p)
        end
    elseif ph=="throw" then
        if not ok then callOff(m,an) release(m,an) an.twice=nil an.live=nil goHome(m,an,false)
        else fly(m,an,p,pos,dt,runState) end
    elseif ph=="stuck" then
        local hp,hr=m:getHullFrame()
        if an.follow then
            local at=an.follow()
            if at then an.q=L.worldToLocal(at,hp,hr) else an.follow=nil end
        end
        local keep=an.q
        local pull=ease((an.age-.9)/.6)
        local shiver=(6+34*pull)*math.sin(an.age*67)
        an.q=add(keep,unit(add(an.way.c,keep,-1)),shiver*.5)
        an.gape=0
        place(m,an,an.way.c,an.way.c,dt)
        an.q=keep
        if math.floor(an.age/.5)~=math.floor((an.age-dt)/.5) then
            W.vfx(p,"sparks",m:getDeckPoint(Anchor.TIP),2.4)
            W.fxAt(p,"creak3",an.lip,.6+.1*an.age,.9,"hand_strain",0)
        end
        if an.age>=Anchor.STUCK or not ok then
            local rib=an.rib
            if rib and ok then
                require("colossus_ribs").rip(p,m,rib)
                an.twice=nil               -- it has its hands full
                local b=m.loco.suspension
                if b then b.rv=b.rv+(keep.Y>0 and 2.6 or -2.6) end
            end
            W.vfx(p,"wallBreak",an.lip,4)
            W.fxAt(p,"metalScreech",an.lip,rib and .42 or .7,1,"hand_tear",0)
            W.fxAt(p,"hoist",m:getDeckPoint(Anchor.TIP),.8,.9,"hand_reel",0)
            goHome(m,an,an.twice)
        end
    elseif ph=="home" then
        if reel(m,an,dt) then
            an.phase,an.age,an.back,an.way,an.rib,an.warn="ready",0,nil,nil,nil,nil
            an.swing=nil
            W.fxAt(p,"heavyDoor",m:getDeckPoint(Anchor.TIP),.6,.9,"hand_home",0)
        end
    end
    if ph=="throw" and an.phase~="throw" and not an.due then an.clock,an.due=0,wait(m,an) end
    an.pos=pos and W.copy(pos) or nil
    if an.phase~="throw" then an.was=nil end
    if an.due and not (ph=="rear" or ph=="throw") then an.clock=an.clock+dt end
    if an.phase~="ready" then return end
    if an.held then
        -- Home. colossus.lua gets it back, hanging straight.
        if not an.twice then
            m.grabRot=an.held an.held=nil
            m.grabPitch,m.grabRoll,m.grabPVel,m.grabRVel=0,0,0,0
            lines(an,false)
            W.pose(m.grab or nil,Anchor.TIP,m.grabRot,true)
            an.lip,an.from,an.to,an.at=nil,nil,nil,nil
        end
    end
    if an.soft and not an.held then
        if not pos or gapTo(pos,m:getDeckPoint(HANG),m:getDeckPoint(Anchor.TIP))>1900 then body(m,an,true) end
    end
    if not ok then an.stood=0 return end
    an.stood=(an.stood or 0)+dt
    an.look=((an.look or 0)+1)%4
    if an.look~=0 and dt<.05 then return end
    if an.twice then
        an.wants=(an.wants or 0)+1
        if rear(m,an,p,pos,false) then an.twice,an.wants,an.due=nil,nil,nil
        elseif an.wants>20 then an.twice,an.wants=nil,nil end      -- somebody else has the turn
        return
    end
    local first=(an.thrown or 0)==0
    if first then
        if an.stood<Anchor.FIRST then return end
        -- Not behind your back.
        if an.stood<Anchor.FIRST+Anchor.LOOK then
            local pc=p.Controller
            local cam=W.valid(pc) and pc.PlayerCameraManager or pc and pc.PlayerCameraManager
            local r=cam and cam.GetCameraRotation and cam:GetCameraRotation()
            if r then
                local d=add(m:getDeckPoint(Anchor.TIP),pos,-1)
                local off=(math.deg(math.atan(d.Y,d.X))-r.Yaw+180)%360-180
                if math.abs(off)>45 then return end
            end
        end
    elseif an.due and an.clock<an.due then return end
    if rear(m,an,p,pos,first) then
        an.due=nil
        an.twice=h.angry and not first or nil
    end
end
Anchor.legsOf=legsOf

function Anchor.tick(m,p,pos,dt,runState)
    local an=m.anchor
    if not an or dt<=0 then return end
    -- With no kit loaded at all (the offline tests) it throws unseen. With a kit but no grab it does not.
    if an.held or not an.copy and (an.phase=="ready" or an.phase=="off") and m.hunt and (m.hunt.act==2 or m.hunt.act==3) and not m.hunt.all
        and (m.grab and W.valid(m.grab) or not (m.fxClass and next(m.fxClass))) then
        return hand(m,an,p,pos,dt,runState)
    end
    if not an.brake then return end
    an.age=an.age+dt
    local tip=m:getDeckPoint(Anchor.TIP)
    local sea=seaZ(m)
    local want=0
    local lost=m.stage~="hunt"
    if an.phase=="ready" then
        -- The band drags on its drum: that is what gives it away.
        if not lost and not m.impervious and not m.wake and m.time>=(an.sparkAt or 0) and m.hunt and m.hunt.all then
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
                Threat.hit(p,m,pos,{kind="hand",damage=Anchor.DAMAGE,source=an.lip,impulse=add(v(0,0,300),away,1300)})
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
