-- Map checks for The Stack: course.lua geometry, foundry.lua build, encounters.lua placement.
-- Run: python tools/tests/run_course_tests.py   (lupa, Lua 5.4). Returns the failure count.
package.path=SCRIPTS_PATH.."?.lua;"..package.path
local pass,fail=0,0
local function check(name,cond,info)
    if cond then pass=pass+1 else fail=fail+1 print("FAIL "..name..(info~=nil and (" : "..tostring(info)) or "")) end
end

-- Movement numbers the layout is built around (see course.lua header).
local STAND,CROUCH=220,152            -- capsule heights, runs/stride5base
local LOW_MIN,LOW_MAX=26,74           -- flow.lua F.lip low assist
local REACH=158                       -- flow.lua F.lip high plant probe
-- Estimated from successive airborne feet samples in runs/runway4.
-- These are geometry checks, not guarantees of a successful jump.
local G=1225
local JUMP=705^2/(2*G)                -- ~203
local KICK=900^2/(2*G)                -- ~331 per kick
local GRAPPLE=4800

local C=require("course")
local blocks,cps,byId=C.blocks,C.checkpoints,C.byId
local function top(b) return b[3]+b[6]/2 end
local function bottom(b) return b[3]-b[6]/2 end
local function lo(b,a) return b[a]-b[a+3]/2 end
local function hi(b,a) return b[a]+b[a+3]/2 end
local function inside(b,x,y,m) m=m or 0 return math.abs(x-b[1])<=b[4]/2-m and math.abs(y-b[2])<=b[5]/2-m end
local function gap(a,b,axis) -- clear distance between footprints along one axis (negative = overlap)
    return math.max(lo(b,axis)-hi(a,axis),lo(a,axis)-hi(b,axis))
end
local function hgap(a,b) return math.max(gap(a,b,1),gap(a,b,2),0) end
local function boxHits(b,x0,x1,y0,y1,z0,z1)
    return lo(b,1)<x1 and hi(b,1)>x0 and lo(b,2)<y1 and hi(b,2)>y0 and lo(b,3)<z1 and hi(b,3)>z0
end
local function support(x,y,z)
    for _,b in ipairs(blocks) do
        if math.abs(top(b)-z)<=1 and inside(b,x,y) then return b end
    end
end
local function clear(x,y,z,r,h)
    for _,b in ipairs(blocks) do
        if boxHits(b,x-r,x+r,y-r,y+r,z+1,z+h) then return false,b.id or (b[1]..","..b[2]..","..b[3]) end
    end
    return true
end

-- Spawn compatibility -------------------------------------------------------------------
local c1=cps[1]
check("spawn at origin",c1[1]==0 and c1[2]==0 and c1[3]==0)
check("spawn faces +X",(c1[4] or 0)==0)
local start=support(0,0,0)
check("start deck under spawn",start and start.id=="start" and inside(start,0,0,200))
check("start deck unchanged",start and start[1]==200 and start[2]==0 and start[3]==-100 and start[4]==1200 and start[5]==1000 and start[6]==200)
check("spawn headroom",clear(0,0,0,60,STAND+40))
local lintel=byId.lintel
check("rope-test anchor kept",lintel and lintel[1]==700 and lintel[3]==1100)
-- Live test modes build temporary geometry at x 505..1055 (low/plant) and z 1900..2220 (weight).
for _,b in ipairs(blocks) do
    if b.id~="start" and b.id~="runway" and b.id~="lintel" then
        check("test zone free "..(b.id or b[1]),not boxHits(b,505,1055,-170,170,1,400) and not boxHits(b,-700,3500,-325,325,1900,2240))
    end
end

-- Checkpoints ------------------------------------------------------------------------
check("seven checkpoints",#cps==7)
for i,c in ipairs(cps) do
    local b=support(c[1],c[2],c[3])
    check("checkpoint "..i.." on a deck",b~=nil)
    if b then check("checkpoint "..i.." room to stand",inside(b,c[1],c[2],150),b.id) end
    local ok,who=clear(c[1],c[2],c[3],60,STAND+40)
    check("checkpoint "..i.." headroom",ok,who)
    if i>1 then check("checkpoint "..i.." climbs",c[3]>=cps[i-1][3] or i==6,c[3]) end
end
check("checkpoints far apart",(function()
    for i=1,#cps do for j=i+1,#cps do
        local d=math.sqrt((cps[i][1]-cps[j][1])^2+(cps[i][2]-cps[j][2])^2)
        if d<300 and math.abs(cps[i][3]-cps[j][3])<160 then return false end
    end end
    return true
end)())

-- Route rules -------------------------------------------------------------------------
local kinds={}
for i,s in ipairs(C.route) do
    local name=i.." "..s.move.." "..(s.to or s.via[1])
    kinds[s.move]=true
    local from,to=byId[s.from],byId[s.to]
    check(name.." from exists",from~=nil)
    if s.to then check(name.." to exists",to~=nil) end
    for _,id in ipairs(s.via or {}) do check(name.." via "..id,byId[id]~=nil) end
    if s.move=="slide" then
        for _,id in ipairs(s.via) do
            local g=byId[id]
            local room=bottom(g)-top(from)
            check(name.." "..id.." crouch fits",room>=CROUCH+15,room)
            check(name.." "..id.." standing blocked",room<=STAND-15,room)
            check(name.." "..id.." spans lane",g[5]>=from[5])
            check(name.." "..id.." over runway",inside(from,g[1],g[2]))
        end
    elseif s.move=="vault" then
        for _,id in ipairs(s.via) do
            local rise=top(byId[id])-top(from)
            check(name.." "..id.." low assist",rise>=LOW_MIN+10 and rise<=LOW_MAX-6,rise)
            check(name.." "..id.." spans lane",byId[id][5]>=from[5])
            check(name.." "..id.." headroom over",clear(byId[id][1],0,top(byId[id]),40,STAND+130))
        end
    elseif s.move=="lip" then
        local rise=top(to)-top(from)
        check(name.." plantable",rise>=200 and rise<=JUMP+REACH-60,rise)
        check(name.." reachable",hgap(from,to)<=350,hgap(from,to))
    elseif s.move=="kick" then
        local a,b=byId[s.via[1]],byId[s.via[2]]
        local axis=a[4]<a[5] and 1 or 2
        local width=gap(a,b,axis)
        check(name.." shaft width",width>=450 and width<=700,width)
        local rise=top(to)-top(from)
        check(name.." needs kicks",rise>JUMP+REACH,rise)
        check(name.." kicks reach",rise<=JUMP+3*KICK*0.75,rise)
        check(name.." walls stand over exit",top(a)>=top(to)+100 and top(b)>=top(to)+100)
        check(name.." walls rise from floor",bottom(a)<=top(from)+1 and bottom(b)<=top(from)+1)
    elseif s.move=="dash" or s.move=="jump" then
        local axis=s.axis=="Y" and 2 or 1
        local span=gap(from,to,axis)
        local drop=top(from)-top(to)
        if s.move=="dash" then
            check(name.." needs a dash",span>=1400 and span<=2000,span)
            check(name.." gentle drop",drop>=0 and drop<=300,drop)
        else
            check(name.." jumpable",span>0 and span<=600,span)
            check(name.." level",math.abs(drop)<=100,drop)
        end
    elseif s.move=="swing" or s.move=="grapple" then
        local a=byId[s.via[1]]
        local ax,ay,az=a[1],a[2],s.via[1]:match("^spire") and top(to)+200 or bottom(a)
        local ex,ey,ez=from[1],from[2],top(from)+180
        local d=math.sqrt((ax-ex)^2+(ay-ey)^2+(az-ez)^2)
        check(name.." anchor in range",d<=GRAPPLE*0.65,d)
        check(name.." anchor above landing",az>=top(to)+150,az)
        if s.move=="swing" then check(name.." gap needs the rope",hgap(from,to)>=2200,hgap(from,to)) end
    end
end
for _,m in ipairs({"slide","vault","lip","kick","dash","swing","grapple","jump"}) do
    check("route uses "..m,kinds[m])
end
check("route ends at finish",C.route[#C.route].to=="finish")
check("finish is last checkpoint",support(cps[#cps][1],cps[#cps][2],cps[#cps][3])==byId.finish)
local onRoute={}
for _,s in ipairs(C.route) do onRoute[s.from]=true if s.to then onRoute[s.to]=true end if s.exit then onRoute[s.exit]=true end end
for i,c in ipairs(cps) do
    local b=support(c[1],c[2],c[3])
    check("checkpoint "..i.." on the route",b and (onRoute[b.id] or b.id=="start"),b and b.id)
end
check("runway meets start deck",gap(byId.start,byId.runway,1)<=0)
for _,id in ipairs({"gate","duct"}) do -- side posts and walls stay out of the lane
    for _,b in ipairs(blocks) do
        if b~=byId[id] and b[1]==byId[id][1] then
            check(id.." posts clear lane",math.abs(b[2])-b[5]/2>=byId.runway[5]/2,b[2])
        end
    end
end

-- Guidance -----------------------------------------------------------------------------
for i,g in ipairs(C.guides) do
    check("guide "..i.." material",g[7]=="amber" or g[7]=="white")
end
for i,l in ipairs(C.lamps) do check("lamp "..i,#l==4) end

-- Encounters -----------------------------------------------------------------------------
local E=require("encounters")
check("zone per checkpoint",#E.zones==#cps)
for i,z in ipairs(E.zones) do
    local c=cps[i]
    check("zone "..i.." at checkpoint",z.at[1]==c[1] and z.at[2]==c[2] and z.at[3]==c[3])
    check("zone "..i.." under cap",#z.enemies<=E.cfg.MAX_ALIVE)
    for j,e in ipairs(z.enemies) do
        local b=support(e[1],e[2],e[3])
        check("gunner "..i.."."..j.." stands on a block",b~=nil,e[1]..","..e[2]..","..e[3])
        check("gunner "..i.."."..j.." headroom",clear(e[1],e[2],e[3],40,STAND))
        for k,c2 in ipairs(cps) do
            local d=math.sqrt((e[1]-c2[1])^2+(e[2]-c2[2])^2)
            check("gunner "..i.."."..j.." off checkpoint "..k,d>=400 or math.abs(e[3]-c2[3])>300,d)
        end
    end
end
check("finish zone empty",#E.zones[#E.zones].enemies==0)

-- Foundry build with stubbed actors --------------------------------------------------------
local W=require("world")
local spawned,lamps,solid={},0,0
W.box=function(p,pos,size,mat,s)
    spawned[#spawned+1]={pos=pos,size=size,mat=mat,solid=s}
    if s then solid=solid+1 end
    return {GetAddress=function() return #spawned end,IsValid=function() return true end,K2_DestroyActor=function() end}
end
W.lamp=function() lamps=lamps+1 return {IsValid=function() return true end,K2_DestroyActor=function() end} end
W.sound=function() end
local warped,yaw
local p={CharacterMovement={StopMovementImmediately=function() end,SetMovementMode=function() end},
    CapsuleComponent={GetScaledCapsuleHalfHeight=function() return 110 end},
    Controller={SetControlRotation=function(_,r) yaw=r.Yaw end}}
function p:K2_SetActorLocation(pos) warped=pos end
local F=require("foundry")
local f=F.enter(p)
check("foundry builds",f and #f.actors==#spawned+lamps,#spawned)
check("actor budget",#f.actors<=450,#f.actors)
check("solid count",solid>=#blocks,solid)
check("spawned at origin",warped and warped.X==0 and warped.Y==0 and warped.Z==F.origin.Z+116 and yaw==0)
local mats={}
for _,s in ipairs(spawned) do mats[s.mat]=true end
check("uses both guide colours",mats.amber and mats.white)
for _,b in ipairs(blocks) do
    for _,t in ipairs(F.trims(b)) do
        if t[4] then check("solid trim only under small decks",t[3]=="brace" and not b.tag) end
    end
end
-- Walking every checkpoint in order advances the index, a fall resets.
local base=F.origin
for i=2,#cps do
    local c=cps[i]
    F.tick(p,f,{X=base.X+c[1],Y=base.Y+c[2],Z=base.Z+c[3]+110},true)
    check("checkpoint "..i.." triggers",f.index==i,f.index)
    F.reset(p,f)
    check("reset "..i.." lands on it",warped.X==base.X+c[1] and warped.Y==base.Y+c[2] and warped.Z==base.Z+c[3]+116)
    check("reset "..i.." yaw",yaw==F.yaw(i))
end
check("fall resets",F.tick(p,f,{X=0,Y=0,Z=base.Z-1000},false)==true)
check("airborne does not trigger",(function() f.index=1 F.tick(p,f,{X=base.X+cps[2][1],Y=base.Y+cps[2][2],Z=base.Z+cps[2][3]+110},false) return f.index==1 end)())

local pitMap=require("pit")
local pit=F.enter(p,pitMap)
for _,layout in ipairs({C,pitMap}) do
    for _,b in ipairs(layout.blocks) do
        if b.tag=="beam" then check("bare steel beam",#F.trims(b)==0) end
    end
end
check("Pit entry at dock",warped.X==0 and warped.Y==0 and warped.Z==base.Z+116)
local P=require("pitcombat")
local v=W.v
local function contact(a,d,n) return P.contact(a,d,n,v(0,0,110),110,40) end
check("fast shot sweeps player",contact(v(-300,0,165),v(1,0,0),600))
check("wall blocks shot",not contact(v(-300,0,165),v(1,0,0),200))
check("side dodge",not contact(v(-300,70,165),v(1,0,0),600))
check("overhead miss",not contact(v(-300,0,240),v(1,0,0),600))
check("vertical shot",contact(v(0,0,500),v(0,0,-1),290))
local tools={["Sniper Magazine Size"]=5,["Max Player Health"]=100,["Shotgun Number of Pellets in Shot"]=7,
    ["Pistol Magazine Size"]=12,["Pistol Current Amount of Bullets in Magazine"]=10,
    ["Current Equipped Weapon"]=0,["Update Ammo Counter"]=function() end}
local s={time=0,queue={},enemies={}}
p.BP_PlayerTools=tools
P.start(p,s,pitMap)
function FindFirstOf() return nil end
local guns=require("arsenal")
guns.start(p,s)
check("arena weapons",tools["Has acquired Sniper Rifle?"] and tools["Has acquired Knife?"]
    and tools["Sniper Current Amount of Bullets in Magazine"]==5 and tools["Grenade Amount"]==3)
tools["Sniper Current Total Ammo Count"]=19
local mag="Shotgun Current Amount of Bullets in Magazine"
check("two shells",tools[mag]==2 and tools["Shotgun Current Total Ammo Count"]==60)
tools[mag]=0
tools["Shotgun Current Total Ammo Count"]=53
guns.tick(p,s,{time=0},false,false)
check("sniper reserve",tools["Sniper Current Total Ammo Count"]==40)
check("native reload owns magazine",tools[mag]==0)
check("revolver cylinder",tools["Pistol Current Amount of Bullets in Magazine"]==6)
check("shell reserve",tools["Shotgun Current Total Ammo Count"]==60)
do
    local oldHit,oldController,oldWeapon=W.hit,p.Controller,tools["Current Equipped Weapon"]
    local function collider(id)
        return {IsValid=function() return true end,GetAddress=function() return id end}
    end
    local guardian,rack,body=collider(90),collider(91),collider(92)
    local count,damage=0,{}
    W.hit=function(_,eye)
        count=count+1
        return eye,nil,guardian,count<=5 and rack or body
    end
    p.Controller={PlayerCameraManager={GetCameraLocation=function() return v(0,0,0) end,
        GetCameraRotation=function() return {Pitch=0,Yaw=0} end}}
    local machine={warden={alive=true,actor=guardian},isTarget=function() return true end,
        hit=function(_,_,_,amount,_,_,_,_,part) damage[part]=(damage[part] or 0)+amount end}
    tools["Current Equipped Weapon"]=1
    s.gun.shells=1
    guns.tick(p,s,{time=0,course={machine=machine}},false,false,function() end)
    check("one shell splits 18 pellets across Warden armor without double damage",
        count==18 and damage[rack]==55 and damage[body]==143)
    W.hit,p.Controller,tools["Current Equipped Weapon"]=oldHit,oldController,oldWeapon
    s.machine=nil
end
s.time=1
s.origin=base
P.tick(p,s,0.01,base)
check("Pit keeps three attackers",#s.queue==3 and s.queue[1][2].hound)
local S=require("spillway")
local spill=F.enter(p,S)
check("no synthetic geometry",#spill.actors==0)
check("coast dock",warped.X==S.origin.X and warped.Y==S.origin.Y and warped.Z==S.origin.Z+116)
local previous=W.hit
local floorZ=-7200
W.hit=function(_,a,b)
    if floorZ and a.Z>=floorZ and b.Z<=floorZ then return v(a.X,a.Y,floorZ),v(0,0,1) end
end
p.CharacterMovement.MovementMode=1
local low=v(15800,51000,floorZ+110)
check("lower path beyond rectangle",not F.tick(p,spill,low,true,0.3))
local group=S.wave(4,W.add(low,S.origin,-1),p)
check("full patrol on lower path",#group==12)
for _,d in ipairs(group) do
    check("patrol at local elevation",d[3]+S.origin.Z==floorZ)
end
p.CharacterMovement.MovementMode=3
p.CharacterMovement.Velocity=v(0,0,-1500)
function p.Controller:GetControlRotation() return {Yaw=28} end
for i=1,10 do check("dive to ground",not F.tick(p,spill,v(15800,51000,-5200),false,0.3)) end
floorZ=nil
for i=1,10 do check("swing over gap",not F.tick(p,spill,low,false,0.3,true)) end
for i=1,5 do check("fall grace",not F.tick(p,spill,low,false,0.3)) end
check("recover locally",F.tick(p,spill,low,false,0.3) and warped.X==low.X and warped.Z==-7084 and yaw==28)
W.hit=previous
F.enter(p,nil)
check("Stack after coast",F.origin.Z==32000 and F.origin.X==0 and F.origin.Y==0)
local function validSpawn(d)
    return d[3]+S.origin.Z> -4600 and d[3]+S.origin.Z< -2200
end
local tested={}
for n=1,16 do
    for _,pos in ipairs({v(0,0,110),v(4000,3360,0),v(5500,-1550,0),v(8810,0,0),v(0,-3200,0)}) do
        local wave=S.wave(n,pos)
        local shooters=0
        for _,d in ipairs(wave) do if not d.hound then shooters=shooters+1 end end
        check("gunner count",shooters==(n<3 and 1 or 2) and not wave[2].hound)
        local unique,ok={},true
        for _,d in ipairs(wave) do
            local key=d[1]..","..d[2]
            if not tested[key] then
                check("spawn floor and clearance "..key,validSpawn(d))
                tested[key]=true
            end
            if unique[key] or (d[1]-pos.X)^2+(d[2]-pos.Y)^2<1700^2 then ok=false end
            unique[key]=true
        end
        check("separated wave "..n,ok and #wave==math.min(4+n*2,12),#wave)
    end
end
base=S.origin
W.hit=function() end
local live={time=1,queue={},origin=base,enemies={}}
P.start(p,live,S)
P.tick(p,live,0.01,base)
check("opening wave queued",#live.queue==6 and live.wave==1)
live.queue={}
live.enemies={{dead=false}}
live.time=6
P.tick(p,live,0.01,base)
check("living enemies hold wave",not live.waveAt)
live.enemies[1].dead=true
P.tick(p,live,0.01,base)
check("brief respite",live.waveAt==8.5 and #live.queue==0)
live.time=8.5
P.tick(p,live,0.01,base)
check("second wave queued",#live.queue==8 and live.wave==2)
-- Run the real queue, cap, death and reset paths against stand-in pawns.
local function noop() end
local actors={}
function ExecuteInGameThread(fn) fn() end
function StaticFindObject(name) return {IsValid=function() return true end} end
function tools:IsValid() return true end
function p:IsValid() return true end
function p:GetWorld() return self end
function p:K2_GetActorLocation() return v(base.X,base.Y,base.Z+110) end
function p.CapsuleComponent:GetScaledCapsuleRadius() return 40 end
p.CharacterMovement.Velocity=v(0,0,0)
tools["Play Damage Visual Effects"]=noop
W.line,W.fx=noop,noop
W.hit=noop
function p:SpawnActor(cls,pos)
    local a={pos=pos,CharacterMovement={MovementMode=1,StopMovementImmediately=noop},CapsuleComponent=p.CapsuleComponent,
        ["Melee Collision"]={SetGenerateOverlapEvents=noop},["Equip Weapon"]=noop,
        ["Play Gun Fire Anim"]=noop,SpawnDefaultController=noop,K2_SetActorRotation=noop,
        LaunchCharacter=noop,AddMovementInput=noop}
    function a:SetActorScale3D(scale) self.scale=scale.X end
    function a:IsValid() return not self.gone end
    function a:K2_DestroyActor() self.gone=true end
    function a:K2_GetActorLocation() return self.pos end
    function a:K2_SetActorLocation(where) self.pos=where end
    actors[#actors+1]=a
    return a
end
do
    local q=p:K2_GetActorLocation()
    local impacts=0
    local group={time=2,enemies={}}
    local r={spent=true,dashAt=8}
    local function target(x,y,z,hound)
        local a={IsValid=function() return true end,
            K2_GetActorLocation=function() return W.add(q,v(x,y,z)) end,
            CapsuleComponent={SetCollisionEnabled=function(_,n) check("pass through",n==0) end}}
        a["Take Damage"]=function() a["Is Dead?"]=true impacts=impacts+1 end
        local e={actor=a,side=1,born=0,hound=hound}
        table.insert(group.enemies,e)
        return e
    end
    local left,right=target(110,-55,0,true),target(110,55,0,true)
    target(-50,0,0,true)
    target(90,115,0,true)
    target(90,0,155,true)
    target(90,0,0,false)
    target(250,0,0,true)
    p.CharacterMovement.Velocity=v(1050,0,0)
    P.rush(p,group,r,1/30)
    check("ordinary run safe",impacts==0)
    p.CharacterMovement.Velocity=v(1700,0,210)
    W.hit=function() return q end
    P.rush(p,group,r,1/30)
    check("wall protects pack",impacts==0)
    W.hit=noop
    P.rush(p,group,r,1/30)
    P.rush(p,group,r,1/30)
    check("two runners once",impacts==2 and left.throw.Y<0 and right.throw.Y>0)
    check("carry and refund once",not r.spent and r.dashAt==0 and p.CharacterMovement.Velocity.X==1855 and p.CharacterMovement.Velocity.Z==210)
    p.CharacterMovement.Velocity=v(0,0,0)
end
local runner={CharacterMovement={MovementMode=1},K2_SetActorRotation=noop,LaunchCharacter=noop,["Play Melee Anim"]=noop}
local fight={arena=S,time=3}
local function bite(x)
    local e={actor=runner,side=1,hound=true,arc=0.25,born=0,attack=0}
    P.drive(p,fight,e,base,W.add(base,v(150,0,0)))
    fight.time=fight.time+0.31
    P.drive(p,fight,e,base,W.add(base,v(x,0,0)))
end
tools["Current Player Health"]=100
bite(-150)
check("dodge behind",tools["Current Player Health"]==100)
bite(150)
bite(150)
check("pack hit protection",tools["Current Player Health"]==93)
E.start(p,base,S)
for n,size in ipairs({6,8,10,12,12}) do
    for i=1,80 do E.tick(p,0.1) if E.status().wave==n and E.status().alive==size then break end end
    local status=E.status()
    check("active wave "..n,status.wave==n and status.alive==size,status.alive)
    for _,a in ipairs(actors) do
        if not a.gone and not a["Is Dead?"] then
            check("heavy silhouette or light runner",a["Total Health"]==190 and a.scale==1.16 or a["Total Health"]==34 and not a.scale)
        end
        a["Is Dead?"]=true
    end
end
E.restart(p,base,S)
for i=1,35 do E.tick(p,0.1) end
check("arena restart retains layout",E.status().wave==1 and E.status().alive==6 and E.status().kills==0)
E.stop()
local gone=true
for _,a in ipairs(actors) do if a:IsValid() then gone=false end end
check("all encounter pawns removed",gone and not E.status())
-- Exercise real cue arbitration independently of the encounter stubs.
local audio=dofile(SCRIPTS_PATH.."world.lua")
local oldFind,played=StaticFindObject,0
StaticFindObject=function()
    return {IsValid=function() return true end,PlaySound2D=function() played=played+1 end}
end
audio.audioTime=1
audio.fx(p,"skim",1,0.2)
audio.fx(p,"skim",1,0.2)
audio.fx(p,"land",1,0.2)
check("shared cue suppressed, distinct catch kept",played==2)
audio.audioTime=1.21
audio.fx(p,"skim",1,0.2)
check("cue recovers",played==3)
StaticFindObject=oldFind
-- Exercise the moving contact in the same actor frame as the shipped machine.
do
    local D=require("dredger")
    local noop=function() end
    local serial=0
    W.box=function(_,pos)
        serial=serial+1
        local id=serial
        local a={pos=pos,yaw=0,GetAddress=function() return id end,
            IsValid=function(self) return not self.dead end,
            K2_DestroyActor=function(self) self.dead=true end,
            SetActorHiddenInGame=noop,SetActorEnableCollision=noop,
            K2_SetActorLocationAndRotation=function(self,q,r) self.pos,self.yaw=q,r.Yaw end,
            K2_SetActorLocation=function(self,q) self.pos=q end,
            K2_GetComponentRotation=function(self) return {Yaw=self.yaw} end,
            K2_GetComponentLocation=function(self) return self.pos end,
            SetCollisionResponseToAllChannels=noop,SetCollisionResponseToChannel=noop}
        a.StaticMeshComponent=a
        return a
    end
    W.fx=noop
    local stage=F.enter(p,D)
    local m=stage.machine
    check("Dredger isolated from waves",not D.wave and m.hp==100)
    check("safe floor excludes moving and breakable roots",not m:stableFloor(stage.lift.deck)
        and not m:stableFloor(m.pin) and m:stableFloor(stage.actors[1]))
    local hook=m:mount(m.ram,m.ram,m.ram.pos)
    m.phase="strike"
    check("strike releases ram",not hook())
    m.phase="buried"
    check("buried ram catchable",hook()~=nil)
    local wheel=m.wheel
    local follow=m:mount(wheel,wheel,W.add(wheel.pos,W.v(120,0,10)))
    wheel.yaw=90
    wheel.pos=W.v(100,300,450)
    check("rim rotates and translates",W.len(W.add(follow(),W.v(100,420,460),-1))<0.001)
    local pin=m:mount(m.pin,m.pin,m.pin.pos)
    p.K2_GetActorLocation=function() return D.origin end
    m:hit(p,m.pin,100)
    check("beach shots shielded",m.hp==100)
    p.K2_GetActorLocation=function() return W.add(D.origin,W.v(0,0,2150)) end
    m:hit(p,m.ram,100)
    check("arm cannot be shot through to pin",m.hp==100)
    m:hit(p,m.pin,50)
    check("pin weakened",m.hp==50)
    m:hit(p,m.pin,50)
    check("broken pin releases grapple",not pin())
    check("drive shutdown",m.hp==0 and m.phase=="offline")
    F.reset(p,stage)
    check("reset invalidates old attachment",not follow() and m.hp==100)
    local ride=m:mount(stage.lift.deck,stage.lift.deck,stage.lift.deck.pos)
    local z=ride().Z
    for i=1,450 do stage.lift:tick(1/60) end
    check("lift docks at deck",math.abs(ride().Z-z-2280)<0.01)
    W.line=noop
    local lift=stage.lift
    for _,case in ipairs({{-65,0,true},{110,1800,true},{-270,0,false}}) do
        lift.phase=0.5
        lift:place(1140,false)
        lift:call(false)
        p.CharacterMovement.Velocity=W.v(0,0,case[2])
        local center=W.add(lift.base,W.v(0,0,1140-48-110-case[1]))
        m:tick(p,center,1/30,false)
        check("lift direction for head gap "..case[1],lift.up==case[3])
    end
    local oldSafe=W.v(0,0,0)
    stage.safe=oldSafe
    W.hit=function() return D.origin,W.v(0,0,1),lift.deck end
    D.recover(p,stage,D.origin,true,0.3,false)
    check("shaft does not overwrite rescue point",stage.safe==oldSafe)
    F.clear(stage)
    check("destroyed deck releases grapple",not ride())

    -- Full Dredger encounter checks: hunt, dismantling, rip covers, coil pierce, crew, power shift, collapse & escape.
    local stage2=F.enter(p,D)
    local m2=stage2.machine
    check("Dredger actor budget reasonable",#stage2.actors<=280,#stage2.actors)
    check("Dredger starts in hunt stage standard config",m2.stage=="hunt" and m2.config.name=="standard")

    -- Core shielded before 2 subsystems break.
    p.K2_GetActorLocation=function() return W.add(D.origin,W.v(0,-2000,6350)) end
    local coreHp=m2.subsystems.core.hp
    m2:hit(p,m2.subsystems.core.actor,100,"revolver")
    check("core shielded before power shift",m2.subsystems.core.hp==coreHp)

    -- Retaining pins: revolver 2.5x snaps 40 HP pin in one 50 dmg shot and weakens cover.
    local trCover=m2.covers[1]
    local pinT1=trCover.pins[1]
    check("tracker cover starts unweakened",not trCover.weakened and not trCover.ripped)
    m2:hit(p,pinT1.actor,50,"revolver")
    check("revolver snaps retaining pin",pinT1.hp==0 and trCover.weakened and m2.report.pinsSnapped==1)

    -- Grapple tension rips weakened cover off and invalidates mount.
    local covValid,covFixed,covPull=m2:mount(trCover.actor,trCover.actor,trCover.basePos)
    check("cover mount returns fixed validate + pull",covValid~=nil and covFixed==true and covPull~=nil)
    local ripped=false
    for i=1,30 do
        if covPull(p,0.05,0.9,0.9,W.add(D.origin,W.v(-680,-1000,4800))) then ripped=true break end
    end
    check("grapple tension rips weakened cover",ripped and trCover.ripped and not covValid() and m2.report.coversRipped==1)
    check("ripped cover spawns debris",#m2.debris>=1)

    -- Charged coil pierces cover & aligned conduit; revolver does not pierce cover.
    local coCover=m2.covers[2]
    check("revolver blocked by intact cover",not m2:hit(p,coCover.actor,50,"revolver"))
    check("charged coil pierces cover",m2:hit(p,coCover.actor,180,"coil",coCover.basePos,nil,0.8)==true)
    check("charged coil pierces aligned conduit",m2:hit(p,m2.coolConduit.actor,180,"coil",m2.coolConduit.pos,nil,0.8)==true)
    check("pierce hits recorded",m2.report.pierceHits>=2)

    -- Dismantle in alternate order (tracker + cooling -> exposes core without breaking drive!).
    m2:hit(p,m2.subsystems.tracker.actor,200,"revolver")
    check("first break triggers overdrive power shift",m2.subsystems.tracker.hp==0 and m2.stage=="overdrive" and m2.power>1.2)
    m2:hit(p,m2.subsystems.cooling.actor,200,"revolver")
    check("second break exposes engine core",m2.subsystems.cooling.hp==0 and m2.stage=="exposed" and m2.hp==100)
    check("dismantle order tracked",m2.report.dismantleOrder[1]=="tracker" and m2.report.dismantleOrder[2]=="cooling")

    -- Shutters slide open, platforms tilt, steam vents stay permanently open when cooling broken.
    W.hit=function() return nil end
    p.CharacterMovement.Velocity=W.v(0,0,0)
    for i=1,20 do m2:tick(p,W.add(D.origin,W.v(-860,-2140,2220)),0.1,false) end
    check("core shutters slide open",m2.shutterOpen>100)
    check("flank decks tilt on exposure",m2.tiltAngle>5)
    check("vented steam launches player upward",p.CharacterMovement.Velocity.Z>=1400)
    check("searchlight off when tracker broken",not m2.spotted)

    -- Sweeper arm is grappleable and destructible turrets can be destroyed.
    local swFollow=m2:mount(m2.sweepTip,m2.sweepTip,m2.sweepTip.pos)
    check("sweeping crane tip grappleable",swFollow~=nil and swFollow()~=nil)
    m2:hit(p,m2.turrets[1].actor,100,"revolver")
    check("mounted turret independently destructible",m2.turrets[1].hp==0)

    -- Reinforce winch drops suspended cargo crate.
    check("cargo starts suspended",not m2.cargo.dropped)
    m2:hit(p,m2.subsystems.reinforce.actor,200,"revolver")
    check("breaking reinforce winch drops cargo",m2.subsystems.reinforce.hp==0 and m2.cargo.dropped)

    -- Shieldbearer riot shield blocks revolver/shotgun and is pierced by charged coil.
    local Crew=require("dredger_crew")
    local dummyShield=W.box(p,D.origin)
    local dummyEnemy={actor=W.box(p,D.origin),dead=false,shield=dummyShield}
    m2.shields[dummyShield:GetAddress()]=dummyEnemy
    check("shield blocks revolver",not m2:hit(p,dummyShield,50,"revolver",D.origin))
    check("shield blocks shotgun",not m2:hit(p,dummyShield,88,"shotgun",D.origin,D.origin))
    check("charged coil pierces shield",m2:hit(p,dummyShield,200,"coil",D.origin,D.origin,0.8)==true and dummyEnemy.shield==nil)

    -- Destroying exposed core starts 45 s collapse (with 1.5x cooling bonus), beats fire, and exit completes escape!
    local beforeCore=m2.subsystems.core.hp
    m2:hit(p,m2.subsystems.core.actor,100,"revolver")
    check("cooling broken amplifies core damage 1.5x",m2.subsystems.core.hp==beforeCore-150)
    m2:hit(p,m2.subsystems.core.actor,100,"revolver")
    check("core destruction starts 45s collapse",m2.stage=="collapse" and m2.collapse==45.0)
    for i=1,70 do m2:tick(p,W.add(D.origin,W.v(0,-1000,200)),0.1,true) end
    check("collapse advances structural failure beat",m2.collapseBeat>=1 and m2.collapse<40)
    -- Reach real Breakwater Concrete Viaduct exit!
    m2:tick(p,W.add(D.origin,W.v(0,-5920,2820)),0.05,true)
    check("viaduct exit completes escape",m2.stage=="escaped" and m2.report.exitTaken=="viaduct" and m2.report.escapeTimeLeft>30)

    -- Test collapse expiry kills player if they don't escape.
    F.reset(p,stage2)
    m2.stage="collapse" m2.collapse=0.05 m2.collapseElapsed=44.95
    p.BP_PlayerTools["Current Player Health"]=100
    m2:tick(p,D.origin,0.1,true)
    check("collapse timeout is lethal",p.BP_PlayerTools["Current Player Health"]==0)

    -- Test modular config cycling on Shift+F8 reset vs staying put on plain F8 reset.
    F.reset(p,stage2,false)
    check("plain reset keeps config",m2.config.name=="standard")
    F.reset(p,stage2,true)
    check("shift reset cycles to fortified",m2.config.name=="fortified" and m2.subsystems.tracker.maxHp>130)
    F.reset(p,stage2,true)
    check("shift reset cycles to overclocked",m2.config.name=="overclocked" and m2.power>1.1)
    F.reset(p,stage2,true)
    check("shift reset wraps to standard",m2.config.name=="standard")

    -- Crew deployment, tech repair beam, reinforcement cutoff, and ram friendly fire.
    local spawnedCrew={}
    local crewState={enemies={},bolts={},queue={},spawned=0,time=0,kills=0,arena=D}
    D.crewStart(p,crewState)
    local function fakeSpawn(_,st,z,d)
        local a=W.box(p,W.add(D.origin,W.v(d[1],d[2],d[3])))
        a["Is Dead?"]=false
        a["Total Health"]=100
        a.Mesh={}
        a.CharacterMovement={MaxWalkSpeed=600,Velocity=W.v(0,0,0),MovementMode=1,StopMovementImmediately=noop}
        a.SetActorScale3D=noop
        a.K2_SetActorLocation=function(self,q) self.pos=q end
        a.K2_GetActorLocation=function(self) return self.pos end
        a.AddMovementInput=noop
        a.LaunchCharacter=noop
        a["Take Damage"]=function(self,dmg) self["Total Health"]=math.max(0,self["Total Health"]-dmg) if self["Total Health"]==0 then self["Is Dead?"]=true end end
        local e={actor=a,zone=z,born=st.time,dead=false,hound=d.hound,role=d.role}
        st.enemies[#st.enemies+1]=e
        st.spawned=st.spawned+1
        spawnedCrew[#spawnedCrew+1]=e
        return e
    end
    m2.time=6.0
    D.crewTick(p,crewState,0.1,W.add(D.origin,W.v(0,-1000,1900)),fakeSpawn,noop)
    check("opening crew garrison deploys",#crewState.enemies>=2)
    m2.time=20.0
    m2.brokenCount=1
    D.crewTick(p,crewState,0.1,W.add(D.origin,W.v(0,-2000,3200)),fakeSpawn,noop)
    local roles={}
    for _,e in ipairs(crewState.enemies) do roles[e.role]=true end
    check("escalating crew includes tech and shield",roles.tech and roles.shield)
    -- Tech repairs damaged subsystem.
    m2.subsystems.drive.hp=60 m2.hp=60
    for _,e in ipairs(crewState.enemies) do
        if e.role=="tech" then
            e.actor.pos=W.add(m2.subsystems.drive.pos,W.v(200,0,0))
            crewState.time=21.0
            D.crewDrive(p,crewState,e,e.actor.pos,W.add(D.origin,W.v(0,0,0)),W.v(0,1,0),2000,true,function() end,noop)
        end
    end
    check("tech repairs damaged subsystem and syncs drive hp",m2.subsystems.drive.hp>60 and m2.hp==m2.subsystems.drive.hp)
    -- Harpoon stake invalidates grapple when expired.
    m2.harpoon.stake={pos=D.origin,expire=25}
    local stakeValid=m2:mount(m2.stakeActor,m2.stakeActor,D.origin)
    check("embedded harpoon stake grappleable",stakeValid~=nil and stakeValid()==true)
    m2.harpoon.stake=nil
    check("expired harpoon stake releases grapple",not stakeValid())
    -- Cleanup shields and crew cleanly.
    D.crewStop(crewState)
    check("crewStop clears shields",next(m2.shields)==nil)

    F.clear(stage2)
end

-- Colossus kinematics & Walking-Mausoleum scale proof checks (M3)
do
    local Loco=require("colossus_loco")
    local Col=require("colossus")
    local function dist3(a,b) return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2) end
    local function isNan(x) return x~=x end

    -- 1. 3D rotator orthonormal basis & localToWorld/worldToLocal round-trip
    local origin=W.v(-20000,6000,7200)
    local rotCases={
        {Pitch=0,Yaw=0,Roll=0},
        {Pitch=-6,Yaw=135,Roll=1.4},
        {Pitch=12.5,Yaw=-42,Roll=-8.3},
        {Pitch=-18,Yaw=179,Roll=22},
    }
    local maxRtErr=0
    for _,r in ipairs(rotCases) do
        local f,rg,u=Loco.rotBasis(r)
        local ortho=math.max(math.abs(f.X*rg.X+f.Y*rg.Y+f.Z*rg.Z),math.abs(f.X*u.X+f.Y*u.Y+f.Z*u.Z),math.abs(rg.X*u.X+rg.Y*u.Y+rg.Z*u.Z))
        check("rotBasis orthonormal",ortho<1e-6,ortho)
        local lp=W.v(1234,-567,890)
        local wp=Loco.localToWorld(lp,origin,r)
        local back=Loco.worldToLocal(wp,origin,r)
        maxRtErr=math.max(maxRtErr,dist3(lp,back))
    end
    check("localToWorld/worldToLocal round-trip < 1e-4",maxRtErr<1e-4,maxRtErr)

    -- 2. composeRot matches sequential localToWorld
    local pRot={Pitch=-4.5,Yaw=118,Roll=2.1}
    local cRot={Pitch=8.0,Yaw=-15,Roll=-6.5}
    local composed=Loco.composeRot(pRot,cRot)
    local testPt=W.v(310,-480,225)
    local cOrigin=Loco.localToWorld(W.v(1000,-200,-400),origin,pRot)
    local seqWorld=Loco.localToWorld(Loco.localToWorld(testPt,W.v(0,0,0),cRot),cOrigin,pRot)
    local compWorld=Loco.localToWorld(testPt,cOrigin,composed)
    local compErr=dist3(seqWorld,compWorld)
    check("composeRot matches sequential transform",compErr<1e-3,compErr)

    -- 3. 2-bone analytical IK preserves L1 & L2 and clamps hyperextension
    local hip=W.v(0,0,7600)
    local ankleNormal=W.v(1200,0,600)
    local knee=Loco.solveLegIK(hip,ankleNormal,W.v(1,0,0),W.v(0,1,0),Loco.L1,Loco.L2,1)
    check("IK normal reach L1 exact",math.abs(dist3(hip,knee)-Loco.L1)<0.05,dist3(hip,knee))
    check("IK normal reach L2 exact",math.abs(dist3(knee,ankleNormal)-Loco.L2)<0.05,dist3(knee,ankleNormal))
    local ankleFar=W.v(0,0,-6000) -- 13600 cm > L1+L2 (9000 cm)
    local kneeFar,_,_,_,clampedD=Loco.solveLegIK(hip,ankleFar,W.v(1,0,0),W.v(0,1,0),Loco.L1,Loco.L2,1)
    check("IK hyperextension clamped <= 0.985*(L1+L2)",clampedD<=0.985*(Loco.L1+Loco.L2)+0.01 and math.abs(dist3(hip,kneeFar)-Loco.L1)<0.05,clampedD)

    -- 4. 4-leg stride stability at 30, 60, and 144 FPS over 2 full cycles (24 s)
    for _,fps in ipairs({30,60,144}) do
        local lc=Loco.new(Loco.WAYPOINTS,Col.origin)
        local minPlanted,footfalls,maxStep,hasNan=4,0,0,false
        local prevFeet={}
        for i,l in ipairs(lc.legs) do prevFeet[i]=W.copy(l.footPos) end
        local steps=math.floor(24*fps)
        local dt=1/fps
        for step=1,steps do
            Loco.step(lc,dt,nil)
            minPlanted=math.min(minPlanted,lc.plantedCount)
            footfalls=footfalls+#lc.events
            if isNan(lc.hullPos.X) or isNan(lc.hullPos.Y) or isNan(lc.hullPos.Z) then hasNan=true end
            for i,l in ipairs(lc.legs) do
                local d=dist3(l.footPos,prevFeet[i])
                if d>maxStep then maxStep=d end
                prevFeet[i]=W.copy(l.footPos)
                if isNan(l.footPos.X) or isNan(l.kneePos.X) then hasNan=true end
            end
            if lc.groundPos.X<-48000 or lc.groundPos.X>-4000 or lc.groundPos.Y<-2000 or lc.groundPos.Y>44000 then
                hasNan=true
            end
        end
        check("colossus gait >=3 grounded @"..fps,minPlanted>=3,minPlanted)
        check("colossus footfalls emitted @"..fps,footfalls>=6,footfalls)
        check("colossus no NaN/OOB @"..fps,not hasNan)
        check("colossus no foot teleport @"..fps,maxStep<(fps==30 and 350 or fps==60 and 200 or 120),string.format("%.1f",maxStep))
    end

    do
        for _,fps in ipairs({30,60,144}) do
            for i=1,4 do
                local lc=Loco.new()
                local leg=lc.legs[i]
                local start=leg.kneePos
                local ankle=leg.anklePos
                Loco.strikeLeg(lc,i,38,false)
                Loco.step(lc,1/fps)
                local tag=" "..leg.id.." @"..fps
                check("knee recoils inward on first frame"..tag,leg.twist*leg.spec.hip.Y<0 and W.len(W.add(start,leg.kneePos,-1))>1)
                check("round leaves foot and hull drive alone"..tag,W.len(W.add(ankle,leg.anklePos,-1))<0.01 and lc.load==0)
                Loco.strikeLeg(lc,i,120,true)
                for n=1,math.floor(fps/2) do Loco.step(lc,1/fps) end
                check("break loads struck corner"..tag,lc.kickPitch*leg.spec.bend<0 and lc.kickRoll*leg.spec.hip.Y>0)
                local before=lc.hullPos
                Loco.stagger(lc,0.7,-0.6,0.6)
                Loco.step(lc,1/fps)
                check("light interruption preserves break"..tag,lc.staggerT>1.5 and W.len(W.add(before,lc.hullPos,-1))<1000/fps)
                Loco.reset(lc)
                check("reset clears impulse"..tag,not leg.twist and lc.load==0 and lc.kickPitch==0)
            end
            local lc=Loco.new()
            local worst=0
            for frame=1,24*fps do
                if frame==fps or frame==13*fps then Loco.setKneel(lc,true) end
                if frame==7*fps or frame==15*fps then Loco.setKneel(lc,false) end
                local old={}
                for i,leg in ipairs(lc.legs) do old[i]=leg.footPos end
                Loco.step(lc,1/fps)
                for i,leg in ipairs(lc.legs) do
                    worst=math.max(worst,W.len(W.add(old[i],leg.footPos,-1))*fps)
                end
            end
            check("mid-step kneel and reversal stay continuous @"..fps,worst<6000,worst)
        end
    end

    -- 5. Kneeling state machine (0 -> 1 -> 0): drops -30 m, pitches -6 deg, pauses leg lifts
    local kl=Loco.new(Loco.WAYPOINTS,Col.origin)
    local standHipZ=kl.hipOrigin.Z
    Loco.setKneel(kl,true)
    local kneelEvents,settles=0,0
    for i=1,360 do -- 6.0 s at 60 FPS
        Loco.step(kl,1/60,nil)
        for _,ev in ipairs(kl.events) do
            if ev.kind=="footfall" and kl.kneel>0.99 then kneelEvents=kneelEvents+1 end
            if ev.kind=="settle" and ev.kneel then settles=settles+1 end
        end
    end
    check("colossus settles onto its knees once",settles==1,settles)
    check("colossus kneels -30m and pitches -6deg",
        math.abs(kl.kneel-1)<1e-4 and math.abs((standHipZ-kl.hipOrigin.Z)-Loco.HIP_KNEEL_DROP)<150 and math.abs(kl.hullRot.Pitch+6.0)<0.2,
        string.format("k=%.2f drop=%.1f pitch=%.2f",kl.kneel,standHipZ-kl.hipOrigin.Z,kl.hullRot.Pitch))
    check("colossus pauses footfalls while kneeling",kneelEvents==0,kneelEvents)
    -- Kneeling, the hull breathes slowly in place; feet stay planted.
    do
        local planted={}
        for i,leg in ipairs(kl.legs) do planted[i]=W.copy(leg.footPos) end
        local lo,hi,slip=math.huge,-math.huge,0
        for i=1,60*16 do
            Loco.step(kl,1/60,nil)
            lo,hi=math.min(lo,kl.hipOrigin.Z),math.max(hi,kl.hipOrigin.Z)
            for j,leg in ipairs(kl.legs) do slip=math.max(slip,W.len(W.add(leg.footPos,planted[j],-1))) end
        end
        check("kneeling hull breathes 60-120 cm with feet planted",hi-lo>60 and hi-lo<120 and slip<0.01,
            string.format("swing=%.1f slip=%.3f",hi-lo,slip))
    end
    -- Walking a curve banks the deck toward the inside, never past 1.5 deg.
    do
        local bl=Loco.new(Loco.WAYPOINTS,Col.origin)
        local most,sameSide,turning=0,0,0
        for i=1,60*200 do
            local yaw0=bl.worldYaw
            Loco.step(bl,1/60,nil)
            local rate=((bl.worldYaw-yaw0+180)%360-180)*60
            most=math.max(most,math.abs(bl.bank))
            if math.abs(rate)>2 then
                turning=turning+1
                if bl.bank*rate>0 then sameSide=sameSide+1 end
            end
        end
        check("hull banks into turns",turning>0 and most>0.6 and most<=1.5 and sameSide/turning>0.8,
            string.format("max=%.2f into=%d/%d",most,sameSide,turning))
    end
    Loco.setKneel(kl,false)
    for i=1,360 do Loco.step(kl,1/60,nil) end
    check("colossus stands back up cleanly",kl.kneel<0.01 and kl.hipOrigin.Z>standHipZ-200,kl.hipOrigin.Z)

    -- 6. Full colossus.lua build/tick/3D-mount/baseRise/toggleKneel/reset/clear
    local origBox,origLamp=W.box,W.lamp
    local origFName=FName
    FName=function(x) return x end
    W.lamp=function(pp,pos,col,rad,int)
        local l=origLamp(pp,pos,col,rad,int)
        l.K2_AttachToActor=function() return true end
        return l
    end
    local nextId=0
    W.box=function(pp,pos,size,mat,solid,cyl,rot)
        local b=origBox(pp,pos,size,mat,solid,cyl,rot)
        nextId=nextId+1
        local id=nextId
        b.GetAddress=function() return id end
        b.SetActorEnableCollision=function(self,x) self.enabled=x end
        b.SetActorHiddenInGame=function(self,x) self.hidden=x end
        b.pos=W.copy(pos)
        b.rot=type(rot)=="table" and {Pitch=rot.Pitch or 0,Yaw=rot.Yaw or 0,Roll=rot.Roll or 0} or {Pitch=0,Yaw=0,Roll=0}
        b.K2_SetActorLocationAndRotation=function(self,np,nr)
            self.pos=W.copy(np)
            self.rot={Pitch=nr.Pitch or 0,Yaw=nr.Yaw or 0,Roll=nr.Roll or 0}
        end
        b.K2_GetActorLocation=function(self) return self.pos end
        b.K2_GetActorRotation=function(self) return self.rot end
        b.K2_AttachToActor=function() return true end
        return b
    end
    local colStage=F.enter(p,Col)
    W.box,W.lamp=origBox,origLamp
    FName=origFName
    local cm=colStage.machine
    -- Flat ship deck under anybody above the hull roof, with a beam overhead.
    -- Matches only the three rays the keel bell uses.
    W.hit=function(_,a,b)
        local d=W.add(b,a,-1)
        local n=W.len(d)
        local q=Loco.worldToLocal(a,cm:getHullFrame())
        if math.abs(q.X)>6600 or math.abs(q.Y)>3400 or q.Z<60 then return end
        if d.Z<-0.99*n and math.abs(n-180)<1 then return W.add(a,W.v(0,0,-90)),W.v(0,0,1),cm.hullRoot end
        if d.Z<-0.99*n and math.abs(n-290)<1 then return W.add(a,W.v(0,0,-230)),W.v(0,0,1),cm.hullRoot end
        if d.Z>0 and math.abs(n-9000)<1 then return W.add(a,d,0.2),W.v(0,0,-1),cm.zone3.routes[1].crane end
    end
    check("colossus actor budget <= 450",#colStage.actors<=450,#colStage.actors)
    check("colossus moving roots <= 28",cm.lastMovingRoots<=28,cm.lastMovingRoots)
    do
        local jets=require("colossus_zone2")
        local movement={Velocity=W.v(100,0,-200),SetMovementMode=function(self,n) self.mode=n end}
        for _,b in ipairs(cm.boilers) do
            local function jet(x,z)
                movement.Velocity=W.v(100,0,-200)
                jets.tick(cm,{CharacterMovement=movement},cm:getDeckPoint(W.add(b.vent,W.v(x,0,z))),1/60)
                return movement.Velocity.Z
            end
            b.nextSteam=1
            check("steam launches on grate",jet(0,150)==1650 and movement.mode==3)
            check("steam releases above lip",jet(0,3650)==-200)
            check("steam leaves neighbouring decks alone",jet(600,150)==-200)
            local fwd=Loco.rotBasis(select(2,cm:getHullFrame()))
            local function along() local q=movement.Velocity return (q.X-100)*fwd.X+q.Y*fwd.Y end
            jet(430,150) local rim=along() jet(0,150) local mid=along()
            check("the column draws you off its rim",rim<mid-20,rim-mid)
            check("a rider who drifts past the rim is kept",jet(430,150)==1650 and jet(540,150)==1650)
            check("but not one who leaves",jet(600,150)==-200 and jet(540,150)==-200)
            local initial=b.gear.rot.Pitch
            cm:tick(p,Col.origin,0.05,false,nil)
            check("gear rotates",math.abs(initial-b.gear.rot.Pitch)>1)
            cm:reset(false)
            check("gear reset and no stale shaft velocity",b.previous==nil and math.abs(initial-b.gear.rot.Pitch)<0.01)
        end
    end
    do
        local roles={}
        for _,info in pairs(cm.tracked) do roles[info.role]=info end
        for _,side in ipairs({1,-1}) do
            local suffix=side==1 and "_fore" or "_aft"
            for _,role in ipairs({"cross","stair","truss","vent","rim","terrace","z4_bridge"}) do
                local info=roles[role..suffix]
                check("attached "..role..suffix,info and info.isHullChild)
            end
            -- The kit piece is cut to these numbers (authoring/colossus_kit.py build_keel_stair).
            local stair,cross=roles["stair"..suffix],roles["cross"..suffix]
            check("keel stair meets the bridge"..suffix,stair.localOffset.Z-653==cross.localOffset.Z+45 and stair.localOffset.X==-side*2600)
            check("keel stair meets the steam shaft"..suffix,roles["vent"..suffix].localOffset.Z+50==stair.localOffset.Z+142)
            local city=cm.zone3.routes[side]
            for _,key in ipairs({"gangway","quay","yard","rampart","ruins","approach","crane","nest","perch"}) do
                local a=city[key]
                check("city mount "..key..suffix,a and cm:mount(a,nil,a.pos)~=nil)
            end
            local route=cm.zone4.routes[side]
            local entry=cm.tracked[route.entry:GetAddress()].localOffset
            local landing=roles["terrace"..suffix].localOffset
            check("level terrace join"..suffix,entry.Z+45==landing.Z+47.5 and entry.Y+325==landing.Y-750)
            for i,a in ipairs(route.flights) do
                local info=cm.tracked[a:GetAddress()]
                local pitch=math.rad(info.localRot.Pitch)
                for j=0,1 do
                    local pad=cm.tracked[route.pads[i+j]:GetAddress()]
                    local y=pad.localOffset.Y*0.8
                    local top=info.localOffset.Z+y*math.tan(pitch)+45/math.cos(pitch)
                    check("walkable crown flight "..i..suffix.." end "..j,
                        math.abs(top-pad.localOffset.Z-45)<12 and math.abs(pitch)<math.rad(35))
                end
            end
        end
        check("both towers serve summit",roles.summit.actor==cm.zone4.summit)
    end
    -- Refuse shafts: a flap is a wall unless it is swinging, a lift lifts, a drop is survivable.
    do
        local S=require("colossus_shafts")
        cm:reset(false)
        local flaps=0
        for _,s in ipairs(cm.shafts) do
            for _,f in ipairs(s.flaps) do
                flaps=flaps+1
                check("flap rests shut and solid "..s.id,f.angle==f.shut and f.solid and cm.tracked[f.actor:GetAddress()]~=nil)
            end
        end
        check("four lifts and drops, four hoppers, one kind of flap",#cm.shafts==8 and flaps==12,flaps)
        for _,s in ipairs(cm.shafts) do
            for _,fps in ipairs({30,144}) do
                S.reset(cm)
                local movement={Velocity=W.v(0,0,0),SetMovementMode=function(self,n) self.mode=n end}
                local pp=setmetatable({CharacterMovement=movement},{__index=p})
                local dt=1/fps
                cm.lastDeckOrigin,cm.lastDeckRot=cm:getHullFrame()
                -- a rider starts a little off centre and is carried by nothing but the shaft
                local q=W.v(s.x+90,s.y-90,s.kind=="up" and s.floor+S.HALF or 40+S.HALF)
                local fastest,wide,lidOpen,t=0,0,nil,0
                local left=false
                while t<8 do
                    S.tick(cm,pp,cm:getDeckPoint(q),dt,nil)
                    if not s.riding and left then break end
                    if s.riding then left=true end
                    local z=q.Z-S.HALF
                    for _,f in ipairs(s.flaps) do
                        if f.lid and s.kind=="up" and lidOpen==nil and z>f.off.Z-230 then lidOpen=f.angle/f.open end
                        if f.angle~=f.shut and f.angle~=f.open and f.solid then fastest=1e9 end
                    end
                    if s.kind=="down" then movement.Velocity.Z=movement.Velocity.Z-1225*dt end
                    local local_=Loco.worldToLocal(movement.Velocity,W.v(0,0,0),select(2,cm:getHullFrame()))
                    q=W.v(q.X+local_.X*dt,q.Y+local_.Y*dt,q.Z+local_.Z*dt)
                    fastest=math.max(fastest,math.abs(local_.Z))
                    if s.riding and t>1 then wide=math.max(wide,math.abs(q.X-s.x),math.abs(q.Y-s.y)) end
                    t=t+dt
                end
                local tag=" "..s.id.." @"..fps
                check("rider leaves the shaft"..tag,left and t<5,t)
                check("rider is drawn to the middle"..tag,wide<30,wide)
                if s.kind=="up" then
                    check("lift speed"..tag,fastest<=S.LIFT+30 and fastest>1200,fastest)
                    check("lid is out of the way in time"..tag,lidOpen and lidOpen>.9,lidOpen)
                    check("thrown clear at the top"..tag,q.Z-S.HALF>=s.top and movement.Velocity.Z>0)
                else
                    check("drop is braked"..tag,fastest<=S.FALL+1225*dt+1,fastest)
                end
            end
        end
        S.reset(cm)
        for i=1,120 do S.tick(cm,p,cm:getDeckPoint(W.v(0,0,9000)),1/60,nil) end
        local shut=true
        for _,s in ipairs(cm.shafts) do for _,f in ipairs(s.flaps) do shut=shut and f.solid and f.angle==f.shut end end
        check("flaps stay shut and solid with nobody near",shut)
    end
    -- Exercise the real Zone 1 movers over one entire counterweight cycle,
    -- including kneeling. Verify local anchors, stop alignment and deck speed.
    local lift=cm.zone.hoist.actor
    local offset=W.v(250,110,45)
    local followLift=cm:mount(lift,nil,Loco.localToWorld(offset,lift.pos,lift.rot))
    local function rel(actor)
        return Loco.worldToLocal(actor.pos,cm:getHullFrame())
    end
    for _,side in ipairs({1,-1}) do
        local route=cm.zone.routes[side]
        for _,actor in ipairs({route.cross,route.stair,route.chute,route.stirrup,route.bridge.actor,route.hoist.actor}) do
            check("zone1 grappleable moving base",not cm:stableFloor(actor) and cm:mount(actor,nil,actor.pos)~=nil)
        end
    end
    for _,fps in ipairs({30,60,144}) do
        cm:reset(false)
        followLift=cm:mount(lift,nil,Loco.localToWorld(offset,lift.pos,lift.rot))
        local low,high,err,speed,balance,sway,clearance=0,-9999,0,0,0,0,9999
        local prev=rel(lift).Z
        for n=1,12*fps do
            if n==fps then cm:setKneel(true) end
            if n==7*fps then cm:setKneel(false) end
            cm:tick(p,Col.origin,1/fps,false,nil)
            local z=rel(lift).Z
            low,high=math.min(low,z),math.max(high,z)
            speed=math.max(speed,math.abs(z-prev)*fps)
            prev=z
            balance=math.max(balance,math.abs(z+rel(cm.zone.routes[-1].hoist.actor).Z+9600))
            err=math.max(err,dist3(followLift(),Loco.localToWorld(offset,lift.pos,lift.rot)))
            sway=math.max(sway,math.abs(rel(cm.zone.bridge.actor).Y-1900))
            local toe=cm:getDeckPoint(W.v(6460,2440,-6120))
            clearance=math.min(clearance,toe.Z-Col.origin.Z-Loco.SEABED_Z)
        end
        check("zone1 stops @"..fps,math.abs(low+5550)<0.01 and math.abs(high+4050)<0.01)
        check("zone1 complementary phases @"..fps,balance<0.01,balance)
        check("zone1 smooth hoist @"..fps,speed<=563,speed)
        check("zone1 lateral sway @"..fps,sway>75 and sway<77,sway)
        check("zone1 grapple local error @"..fps,err<0.01,err)
        check("zone1 chute clears sea @"..fps,clearance>400,clearance)
    end
    cm:reset(false)
    check("zone1 reset drops cable and clears rise",not followLift() and cm:baseRise(lift)==0)
    local hullHit=W.add(cm.hullRoot:K2_GetActorLocation(),W.v(200,-150,0))
    local followFn,fixed=cm:mount(cm.hullRoot,cm.hullRoot,hullHit)
    check("colossus hull mount is moving",followFn~=nil and fixed==false)
    local beforePt=followFn()
    for i=1,30 do cm:tick(p,Col.origin,0.05,false,nil) end
    local afterPt=followFn()
    check("colossus 3D mount moves with hull",dist3(beforePt,afterPt)>100,dist3(beforePt,afterPt))
    check("colossus baseRise reports vertical vel on hull",type(cm:baseRise(cm.hullRoot,Col.origin))=="number")
    check("colossus toggleKneel toggles target",cm:toggleKneel()==1 and cm:toggleKneel()==0)
    local first,other=cm.legActors[1],cm.legActors[2]
    -- The Hunt: one lock a leg, at the knee. Ankles are armour.
    local mount=cm:mount(first.knee.actor,nil,first.knee.actor.pos)
    check("armour stops coil",not cm:hit(p,cm.hullRoot,270,"coil",nil,nil,1))
    local kneeHp=first.knee.maxHp
    cm:hit(p,first.ankle.actor,5000,"revolver")
    check("ankles are armour",first.ankle.hp==first.ankle.maxHp and not cm:isTarget(first.ankle.actor) and cm.loco.kneelTarget==0)
    -- A lock only takes fire while it is open, which the swing of its leg decides.
    for i=1,2 do cm.knees[i].hold,cm.knees[i].shut=5,false end
    check("charged coil pierces",cm:hit(p,other.knee.actor,180,"coil",nil,nil,0.65))
    cm:hit(p,first.knee.actor,kneeHp/2,"revolver")
    check("a knee takes damage",first.knee.hp==kneeHp/2 and cm:isTarget(first.knee.actor))
    cm:hit(p,first.knee.actor,kneeHp/2,"revolver")
    check("a knee is worth several shots",kneeHp>=300)
    check("broken knee detaches grapple",mount()==nil and not cm:isTarget(first.knee.actor)
        and first.knee.actor.hidden and not first.knee.actor.enabled and first.knee.shell[1].hidden)
    check("a broken lock leaves a tendon to cut",cm.loco.kneelTarget==0 and cm.knees[1].tendon~=nil)
    require("colossus_hunt").cut(p,cm,cm.knees[1].tendon,1500)
    check("one knee drops the ship",cm.loco.kneelTarget==1 and cm.loco.legs[1].lame==true and cm.stats.legsCrippled==1)
    for i=1,34 do cm:tick(p,Col.origin,0.05,false,nil) end
    check("it crashes, it does not lower itself",cm.loco.kneel==1)
    Loco.stand(cm.loco)
    for i=1,100 do cm:tick(p,Col.origin,0.05,false,nil) end
    check("stride resumes",cm.loco.kneel==0)
    local oldGen=cm.generation
    F.reset(p,colStage,false)
    check("colossus reset increments generation & zeroes dist",cm.generation>oldGen and cm.loco.dist==0)
    check("reset heals the legs",not cm.loco.legs[1].lame)
    check("reset rebuilds caps",first.knee.hp==kneeHp and first.knee.actor.enabled and not first.knee.shell[1].hidden)

    -- From here on single attacks and parts are checked on their own, whatever act they belong to.
    cm.hunt.all=true

    -- 7. M5 Colossus Hazards, Friendly-Fire, Cargo Drop, Hull Plating, Garrisons & Defenders
    do
        local Hz=require("colossus_hazards")
        local CCrew=require("colossus_crew")
        check("m5 hazards built (2 cranes, 2 deck guns, 2 purges, 2 cargos, 2 plates)",
            cm.hazards and #cm.hazards.cranes==2 and #cm.hazards.guns==2
            and #cm.hazards.purges==2 and #cm.hazards.cargos==2 and #cm.hazards.plates==2)
        check("m5 garrisons built (2 fore/aft)",cm.garrisons and #cm.garrisons==2)

        -- Mock enemy in E.state() to verify friendly-fire strikes across M5 hazards.
        local fakeEnemy={
            dead=false,
            actor={
                ["Is Dead?"]=false,
                IsValid=function() return true end,
                K2_GetActorLocation=function(self) return self._pos end,
                ["Take Damage"]=function(self,dmg) self._hp=(self._hp or 100)-dmg if self._hp<=0 then self["Is Dead?"]=true end end,
                LaunchCharacter=function(self,vel) self._launched=vel end,
            }
        }
        local origState=E.state
        E.state=function() return {enemies={fakeEnemy}} end

        -- Footfall shockwave hurts nearby player & kills nearby defender (friendly fire).
        local footWp=cm:toWorld(cm.loco.legs[1].anklePos)
        fakeEnemy.actor._pos=W.add(footWp,W.v(400,0,80))
        fakeEnemy.actor._hp=100
        fakeEnemy.actor["Is Dead?"]=false
        local m5Tools={["Current Player Health"]=100,["Max Player Health"]=100}
        local m5Move={Velocity=W.v(0,0,0),SetMovementMode=function(self,mode) self.mode=mode end}
        local m5Player={BP_PlayerTools=m5Tools,CharacterMovement=m5Move}
        Hz.onFootfall(m5Player,cm,footWp)
        check("m5 footfall leaves the player to the Stomp",m5Tools["Current Player Health"]==100)
        check("m5 footfall shockwave friendly-fire kills defender",
            fakeEnemy.actor["Is Dead?"]==true and cm.stats.friendlyKills>=1,cm.stats.friendlyKills)

        -- Quay crane. The drum is the only thing that hurts, on both sides of the ship.
        local Crane=require("colossus_crane")
        local Vents=require("colossus_vents")
        local crane=cm.hazards.cranes[1]
        check("crane jib and drum are grappleable",cm:mount(crane.actor,nil,crane.actor.pos)~=nil
            and cm:mount(crane.drum,nil,crane.drum.pos)~=nil)
        local function yes() return true end
        -- where(cr,age) gives the player's lane point. Returns hits, time and drum lows.
        local function runCrane(cr,where,dt)
            Crane.reset(cr)
            cr.age=Crane.COOLDOWN
            local out={hits=0,crew=0,low=9999,lowWind=9999}
            local stub={strikeDefenders=function() out.crew=out.crew+1 return 0 end,
                detonateOrdnance=function(_,_,o) out.ord=o end}
            for _=1,math.floor(9/dt) do
                local a=where(cr)
                local q=W.v(cr.side*a.X,cr.side*a.Y,a.Z)
                Crane.tick(cm,m5Player,cr,cm:getDeckPoint(q),q,dt,yes,function(_,_,_,_,_,imp) out.hits=out.hits+1 out.imp=imp
                    if out.at then out.gap=cr.age-out.at end out.at=cr.age end,stub)
                local bottom=Crane.drumAt(cr).Z-Crane.DRUM
                if cr.phase=="windup" then
                    out.wind=true
                    out.lowWind=math.min(out.lowWind,bottom)
                    if cr.way then out.lane=out.lane or Crane.hang(cr) out.moved=dist3(out.lane,Crane.hang(cr)) out.way=out.way or cr.way end
                elseif cr.phase=="sweep" then
                    out.swept=true
                    out.low=math.min(out.low,bottom)
                elseif cr.phase=="recover" then
                    out.done=true
                    out.lowDone=math.min(out.lowDone or 9999,math.abs(cr.swing)<0.15 and bottom or 9999)
                end
                if out.done and cr.phase=="idle" then break end
            end
            return out
        end
        for _,cr in ipairs(cm.hazards.cranes) do
            for _,dt in ipairs({1/144,1/30}) do
                local at=W.v(1300,2650,440)
                local r=runCrane(cr,function() return at end,dt)
                check("drum hits a still player out and back "..cr.id,r.wind and r.swept and r.done and r.hits==2,r.hits)
                check("drum skims the deck without touching it",r.low>350 and r.low<385,r.low)
                check("drawing back stays over head height",r.lowWind>640 and r.lowDone>640,r.lowWind.." "..tostring(r.lowDone))
                check("line is committed once drawn back",r.moved and r.moved<90,r.moved)
                local side=runCrane(cr,function(c) return W.v(1300,2650+((c.way and c.phase~="idle") and 260 or 0),440) end,dt)
                check("two and a half metres off the line is safe",side.hits==0,side.hits)
                local hop=runCrane(cr,function(c)
                    if c.phase=="sweep" then local d=Crane.drumAt(c) return W.v(d.X,d.Y,d.Z+150) end
                    return at
                end,dt)
                check("riding the drum is safe",hop.hits==0,hop.hits)
            end
        end
        do
            local r=runCrane(crane,function() return W.v(1920,3010,440) end,1/60)
            check("drum sets off a canister on its line",r.ord~=nil)
            local sys=cm.dismantle.byId.cooling
            local D=require("colossus_dismantle")
            local open,torn=D.openCover,nil
            D.openCover=function(_,_,x,src) torn=x.id..src return true end
            local bounce=runCrane(crane,function() return W.v(1900,2740,440) end,1/60)
            D.openCover=open
            check("drum tears the system cover it is baited into",torn=="coolingcrane",torn)
            check("a rebound does not hit twice at once",bounce.hits<=2 and (bounce.gap or 9)>1,tostring(bounce.gap))
            torn=nil
            D.openCover=function(_,_,x) torn=x.id return true end
            runCrane(crane,function() return W.v(1300,2700,440) end,1/60)
            D.openCover=open
            check("a spent swing only knocks on the armour",torn==nil,torn)
            check("cover test left the system intact",not sys.coverOpen)
            for a=Crane.ARC[1],Crane.ARC[2],0.05 do
                local x,y=Crane.PIVOT.X+math.cos(a)*1550,Crane.PIVOT.Y+math.sin(a)*1550
                if x<2015+90 and y<2205 then check("jib clears the Crown",false,x.." "..y) end
            end
            check("yard is out of the crane's reach",not Crane.inZone(crane,W.v(3850,1400,450)))
        end

        -- Steam vents: the column on an open lid is the hit volume.
        do
            local function runVents(pg,where,dt)
                Vents.reset(pg)
                pg.age=Vents.COOLDOWN
                local out={hits=0,order={}}
                local stub={strikeDefenders=function() return 0 end}
                for _=1,math.floor(6/dt) do
                    local a=where(pg)
                    local q=W.v(pg.side*a.X,pg.side*a.Y,a.Z)
                    Vents.tick(cm,m5Player,pg,cm:getDeckPoint(q),q,dt,false,yes,function() out.hits=out.hits+1
                        local top=0 for i,id in ipairs(pg.order) do if pg.lids[id].struck then top=math.max(top,Vents.column(pg.age,i)) end end
                        out.live=top>0 end,stub)
                    for _,lid in ipairs(pg.lids) do
                        -- A lid that moves must never be able to shove the player.
                        if lid.solid and lid.angle~=(out["a"..lid.x] or 0) and lid.angle~=0 then out.shove=true end
                        out["a"..lid.x]=lid.angle
                        if lid.blown and not out[lid.x] then out[lid.x]=true out.order[#out.order+1]=lid.x out.first=out.first or pg.age end
                    end
                    if pg.phase=="purge" then out.fired=true elseif out.fired then break end
                end
                out.phase=pg.phase
                return out
            end
            for _,pg in ipairs(cm.hazards.purges) do
                local on=runVents(pg,function() return W.v(1750,2630,440) end,1/60)
                check("standing on a lid scalds once "..pg.id,on.hits==1 and on.live,on.hits)
                check("pressure runs toward the player",on.order[1]==650 and on.order[3]==1750)
                check("lids warn before the first blow",on.first>=Vents.WARN)
                check("vents finish shut",on.phase=="idle")
                check("a swinging lid is never solid",not on.shove)
                for _=1,120 do Vents.tick(cm,m5Player,pg,cm:getDeckPoint(W.v(0,0,0)),W.v(0,0,0),1/60,false,function() return false end,function() end,{strikeDefenders=function() return 0 end}) end
                check("a shut lid is deck again",pg.lids[1].solid and pg.lids[2].solid and pg.lids[3].solid)
                local back=runVents(pg,function() return W.v(700,2630,440) end,1/60)
                check("and turns round for a player at the near end",back.order[1]==1750 and back.order[3]==650)
                check("the deck between lids is safe",runVents(pg,function() return W.v(925,2630,440) end,1/60).hits==0)
                check("the deck beside a lid is safe",runVents(pg,function() return W.v(1200,3010,440) end,1/60).hits==0)
                check("above the column is safe",runVents(pg,function(g)
                    return W.v(1200,2630,g.phase=="purge" and 1300 or 440) end,1/60).hits==0)
                Vents.reset(pg)
            end
        end
        for _,cr in ipairs(cm.hazards.cranes) do Crane.reset(cr) end
        crane.age=5.1
        local yardPos=cm:getDeckPoint(W.v(1300,2650,440))
        cm:tick(m5Player,yardPos,0.05,true,nil)
        check("m5 crane winds up on the quay",crane.phase=="windup",crane.phase)
        for _=1,36 do cm:tick(m5Player,yardPos,0.05,true,nil) end
        check("m5 crane drum swings",crane.phase=="sweep",crane.phase)
        for _=1,80 do cm:tick(m5Player,yardPos,0.05,true,nil) end
        check("m5 crane recovers cleanly",crane.phase=="recover" or crane.phase=="idle",crane.phase)

        -- Deck-clearing steam purge cycles idle -> telegraph -> purge and strikes defenders.
        local pg=cm.hazards.purges[1]
        do
            pg.age=7.6
            cm.boss.bellAge=30   -- long enough aboard for the bell to want you off
            local warned,fired,flak,overlap=false,false,false,false
            for frame=1,380 do
                yardPos=cm:getDeckPoint(pg.off)
                cm.lantern.phase,cm.lantern.seen="hold",cm.time
                cm:tick(m5Player,yardPos,0.05,true,nil)
                local n=(cm.boss.bellPhase=="windup" or cm.boss.bellBlastAge) and 1 or 0
                for _,c in ipairs(cm.hazards.cranes) do
                    if c.phase=="windup" or c.phase=="sweep" then n=n+1 end
                end
                for _,g in ipairs(cm.hazards.purges) do
                    if g.phase=="telegraph" or g.phase=="purge" then n=n+1 end
                end
                if n+#cm.hazards.flaks>1 then overlap=true end
                if frame==30 then check("boarding toll takes priority",cm.boss.bellPhase=="windup") end
                if pg.phase=="telegraph" then warned=true end
                if pg.phase=="purge" and warned then fired=true end
                if #cm.hazards.flaks>0 then flak=true end
                if fired and flak and #cm.hazards.flaks==0 then break end
            end
            check("yard attacks never overlap",not overlap)
            check("m5 steam purge telegraphs then fires",fired)
            check("m5 the lamp holds and the guns fire",flak)
        end
        check("m5 flak airburst detonates cleanly",#cm.hazards.flaks==0,#cm.hazards.flaks)

        -- Dropped fortress cargo: shooting pin drops pod, crushes defenders, cracks hull plate.
        local cargo=cm.hazards.cargos[1]
        local plate=cm.hazards.plates[1]
        fakeEnemy.actor._pos=cm:getDeckPoint(cargo.landOff)
        fakeEnemy.actor._hp=150
        fakeEnemy.actor["Is Dead?"]=false
        check("m5 cargo pin is shootable target",cm:isTarget(cargo.pin))
        cm:hit(m5Player,cargo.pin,40,"revolver")
        check("m5 cargo pin snaps and starts drop",cargo.dropped and cargo.falling)
        for _=1,23 do cm:tick(m5Player,yardPos,0.05,true,nil) end
        check("cargo cannot crush defenders before reaching the deck",
            cargo.falling and not plate.cracked and not fakeEnemy.actor["Is Dead?"])
        for _=1,3 do cm:tick(m5Player,yardPos,0.05,true,nil) end
        check("cargo lands within one step of the gravity prediction",
            cargo.fallT>=math.sqrt(2*966/1225) and cargo.fallT<math.sqrt(2*966/1225)+.05)
        check("m5 cargo drop cracks hull plating & crushes defender",
            not cargo.falling and plate.cracked and cm.stats.platesCracked>=1 and fakeEnemy.actor["Is Dead?"]==true,
            tostring(plate.cracked).."/"..tostring(cm.stats.platesCracked))

        -- Dorsal garrisons & all 5 defender roles + shieldbearer coil pierce.
        local gar=cm.garrisons[1]
        check("m5 garrison is targetable",cm:isTarget(gar.actor))
        cm:hit(m5Player,gar.actor,100,"revolver")
        check("m5 garrison takes partial damage",gar.hp==120 and not gar.destroyed,gar.hp)
        local pierced=cm:hit(m5Player,gar.actor,180,"coil",nil,nil,0.75)
        check("m5 garrison destroyed & coil pierces",gar.destroyed and pierced and cm.stats.garrisonsDestroyed==1)

        local crewSt={origin=Col.origin,time=1,spawned=0,enemies={},bolts={}}
        CCrew.start(m5Player,crewSt,cm)
        local rolesDeployed=0
        local function mockSpawn(pp,st,z,d)
            st.spawned=st.spawned+1
            local ac={
                IsValid=function() return true end,
                GetAddress=function() return 9000+st.spawned end,
                SetActorScale3D=function() end,
                K2_GetActorLocation=function() return W.add(st.origin,W.v(d[1],d[2],d[3])) end,
                ["Total Health"]=100,
                CharacterMovement={MaxWalkSpeed=400,StopMovementImmediately=function() end},
                AddMovementInput=function() end,
                LaunchCharacter=function() end,
            }
            local e={actor=ac,zone=z,born=st.time}
            st.enemies[#st.enemies+1]=e
            return e
        end
        for _,spec in ipairs({
            {"z1_cross_fore","harpooner"},
            {"z3_yard_fore","climber"},
            {"z3_yard_aft","shield"},
            {"z3_ruins_fore","tech"},
            {"z3_nest_fore","marksman"},
        }) do
            local e=CCrew.deploy(m5Player,crewSt,mockSpawn,spec[1],spec[2])
            if e and e.role==spec[2] then rolesDeployed=rolesDeployed+1 end
        end
        check("m5 all 5 defender archetypes deploy on moving pads",rolesDeployed==5,rolesDeployed)
        local shieldE=crewSt.enemies[3]
        check("m5 shieldbearer riot plate targetable & blocks revolver",
            shieldE.shield and cm:isTarget(shieldE.shield) and not cm:hit(m5Player,shieldE.shield,50,"revolver",W.v(0,0,0)))
        check("m5 charged coil pierces & shatters shieldbearer plate",
            cm:hit(m5Player,shieldE.shield,180,"coil",W.v(0,0,0),nil,0.7) and shieldE.shield==nil)
        CCrew.stop(crewSt)
        E.state=origState

        -- Reset restores all M5 cargo pins, hull plates, and garrisons cleanly.
        F.reset(p,colStage,false)
        check("m5 reset restores cargo, plates & garrisons",
            not cargo.dropped and not plate.cracked and not gar.destroyed and gar.hp==gar.maxHp)

        -- M6: Multi-Stage Non-Linear Dismantling, Grapple Cover-Rip, Leg Stagger & Crown Finale.
        local dm=cm.dismantle
        check("m6 dismantle state initialized with 4 systems + 2 crown shutters",
            dm~=nil and #dm.systems==4 and #dm.shutters==2 and dm.crownCore~=nil)
        check("m6 crown core starts shielded",not dm.crownExposed and not dm.crownDestroyed)

        -- 1. Grapple-rip a leg crust cap -> stagger + cover-rip credit.
        local flAnkle=cm.legActors[1].ankle
        cm:hit(m5Player,flAnkle.actor,10,"shotgun")
        local _,_,legPull=cm:mount(flAnkle.actor,nil,flAnkle.actor:K2_GetActorLocation())
        check("m6 leg ankle cap exposes grapple pull callback",type(legPull)=="function")
        local rippedLeg=false
        for _=1,12 do if legPull(m5Player,0.08,0.5,1) then rippedLeg=true break end end
        check("m6 grapple-ripping leg cap shatters it and staggers Colossus",
            rippedLeg and flAnkle.hp==0 and (cm.loco.staggerT or 0)>0 and (cm.stats.coversRipped or 0)>=1)

        -- 2. Grapple-rip Tracking Observatory cover & destroy core (disables fore searchlight + lists hull).
        local sysTrack=dm.byId.tracking
        local _,_,trackPull=cm:mount(sysTrack.cover,nil,cm:getDeckPoint(sysTrack.spec.coverOff))
        check("m6 tracking cover exposes grapple rip callback",type(trackPull)=="function")
        local trackRipped=false
        for _=1,12 do if trackPull(m5Player,0.08,0.5,1) then trackRipped=true break end end
        check("m6 grapple rips tracking cover open",trackRipped and sysTrack.coverOpen)
        cm:hit(m5Player,sysTrack.core,220,"revolver")
        check("m6 tracking destroyed & adds permanent hull roll list",
            sysTrack.destroyed and dm.broken==1 and math.abs(cm.loco.listRollTarget)>0.5)

        -- 3. Snap Cooling Furnaces retaining pin -> opens cover; destroy core -> ruptures fore purge.
        local sysCool=dm.byId.cooling
        check("m6 cooling retaining pin is targetable",cm:isTarget(sysCool.pin))
        cm:hit(m5Player,sysCool.pin,50,"revolver")
        check("m6 revolver snaps cooling retaining pin & opens cover",
            sysCool.pinSnapped and sysCool.coverOpen and (cm.stats.pinsSnapped or 0)>=1)
        cm:hit(m5Player,sysCool.core,240,"revolver")
        cm:tick(m5Player,yardPos,0.05,true,nil)
        check("m6 cooling destroyed & fore steam purge ruptured",
            sysCool.destroyed and cm.hazards.purges[1].phase=="ruptured",cm.hazards.purges[1].phase)

        -- 4. Coil-gun pierces Garrison Hoists armor cover directly + destroys hoist core.
        local sysHoist=dm.byId.hoist
        local piercedCover=cm:hit(m5Player,sysHoist.cover,180,"coil",nil,nil,0.8)
        check("m6 charged coil pierces armor cover",piercedCover and (cm.stats.pierceHits or 0)>=1)
        cm:hit(m5Player,sysHoist.core,220,"coil",nil,nil,0.8)
        check("m6 garrison hoist destroyed",sysHoist.destroyed and dm.broken==3)

        -- 5. Destroy Drive Turbines (4th system) -> slows stride (0.55x) & exposes Crown Citadel!
        local sysDrive=dm.byId.drive
        cm:hit(m5Player,sysDrive.pin,50,"revolver")
        cm:hit(m5Player,sysDrive.core,260,"coil",nil,nil,0.8)
        check("m6 drive turbines destroyed -> crippled stride speedScale 0.55",
            sysDrive.destroyed and math.abs((cm.loco.speedScale or 1)-0.55)<0.01,cm.loco.speedScale)
        check("m6 destroying all 4 systems exposes Crown Citadel & shears shutters",
            dm.crownExposed and dm.shutters[1].open and dm.shutters[2].open and #dm.order==4)

        -- 6. Destroy Exposed Crown Core -> automatically triggers M7 Great Collapse!
        cm:hit(m5Player,dm.crownCore.actor,400,"coil",nil,nil,0.9)
        check("m6 exposed Crown Core destroyed cleanly",dm.crownDestroyed and dm.crownCore.hp==0)

        -- M7: The Great Collapse (45–55 s playable escape), cascading failure, configs & telemetry.
        local co=cm.collapse
        local Collapse=require("colossus_collapse")
        check("m7 crown detonation starts Great Collapse automatically",
            co~=nil and co.active and cm.stage=="collapse" and #co.exits==3 and co.duration==55.0)
        -- Step collapse through beats 1..5 while player stays on hull; verify roll list, sinking & sheared pieces.
        local startHipZ=cm.loco.hullPos.Z
        for _=1,500 do
            cm:tick(m5Player,yardPos,0.1,false,nil)
        end
        check("m7 collapse cascades through all 5 structural failure beats",co.beat==5,co.beat)
        check("m7 collapse shears spire, Zone 4 bridges/pads & Zone 1 bridges",#co.sheared>=9,#co.sheared)
        check("m7 collapsing Colossus lists sideways (>20 deg) and sinks into bay",
            cm.loco.hullRot.Roll>20 and cm.loco.hullPos.Z<startHipZ-3000,
            string.format("roll=%.1f dz=%.0f",cm.loco.hullRot.Roll,cm.loco.hullPos.Z-startHipZ))

        -- Escape to Breakwater viaduct coastal zone!
        local viaductPos=cm:toWorld(Collapse.EXITS[2].rel)
        cm:tick(m5Player,viaductPos,0.05,true,nil)
        check("m7 reaching Breakwater viaduct finishes escape & prints report",
            co.escaped and cm.stage=="escaped" and co.exitTaken=="viaduct" and co.left>0,co.exitTaken)
        local rep=Collapse.printReport(cm)
        check("m7 telemetry report includes config, systems, exit & actor/mover counts",
            rep:find("config=standard",1,true)~=nil and rep:find("exit=viaduct",1,true)~=nil
            and rep:find("movers=26",1,true)~=nil,rep)

        -- Clean F8 reset restores all M6/M7 state, sheared pieces, debris & beacons.
        F.reset(p,colStage,false)
        check("m6+m7 reset restores systems, shutters, crown, sheared parts, debris & loco",
            dm.broken==0 and not dm.crownExposed and not dm.crownDestroyed
            and not dm.shutters[1].open and not sysTrack.destroyed and not sysDrive.destroyed
            and not co.active and not co.escaped and #co.sheared==0 and #co.debris==0
            and cm.stage=="hunt" and not cm.loco.collapseActive
            and math.abs((cm.loco.speedScale or 0)-1.0)<0.01 and math.abs(cm.loco.listRollTarget or 99)<0.01)

        -- Replayable Colossus configs via Shift+F8: fortified -> overclocked -> standard.
        F.reset(p,colStage,true)
        check("m7 Shift+F8 cycles to fortified config with 1.4x HP scaling",
            cm.config.name=="fortified" and cm.config.fortified and dm.byId.tracking.maxHp>200,cm.config.name)
        F.reset(p,colStage,true)
        check("m7 Shift+F8 cycles to overclocked config (1.18x stride, 45s collapse)",
            cm.config.name=="overclocked" and cm.config.overclocked
            and math.abs((cm.loco.speedScale or 0)-1.18)<0.01 and co.duration==45.0,cm.config.name)

        -- Verify collapse timer expiry fails cleanly in overclocked (45 s) mode.
        Collapse.start(m5Player,cm)
        for _=1,460 do cm:tick(m5Player,yardPos,0.1,false,nil) end
        check("m7 collapse timer expiry marks failed and zeroes player health",
            co.failed and cm.stage=="failed" and m5Player.BP_PlayerTools["Current Player Health"]==0,cm.stage)
        m5Player.BP_PlayerTools["Current Player Health"]=100

        -- Cycle back to standard and verify clean reset.
        F.reset(p,colStage,true)
        check("m7 Shift+F8 wraps back to standard config cleanly",
            cm.config.name=="standard" and cm.stage=="hunt" and not co.failed,cm.config.name)

        -- M7 3D colossal audio spatialization & 200 m bay rolloff.
        local pOrigin=W.v(0,0,0)
        local nearPos=W.v(2000,0,0)
        local nearOut,nearVol=W.spatializeColossal(pOrigin,nearPos,0.9,true)
        check("m7 audio keeps close (<45m) wide cues at exact world pos & full vol",
            nearOut.X==2000 and math.abs(nearVol-0.9)<1e-6,nearVol)
        local farPos=W.v(18000,6000,8000) -- ~206 m away on Breakwater beach
        local farOut,farVol=W.spatializeColossal(pOrigin,farPos,1.0,true)
        local farDist=W.len(farOut)
        local dirDot=(W.unit(farPos).X*W.unit(farOut).X)+(W.unit(farPos).Y*W.unit(farOut).Y)+(W.unit(farPos).Z*W.unit(farOut).Z)
        check("m7 audio projects 200m colossal cues inside attenuation radius along exact 3D direction",
            farDist>=3200 and farDist<=5200 and dirDot>0.9999 and farVol>0.30 and farVol<0.75,
            string.format("dist=%.0f dot=%.5f vol=%.2f",farDist,dirDot,farVol))
        local localOut,localVol=W.spatializeColossal(pOrigin,farPos,0.8,false)
        check("m7 audio leaves local/close cues unprojected",
            localOut.X==18000 and math.abs(localVol-0.8)<1e-6,localVol)
        local aud=W.auditAudio()
        check("m7 audio audit reports all heavy + core cues",aud.total>=35 and aud.loaded==aud.total,
            string.format("%d/%d",aud.loaded,aud.total))

        -- M8 Tests: Post-Collapse Living Wreckage, Interior Boiler Shortcuts & Flywheels,
        -- Campaign-Isolated Records/Medals/Splits, and Compact HUD Formatting.
        local Records=require("records")
        local HUD=require("hud")

        -- 1. Interior Boiler-Core Shortcuts & Interactive Flywheels
        check("m8 boilers build 2 breachable hull grates (fore & aft)",
            cm.boilers and #cm.boilers==2 and cm.boilers[1].grate~=nil and cm.boilers[2].grate~=nil)
        local b1=cm.boilers[1]
        check("m8 boiler grate is a registered target with 120 hp",
            cm:isTarget(b1.grate) and b1.grateInfo and b1.grateInfo.hp==120,b1.grateInfo and b1.grateInfo.hp)
        local mesh=b1.grate.StaticMeshComponent
        function mesh:K2_SetRelativeLocation(off) self.plateOff=off end
        function mesh:K2_SetRelativeRotation(rot) self.plateRot=rot end
        local breached=cm:hit(m5Player,b1.grate,45,"coil",nil,nil,0.85)
        check("m8 charged coil gun breaches exterior hull grate in 1 hit & tracks shortcut stat",
            breached and b1.breached and b1.grateInfo.hp==0 and (cm.stats.shortcutsBreached or 0)==1,
            cm.stats and cm.stats.shortcutsBreached)
        -- Stepping into breached interior steam duct launches player upward past flywheel.
        local ductPos=cm:getDeckPoint(W.add(b1.shortcutVent,W.v(0,0,400)))
        m5Player.CharacterMovement.Velocity=W.v(0,0,0)
        cm:tick(m5Player,ductPos,0.05,false,nil)
        check("m8 breached interior steam duct launches rider upward (>=1900 cm/s)",
            m5Player.CharacterMovement.Velocity.Z>=1900,m5Player.CharacterMovement.Velocity.Z)
        check("breached plate peels out and falls in hull space",
            mesh.plateOff.Y>b1.grateOff.Y and mesh.plateOff.Z<b1.grateOff.Z and mesh.plateRot.Roll>0)
        -- Interactive flywheel spoke slingshot on rising side.
        b1.spokeAt=0
        local spokeRad=math.rad((b1.side*cm.time*28)%360)
        local fwLocal=W.v(b1.hub.X+math.cos(spokeRad)*750,b1.hub.Y,b1.hub.Z+math.sin(spokeRad)*750)
        local fwPos=cm:getDeckPoint(fwLocal)
        m5Player.CharacterMovement.Velocity=W.v(0,0,0)
        cm:tick(m5Player,fwPos,0.05,false,nil)
        check("m8 spinning flywheel spoke triggers kinematic boost & cooldown",
            (b1.spokeAt or 0)>cm.time and W.len(m5Player.CharacterMovement.Velocity)>500,
            W.len(m5Player.CharacterMovement.Velocity))

        -- 2. Post-Collapse Living Wreckage & Campaign-Isolated Records/Medals/Splits
        Records.resetMemory()
        local tmpDir=(os.getenv("TEMP") or "/tmp").."/mgod-m8-rec-"..os.time().."/"
        os.execute((package.config:sub(1,1)=="\\" and ('mkdir "'..tmpDir:gsub("/","\\")..'" 2>nul') or ('mkdir -p "'..tmpDir..'"')))
        Records.init(tmpDir)
        check("m8 records grading awards S/A/B/C accurately across modes",
            Records.grade("Stack",35)=="S" and Records.grade("Stack",50)=="A"
            and Records.grade("Stack",75)=="B" and Records.grade("Stack",95)=="C"
            and Records.grade("Colossus",150,{damageTaken=20},"standard")=="S"
            and Records.grade("Colossus",150,{damageTaken=90},"standard")=="A"
            and Records.grade("Colossus",190,{damageTaken=40},"fortified")=="S")
        Collapse.start(m5Player,cm)
        cm:tick(m5Player,yardPos,0.1,false,nil)
        Collapse.finishEscape(m5Player,cm,"viaduct")
        check("m8 escape enters Living Wreckage mode & saves Colossus record with medal",
            co.wreckage and cm.loco.wreckageActive and cm.lastRecord~=nil
            and (cm.lastRecord.medal=="S" or cm.lastRecord.medal=="A" or cm.lastRecord.medal=="B" or cm.lastRecord.medal=="C"),
            cm.lastRecord and cm.lastRecord.medal)
        -- Tick 5.5s so Living Wreckage settles smoothly into walkable capsized pose.
        for _=1,55 do cm:tick(m5Player,viaductPos,0.1,true,nil) end
        check("m8 Living Wreckage settles to navigable capsized pose (roll ~22 deg, pitch ~-11 deg, stationary)",
            co.wreckSettled and math.abs(cm.loco.hullRot.Roll-22)<1.5 and math.abs(cm.loco.hullRot.Pitch+11)<1.5,
            string.format("settled=%s roll=%.1f pitch=%.1f",tostring(co.wreckSettled),cm.loco.hullRot.Roll,cm.loco.hullRot.Pitch))
        -- Verify persistence & reload outside save.sav
        Records.init(tmpDir)
        local loadedRec=Records.get("Colossus","standard")
        check("m8 records persist and reload cleanly from isolated MGOverdrive_records.lua",
            loadedRec~=nil and loadedRec.clears==1 and loadedRec.bestMedal~=nil,
            loadedRec and loadedRec.bestMedal)
        os.remove(tmpDir.."MGOverdrive_records.lua")

        -- 3. Compact Overdrive HUD formatting across modes & stages
        local mockState={time=42.5,course=colStage}
        local hudEsc,barEsc=HUD.format(mockState)
        check("m8 HUD formats escaped Living Wreckage state & hides boss bar",
            hudEsc:find("TITAN FELLED",1,true)~=nil and hudEsc:find("EXPLORE WRECKAGE",1,true)~=nil and barEsc==nil,hudEsc)
        F.reset(p,colStage,false)
        check("m8 reset restores breached boiler grates & clears Living Wreckage",
            not b1.breached and b1.grateInfo.hp==120 and not co.wreckage and not cm.loco.wreckageActive)
        check("reset re-seats the blast door and clears jet timers",
            mesh.plateOff.Z==b1.grateOff.Z and mesh.plateRot.Roll==0 and not b1.plateAt and not b1.jetHitAt)
        -- 4. The new weather of the fight: Lantern, Shake, waking and the fall
        ;(function()
            local Loco=require("colossus_loco")
            local Lantern=require("colossus_lantern")
            local Shake=require("colossus_shake")
            local Power=require("colossus_power")
            local Fall=require("colossus_fall")
            local worst,back,last=0,false,0
            for i=1,5500 do
                local f=Loco.lurch(i/5500)
                worst,back=math.max(worst,f-last),back or f<last-1e-9
                last=f
            end
            check("fall: the hull only ever goes down, never in a jump, and ends all the way over",
                not back and worst<.03 and math.abs(last-1)<1e-6 and Loco.lurch(0)==0,worst)
            check("fall: four drops, each at least a tenth of the way",#Loco.LURCH==4 and (function()
                for _,b in ipairs(Loco.LURCH) do if Loco.lurch(b[1]+b[2]+1e-6)-Loco.lurch(b[1])<.0999 then return false end end
                return true
            end)())
            -- Escape late: the wreck has to start from the pose the player last saw.
            F.reset(p,colStage,false)
            require("colossus_collapse").start(m5Player,cm)
            for _=1,500 do cm:tick(m5Player,yardPos,0.1,false,nil) end
            local roll,z=cm.loco.hullRot.Roll,cm.loco.hullPos.Z
            require("colossus_collapse").finishEscape(m5Player,cm,"beach")
            cm:tick(m5Player,viaductPos,0.016,true,nil)
            check("fall: escaping late does not snap the hull to the wreck pose",
                math.abs(cm.loco.hullRot.Roll-roll)<3 and math.abs(cm.loco.hullPos.Z-z)<200,
                string.format("droll=%.1f dz=%.0f",cm.loco.hullRot.Roll-roll,cm.loco.hullPos.Z-z))
            for _=1,90 do cm:tick(m5Player,viaductPos,0.1,true,nil) end
            check("fall: it still settles to the same walkable wreck",
                co.wreckSettled and math.abs(cm.loco.hullRot.Roll-22)<1.5,cm.loco.hullRot.Roll)
            F.reset(p,colStage,false)
            for i,o in ipairs(Fall.FIRES) do
                check("fall: deck fire "..i.." leaves a way past",i==1 or math.abs(o[1].Y)-Fall.BURN>2190 or math.abs(o[1].Y)+Fall.BURN<3240)
            end

            -- Lantern: the drawn cone and the rule are the same cone.
            local from,at={X=0,Y=0,Z=10000},{X=10000,Y=0,Z=0}
            check("lantern: the pool covers its own radius on the ground and no more",
                Lantern.inside(from,at,900,{X=10000,Y=880,Z=0}) and not Lantern.inside(from,at,900,{X=10000,Y=920,Z=0}))
            check("lantern: half way up the beam it is half as wide",
                Lantern.inside(from,at,900,{X=5000,Y=440,Z=5000}) and not Lantern.inside(from,at,900,{X=5000,Y=460,Z=5000}))
            check("lantern: nothing behind the lamp or under the ground is lit",
                not Lantern.inside(from,at,900,{X=-500,Y=0,Z=10500}) and not Lantern.inside(from,at,900,{X=12000,Y=0,Z=-2000}))
            check("lantern: it looks at most six times a second",Lantern.LOOK>=1/6)
            local la=cm.lantern
            if la then
                la.info=la.info or {hp=0}
                la.phase="hold"
                Lantern.cancel(cm)
                check("lantern: an interruption sends it back on patrol and frees the turn",la.phase=="sweep" and not Lantern.holds(cm) and la.rest>0)
                la.hp=20
                Lantern.hit(m5Player,cm,25,"revolver",{X=0,Y=0,Z=0},0)
                check("lantern: a broken lens is dark",la.phase=="dark" and la.hp==0)
                check("lantern: a dark lens cannot be hit again",Lantern.hit(m5Player,cm,25,"revolver",{X=0,Y=0,Z=0},0)==false and la.hp==0)
                for _=1,math.ceil(Lantern.DARK/.1)+2 do cm.time=(cm.time or 0)+.1 Lantern.tick(cm,m5Player,nil,.1,nil) end
                check("lantern: it strikes again with a whole lens",la.phase=="sweep" and la.hp==la.maxHp,la.phase)
                Lantern.reset(cm)
            end

            -- Shake: a readable lean, one whip, and a deck that comes to rest.
            check("shake: it starts and ends level",Shake.pose(0)==0 and Shake.pose(Shake.TIME)==0 and math.abs(Shake.pose(Shake.TIME-.02))<.3)
            check("shake: it holds the lean long enough to read",Shake.pose(1.7)>=Shake.TIP*.99 and Shake.LEAN-1.7>=.55)
            local jump=0
            for i=1,620 do jump=math.max(jump,math.abs(Shake.pose(i*.01)-Shake.pose((i-1)*.01))) end
            check("shake: no frame of it teleports the deck",jump<.5,jump)
            check("shake: the throw comes while the deck is dropping away",Shake.THROW>Shake.LEAN and Shake.THROW<Shake.LEAN+Shake.WHIP)
            local sh=cm.shake
            if sh then
                local flung
                local player={BP_PlayerTools=m5Tools,CharacterMovement={SetMovementMode=function() end}}
                for _,hooked in ipairs({false,true}) do
                    Shake.reset(cm)
                    cm.stage="hunt" cm.hooked=hooked cm.impervious=nil cm.wake=nil
                    sh.phase,sh.age,sh.side,sh.thrown,sh.held="shake",Shake.THROW-.01,1,false,nil
                    player.CharacterMovement.Velocity=nil
                    local boss=require("colossus_boss")
                    local footing=boss.footing
                    boss.footing=function() return true end
                    Shake.tick(cm,player,cm:getDeckPoint({X=0,Y=2700,Z=400}),true,.02,nil)
                    boss.footing=footing
                    flung=player.CharacterMovement.Velocity
                    if hooked then check("shake: a hooked player keeps hold and is paid for it",flung==nil and sh.held==true and cm.boss.overdriveUntil>=(cm.time or 0)+4)
                    else check("shake: boots on the deck are thrown over the low side",flung~=nil and flung.Z>0 and not sh.held) end
                end
                -- In the air without a line: safe, but nothing to be paid for.
                Shake.reset(cm)
                cm.hooked=false
                sh.phase,sh.age,sh.side,sh.thrown,sh.held="shake",Shake.THROW-.01,1,false,nil
                player.CharacterMovement.Velocity=nil
                local boss=require("colossus_boss")
                local footing=boss.footing
                boss.footing=function() return nil end
                Shake.tick(cm,player,cm:getDeckPoint({X=0,Y=2700,Z=700}),false,.02,nil)
                boss.footing=footing
                check("shake: a lucky jump is safe but not paid for",player.CharacterMovement.Velocity==nil and not sh.held)
                cm.hooked=nil
                Shake.reset(cm)
                check("shake: reset levels the hull",cm.loco.shakeRoll==0 and sh.phase=="idle")
            end

            -- Anchor: the falls always lie along the cable, whatever the ship does.
            local Anchor=require("colossus_anchor")
            local far=0
            for i=0,11 do
                local tip={X=9000*math.cos(i),Y=9000*math.sin(i),Z=12000-i*500}
                local head,rot=Anchor.pose({X=100,Y=-50,Z=0},tip,i*.6)
                local lip=Loco.localToWorld({X=0,Y=0,Z=-Anchor.DEPTH},head,rot)
                far=math.max(far,math.abs(lip.X-100),math.abs(lip.Y+50),math.abs(lip.Z))
                local d=Loco.localToWorld({X=0,Y=0,Z=1},{X=0,Y=0,Z=0},rot)
                local len=math.sqrt((tip.X-100)^2+(tip.Y+50)^2+tip.Z^2)
                far=math.max(far,1000*(1-(d.X*(tip.X-100)+d.Y*(tip.Y+50)+d.Z*tip.Z)/len))
            end
            check("anchor: buckets stay where they bit and point at the boom",far<2,far)
            check("anchor: it is a chance to board, not a stunlock",Anchor.REST>=2.5*Anchor.HOLD)
            local eye=cm:getDeckPoint({X=20000,Y=9000,Z=-8000})
            local lens=cm:getDeckPoint(Lantern.OFF)
            local d={X=lens.X-eye.X,Y=lens.Y-eye.Y,Z=lens.Z-eye.Z}
            local n=math.sqrt(d.X^2+d.Y^2+d.Z^2)
            local dir={X=d.X/n,Y=d.Y/n,Z=d.Z/n}
            local keepInfo=cm.lantern.info
            cm.lantern.info={hp=1}
            check("reach: a true shot at the lens carries from the water",cm:reach(eye,dir,9500)>n)
            check("reach: a miss does not",cm:reach(eye,{X=dir.X,Y=dir.Y,Z=dir.Z+.05},9500)==9500)
            cm.lantern.phase="dark"
            check("reach: nor does a shot at a dead lamp",cm:reach(eye,dir,9500)==9500)
            cm.lantern.phase="sweep"
            cm.lantern.info=keepInfo

            -- Waking: every circuit is dark, then on, in order from the pads up.
            local ok=true
            for i=1,#Power.ORDER do
                if Power.waking(1.9,i)~=0 or Power.waking(Power.STAND+.5,i)~=1 then ok=false end
                if i>1 and Power.waking(2+(i-1)*.3-.01,i)~=0 then ok=false end
            end
            check("wake: circuits close one after another and all before it stands",ok)
            for id in pairs(Power.CIRCUIT) do check("power: "..id.." is a real system",cm.dismantle.byId[id]~=nil) end
            F.reset(p,colStage,false)
        end)()
        local hudHunt,barHunt=HUD.format(mockState)
        check("m8 HUD is one quiet line on the Scrape, with no codes and no bar",
            hudHunt:find("THE SCRAPE",1,true)~=nil and not hudHunt:find("SYS",1,true) and not hudHunt:find("LEGS",1,true)
            and not hudHunt:find("\n",1,true) and barHunt==nil,hudHunt)
        local hudStack,barStack=HUD.format({time=28.4,course={runTime=28.4,index=4,layout={checkpoints={1,2,3,4,5,6,7}}}})
        check("m8 HUD formats The Stack with timer & checkpoint progress",
            hudStack:find("THE STACK",1,true)~=nil and hudStack:find("CP 4/7",1,true)~=nil and barStack==nil,hudStack)
        local hudStackClear=HUD.format({time=34.2,course={runTime=34.2,index=7,finished=true,lastRecord={medal="S",bestTime=34.2,isNewBest=true},layout={checkpoints={1,2,3,4,5,6,7}}}})
        check("m8 HUD formats The Stack clear banner with medal & NEW PB",
            hudStackClear:find("THE STACK CLEAR",1,true)~=nil and hudStackClear:find("[S] NEW PB",1,true)~=nil,hudStackClear)
        local hudPitClear=HUD.format({time=62.0,arena={name="Pit"}},{wave=5,kills=28,lastRecord={medal="S",bestTime=62.0,isNewBest=true}})
        check("m8 HUD formats Pit 5-wave clear medal & PB",
            hudPitClear:find("PIT",1,true)~=nil and hudPitClear:find("5W [S] NEW PB",1,true)~=nil,hudPitClear)
        local hudBwClear=HUD.format({time=105.5,arena={name="Breakwater"}},{wave=5,kills=48,lastRecord={medal="S",bestTime=105.5,isNewBest=false}})
        check("m8 HUD formats Breakwater 5-wave clear medal & PB",
            hudBwClear:find("BREAKWATER",1,true)~=nil and hudBwClear:find("5W [S]",1,true)~=nil,hudBwClear)
        check("m8 total Colossus actors & moving roots stay strictly within budget (<=450 / <=28)",
            cm.spawnedActors<=450 and cm.lastMovingRoots<=28,
            string.format("actors=%d movers=%d",cm.spawnedActors,cm.lastMovingRoots))

        -- ---- M9 Colossus Boss & Combat Escalation (Megapolish) checks ----
        ;(function()
        local Atm=require("colossus_atmosphere")
        local Warden=require("colossus_warden")
        local Dismantle=require("colossus_dismantle")
        F.reset(p,colStage,false)
        check("m9 atmosphere starts in hunt phase with 6 volatile deck ordnance canisters",
            cm.atmosphere~=nil and Atm.targetPhase(cm)=="hunt" and #(cm.hazards.ordnance or {})==6,
            #(cm.hazards.ordnance or {}))

        -- 1. Mutator cycling & tempest / lowgrav / glass / titan parameters
        check("m9 mutator cycles to tempest and escalates atmosphere to squall",
            cm:cycleMutator(m5Player)=="tempest" and Atm.targetPhase(cm)=="squall"
            and (cm.atmosphere.lightningCount or 0)>=1,cm.mutator)
        check("m9 mutator cycles to lowgrav (0.62x gravity)",
            cm:cycleMutator(m5Player)=="lowgrav" and math.abs((cm.gravityScale or 1)-0.62)<0.01,cm.gravityScale)
        check("m9 mutator cycles to glass (2.0x dmg dealt & taken)",
            cm:cycleMutator(m5Player)=="glass" and cm.damageDealtMult==2.0 and cm.damageTakenMult==2.0)
        -- Mock BP_MechaBoss class for offline Warden combat proof
        local fakeBossClass={IsValid=function() return true end,name="BP_MechaBoss_C"}
        Warden.setClassForTest(fakeBossClass)
        local testWorld=p:GetWorld()
        local origSpawnActor=testWorld.SpawnActor
        m5Player.GetWorld=function() return testWorld end
        local bossActor=nil
        testWorld.SpawnActor=function(self,cls,pos,rot)
            if cls==fakeBossClass then
                local b={
                    _addr=990001,
                    _pos=W.copy(pos),
                    ["Total Health"]=900,
                    ["Starting Health"]=900,
                    ["Is Dead?"]=false,
                    ["Left Missile Launchers Health"]=650,
                    ["Right Missile Launchers Health"]=650,
                    ["Has Left Missile Launcher been Destroyed?"]=false,
                    Mesh={IsValid=function() return true end},
                    CapsuleComponent={GetScaledCapsuleHalfHeight=function() return 180 end},
                    IsValid=function(s) return not s._destroyed end,
                    GetAddress=function(s) return s._addr end,
                    K2_GetActorLocation=function(s) return s._pos end,
                    K2_SetActorLocationAndRotation=function(s,np) s._pos=W.copy(np) end,
                    K2_SetActorLocation=function(s,np) s._pos=W.copy(np) end,
                    K2_DestroyActor=function(s) s._destroyed=true end,
                    ["Take Damage"]=function(s,amt)
                        s["Total Health"]=math.max(0,(s["Total Health"] or 0)-amt)
                        if s["Total Health"]<=450 then s["Has Left Missile Launcher been Destroyed?"]=true end
                    end,
                    ["Become Staggered"]=function(s) s._staggered=(s._staggered or 0)+1 end,
                    ["Kill Character"]=function(s) s["Is Dead?"]=true end,
                    ["Turn Off Core"]=function(s) s._coreOff=true end,
                    ["Orient Rotation to Player"]=function(s) s._oriented=true end,
                    ["Start using Machine Gun"]=function(s) s._mg=(s._mg or 0)+1 end,
                }
                bossActor=b
                return b
            end
            return origSpawnActor(self,cls,pos,rot)
        end
        check("m9 titan mutator immediately deploys the Iron Warden",
            cm:cycleMutator(m5Player)=="titan" and cm.warden.spawned and cm.warden.alive and bossActor~=nil)
        check("both launcher breaks fit within body health",
            bossActor["Left Missile Launchers Health"]==math.floor(cm.warden.maxHp*.28+.5)
            and bossActor["Right Missile Launchers Health"]==bossActor["Left Missile Launchers Health"])
        do
            local probe={time=cm.time,getHullFrame=function() return cm:getHullFrame() end}
            local w=Warden.build(probe)
            local target=cm:getDeckPoint(W.v(3950,4000,800))
            local fired,bullets=0,0
            local actor={IsValid=function() return true end,
                K2_GetActorLocation=function() return cm:getDeckPoint(W.v(3950,1040,850)) end,
                ["Use Missle Launcher"]=function() fired=fired+1 end,
                ["Start using Machine Gun"]=function() bullets=bullets+1 end,
                ["Is Staggered?"]=true}
            w.spawned,w.alive,w.actor,w.attackIdx=true,true,actor,1
            w.partsSeen.right=true
            Warden.tick(m5Player,probe,target,.05)
            check("stagger cannot consume an attack turn",w.attackIdx==1 and w.nextAttack==0 and fired==0)
            actor["Is Staggered?"]=false
            Warden.tick(m5Player,probe,target,.05)
            check("left rack takes the next available turn",fired==1 and w.attackIdx==2)
            w.partsSeen.right=nil
            w.partsSeen.left=true
            probe.time=probe.time+6
            Warden.tick(m5Player,probe,target,.05)
            check("right rack takes the next available turn",fired==2 and w.attackIdx==3)
            w.partsSeen.right=true
            w.attackIdx=1
            probe.time=probe.time+6
            Warden.tick(m5Player,probe,target,.05)
            check("both broken racks leave the gun online",fired==2 and bullets==1)
        end
        check("m9 HUD names a new mutator",
            HUD.format(mockState):find("MUTATOR: TITAN",1,true)~=nil,HUD.format(mockState))
        do
            local director=require("colossus_boss")
            local target=cm:getDeckPoint(W.v(3600,1000,360))
            cm.warden.nextAttack=0
            cm.boss.bellAge=24
            director.tick(cm,m5Player,target,true,0.05,nil)
            Warden.tick(m5Player,cm,target,0.05)
            check("Warden holds fire during toll",cm.boss.bellPhase=="windup" and not bossActor._mg)
            for i=1,120 do
                cm.time=cm.time+0.05
                director.tick(cm,m5Player,target,false,0.05,nil)
                Warden.tick(m5Player,cm,target,0.05)
                if i==60 then check("Warden holds through recovery",not bossActor._mg) end
                if i==84 then check("Warden heavy waits out the toll's recovery",not bossActor._mg and not cm.boss.threat) end
            end
            check("Warden gets one salvo after recovery",bossActor._mg==1 and cm.boss.threat.kind=="warden")
            cm.boss.bellAge=24
            director.tick(cm,m5Player,target,true,0.05,nil)
            check("salvo delays next toll",cm.boss.bellPhase=="idle")
            local oldFind=FindAllOf
            local x=0
            local shot={IsValid=function() return true end,GetAddress=function() return 7 end,
                K2_GetActorLocation=function() return W.v(x,0,0) end}
            FindAllOf=function(cls) return cls=="BP_Missile_Projectile_C" and {shot} or {} end
            local function tickDirector(seconds)
                cm.time=cm.time+seconds
                director.tick(cm,m5Player,target,true,0.05,nil)
            end
            bossActor["Is Currently Updating Charge?"]=true
            tickDirector(4)
            check("native charge extends expired salvo",cm.boss.threat and cm.boss.threat.kind=="warden")
            bossActor["Is Currently Updating Charge?"]=false
            for i=1,5 do x=x+120 tickDirector(0.15) end
            check("round in flight holds turn after charge",cm.boss.threat and cm.boss.threat.kind=="warden")
            tickDirector(0.55)
            check("hold through the gap between rounds",cm.boss.threat and cm.boss.threat.kind=="warden")
            tickDirector(0.4)
            check("spent round releases into recovery",not cm.boss.threat and cm.boss.recoverUntil>cm.time)
            tickDirector(1)
            check("toll resumes after flight",cm.boss.bellPhase=="windup")
            bossActor["Is using Missle Launcher?"]=true
            tickDirector(0.05)
            check("native launch interrupts competing toll",cm.boss.threat.kind=="warden"
                and cm.boss.bellPhase=="idle" and #cm.boss.bellSeams==0)
            bossActor["Is using Missle Launcher?"]=false
            bossActor["Is Firing Vertical Missiles?"]=true
            tickDirector(0.1)
            tickDirector(10)
            check("stale vertical flag releases turn",not cm.boss.threat)
            bossActor["Is Firing Vertical Missiles?"]=false
            tickDirector(2)
            local mark={IsValid=function() return true end,GetAddress=function() return 9 end,
                K2_GetActorLocation=function() return W.v(500,0,0) end}
            local marks={}
            FindAllOf=function(cls) return cls=="BP_MissileStrike_C" and marks or {} end
            bossActor["Is Firing Vertical Missiles?"]=true
            tickDirector(0.1)
            check("vertical launch claims turn",cm.boss.threat and cm.boss.threat.kind=="warden")
            bossActor["Is Firing Vertical Missiles?"]=false
            marks={mark}
            for i=1,6 do tickDirector(0.5) end
            check("strike marker holds turn after flag clears",cm.boss.threat and cm.boss.threat.kind=="warden")
            -- A second marker can appear shortly before the first times out.
            local late={IsValid=function() return true end,GetAddress=function() return 10 end}
            marks={mark,late}
            for i=1,5 do tickDirector(.5) end
            check("each strike marker holds its own fuse",cm.boss.threat and cm.boss.threat.kind=="warden")
            for i=1,4 do tickDirector(.5) end
            check("spent registered markers release the director",not (cm.boss.threat and cm.boss.threat.kind=="warden"))
            marks={}
            tickDirector(0.2)
            tickDirector(1)
            check("cleared strike releases turn",not (cm.boss.threat and cm.boss.threat.kind=="warden"))
            -- Native strike markers miss the dynamic deck; seat them on it.
            local moved,attached=nil,false
            local lost={IsValid=function() return true end,GetAddress=function() return 11 end,
                K2_GetActorLocation=function() return W.v(0,0,0) end,
                K2_SetActorLocation=function(_,at) moved=at end,
                K2_AttachToActor=function() attached=true end}
            FindAllOf=function(cls) return cls=="BP_MissileStrike_C" and {lost} or {} end
            local oldHit,oldName=W.hit,FName
            FName=FName or function(x) return x end
            W.hit=function(_,a,b) return W.v(a.X,a.Y,6650) end
            local wd=cm.warden
            wd.strikeScanUntil=cm.time+5
            Warden.seatStrikes(m5Player,cm,wd,bossActor,W.v(-30000,45000,6700))
            W.hit,FName=oldHit,oldName
            check("strike marker lost at origin is seated on deck near player",moved and math.abs(moved.X+30000)<=700
                and math.abs(moved.Y-45000)<=700 and math.abs(moved.Z-6652)<1)
            check("seated marker rides the hull",attached or not W.valid(cm.hullRoot))
            local gone=false
            lost.K2_DestroyActor=function() gone=true end
            FName=FName or function(x) return x end
            for i=1,12 do
                cm.time=cm.time+1
                Warden.seatStrikes(m5Player,cm,wd,bossActor,W.v(-30000,45000,6700))
            end
            FName=oldName
            check("stale strike marker is cleared after its fuse window",gone)
            wd.strikeScanUntil=nil
            FindAllOf=oldFind
        end
        -- 2. Warden hit routing, part break, stagger & Overdrive Surge defeat reward
        check("m9 Colossus:isTarget recognizes live Iron Warden",cm:isTarget(bossActor))
        local crownBefore=cm.dismantle.crownCore.hp
        m5Player.BP_PlayerTools["Current Player Health"]=45
        cm:hit(m5Player,bossActor,400,"coil",bossActor._pos,yardPos,0.9,bossActor.Mesh)
        check("m9 charged coil hit damages, staggers, and breaks Warden armor part",
            cm.warden.hp<cm.warden.maxHp and (bossActor._staggered or 0)>=1 and cm.warden.partsBroken>=1,
            string.format("hp=%d parts=%d",cm.warden.hp,cm.warden.partsBroken))
        cm:hit(m5Player,bossActor,900,"coil",bossActor._pos,yardPos,0.9,bossActor.Mesh)
        check("m9 felling Iron Warden triggers Overdrive Surge (full heal, -25% Crown HP, split & stat)",
            cm.warden.defeated and not cm.warden.alive
            and m5Player.BP_PlayerTools["Current Player Health"]==100
            and cm.dismantle.crownCore.hp<crownBefore
            and cm.stats.wardenDefeated==true and cm.dismantle.splits.warden~=nil)
        testWorld.SpawnActor=origSpawnActor
        m5Player.GetWorld=nil
        Warden.setClassForTest(nil)

        -- 3. Interactive volatile deck ordnance (shoot & grapple-yank detonation + adjacent plate crack)
        cm:cycleMutator(m5Player) -- back to none
        F.reset(p,colStage,false)
        local ord1=cm.hazards.ordnance[1]
        local ord2=cm.hazards.ordnance[2]
        local pl1=cm.hazards.plates[1]
        check("m9 reset restores ordnance canisters & clears Warden state",
            not ord1.detonated and not cm.warden.spawned and not cm.warden.defeated and cm.mutator=="none")
        cm:hit(m5Player,ord1.actor,50,"revolver",cm:getDeckPoint(ord1.off),yardPos)
        check("m9 shooting yard fuel canister detonates it and cracks adjacent hull plate",
            ord1.detonated and pl1.cracked and (cm.stats.ordnanceDetonated or 0)>=1)
        local pullOrd=Dismantle.pullCallback(cm,ord2.info)
        check("m9 grapple-yanking volatile canister detonates it rapidly and opens adjacent cover",
            pullOrd~=nil and pullOrd(m5Player,0.3,1,1)==true and ord2.detonated and cm.dismantle.byId.tracking.coverOpen)

        -- 4. Kinetic Grapple-Slam & Music Toggle
        F.reset(p,colStage,false)
        local slamPos=cm:getDeckPoint(cm.hazards.ordnance[1].off)
        local slamHits=cm:onSlam(m5Player,slamPos,950,110)
        check("m9 Kinetic Grapple-Slam triggers radial impacts, detonates ordnance & updates stats",
            slamHits>=1 and (cm.stats.slams or 0)==1 and cm.hazards.ordnance[1].detonated,slamHits)
        check("m9 boss music toggles cleanly on/off",cm:toggleMusic()==false and cm:toggleMusic()==true)
        local repM9=Collapse.printReport(cm)
        check("m9 RUN REPORT logs mutator, ordnance, slams, kicks & warden status",
            repM9:find("mut=none",1,true)~=nil and repM9:find("ord=1",1,true)~=nil
            and repM9:find("slams=1",1,true)~=nil and repM9:find("warden=0",1,true)~=nil,repM9)
        check("m9 total Colossus actors & moving roots stay strictly within budget (<=450 / <=28)",
            cm.spawnedActors<=450 and cm.lastMovingRoots<=28,
            string.format("actors=%d movers=%d",cm.spawnedActors,cm.lastMovingRoots))

        -- 5. Gameplay Responsiveness, Interior Boiler Pressure Valve, Summit Bell Resonance & Phase HUD
        F.reset(p,colStage,false)
        -- Non-lethal leg lock hit produces live target readout & arms defensive leg steam blowout
        local leg1Ankle=cm.legActors[1].ankle
        cm:hit(m5Player,leg1Ankle.actor,leg1Ankle.maxHp/2,"revolver")
        check("gameplay leg lock partial hit sets live HP target readout",
            cm.targetText~=nil and cm.targetText:find("50%%",1,false)~=nil,cm.targetText)
        -- Armored hull ricochet sets helpful guidance hint without returning pierce
        local armorHit=cm:hit(m5Player,cm.hullRoot,50,"revolver",cm:getDeckPoint(W.v(0,0,0)))
        check("gameplay armored hull hit gives ricochet hint cleanly",
            armorHit==false and cm.targetText~=nil and cm.targetText:find("ARMORED",1,true)~=nil,cm.targetText)
        -- Breaching boiler grate reveals interior pressure valve; blowing valve damages Cooling & surges updraft
        local bf=cm.boilers[1]
        cm:hit(m5Player,bf.grate,45,"coil",nil,nil,0.85)
        check("gameplay breaching boiler grate reveals interior pressure valve",
            bf.breached and bf.valve~=nil and not bf.valveBlown)
        local coolBefore=cm.dismantle.byId.cooling.hp
        local pullValve=Dismantle.pullCallback(cm,bf.valveInfo)
        check("gameplay grapple-ripping interior boiler valve overloads Cooling system & surges updraft",
            pullValve~=nil and pullValve(m5Player,0.6,1,1)==true and bf.valveBlown
            and cm.dismantle.byId.cooling.coverOpen and cm.dismantle.byId.cooling.hp<coolBefore
            and (bf.surgeUntil or 0)>cm.time,
            string.format("hp=%d->%d",coolBefore,cm.dismantle.byId.cooling.hp))
        do
            local sys=cm.dismantle.byId.cooling
            check("surviving Cooling core reports remaining pressure damage",
                not sys.destroyed and cm.bannerText:find("COOLING CORE "..math.ceil(100*sys.hp/sys.maxHp).."%",1,true))
            local Z=require("colossus_zone2")
            local probe={time=bf.overloadAt,boilers={{side=1,hub=bf.hub,vent=bf.vent,shortcutVent=bf.shortcutVent,overloadAt=bf.overloadAt}}}
            local hp,hr=cm:getHullFrame()
            for _,pair in ipairs({{0,0},{2.25,45},{4.5,90},{7,90}}) do
                probe.time=bf.overloadAt+pair[1]
                Z.move(probe,hp,hr,false,function() end)
                check("surge flywheel phase at "..pair[1],
                    math.abs(probe.boilers[1].wheelAngle-(28*probe.time+pair[2])%360)<.001)
            end
        end
        -- Summit Great Bell resonance damages exposed Crown Core & enters 8s cooldown
        Dismantle.exposeCrown(m5Player,cm)
        do
            local oldHit=W.hit
            local eye,dir=W.v(0,0,0),W.v(1,0,0)
            local surface,range=cm.zone4.summitBell
            W.hit=function(_,a,b)
                range=b.X-a.X
                return b,nil,surface
            end
            local _,bell=cm:traceBell(p,eye,dir)
            check("aimed casting trace reaches fore corner",bell==surface and range==5600)
            surface=cm.zone4.summit
            check("bridge cover stops aimed toll",not cm:traceBell(p,eye,dir))
            surface=cm.dismantle.crownCore.actor
            check("aimed toll grants no extended core damage",not cm:traceBell(p,eye,dir))
            surface=cm.zone4.bow
            cm.impervious=true
            check("no aimed toll in Impervious",not cm:traceBell(p,eye,dir))
            cm.impervious=false
            W.hit=oldHit
        end
        local crownHpBefore=cm.dismantle.crownCore.hp
        local dais=cm:getDeckPoint(W.v(-400,-700,6850))
        local function guardAt(distance)
            return {actor=setmetatable({_pos=W.add(dais,W.v(distance,0,0)),_hp=300,
                ["Is Dead?"]=false,_launched=false},{__index=fakeEnemy.actor})}
        end
        local edge,outside=guardAt(2200),guardAt(2201)
        E.state=function() return {enemies={edge,outside}} end
        local bellOk=cm:hit(m5Player,cm.zone4.summitBell,50,"revolver")
        local bellCd=cm:hit(m5Player,cm.zone4.summitBell,50,"revolver")
        E.state=origState
        check("summit launches survivor at 22 m once",edge.actor._hp==120 and edge.actor._launched.Z>0)
        check("summit stops beyond 22 m",outside.actor._hp==300 and not outside.actor._launched)
        check("gameplay Summit Great Bell resonance shakes exposed Crown Core & respects cooldown",
            bellOk==true and bellCd==false and cm.dismantle.crownCore.hp<crownHpBefore
            and (cm.stats.bellTolls or 0)==1,
            string.format("crown=%d->%d",crownHpBefore,cm.dismantle.crownCore.hp))
        cm:applyTransforms(false)
        check("summit band dark while cooling",cm.zone4.swinging and not cm.zone4.bandLit and cm.zone4.coreKick==cm.time)
        check("cast bronze shares the cooldown",cm:isTarget(cm.zone4.bow) and cm:isTarget(cm.zone4.waist)
            and not cm:hit(m5Player,cm.zone4.bow,50,"revolver"))
        cm.summitBellAt=cm.time
        cm:applyTransforms(false)
        check("summit band relights at rest",cm.zone4.bandLit and not cm.zone4.swinging and not cm.zone4.coreKick)
        cm.lastPlayerPos=cm:getDeckPoint(W.v(-4600,-700,6900))
        cm:hit(m5Player,cm.dismantle.crownCore.actor,10,"revolver")
        check("direct hit rocks core independently",cm.zone4.coreRock and cm.zone4.coreRock.pv<0 and not cm.zone4.coreKick)
        cm.stepDt=1/60
        for n=1,150 do cm:applyTransforms(false) end
        check("crown settles after direct hit",not cm.zone4.coreRock)
        -- Phase-aware HUD shows live objective guidance for Crown Exposed & Dorsal Systems
        local hudCrown=HUD.format({time=cm.time,course=colStage})
        check("gameplay HUD stays one line with the Crown open",not hudCrown:find("\n",1,true) and not hudCrown:find("CROWN %d"),hudCrown)
        F.reset(p,colStage,false)
        cm.lastPlayerPos=cm:getDeckPoint(W.v(3800,1100,355))
        local hudDorsal=HUD.format({time=cm.time,course=colStage})
        check("gameplay HUD no longer sends you to the old systems",not hudDorsal:find("OBJ:",1,true),hudDorsal)

        -- 6. Living Boss Director: Bow Eye, Great Bell Toll (airborne dodge -> Overdrive), Stern Jetwash & Diegetic Visual Tells
        local Boss=require("colossus_boss")
        F.reset(p,colStage,false)
        check("boss director initialized with Bow Eye weakpoint, diegetic tells & actor/mover budget intact",
            cm.boss~=nil and cm.boss.eyeActor~=nil and #cm.boss.eyeCracks==4 and cm.boss.eyeLight~=nil
            and cm.boss.bellLight~=nil and cm.boss.sternLight~=nil and not cm.boss.eyeBlinded
            and cm.boilers[1].grateLamp~=nil and cm.boilers[1].intLamp~=nil and cm.zone4.summitLamp~=nil
            and cm.spawnedActors<=450 and cm.lastMovingRoots<=28,
            string.format("actors=%d movers=%d",cm.spawnedActors,cm.lastMovingRoots))
        -- Bow Eye charges & fires when player is in front of prow; shooting out lens blinds & staggers
        -- The pilot glass sits 227 cm down the 0.32 rad sounder axis.
        local face=W.v(6600+3470+227*math.cos(.32),0,-656-227*math.sin(.32))
        check("Eye target follows the prow glass",W.len(W.add(cm.boss.eyeOff,face,-1))<1)
        -- Stay outside the 9 m minimum firing distance after moving the lens.
        local bowFront=cm:getDeckPoint(W.add(face,W.v(3200,0,-800)))
        do
            local function step(pos,n)
                for _=1,n do cm.time=cm.time+0.1 Boss.tick(cm,m5Player,pos,true,0.1,nil) end
            end
            local b=cm.boss
            local deck=cm:getDeckPoint(W.v(3600,1000,360))
            local trace=W.hit
            step(bowFront,14)
            check("new approach draws a prompt charge",b.eyePhase=="charge")
            local age=b.eyeAge
            W.hit=function() return deck end
            step(bowFront,1)
            check("cover pauses lock",b.eyeAge==age and not b.eyePath)
            step(bowFront,2)
            check("sustained cover drops lock",b.eyePhase=="idle" and not b.eyeTarget)
            W.hit=trace
            cm:hit(m5Player,b.eyeActor,5,"shotgun")
            check("shot contracts iris",b.eyeRecoil and b.eyeRecoil.strength>0)
            step(bowFront,3)
            check("lens shot provokes fresh charge",b.eyePhase=="charge" and b.eyeAge<0.2)
            step(bowFront,24)
            check("provoked eye still needs full charge",b.eyePhase=="fire")
            check("iris settles before discharge",not b.eyeRecoil)
            -- Cover clips the cut at its own surface and shelters what stands behind.
            m5Tools["Current Player Health"]=100
            local wall=W.add(cm:getDeckPoint(b.eyeOff),W.v(600,0,-150))
            W.hit=function() return W.copy(wall),W.v(0,0,1) end
            step(bowFront,16)
            W.hit=trace
            check("cover shelters the player from the whole cut",m5Tools["Current Player Health"]==100 and b.eyePhase=="idle")
            check("cut leaves its heat on the cover it struck",#b.eyeScar==1 and W.len(W.add(b.eyeScar[1].pos,wall,-1))<1)
            step(bowFront,40)
            check("scar cools",#b.eyeScar==0)
            F.reset(p,colStage,false)
            b=cm.boss
            do
                local Eye=require("colossus_eye")
                local from=cm:getDeckPoint(b.eyeOff)
                local sea=cm:toWorld(W.v(0,0,-309.2)).Z
                local stand=W.v(from.X+5000,from.Y,sea+90)
                local function arm()
                    F.reset(p,colStage,false)
                    b=cm.boss
                    m5Player.CharacterMovement.Velocity=W.v(0,500,0)
                    m5Tools["Current Player Health"]=100
                    b.eyeAge=12
                    step(stand,1)
                    step(stand,15)
                end
                arm()
                check("Eye locks a line on the water",b.eyePhase=="charge" and b.eyePath and #b.eyePath.points==Eye.POINTS
                    and math.abs(b.eyePath.points[5].pos.Z-sea)<1 and b.eyePath.points[5].water)
                check("cut comes from behind the player's motion",b.eyePath.start.Y<stand.Y and b.eyePath.finish.Y>stand.Y)
                local line=b.eyePath
                local fled=W.add(stand,W.v(1500,0,0))
                step(fled,7)
                check("locked line never follows",b.eyePath==line)
                step(fled,18)
                check("backing out of the line is safe",m5Tools["Current Player Health"]==100 and #b.eyeScar>=5)
                step(stand,1)
                check("fresh scar burns feet",m5Tools["Current Player Health"]==100-Eye.SCAR_DAMAGE,m5Tools["Current Player Health"])
                for _=1,6 do cm.time=cm.time+0.1 Boss.tick(cm,m5Player,W.add(stand,W.v(0,0,300)),false,0.1,nil) end
                check("leaving the ground clears the scar",m5Tools["Current Player Health"]==100-Eye.SCAR_DAMAGE)
                for _=1,2 do cm.time=cm.time+0.1 Boss.tick(cm,m5Player,W.add(stand,W.v(0,0,-90)),false,0.1,nil) end
                check("boiling water burns swimmers",m5Tools["Current Player Health"]==100-2*Eye.SCAR_DAMAGE,m5Tools["Current Player Health"])
                arm()
                step(stand,24)
                local lost=100-m5Tools["Current Player Health"]
                check("standing on the line is cut once",lost>=Eye.DAMAGE and lost<=Eye.DAMAGE+3*Eye.SCAR_DAMAGE,lost)
                arm()
                for _=1,24 do cm.time=cm.time+0.1 Boss.tick(cm,m5Player,W.add(stand,W.v(-600,0,(from.Z-sea)*600/5000-60)),false,0.1,nil) end
                check("swinging through the shaft still cuts",m5Tools["Current Player Health"]<=100-Eye.DAMAGE)
                arm()
                for _=1,24 do cm.time=cm.time+0.1 Boss.tick(cm,m5Player,W.add(stand,W.v(700,0,900)),false,0.1,nil) end
                check("swinging clear of line and shaft is safe",m5Tools["Current Player Health"]==100)
                arm()
                b.eyeAge=1.6
                cm:hit(m5Player,b.eyeActor,60,"coil",nil,nil,0.9)
                check("heavy hit breaks the lock",b.eyePhase=="charge" and not b.eyePath and b.eyeAge<Eye.LOCK)
                -- Bridge between the light and somebody underneath it.
                local under={pos=W.v(from.X+5000,from.Y,sea+900),normal=W.v(0,0,1)}
                check("deck shelters whoever is under it",not Eye.touches(p,from,nil,under,stand))
                check("light with nothing to hit burns nothing",Eye.strike(cm,b,p,from,W.add(from,W.v(5000,0,900)))==nil)
                F.reset(p,colStage,false)
                b=cm.boss
            end
            step(bowFront,16)
            step(deck,1)
            check("boarding breaks eye lock",b.eyePhase=="idle" and not b.eyeTarget)
            b.bellAge=30
            step(deck,20)
            check("staying aboard brings the toll",b.bellPhase=="windup")
            b.bellAge=2.35
            cm.dismantle.broken=1
            step(deck,1)
            check("sabotage cancels imminent toll",b.bellPhase=="idle" and #b.bellSeams==0 and not b.bellBlastAge)
            step(deck,20)
            check("bell answers sabotage after stagger",b.bellPhase=="windup")
            F.reset(p,colStage,false)
            local la,hz=cm.lantern,cm.hazards
            la.phase,la.seen,hz.spotted,hz.flakAt="hold",cm.time,true,0
            cm:tick(m5Player,deck,0.05,true,nil)
            check("one shell, one warning",#hz.flaks==1 and hz.flaks[1].tell.kind=="flak")
            local tell=hz.flaks[1].tell
            local pinned=W.copy(hz.flaks[1].at)
            for _=1,10 do la.phase,la.seen="hold",cm.time cm:tick(m5Player,W.add(deck,W.v(1500,0,0)),0.05,true,nil) end
            check("a shell in the air keeps its mark",#hz.flaks==1 and W.len(W.add(hz.flaks[1].at,pinned,-1))<1)
            m5Tools["Current Player Health"]=100
            hz.flaks[1].age=1.14
            cm.dismantle.broken=1
            cm:tick(m5Player,deck,0.05,true,nil)
            check("sabotage cancels flak and its warning before impact",tell.over and #cm.hazards.flaks==0 and not b.threat and b.recoverUntil>cm.time and m5Tools["Current Player Health"]==100)
            F.reset(p,colStage,false)
        end
        cm.boss.eyeAge=12.0
        cm:tick(m5Player,bowFront,0.1,true,nil)
        cm:tick(m5Player,bowFront,0.1,true,nil)
        check("boss Bow Eye enters charge telegraph with its lamp hunting the ground",
            cm.boss.eyePhase=="charge" and cm.boss.eyeTarget~=nil and cm.boss.eyeSpot~=nil,cm.boss.eyePhase)
        local hudEye=HUD.format({time=cm.time,course=colStage})
        check("boss HUD surfaces urgent Bow Eye telegraph alert",
            hudEye:find("BOW EYE",1,true)~=nil,hudEye)
        cm:hit(m5Player,cm.boss.eyeActor,200,"coil",nil,nil,0.9)
        check("boss shattering Bow Eye blinds fore beam, clears the line & updates stat",
            cm.boss.eyeBlinded and cm.stats.bowEyeBlinded==true and not cm.boss.eyePath and #cm.boss.eyeScar==0)
        -- Great Bell Toll: windup -> split seams -> airborne dodge grants +35% Overdrive DMG window!
        F.reset(p,colStage,false)
        local onDeckPos=cm:getDeckPoint(W.v(3600,1000,360))
        cm.boss.bellAge=23.0
        cm:tick(m5Player,onDeckPos,0.1,true,nil)
        cm:tick(m5Player,onDeckPos,0.1,true,nil)
        check("boss Great Bell enters windup telegraph with split deck seams",
            cm.boss.bellPhase=="windup" and #cm.boss.bellSeams==8 and #cm.boss.bellLips==8,cm.boss.bellPhase)
        local hudBell=HUD.format({time=cm.time,course=colStage})
        check("boss HUD surfaces urgent Great Bell airborne warning",
            hudBell:find("LET GO",1,true)~=nil,hudBell)
        -- Advance past 2.4s windup while AIRBORNE (ground=false) -> clean dodge + Overdrive!
        local foot=cm.boss.bellFoot
        cm:tick(m5Player,W.add(onDeckPos,W.v(0,0,500)),0.1,false,nil)
        check("jump leaves seams on deck",cm.boss.bellFoot==foot)
        for _=1,25 do cm:tick(m5Player,onDeckPos,0.1,false,nil) end
        check("boss dodging Great Bell airborne grants +35% Overdrive window & dodge stat",
            Boss.overdriveMultiplier(cm)>1.3 and (cm.stats.bellDodges or 0)>=1,
            Boss.overdriveMultiplier(cm))
        for _=1,6 do cm:tick(m5Player,onDeckPos,0.1,false,nil) end
        check("toll takes its hatches with it",#cm.boss.bellSeams==0 and #cm.boss.bellLips==0 and #cm.boss.bellSites==0)
        cm.boss.bellAge=23
        cm:tick(m5Player,cm:getDeckPoint(W.v(0,0,-2000)),0.1,true,nil)
        check("keel cannot trigger deck toll",cm.boss.bellPhase=="idle")
        -- Stern Exhaust Turbine Jetwash launches player upward & aft
        local sternPos=cm:getDeckPoint(W.v(-10600,0,-700))
        m5Player.CharacterMovement.Velocity=W.v(0,0,0)
        cm:tick(m5Player,sternPos,0.05,false,nil)
        check("boss Stern Exhaust Turbine jetwash catapults player upward (>=1600 cm/s)",
            m5Player.CharacterMovement.Velocity.Z>=1600,m5Player.CharacterMovement.Velocity.Z)

        -- M11: the Eye gets the bow to itself. M12: what the keel bell may touch.
        do
            local B=require("colossus_boss")
            local Eye=require("colossus_eye")
            local floor=W.hit
            local b,now
            local water=cm:getDeckPoint(W.v(13600,0,-1500))
            local flank=cm:getDeckPoint(W.v(3000,9000,-1500))
            local deck=cm:getDeckPoint(W.v(3600,1000,360))
            local function fresh()
                F.reset(p,colStage,false)
                b=cm.boss
                m5Tools["Current Player Health"]=100
            end
            local function run(pos,ground,n,dt)
                for _=1,n do cm.time=cm.time+(dt or 0.05) B.tick(cm,m5Player,pos,ground,dt or 0.05,nil) end
            end
            fresh()
            run(water,true,2)
            check("first Eye look reserves the bow",B.eyeTurn(cm) and not B.claim(cm,"flak",{}) and not B.claim(cm,"warden",{}))
            check("a refused weapon keeps no place in the queue",next(b.waiting)==nil)
            run(flank,true,2)
            check("flank start is never stalled",not B.eyeTurn(cm) and B.claim(cm,"flak",{}))
            fresh()
            b.eyeCooldown=99
            for _=1,240 do b.eyeAge=0 run(water,true,1) end
            check("an Eye that never fires gives the bow back",not B.eyeTurn(cm))
            fresh()
            run(water,true,30)
            check("Eye owns its first charge",b.threat and b.threat.kind=="eye")
            cm.lantern.phase,cm.hazards.spotted,cm.hazards.flakAt="hold",true,0
            require("colossus_hazards").tick(cm,m5Player,water,0.05,nil)
            check("the guns stand down for the Eye",#cm.hazards.flaks==0)
            cm.lantern.phase="sweep"
            local ended
            for i=1,200 do
                run(W.add(water,W.v(1500,0,0)),true,1)
                if not ended and b.eyePhase=="idle" then ended=cm.time end
                if ended and cm.time-ended>Eye.SCAR_TIME+0.2 then break end
            end
            check("flak waits until the cut has cooled",ended and #b.eyeScar==0 and not B.claim(cm,"flak",{}))
            run(water,true,30)
            check("flak returns after the first lesson",B.claim(cm,"flak",{}))

            -- One clock.
            local prev=B.toll(0)
            local jump=0
            for i=1,240 do
                local s=B.toll(i/100)
                if i<240 then jump=math.max(jump,math.abs(s.lift-prev.lift),math.abs(s.pull-prev.pull)) end
                prev=s
            end
            check("toll motion is continuous",jump<2.2,jump)
            check("three beats, one strike",B.toll(0).beat==1 and B.toll(0.8).beat==2 and B.toll(1.6).beat==3
                and not B.toll(2.399).strike and B.toll(2.4).strike and B.toll(2.4).lift==0 and B.toll(2.4).pull==0)

            -- Surfaces.
            fresh()
            W.hit=function() return W.copy(deck),W.v(0,0,1),{IsValid=function() return true end,GetAddress=function() return -5 end} end
            b.bellAge=30
            run(deck,true,4)
            check("a cliff beside the hull never starts a toll",b.bellPhase=="idle")
            W.hit=function() end
            run(deck,true,4)
            check("no surface, no toll",b.bellPhase=="idle")
            W.hit=floor
            for name,z in pairs({water=-5200,undercarriage=-3000,boilers=-900}) do
                fresh()
                b.bellAge=30
                run(cm:getDeckPoint(W.v(0,900,z)),true,6)
                check("no toll in the "..name.." under the hull",b.bellPhase=="idle" and m5Tools["Current Player Health"]==100)
            end
            fresh()
            b.bellAge=30
            W.hit=function(a1,a,c) if c.Z>a.Z then return end return floor(a1,a,c) end
            run(deck,true,10)
            check("first toll waits for an overhead hook",b.bellPhase=="idle" and not b.threat)
            W.hit=floor
            run(deck,true,1)
            check("first toll starts under a hook",b.bellPhase=="windup" and b.bellAnchor.Z>deck.Z+450)

            -- The seams belong to the ship.
            local before={}
            for i,s in ipairs(b.bellSites) do before[i]=W.copy(s.off) end
            run(W.add(deck,W.v(1200,300,0)),true,10)
            local same=#before>8
            for i,s in ipairs(b.bellSites) do same=same and W.len(W.add(s.off,before[i],-1))==0 end
            check("seams never follow the player",same and #b.bellSeams==8 and #b.bellLips==8,#before)
            for _,s in ipairs(b.bellSites) do
                same=same and math.abs(s.off.X/B.SEAM.X-math.floor(s.off.X/B.SEAM.X+0.5))<1e-3
            end
            check("seams sit on the hull lattice",same)

            -- Jump window. Only the strike frame reads the feet.
            local function toll(groundAt)
                fresh()
                b.bellAge=30
                run(deck,true,1,0.01)
                local n=0
                while b.bellPhase=="windup" and n<300 do n=n+1 run(deck,groundAt(b.bellAge+0.01),1,0.01) end
                run(deck,groundAt(B.TOLL),1,0.01)
                while b.due do run(deck,groundAt(B.TOLL),1,0.01) end   -- the grace after the beat
                return 100-m5Tools["Current Player Health"],cm.stats.bellDodges or 0
            end
            local hurt,dodge=toll(function() return true end)
            check("struck hatches lie flat while they settle",#b.bellLips==8 and b.bellPhase=="idle" and b.bellBlastAge~=nil and B.toll(0).lift==0)
            check("the strike blacks the lamps out",B.sag({boss={bellBlastAge=.05}})<.1 and B.sag(cm)>.1)
            run(deck,true,60,0.01)
            check("hatches gone and lamps back inside half a second",#b.bellLips==0 and #b.bellSeams==0 and not b.bellBlastAge and B.sag(cm)==1)
            local function low(age) return B.sag({boss={bellPhase="windup",bellAge=age}}) end
            check("each hammer blow drags the lamps lower",low(0)>low(.8) and low(.8)>low(1.6) and low(1.6)>.1 and low(.79)>.9 and low(2.39)>.85)
            check("standing through the strike hurts once",hurt==B.TOLL_DAMAGE and dodge==0,hurt)
            hurt,dodge=toll(function(t) return t<2.39 end)
            check("a jump one frame early is a dodge",hurt==0 and dodge==1)
            hurt,dodge=toll(function(t) return t<1.0 or t>2.2 end)
            check("landing before the strike is not a dodge",hurt==B.TOLL_DAMAGE and dodge==0)
            run(deck,true,10,0.05)
            check("landing after the strike is safe",m5Tools["Current Player Health"]==100-B.TOLL_DAMAGE)
            fresh()
            b.bellAge=30
            run(deck,true,1)
            W.hit=function() end
            run(deck,true,60)
            W.hit=floor
            check("feet off the ship take nothing",m5Tools["Current Player Health"]==100)

            -- Both bells at once.
            fresh()
            b.bellAge=30
            run(deck,true,12)
            local age=b.bellAge
            local heard={}
            local fxAt=W.fxAt
            W.fxAt=function(_,key,_,pitch,_,channel) heard[channel or key]=pitch end
            check("the summit bell still answers during a keel toll",cm:ringSummitBell(m5Player,nil,"revolver"))
            check("ringing it leaves the keel clock alone",b.bellPhase=="windup" and b.bellAge==age and b.threat.kind=="bell")
            check("ringing it asks for no jump and grants no buff",m5Tools["Current Player Health"]==100
                and B.overdriveMultiplier(cm)==1 and (cm.stats.bellDodges or 0)==0)
            local high=heard.summit_bell_toll
            heard={}
            run(deck,false,60)
            check("keel tolls low, summit chimes high",heard.boss_bell_toll and heard.boss_bell_toll<0.7 and high>1.2)
            check("the keel strike never swings the summit clapper",cm.stats.bellTolls==1 and cm.stats.bellDodges==1)
            -- Decorative bells keep quiet inside a phrase.
            fresh()
            b.bellAge=30
            run(deck,true,4)
            heard={}
            require("colossus_dismantle").destroySystem(m5Player,cm,cm.dismantle.systems[1],"shotgun")
            local rung=false
            for k in pairs(heard) do if k:find("^sys_bell") then rung=true end end
            check("decorative bells stay silent in a phrase",not rung)
            W.fxAt=fxAt
            fresh()
            b.bellAge=30
            run(deck,true,20)
            F.reset(p,colStage,false)
            check("restart mid-phrase leaves nothing behind",b.bellPhase=="idle" and #b.bellSites==0 and #b.bellSeams==0
                and #b.bellLips==0 and not b.bellAnchor and not B.phrase(cm))
            F.reset(p,colStage,false)
        end

        -- 7. The Scrape (Impervious): it walks the bay, can't be hurt and never attacks.
        F.reset(p,colStage,false)
        cm:setImpervious(true)
        local tools=m5Player.BP_PlayerTools
        if tools then tools["Current Player Health"]=100 end
        local part
        for _,info in pairs(cm.tracked) do
            if info.hp and info.hp>0 and info.actor and not info.kind then part=info break end
        end
        local partHp=part and part.hp
        local struck=part and cm:hit(m5Player,part.actor,500,"coil",nil,nil,1.0)
        check("impervious Scrape ignores shots",part~=nil and not struck and part.hp==partHp)
        check("impervious Scrape ignores slams",cm:onSlam(m5Player,onDeckPos,950,500)==0)
        cm.boss.eyeAge=12.0
        cm.boss.bellAge=23.0
        local hull0=W.copy(cm.loco.hullPos)
        for _=1,60 do cm:tick(m5Player,bowFront,0.1,true,nil) end
        for _=1,30 do cm:tick(m5Player,onDeckPos,0.1,true,nil) end
        check("impervious Scrape never attacks",cm.boss.eyePhase=="idle" and cm.boss.bellPhase=="idle"
            and (not tools or tools["Current Player Health"]==100),
            string.format("eye=%s bell=%s hp=%s",tostring(cm.boss.eyePhase),tostring(cm.boss.bellPhase),tostring(tools and tools["Current Player Health"])))
        local moved=math.sqrt((cm.loco.hullPos.X-hull0.X)^2+(cm.loco.hullPos.Y-hull0.Y)^2)
        check("impervious Scrape keeps walking",moved>10,moved)
        local hudTour=HUD.format({time=cm.time,course=colStage})
        check("impervious HUD names the mode",hudTour:find("THE SCRAPE (IMPERVIOUS)",1,true)~=nil,hudTour)
        cm:setImpervious(false)
        check("fighting Scrape banner restored",cm.bannerText:find("KNEE",1,true)~=nil)
        local Tour=require("scrape_impervious")
        check("impervious layout spawns no crew and reuses the bay",Tour.crew==false and not Tour.crewStart
            and not Tour.crewTick and Tour.map==Col.map and Tour.build~=Col.build and Tour.impervious==true)
        end)()
    end

    -- The deck skins and the roaming lamps, on bare stand-ins.
    ;(function()
        local Skin,Power=require("colossus_skin"),require("colossus_power")
        local hadName=FName
        FName=FName or function(x) return x end
        local made=0
        local function valid(x) x.IsValid=function() return true end return x end
        local mat=valid({})
        local function comp()
            return valid({CreateDynamicMaterialInstance=function(self)
                made=made+1
                local mid=valid({s={}})
                mid.SetScalarParameterValue=function(o,_,x) o.last=x end
                mid.SetVectorParameterValue=function(o,_,x) o.size=x end
                self.got=mid
                return mid
            end,SetMaterial=function(self,_,x) self.got=x end})
        end
        local m={atmosphere={phase="hunt"},life={air={rain=0}}}
        Skin.open(m,{SkinQuay=mat})
        local a,b,c,d=comp(),comp(),comp(),comp()
        W.skin(a,"Cement_06",{X=100,Y=200,Z=30})
        W.skin(b,"Cement_06",{X=100,Y=200,Z=30})
        W.skin(c,"Cement_06",{X=900,Y=200,Z=30})
        W.skin(d,"MetalRusted_01",{X=100,Y=200,Z=30})
        check("equal slabs share one skin, others get their own size",made==2 and a.got==b.got and c.got~=a.got and c.got.size.R==900)
        check("a surface without a skin is left alone",d.got==nil)
        Skin.close()
        check("skins stop at the end of the build",W.skin==nil)
        m.atmosphere.phase="tempest"
        for _=1,100 do Skin.tick(m,.1) end
        check("decks soak in the tempest",math.abs(m.skins.wet-Skin.WET.tempest)<.01,m.skins.wet)
        m.atmosphere.phase="hunt"
        Skin.tick(m,1)
        local drying=m.skins.wet
        for _=1,300 do Skin.tick(m,.1) end
        check("and dry slowly after it",drying>.9 and math.abs(m.skins.wet-Skin.WET.hunt)<.01,drying)

        local spots={}
        for i=1,60 do spots[i]={i*100,0,0,"mid"} end
        local pm={dressSpots=spots,dressLamps={}}
        for i=1,10 do
            pm.dressLamps[i]={comp={K2_SetRelativeLocation=function(o,x) o.at=x.X end}}
        end
        local function lit()
            local n,lo,hi={},1e9,0
            for _,l in ipairs(pm.dressLamps) do if n[l.spot] then return -1 end n[l.spot]=true lo,hi=math.min(lo,l.spot),math.max(hi,l.spot) end
            return lo,hi
        end
        Power.assign(pm,{X=0,Y=0,Z=0})
        local lo,hi=lit()
        check("lights sit on the nearest lamps",lo==1 and hi==10 and pm.lampEdge==1100,tostring(lo).."-"..tostring(hi))
        local kept={}
        for _,l in ipairs(pm.dressLamps) do kept[l]=l.spot end
        Power.assign(pm,{X=950,Y=0,Z=0})
        lo,hi=lit()
        local still=0
        for l,s in pairs(kept) do if l.spot==s then still=still+1 end end
        check("they follow the player and never double up",lo>1 and hi-lo==9 and still>=5,string.format("%s-%s kept %d",tostring(lo),tostring(hi),still))
        check("a light moves with its lamp",pm.dressLamps[1].comp.at==pm.dressLamps[1].spot*100)

        -- Shooting one out: it stays dark, its light moves on, a restart mends it.
        local gone=pm.dressLamps[1].spot
        local was=W.box
        local shells=0
        W.box=function() shells=shells+1 return {IsValid=function() return true end,K2_AttachToActor=function() end,
            SetActorHiddenInGame=function(o,h) o.hid=h end,K2_SetActorLocationAndRotation=function() end,SetActorScale3D=function() end} end
        for i,s in ipairs(spots) do s[5],s[6],s[7],s[8],s[9]=false,i*100,0,0,26 end
        pm.getHullFrame=function() return W.v(0,0,0),{Pitch=0,Yaw=0,Roll=0} end
        local function fire(x,y) return Power.shoot(pm,m5Player,W.v(x,-900,0),W.v(x,y or 60,0),"revolver") end
        check("a shot past the glass leaves it lit",fire(gone*100+48)==nil and not pm.smashed)
        check("a wall in front of it stops the shot",fire(gone*100,-300)==nil)
        check("a shot through the glass puts the lamp out",fire(gone*100)==gone and pm.smashed[gone] and shells==1)
        Power.assign(pm,{X=950,Y=0,Z=0})
        lit()
        local held=false
        for _,l in ipairs(pm.dressLamps) do held=held or l.spot==gone end
        check("its light goes to another lamp",not held and select(1,lit())~=-1)
        for i=1,60 do fire(i*100) end
        check("burnt-out shells are recycled",shells==Power.SMASHED and #pm.soot==shells,shells)
        -- A lamp on a knee landing goes where the landing goes, and its light with it.
        local dk={IsValid=function() return true end,K2_GetActorLocation=function(o) return o.pos end,K2_GetActorRotation=function() return {Pitch=0,Yaw=0,Roll=0} end}
        local lamp={0,0,0,"leg1",1.6,0,0,0,33,deck=dk,at=W.v(-330,130,-511),bulb=W.v(-330,130,-419)}
        pm.rideSpots={lamp}
        spots[#spots+1]=lamp
        dk.pos=W.v(9000,-500,-3000)
        Power.ride(pm)
        check("a knee lamp hangs under its landing",lamp[1]==8670 and lamp[2]==-370 and lamp[3]==-3511 and lamp[8]==-3419,lamp[1]..","..lamp[2]..","..lamp[3])
        dk.pos=W.v(9100,-500,-2800)
        Power.ride(pm)
        check("and walks with it",lamp[1]==8770 and lamp[3]==-3311)
        local parent
        for _,shell in ipairs(pm.soot) do shell.K2_AttachToActor=function(_,to) parent=to end end
        local out=Power.shoot(pm,m5Player,W.v(8770,-2000,-3219),W.v(8770,-370,-3219),"revolver")
        check("it can be shot out, and the soot rides the landing",out==#spots and parent==dk,tostring(out))
        spots[#spots]=nil
        W.box=was
        pm.loco={}
        Power.reset(pm)
        local tint
        pm.circuits={pit={mid={IsValid=function() return true end,SetVectorParameterValue=function(_,_,c) tint=c end}}}
        Power.coals(pm,Power.EMBER*.12)
        local dull=tint
        Power.coals(pm,Power.EMBER)
        check("the coals go from dull red to orange as a hatch opens",dull.R<tint.R and dull.G/dull.R<.15 and tint.G/tint.R>.2 and tint.G<tint.R*.4)
        check("the coals are not on the ship's lamp circuits",Power.group(pm,"dressPit",W.v(0,0,0))=="pit")
        check("a restart mends every lamp",pm.smashed==nil and pm.soot[1].hid==true)
        FName=hadName
    end)()

    F.clear(colStage)
    check("colossus clear removes activeMachine",Col.activeMachine==nil)
end
print(string.format("%d passed, %d failed (%d Stack + %d Pit + %d Breakwater actors, %d solid, %d lamps)",pass,fail,#f.actors,#pit.actors,#spill.actors,solid,lamps))
return fail
