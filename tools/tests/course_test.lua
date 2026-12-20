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
print(string.format("%d passed, %d failed (%d Stack + %d Pit + %d Breakwater actors, %d solid, %d lamps)",pass,fail,#f.actors,#pit.actors,#spill.actors,solid,lamps))
return fail
