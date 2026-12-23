-- Unit tests for MGOverdrive/Scripts/motion.lua. Run: python tools/tests/run_lua_tests.py
local M = dofile(MOTION_PATH)
local pass, fail = 0, 0
local function check(name, cond, info)
  if cond then pass = pass + 1 else fail = fail + 1; print("FAIL " .. name .. (info and (" : " .. tostring(info)) or "")) end
end
local function near(a, b, tol) return math.abs(a - b) <= (tol or 1) end
local V, len, dot, hlen = M.vec, M.len, M.dot, M.hlen
local zero = V()

-- purity
local vin = V(100, 200, 300); local out = M.pull(vin, V(1000, 0, 0), zero, 0.016)
check("pull no mutate", vin.X == 100 and vin.Y == 200 and vin.Z == 300)
check("pull new table", out ~= vin)

-- pull from rest accelerates toward anchor
out = M.pull(zero, V(3000, 0, 0), zero, 0.1)
check("pull accel toward", out.X > 0 and near(out.Y, 0) and near(out.Z, 0), out.X)
check("pull accel bounded", out.X <= 900 + 1, out.X)

-- tangential preserved
out = M.pull(V(0, 1500, 0), V(3000, 0, 0), zero, 0.016)
check("pull keeps tangential", near(out.Y, 1500, 15), out.Y)

-- out of range / zero dt
out = M.pull(V(5, 6, 7), V(5000, 0, 0), zero, 0.016)
check("pull out of range noop", out.X == 5 and out.Y == 6 and out.Z == 7)
out = M.pull(V(5, 6, 7), V(1000, 0, 0), zero, 0)
check("pull dt0 noop", out.X == 5)

-- fast dive toward anchor is not braked far from it
out = M.pull(V(3000, 0, 0), V(4000, 0, 0), zero, 0.016)
check("pull keeps dive speed", near(out.X, 3000), out.X)

-- steering perpendicular to rope
out = M.pull(zero, V(0, 0, 3000), V(1, 0, 0), 0.1)
check("pull steer", out.X > 200 and out.Z > 0, out.X)
out = M.pull(zero, V(3000, 0, 0), V(1, 0, 0), 0.1)
check("pull steer along rope adds nothing", near(out.X, 900), out.X)

-- speed cap
out = M.pull(V(0, 6000, 0), V(3000, 0, 0), zero, 0.016)
check("pull speed cap", len(out) <= M.cfg.PULL_MAX_SPEED + 1, len(out))

-- NaN / bad input safety
out = M.pull({X = 0/0, Y = nil, Z = math.huge}, V(1000, 0, 0), nil, 0.016)
check("pull sanitizes", out.X == out.X and out.Z ~= math.huge)

-- simulation: reel from 4800 with gravity, reaches anchor, ~2200 cruise, no wild overshoot
do
  local pos, vel, anchor, dt = V(0, 0, 0), V(0, 600, 0), V(3800, 0, 2900), 1/60
  local maxSpeed, minDist, t = 0, 1e9, 0
  for i = 1, 600 do
    vel = M.pull(vel, M.sub(anchor, pos), zero, dt)
    vel.Z = vel.Z - 980 * dt
    pos = M.add(pos, M.scale(vel, dt))
    local d = len(M.sub(anchor, pos)); minDist = math.min(minDist, d)
    maxSpeed = math.max(maxSpeed, len(vel)); t = t + dt
    if d < 150 then break end
  end
  check("sim reaches anchor", minDist < 150, minDist)
  check("sim time sane", t > 1.5 and t < 4, t)
  check("sim cruise ~2200", maxSpeed > 2000 and maxSpeed <= M.cfg.PULL_MAX_SPEED + 50, maxSpeed)
  print(string.format("  sim: %.2fs to anchor, peak %.0f cm/s", t, maxSpeed))
end

-- swing: rope horizontal, sideways speed keeps going around (velocity carried on release)
do
  local vel = V(0, 1800, 0)
  for i = 1, 30 do vel = M.pull(vel, V(2000, 0, 0), zero, 1/60) end
  check("swing retains speed", len(vel) >= 1600, len(vel))
end

-- dash
out = M.dash(zero, V(1, 0, 0))
check("dash min speed", near(out.X, 1660) and near(len(out), 1660), out.X)
out = M.dash(V(0, 2000, -800), V(1, 0, 0))
check("dash preserves speed", near(len(out), len(V(0, 2000, -800))) and near(out.Z, 0), len(out))
out = M.dash(V(9000, 0, 0), V(0, 1, 0))
check("dash cap", near(len(out), M.cfg.DASH_MAX_SPEED))
out = M.dash(V(1, 2, 3), zero)
check("dash zero dir noop", out.X == 1 and out.Z == 3)
out = M.dash(zero, V(3, 4, 0))
check("dash normalizes dir", near(out.X, 996) and near(out.Y, 1328))

-- kick
out = M.kick(V(-800, 300, -600), V(1, 0, 0), zero)
check("kick away", out.X >= M.cfg.KICK_OUT - 1, out.X)
check("kick up", out.Z >= M.cfg.KICK_UP, out.Z)
check("kick keeps along-wall", near(out.Y, 300))
out = M.kick(zero, V(1, 0, 0), V(-1, 0, 0))
check("kick wish never into wall", out.X >= M.cfg.KICK_OUT - 1, out.X)
out = M.kick(zero, V(1, 0, 0), V(0, 1, 0))
check("kick wish along wall", out.Y > 300)
out = M.kick(V(0, 0, 1500), V(1, 0, 0), zero)
check("kick keeps higher Z", out.Z == 1500)
out = M.kick(V(0, 9000, 0), V(1, 0, 0), zero)
check("kick hcap still pushes out", hlen(out) <= M.cfg.KICK_MAX_HSPEED + M.cfg.KICK_OUT and out.X >= M.cfg.KICK_OUT * 0.5 - 1, out.X)
out = M.kick(V(10, 20, 30), V(0, 0, 1), zero)
check("kick floor normal noop", out.X == 10 and out.Z == 30)

-- slide
out = M.slide(V(600, 0, 0), V(1, 0, 0))
check("slide min", near(out.X, 1320), out.X)
out = M.slide(V(1200, 0, 300), V(1, 0, 0))
check("slide boost", near(out.X, 1650) and out.Z == 0, out.X)
out = M.slide(V(2300, 0, -200), V(1, 0, 0))
check("slide cap", near(out.X, 2400) and out.Z == -200, out.X)
out = M.slide(V(3000, 0, 0), V(1, 0, 0))
check("slide keeps fast", near(out.X, 3000))
out = M.slide(V(0, 1000, 0), zero)
check("slide fallback heading", near(out.Y, 1450) and near(out.X, 0))
out = M.slide(zero, zero)
check("slide nothing noop", out.X == 0 and out.Y == 0)

out=M.recoil(V(0,350,0),V(-1,0,0),false)
check("blast preserves strafe",out.X==880 and out.Y==350)
out=M.recoil(V(0,0,-2300),V(0,0,-1),false)
check("downshot arrests dive",out.Z>=620)
out=M.recoil(zero,V(0,0,-1),true)
check("ground rocket jump",out.Z>=650)
check("load then bite",M.tension(0.02)<0.02 and M.tension(0.13)-M.tension(0.08)>0.08)
check("steady winch",near(M.tension(1)-M.tension(0.2),0.8,0.0001))
-- Model the game's per-frame reset of only the X component.
local A=dofile(MOTION_PATH:gsub("motion.lua$","arm.lua"))
local mesh={RelativeLocation=zero,RelativeRotation={Pitch=0,Yaw=-90,Roll=0}}
function mesh:IsValid() return true end
function mesh:GetAddress() return 5 end
function mesh:K2_SetRelativeLocationAndRotation(l,r)
    self.RelativeLocation,self.RelativeRotation=l,r
end
local pawn={["Current Player Mesh Ref"]=mesh,IsValid=mesh.IsValid}
local function diff(a,b) return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
for _,goal in ipairs({V(32,-12,-8),V(80,0,0),V(1,0,0)}) do
    local q,r,w,e=A._math.bend(zero,V(24,0,0),V(24,26,0),goal,V(0,-1,-1))
    check("upper arm length",near(len(e),24,0.001))
    check("forearm length",near(len(diff(w,e)),26,0.001))
    check("upper rotation",len(diff(V(A._math.qrot(q,24,0,0)),e))<0.001)
    check("forearm rotation",len(diff(V(A._math.qrot(r,0,26,0)),diff(w,e)))<0.001)
end
A.pose(pawn,"windup",0.5,1/60)
A.reset(pawn)
check("unsupported mesh stays put",len(mesh.RelativeLocation)==0 and mesh.RelativeRotation.Yaw==-90)
local C=dofile(MOTION_PATH:gsub("motion.lua$","combat.lua"))
local tools={IsValid=mesh.IsValid,["Current Equipped Weapon"]=1,
    ["Shotgun Current Amount of Bullets in Magazine"]=5}
pawn.BP_PlayerTools=tools
function pawn:K2_GetActorLocation() return zero end
local enemy={IsValid=mesh.IsValid,GetAddress=mesh.GetAddress,["Is Dead?"]=false,
    ["Last Damage Originator Location"]=zero}
function FindAllOf(cls) return cls=="BP_Merc_C" and {enemy} or {} end
check("equip is not fire",not C.tick(pawn,0.01,true))
tools["Is Shotgun in Recoil Delay?"]=true
check("recoil onset",C.tick(pawn,0.01,true))
tools["Shotgun Current Amount of Bullets in Magazine"]=4
check("no double impulse",not C.tick(pawn,0.01,true))
enemy["Is Dead?"]=true
local _,reward=C.tick(pawn,0.01,true)
check("aerial kill",reward)
_,reward=C.tick(pawn,0.51,true)
check("rescan does not pay twice",not reward)
enemy["Is Dead?"]=false
C.tick(pawn,0.01,true)
enemy["Did Last Damage Come From Another Enemy?"]=true
enemy["Is Dead?"]=true
_,reward=C.tick(pawn,0.01,true)
check("no reward for friendly fire",not reward)

package.path=MOTION_PATH:gsub("motion.lua$","?.lua;")..package.path
local G=require("grapple")
local W=require("world")
local E=require("encounters")
local B=require("feedback")
do
    local start=B.slidePose(0,110)
    local hit=B.slidePose(0.145,80)
    local low=B.slidePose(0.4,68)
    check("slide compresses then settles",start==0 and hit>low+30 and low==56)
    check("native crouch takes over travel",near(B.slidePose(0.4,88)-low,38))
    check("slide keeps entry speed",M.coast(1500,0.2)>1360)
    check("slide slows into crouch",M.coast(1500,1.04)<610)
end
check("high speed crossing",G.contact(V(300,0,0),V(-300,0,0)))
check("miss outside chest",not G.contact(V(300,195,0),V(-300,195,0)))
check("no run owns a map merc",not E.resolve(enemy))
W.fx=function() end
pawn.CharacterMovement={Velocity=zero}
local F=require("flow")
do
    local x,y=V(1,0,0),V(0,1,0)
    local fast=V(1800,0,-230)
    local f={ground=false,vel=fast}
    F.input(f,1,{jump=true,dash=true},{},false,fast)
    F.input(f,1.13,{}, {},true,V(420,0,0))
    check("jump queued past dash expiry",f.jump and not f.dash)
    check("carry touchdown",F.carry(f,1.13,V(420,0,0),x,false).X>1790)
    check("brake on reverse",F.carry(f,1.13,V(420,0,0),V(-1,0,0),true).X==420)
    F.input(f,1.16,{}, {},false,fast)
    check("coyote survives falling step",not f.jump and f.edge>1.16)
    F.input(f,2,{}, {},true,zero)
    F.input(f,2.01,{jump=true},{},false,V(0,0,500))
    check("native jump consumed",not f.edge and not f.jump)
    for _,fps in ipairs({30,60,144}) do
        local a=fast
        for i=1,fps do a=F.strafe(a,y,1/fps) end
        check("turn without speed gain "..fps,near(hlen(a),1800,0.01) and a.Y>1750 and a.Z==-230)
    end
    local _,low,boost=F.low({},1,{slide=true},{},true,V(550,0,0),x,x,false,638,true)
    check("walk crouches",low and not boost)
    _,low,boost=F.low({},1,{slide=true},{},true,V(980,0,0),x,x,true,638,true)
    check("sprint slides",low and boost)
    local air=F.low({},1,{slide=true},{},false,fast,y,x,false,638,true)
    check("air slide turns without dropping",air.Y>0 and air.Z==fast.Z)
    local anchor=V(0,0,2400)
    check("bottom release",M.sling(fast,anchor).X>2000)
    check("side release",M.sling(fast,y).X==1800)
    check("a falling release is not thrown down",M.sling(V(1800,0,-300),anchor).Z==-300)
    -- One solver for haul and swing. The same second must come out the same at any
    -- frame rate, and holding a rope must never make speed out of nothing.
    local function fly(c,vel,pos,at,fps,seconds,gravity)
        c.rope=c.rope or len(M.sub(at,pos))
        local out={fastest=0,longest=0}
        for i=1,math.floor(seconds*fps+0.5) do
            local load,taut
            vel,c.rope,load,taut=M.line(vel,M.sub(at,pos),c,1/fps)
            vel.Z=vel.Z-(gravity or 1225)/fps
            pos=M.add(pos,M.scale(vel,1/fps))
            out.fastest=math.max(out.fastest,len(vel))
            out.longest=math.max(out.longest,len(M.sub(at,pos))-c.rope)
            check("load stays in range",load>=0 and load<=1)
        end
        out.vel,out.pos,out.rope=vel,pos,c.rope
        return out
    end
    local ref={}
    for _,fps in ipairs({30,60,144}) do
        local aim=M.norm(V(2000,0,1200))
        local pull=fly({reel=1,aim=aim,gravity=1225},V(),V(),V(2000,0,1200),fps,0.25)
        check("the bite is immediate @"..fps,len(pull.vel)>1300,len(pull.vel))
        ref.pull=ref.pull or pull
        check("haul matches @"..fps,len(M.sub(pull.pos,ref.pull.pos))<60,len(M.sub(pull.pos,ref.pull.pos)))
        local hang=fly({reel=1,rest=190,aim=aim,gravity=1225},V(),V(),V(2000,0,1200),fps,3)
        check("the haul ends at the hook, not through it @"..fps,near(len(M.sub(V(2000,0,1200),hang.pos)),190,45) and len(hang.vel)<420,len(M.sub(V(2000,0,1200),hang.pos)))
        local arc=fly({reel=0},V(1500,0,0),V(),V(0,0,2000),fps,1)
        check("a swing climbs @"..fps,arc.pos.X>1100 and arc.pos.Z>300 and arc.longest<40,arc.longest)
        check("a swing makes no speed of its own @"..fps,arc.fastest<=1510,arc.fastest)
        ref.arc=ref.arc or arc
        check("swing matches @"..fps,len(M.sub(arc.pos,ref.arc.pos))<60,len(M.sub(arc.pos,ref.arc.pos)))
        local fall=fly({reel=0},V(700,0,-1300),V(),V(300,0,1500),fps,0.4)
        check("a fall turns into swing @"..fps,fall.vel.X>1000 and fall.longest<140,fall.vel.X)
        local low=fly({reel=0,pay=1},V(),V(),V(0,0,600),fps,1)
        check("pulling back lets you down @"..fps,low.pos.Z<-500 and low.pos.Z>-1300,low.pos.Z)
    end
    local free=M.line(V(1000,0,-250),anchor,{reel=0,rope=2800},0.016)
    check("a loose line is not felt",free.X==1000 and free.Z==-250)
    local aside=M.line(V(1500,0,0),V(3000,0,0),{reel=1,rope=3000,aim=M.norm(V(1,0.4,0))},0.1)
    check("the view steers the haul",aside.Y>80,aside.Y)
    local steer=M.line(V(1200,0,0),anchor,{reel=0,rope=2400,wish=y},0.1)
    check("strafe steers the swing",steer.Y>150,steer.Y)
    local fastIn=V(3000,0,0)
    check("no cut to speed you brought",len(M.line(fastIn,V(4000,0,0),{reel=1,rope=4000,aim=x},0.016))>=2999)
    check("solver never edits its inputs",fastIn.X==3000 and anchor.Z==2400)
    check("bad input is survived",M.line({X=0/0},V(0,0,0),{rope=1},0.016).X==0)
    for _,held in ipairs({true,false}) do
        local state={lipDir=x,plant={speed=1200,top=190,untilTime=1.1}}
        check("plant lifts",F.climb(state,1,zero,x,held).Z==620)
        local exit=F.climb(state,1.12,zero,x,held)
        check("ledge exit",exit.X==1445 and exit.Z==(held and 925 or 620) and not state.plant)
    end
    local away={lipDir=x,plant={speed=1200,top=190,untilTime=1.1}}
    check("push away",F.climb(away,1,zero,V(-1,0,0),true).X< -1100 and not away.plant)
    check("hard reel",M.pull(V(0,0,2150),anchor,x,0.05,true).Z>2200)
    local old=W.hit
    local count=0
    local function probe(ceiling)
        count=0
        W.hit=function()
            count=count+1
            if count==1 then return V(125,0,9),V(-1,0,0) end
            if count==2 then return V(155,0,60),V(0,0,1) end
            if ceiling then return V(0,0,190) end
        end
        return F.lip({CapsuleComponent={GetScaledCapsuleHalfHeight=function() return 90 end}}, {},1,V(0,0,90),fast,x)
    end
    check("clear lip",probe(false).Z>500)
    check("blocked lip",not probe(true))
    W.hit=old
end
local base=V(4,5,6)
mesh.RelativeLocation=base
function mesh:K2_SetRelativeLocation(l) self.RelativeLocation=l end
for _,fps in ipairs({30,60,144}) do
    local st={}
    B.dash(pawn,st,V(1100,0,0),V(1,0,0),V(0,1,0),true)
    for i=1,fps do B.tick(pawn,st,1/fps) end
    check("lag settles "..fps,len(diff(mesh.RelativeLocation,base))<0.01)
    B.reset(st)
end
do
    local camera={RelativeRotation={Pitch=3,Yaw=7,Roll=0},IsValid=mesh.IsValid}
    function camera:K2_SetRelativeRotation(r) self.RelativeRotation=r end
    pawn["Current Camera Ref"]=camera
    pawn.Controller={PlayerCameraManager={GetCameraRotation=function() return {Yaw=0,Pitch=0,Roll=0} end}}
    pawn.CharacterMovement.Velocity=V(0,700,0)
    local state={time=1}
    for i=1,60 do B.tick(pawn,state,1/60) end
    local r=camera.RelativeRotation
    check("bank bounded without aim drift",r.Roll>0.7 and r.Roll<1 and r.Pitch==3 and r.Yaw==7)
    B.reset(state)
    check("bank restored",camera.RelativeRotation.Roll==0)
    B.tick(pawn,state,1/60)
    camera.RelativeRotation.Roll=4
    B.reset(state)
    check("native roll respected",camera.RelativeRotation.Roll==4)
    pawn["Current Camera Ref"]=nil
    pawn.Controller=nil
end
local sys={}
function StaticFindObject() return sys end
local function str(x) return {ToString=function() return x end} end
function sys:GetCommandLine() return str("-nosteam") end
function sys:GetProjectSavedDirectory() return str("campaign/Saved/") end
local hooks={}
function RegisterHook(k,fn) hooks[k]=fn end
-- In-process Stack runs: travel, guard, return. TEST_TMP comes from the runner.
local tmp=TEST_TMP.."/"
local function put(path,b) local h=assert(io.open(path,"wb")) h:write(b) h:close() end
local function get(path) local h=io.open(path,"rb") if not h then return nil end local b=h:read("a") h:close() return b end
put(tmp.."SaveGames/save.sav","CAMPAIGN")
function sys:GetProjectSavedDirectory() return str(tmp) end
local consoles={}
function sys:ExecuteConsoleCommand(_,cmd) consoles[#consoles+1]=cmd end
function sys:SetInputMode_GameOnly() end
local function ref(t) t.IsValid=function() return true end return t end
local disk={["Current FOV"]=90,["Current Master Volume"]=1,["Found Log 01?"]=false}
local loaded,writes
function sys:LoadGameFromSlot(slot)
    if slot~="save" then return nil end
    loaded=ref({}) for k,x in pairs(disk) do loaded[k]=x end
    return loaded
end
-- Mirrors the native: the pre-hook may rewrite the slot before the write.
writes={}
function sys:SaveGameToSlot(obj,slot)
    local p={v=slot,get=function(self) return str(self.v) end,set=function(self,x) self.v=x end}
    hooks["/Script/Engine.GameplayStatics:SaveGameToSlot"](nil,nil,p,nil)
    writes[#writes+1]=p.v
    if p.v=="save" then
        for k in pairs(disk) do disk[k]=obj[k] end
        put(tmp.."SaveGames/save.sav","SETTINGS")
    end
    return true
end
local queue={}
-- Lua on UE4SS's async thread corrupts the state the game thread is using.
function ExecuteWithDelay() error("async timer: use ExecuteInGameThreadWithDelay") end
function ExecuteInGameThreadWithDelay(ms,fn) queue[#queue+1]={ms,fn} end
function ExecuteInGameThread(fn) fn() end
function LoopAsync() error("async loop: use LoopInGameThreadWithDelay") end
local polls={}
function LoopInGameThreadWithDelay(_,fn) polls[#polls+1]=fn end
local function flush(limit)
    local i=1
    while i<=#queue do
        local q=queue[i]
        if q[1]<=limit then table.remove(queue,i) q[2]() i=1 else i=i+1 end
    end
end
local gi={IsValid=function() return true end,["Need to Load Autosave Data?"]=false,
    ["Current Difficulty Level"]=1,
    ["Save Game Ref"]=ref({["Current FOV"]=90,["Current Master Volume"]=1,["Found Log 01?"]=false})}
function FindFirstOf(cls) if cls=="BP_GameInstance_C" then return gi end end
local camera={StartCameraFade=function() end}
local function actor(map,addr)
    return {IsValid=function() return true end,GetAddress=function() return addr end,
        GetClass=function() return {GetFName=function() return str("BP_PlayerCharacter_C") end} end,
        GetFullName=function() return "/Game/Maps/"..map.."."..map..":PersistentLevel.Player" end,
        Controller={PlayerCameraManager=camera}}
end
local function restart(p) hooks["/Script/Engine.PlayerController:ClientRestart"](nil,{get=function() return p end}) end
local tickKey="/Game/CustomContent/Player/BP_PlayerCharacter.BP_PlayerCharacter_C:ReceiveTick"
local ticks,tokens={},{}
local selectedLayout
local api=require("session")(function(obj,_,quit,layout)
    selectedLayout=layout
    ticks[#ticks+1]=obj:get()
    tokens[quit]=true
    if #ticks==2 then quit() end
end)
local campaign=actor("MetalGardenMap",11)
restart(campaign)
check("campaign never acquires tick hook",hooks[tickKey]==nil)
local menuPawn=actor("MainMenuLevel",12)
restart(menuPawn)
api.enter()
check("guard armed on entry",require("guard").armed() and api.phase()=="travel")
check("save copied on entry",get(tmp.."MGOverdrive-guard.sav")=="CAMPAIGN")
flush(1000)
check("travel to the stack map",consoles[#consoles]=="open /Game/CustomContent/Maps/TestMap")
local stackPawn=actor("TestMap",13)
restart(stackPawn)
check("stack run adopts the pawn",api.phase()=="playing" and hooks[tickKey]~=nil)
local function param(v) return {v=v,get=function(self) return type(self.v)=="string" and str(self.v) or self.v end,
    set=function(self,x) self.v=x end} end
local slot=param("save")
hooks["/Script/Engine.GameplayStatics:SaveGameToSlot"](nil,param(1),slot,param(0))
check("campaign slot redirected",slot.v=="MGOverdrive_Stack",slot.v)
local other=param("options")
hooks["/Script/Engine.GameplayStatics:SaveGameToSlot"](nil,param(1),other,param(0))
check("other slots untouched",other.v=="options")
local progress=param(100)
hooks["/Script/OnlineSubsystemUtils.AchievementWriteCallbackProxy:WriteAchievementProgress"](nil,param(1),param(2),param("x"),progress,param(0))
check("achievement progress zeroed",progress.v==0)
put(tmp.."SaveGames/save.sav","CLOBBERED")
put(tmp.."SaveGames/MGOverdrive_Stack.sav","SCRATCH")
gi["Need to Load Autosave Data?"]=true
-- In the Stack: an option change plus campaign-looking junk on the live object.
local stackRef=ref({["Current FOV"]=105,["Current Master Volume"]=1,["Found Log 01?"]=true})
gi["Save Game Ref"]=stackRef
local wrap={get=function() return stackPawn end}
hooks[tickKey]({get=function() return campaign end},param(0.016))
check("other pawns never tick",#ticks==0)
hooks[tickKey](wrap,param(0.016))
hooks[tickKey](wrap,param(0.016))
check("quit leaves the stack",api.phase()=="leaving" and #ticks==2)
hooks[tickKey](wrap,param(0.016))
check("no ticks while leaving",#ticks==2)
flush(1000)
check("travel back to the menu",consoles[#consoles]=="open /Game/CustomContent/Maps/MainMenuLevel")
check("option change written to the real slot",writes[#writes]=="save" and disk["Current FOV"]==105,writes[#writes])
check("run junk never reaches disk",disk["Found Log 01?"]==false)
check("clobbered save restored, then options saved",get(tmp.."SaveGames/save.sav")=="SETTINGS")
check("scratch slot removed",get(tmp.."SaveGames/MGOverdrive_Stack.sav")==nil)
check("run flags restored",gi["Need to Load Autosave Data?"]==false)
check("save ref reloaded from disk",gi["Save Game Ref"]==loaded and gi["Save Game Ref"]~=stackRef)
check("live ref keeps the option",loaded["Current FOV"]==105 and loaded["Found Log 01?"]==false)
local writesAfterRun=#writes
restart(actor("MainMenuLevel",14))
check("menu return disarms",api.phase()=="menu" and not require("guard").armed())
check("guard copy removed",get(tmp.."MGOverdrive-guard.sav")==nil)
check("menu restore keeps the saved options",get(tmp.."SaveGames/save.sav")=="SETTINGS" and #writes==writesAfterRun)
slot=param("save")
hooks["/Script/Engine.GameplayStatics:SaveGameToSlot"](nil,param(1),slot,param(0))
check("campaign saves pass when disarmed",slot.v=="save")
queue={}
api.enter() flush(1000) restart(actor("TestMap",13))
hooks[tickKey](wrap,param(0.016))
local n=0 for _ in pairs(tokens) do n=n+1 end
check("same pawn address, new run token",n==2)
-- The game's own Return to Menu ends a run too.
restart(actor("MainMenuLevel",15))
check("pause menu return disarms",api.phase()=="menu" and not require("guard").armed())
check("no option change, no write",#writes==writesAfterRun)
-- Exercise the three actual menu callbacks, including a return to the
-- course after an arena. Both native click events can fire in one frame.
do
    local rows={}
    local box=ref({AddChildToVerticalBox=function(_,w) rows[#rows+1]=w end,
        GetChildrenCount=function() return #rows end})
    local button=ref({GetParent=function() return box end,GetClass=function() return {} end})
    local menu=ref({Widget_MainSelection_160=button,IsInViewport=function() return true end,
        GetAddress=function() return 41 end})
    function FindFirstOf(cls)
        if cls=="BP_GameInstance_C" then return gi end
        if cls=="MainMenu_C" then return menu end
    end
    function FText(x) return str(x) end
    function sys:Create()
        local w=actor("MainMenuLevel",51+#rows)
        function w:GetParent() return box end
        local label={SetText=function(self,x) self.x=x end,GetText=function(self) return self.x end}
        w.Text_01,w.Text_02=label,label
        return w
    end
    restart(menuPawn)
    restart(menuPawn)
    check("one menu poll per session, on the game thread",#polls==1,#polls)
    polls[1]()
    check("public menu shows only The Scrape and its impervious version",#rows==2 and rows[1]["Main Menu Text"]:ToString()=="Overdrive The Scrape" and rows[2]["Main Menu Text"]:ToString()=="Overdrive The Scrape (Impervious)")
    local click=hooks["/Game/CustomContent/Player/UI/Widget_MainSelection.Widget_MainSelection_C:Call Button Click"]
    queue={}
    click(param(rows[1]))
    click(param(rows[1]))
    flush(1000)
    restart(campaign)
    hooks[tickKey](param(campaign),param(0.016))
    check("The Scrape row routes to colossus",api.phase()=="playing" and selectedLayout==require("colossus"))
    restart(menuPawn) polls[1]()
    check("return from The Scrape",#rows==2 and not require("guard").armed())
    queue={}
    click(param(rows[2]))
    flush(1000)
    restart(campaign)
    hooks[tickKey](param(campaign),param(0.016))
    check("impervious row routes to the impervious layout",api.phase()=="playing" and selectedLayout==require("scrape_impervious"))
    restart(menuPawn) polls[1]()
    check("return from impervious Scrape",#rows==2 and not require("guard").armed())
    -- MG_PLAYTEST=1 puts the playtest maps back on a fresh menu build.
    api.setPlaytest(true)
    rows={}
    menu=setmetatable({
        ["Is a Pause Menu?"]=false,IsInViewport=function() return true end,
        Widget_MainSelection_160=menu.Widget_MainSelection_160,
        GetAddress=function() return 43 end,
    },{__index=actor("MainMenuLevel",43)})
    restart(menuPawn) polls[1]()
    check("playtest menu adds three rows",#rows==5 and rows[1]["Main Menu Text"]:ToString()=="Overdrive The Stack" and rows[2]["Main Menu Text"]:ToString()=="Overdrive The Pit" and rows[3]["Main Menu Text"]:ToString()=="Overdrive The Breakwater" and rows[4]["Main Menu Text"]:ToString()=="Overdrive The Scrape" and rows[5]["Main Menu Text"]:ToString()=="Overdrive The Scrape (Impervious)")
    for _,i in ipairs({4,3,2,1}) do
        queue={}
        click(param(rows[i]))
        click(param(rows[i]))
        flush(1000)
        restart(i>=3 and campaign or stackPawn)
        hooks[tickKey](i>=3 and param(campaign) or wrap,param(0.016))
        local expected=i==4 and require("colossus") or i==3 and require("spillway") or i==2 and require("pit") or nil
        check("menu routes row "..i,api.phase()=="playing" and selectedLayout==expected)
        restart(menuPawn) polls[1]()
        check("return from row "..i,#rows==5 and not require("guard").armed())
    end
    -- Opting into legacy Dredger restores the 5th menu row on a fresh menu build.
    api.setLegacyDredger(true)
    rows={}
    menu=setmetatable({
        ["Is a Pause Menu?"]=false,IsInViewport=function() return true end,
        Widget_MainSelection_160=menu.Widget_MainSelection_160,
        GetAddress=function() return 42 end,
    },{__index=actor("MainMenuLevel",42)})
    restart(menuPawn) polls[1]()
    check("legacy Dredger opt-in restores the Dredger row",#rows==6 and rows[4]["Main Menu Text"]:ToString()=="Overdrive The Dredger" and rows[5]["Main Menu Text"]:ToString()=="Overdrive The Scrape")
    queue={}
    click(param(rows[4]))
    flush(1000)
    restart(campaign)
    hooks[tickKey](param(campaign),param(0.016))
    check("legacy Dredger row routes to dredger",api.phase()=="playing" and selectedLayout==require("dredger"))
    restart(menuPawn) polls[1]()
    api.setLegacyDredger(false)
end
-- A crash leaves a copy; never overwrite a possibly newer save at startup.
put(tmp.."MGOverdrive-guard.sav","OLDER")
put(tmp.."SaveGames/save.sav","NEWER")
require("guard").startup(tmp)
check("startup keeps the newer save",get(tmp.."SaveGames/save.sav")=="NEWER" and get(tmp.."MGOverdrive-guard.sav")==nil)
local owner={actor=enemy}
enemy["Is Dead?"]=false
function enemy:K2_GetActorLocation() return V(120,0,0) end
function E.resolve() return owner end
local kicks=0
pawn.CharacterMovement={SetMovementMode=function() kicks=kicks+1 end}
pawn.CapsuleComponent={IgnoreActorWhenMoving=function() end,GetScaledCapsuleHalfHeight=function() return 100 end}
W.fx=function() end
W.sound=function() end
W.line=function() end
-- A complete windup/throw can fit inside two slow frames. Sample the
-- same instants at several render rates, including a mid-flight abort.
do
    local A=require("arm")
    local function run(fps,duration,abort)
        local state
        for i=0,math.floor(duration*fps+0.5) do
            local age=i/fps
            local released=abort and age>=abort and age-abort or nil
            local phase,t=A.grapplePhase(age,0.12,released)
            state=A._simulate(phase,t,1/fps,state,{age=age,flight=0.12,released=released,
                tension=0.75,swing=true,reel=0.8,stroke=math.max(0,age-0.25)*1.6})
        end
        return state
    end
    for _,fps in ipairs({30,60,120}) do
        local cock=run(fps,1/30)
        local reach=run(fps,0.1)
        check("draw and extend at "..fps,cock.pos[1]<-4 and reach.pos[1]>10,cock.pos[1].." "..reach.pos[1])
        check("open through launch at "..fps,reach.pos[8]<-8,reach.pos[8])
        check("close under load at "..fps,run(fps,1/3).pos[8]>16)
        check("abort fades fully at "..fps,run(fps,0.5,0.2).w<0.001)
        for _,t in ipairs({0.1,0.2,0.3,0.5,0.7}) do
            local a,b=run(fps,t),run(240,t)
            check("consistent wrist "..fps.." @"..t,near(a.pos[1],b.pos[1],0.65)
                and near(a.pos[7],b.pos[7],1.6) and near(a.pos[8],b.pos[8],1.6))
        end
    end
end
require("arm").pose=function() return zero end
do
    local aim=V(1,0,0)
    local state={time=0,prev={swing=true}}
    local wall=V(2100,0,1600)
    local function hit(_,_,finish)
        check("casts to full range",len(finish)==M.cfg.PULL_RANGE)
        return wall,zero,nil
    end
    E.resolve=function() end
    W.hit=hit
    G.cast(pawn,state,zero,aim)
    check("unmarked surface accepted",state.grip and state.grip.anchor==wall and not state.grip.enemy)
    W.hit=function() end
    state.time=5
    G.tick(pawn,state,1/60,zero,aim,V(0,1,0),zero,zero,zero,false)
    check("long swing stays connected",state.grip and state.grip.latched)
    W.hit=function() return V(600,0,400) end
    state.time=5.1
    G.tick(pawn,state,1/60,zero,aim,V(0,1,0),zero,zero,zero,false)
    check("a corner brushing past does not cut the line",state.grip.release==nil)
    state.time=5.3
    G.tick(pawn,state,1/60,zero,aim,V(0,1,0),zero,zero,zero,false)
    check("wall breaks line",state.grip.release~=nil)
    G.reset(pawn,state)
    W.hit=function() end
    G.cast(pawn,state,zero,aim)
    check("open air misses",not state.grip)
    local member=E.member
    E.member=function() return owner end
    W.hit=function() return V(400,0,0),zero,enemy end
    G.cast(pawn,state,zero,aim)
    check("dead pawn is not terrain",not state.grip)
    E.member=member
end
-- An anchor that leaps away was a reset. The same leap on a ship that is
-- shaking itself is the moment the line exists for.
do
    local aim=V(1,0,0)
    local at=V(1500,0,900)
    W.hit=function() return at,zero,nil end
    for _,roll in ipairs({0,6}) do
        local moved=V(1500,0,900)
        local state={time=0,prev={swing=true},course={machine={loco={shakeRoll=roll},mount=function()
            return function() return moved end end,tracked={}}}}
        G.cast(pawn,state,zero,aim)
        W.hit=function() end
        state.time=1
        G.tick(pawn,state,1/60,zero,aim,V(0,1,0),zero,zero,zero,false)
        moved=V(1500,90,900) -- 54 m/s for one frame
        state.time=1+1/60
        G.tick(pawn,state,1/60,zero,aim,V(0,1,0),zero,zero,zero,false)
        local let=not state.grip or state.grip.release~=nil
        if roll==0 then check("a leaping anchor drops the line",let) else check("the Shake never tears off your hook",not let) end
        G.reset(pawn,state)
        W.hit=function() return at,zero,nil end
    end
end
-- A fast approach should spool at the closing speed. Coasting on a
-- loose line must leave the character velocity alone, even on static walls.
do
    local aim,right=V(1,0,0),V(0,1,0)
    local state={time=0}
    W.hit=function() return V(4000,0,0),zero end
    G.cast(pawn,state,zero,aim)
    W.hit=function() end
    local g=state.grip
    local velocity=V(2550,0,0)
    state.time=0.6
    G.tick(pawn,state,1/60,zero,aim,right,zero,velocity,aim,false)
    check("winch follows fast approach",near(g.intake,2550,1))
    state.time=0.7
    g.rope=4600
    pawn.CharacterMovement.Velocity=velocity
    g.reel,g.hauling=0,false
    G.tick(pawn,state,1/60,zero,V(0,0,1),right,zero,velocity,zero,false)
    check("static slack coasts",g.reel==0 and not g.taut and len(M.sub(pawn.CharacterMovement.Velocity,velocity))<0.01)
    local axis=g.cross
    state.time=0.8
    G.tick(pawn,state,1/60,zero,aim,V(0,-1,0),zero,velocity,aim,false)
    check("hook does not flip with view",dot(axis,g.cross)>0.99)
    G.release(pawn,state)
    local shape=g.shape
    G.tick(pawn,state,1/60,zero,aim,right,zero,velocity,aim,false)
    check("release begins on existing curve",near(shape.sag,g.shape.sag,0.001)
        and near(shape.sweep,g.shape.sweep,0.001) and near(shape.wave,g.shape.wave,0.001))
    G.reset(pawn,state)
end
-- Moving contacts must never turn slack into a push or pay velocity twice.
do
    E.resolve=function() end
    local aim=V(0,0,1)
    local right=V(0,1,0)
    local function step(point,rope,velocity,look)
        local state={time=0}
        W.hit=function() return V(0,0,1500),zero end
        G.cast(pawn,state,zero,aim)
        W.hit=function() end
        state.time=1
        state.grip.mount=function() return point end
        state.grip.rope=rope
        if look then state.grip.reel,state.grip.hauling=0,false end
        pawn.CharacterMovement.Velocity=velocity
        G.tick(pawn,state,1/60,zero,look or aim,right,zero,velocity,zero,false)
        return state,pawn.CharacterMovement.Velocity
    end
    local state,vel=step(V(0,0,1250),1500,zero)
    check("fast plunge opens latch",state.grip.release and len(vel)==0)
    local free=V(0,0,-2000)
    state,vel=step(V(0,0,1540),2500,free,V(1,0,0))
    check("slack moving line preserves fall",len(diff(vel,free))<0.01)
    state,vel=step(V(0,0,1540),1500,zero)
    check("taut haul bounded",vel.Z>0 and len(vel)<=3600.01)
    G.release(pawn,state)
    check("release preserves impulse once",len(diff(pawn.CharacterMovement.Velocity,vel))<0.01)
end
-- What the hook does for you: near misses, edges, corners, and the leap.
do
    E.resolve=function() end
    local member=E.member
    E.member=function() end
    local aim,right=V(1,0,0),V(0,1,0)
    -- A box from x0 to x1, y +-400, up to z=top, over open air.
    local function box(x0,x1,top)
        return function(_,a,b)
            local d=M.sub(b,a)
            if math.abs(d.X)<1e-6 then
                if a.X>x0 and a.X<x1 and math.abs(a.Y)<400 and a.Z>top and b.Z<=top then return V(a.X,a.Y,top),V(0,0,1) end
                return
            end
            local u=(x0-a.X)/d.X
            if u<0 or u>1 then return end
            local y,z=a.Y+u*d.Y,a.Z+u*d.Z
            if math.abs(y)<400 and z<top then return V(x0,y,z),V(-1,0,0) end
        end
    end
    W.hit=box(2000,2600,-40)
    local state={time=0,flow={}}
    local found=G.find(pawn,state,zero,aim)
    check("a near miss still catches",found and found.assisted and found.anchor.Z<-40)
    check("the exact ray needs no help",not G.find(pawn,state,zero,(M.norm(V(1,0,-0.05)))).assisted)
    check("open sky is still a miss",not G.find(pawn,state,zero,V(0,0,1)))
    -- Hook the wall 100 under its top with forward held: end up over the edge.
    for _,held in ipairs({true,false}) do
        W.hit=box(2000,3200,700)
        state={time=0,flow={}}
        local pos,vel=V(),V()
        local move={SetMovementMode=function() end,Velocity=vel}
        local body={IsValid=pawn.IsValid,CharacterMovement=move,CapsuleComponent=pawn.CapsuleComponent}
        function body:K2_GetActorLocation() return pos end
        local look=M.norm(V(2000,0,540))
        G.cast(body,state,V(0,0,60),look)
        check("edge found above the hook",state.grip.ledge and near(state.grip.ledge,100,2) and state.grip.into.X==1)
        local let
        for i=1,240 do
            state.time=i/60
            local eye=M.add(pos,V(0,0,60))
            if state.grip and not state.grip.release then
                G.tick(body,state,1/60,eye,M.norm(M.sub(V(2000,0,600),eye)),right,pos,move.Velocity,held and aim or zero,false)
            elseif not let then let=true break end
            vel=move.Velocity
            vel.Z=vel.Z-1225/60
            if pos.X+vel.X/60>1960 and pos.Z-100<700 then vel.X=0 end
            pos=M.add(pos,M.scale(vel,1/60))
        end
        if held then
            check("forward carries you over the edge",let and pos.Z>800 and move.Velocity.X>=780 and move.Velocity.Z<=361,pos.Z)
        else
            check("without forward you hang there",not let and pos.Z<620 and len(move.Velocity)<400,pos.Z)
            local up=G.leap(body,state,pos,move.Velocity,aim)
            check("jump from the hang clears the edge",up.Z>850 and state.flow.over and near(state.flow.over.top,700,2),up.Z)
            check("jump keeps speed",G.leap(body,state,pos,V(0,1700,300),zero).Y==1700)
        end
    end
    -- Look rule, with room between start and stop so it never flickers.
    W.hit=function() return V(3000,0,0),V(-1,0,0) end
    state={time=0,flow={}}
    G.cast(pawn,state,zero,aim)
    W.hit=function() end
    local function sight(degrees,wish)
        state.time=state.time+0.2
        local a=math.rad(degrees)
        for _=1,20 do
            state.time=state.time+1/60
            pawn.CharacterMovement.Velocity=zero
            G.tick(pawn,state,1/60,zero,V(math.cos(a),math.sin(a),0),right,zero,zero,wish or zero,false)
        end
        return state.grip.reel
    end
    check("facing the hook hauls",sight(0)==1 and sight(30)==1)
    check("looking away swings",sight(60)<0.05)
    check("between the two it stays as it was",sight(32)<0.05 and sight(20)>0.95 and sight(32)>0.95)
    check("pull back lets line out",sight(0,V(-1,0,0))<0.05 and state.grip.pay>0.9)
    G.reset(pawn,state)
    -- A slab from x0 to x1 and z0 to z1. As in the engine, a trace that starts inside
    -- hits right there, facing back along the trace.
    local function slab(x0,x1,z0,z1)
        return function(_,a,b)
            local d=M.sub(b,a)
            if a.X>x0 and a.X<x1 and a.Z>z0 and a.Z<z1 then return V(a.X,a.Y,a.Z),(M.norm(M.scale(d,-1))) end
            local near,far,n=0,1
            for _,k in ipairs({"X","Z"}) do
                local lo,hi=k=="X" and x0 or z0,k=="X" and x1 or z1
                if math.abs(d[k])<1e-6 then if a[k]<=lo or a[k]>=hi then return end
                else
                    local u,w=(lo-a[k])/d[k],(hi-a[k])/d[k]
                    if u>w then u,w=w,u end
                    if u>near then near=u n=k=="X" and V(d.X>0 and -1 or 1,0,0) or V(0,0,d.Z>0 and -1 or 1) end
                    far=math.min(far,w)
                end
            end
            if near>far or not n then return end
            return M.add(a,M.scale(d,near)),n
        end
    end
    W.hit=slab(1700,3000,950,1050)
    local function under(x)
        state={time=0,flow={}}
        G.cast(pawn,state,zero,(M.norm(V(x,0,950))))
        return state.grip
    end
    local rim=under(1780)
    check("just under a rim catches the rim",near(rim.anchor.X,1700,1) and rim.into and rim.into.X==1 and near(rim.ledge,76,2))
    local deep=under(2100)
    check("deep under a slab stays put",near(deep.anchor.Z,950,1) and near(deep.anchor.X,2100,1) and not deep.ledge)
    -- A deck hooked from its own height: land on it, never against its side.
    W.hit=slab(1700,3000,-100,0)
    state={time=0,flow={}}
    do
        local pos,vel=V(0,0,150),V()
        local body={IsValid=pawn.IsValid,CapsuleComponent=pawn.CapsuleComponent,CharacterMovement={SetMovementMode=function() end,Velocity=vel}}
        function body:K2_GetActorLocation() return pos end
        G.cast(body,state,V(0,0,210),(M.norm(V(2000,0,-215))))
        check("the deck top is hooked",state.grip.floor and near(state.grip.anchor.Z,0,1))
        local low,let=1e9
        for i=1,180 do
            state.time=i/60
            local eye=M.add(pos,V(0,0,60))
            if not state.grip or state.grip.release then let=true break end
            G.tick(body,state,1/60,eye,(M.norm(M.sub(state.grip.anchor,eye))),right,pos,body.CharacterMovement.Velocity,aim,false)
            vel=body.CharacterMovement.Velocity
            vel.Z=vel.Z-1225/60
            pos=M.add(pos,M.scale(vel,1/60))
            if pos.X>1660 then low=math.min(low,pos.Z) end
        end
        check("the haul comes in over the deck",let and low>100,low)
        check("it lands you there, not past it",M.hlen(vel)<1800 and M.hlen(vel)>1200,M.hlen(vel))
    end
    G.reset(pawn,state)
    E.member=member
end
for _,scenario in ipairs({"hold","early","ceiling","dead","cover"}) do
    local state={time=0}
    E.resolve=function() return owner end
    W.hit=function() return V(300,0,0),zero,enemy end
    G.cast(pawn,state,zero,V(1,0,0))
    if scenario=="early" then G.release(pawn,state) end
    if scenario=="dead" then E.resolve=function() end end
    W.hit=function(_,a,b)
        if scenario=="cover" or (scenario=="ceiling" and b.Z>200) then return V(20,0,0) end
    end
    local before=kicks
    for i=1,36 do
        state.time=i/60
        G.tick(pawn,state,1/60,zero,V(1,0,0),V(0,1,0),zero,zero,zero,false)
    end
    check("single contact "..scenario,kicks-before==(scenario=="hold" and 1 or 0))
    check("release clears "..scenario,not state.grip)
end
-- Water surface filtering and swimming grapple breach.
do
    E.resolve=function() end
    local waterActor={IsValid=function() return true end,GetFullName=function() return "StaticMeshActor /Game/CustomContent/Maps/Sublevel_02.SM_WaterPlane_Sublevel02" end}
    local rockActor={IsValid=function() return true end,GetFullName=function() return "StaticMeshActor /Game/CustomContent/Maps/Sublevel_02.SM_Cliff_01" end}
    check("water surface detected",G.isWaterSurface(waterActor,nil) and not G.isWaterSurface(rockActor,nil))
    check("swimming detection covers mode 4 and bp flag",
        G.isSwimming({CharacterMovement={MovementMode=4}})
        and G.isSwimming({CharacterMovement={MovementMode=5},["Is Player Swimming?"]=true})
        and not G.isSwimming({CharacterMovement={MovementMode=5},["Is Player Swimming?"]=false})
        and not G.isSwimming({CharacterMovement={MovementMode=3}}))
    local state={time=0}
    local hits=0
    W.hit=function(_,a,b,ign,ignored)
        hits=hits+1
        if ignored and #ignored>=2 then return V(0,0,1600),V(0,0,-1),rockActor,nil end
        return V(0,0,180),V(0,0,1),waterActor,nil
    end
    G.cast(pawn,state,zero,V(0,0,1))
    check("cast traces through water plane",state.grip and state.grip.anchor.Z==1600 and hits==2)
    -- Obstruction trace through water plane must not release the grapple.
    local stopCount,setMode,splashCount,vfxCount=0,nil,0,0
    local oldFxAt,oldVfx=W.fxAt,W.vfx
    W.fxAt=function(_,key) if key=="waterSplash" then splashCount=splashCount+1 end end
    W.vfx=function(_,key) if key=="steam" then vfxCount=vfxCount+1 end end
    local swimPawn={
        IsValid=function() return true end,
        CharacterMovement={MovementMode=5,Velocity=zero,SetMovementMode=function(self,m) setMode=m self.MovementMode=m end},
        ["Is Player Swimming?"]=true,
        ["Can Player Swim in Current Water Volume?"]=true,
        ["Stop Swimming"]=function(self) stopCount=stopCount+1 self["Is Player Swimming?"]=false end,
        CapsuleComponent=pawn.CapsuleComponent,
    }
    W.hit=function(_,a,b,ign,ignored)
        if ignored and #ignored>=2 then return nil end
        return V(0,0,120),V(0,0,1),waterActor,nil
    end
    state.grip.player=swimPawn
    state.time=0.5
    G.tick(swimPawn,state,1/60,zero,V(0,0,1),V(0,1,0),zero,zero,zero,false)
    check("water plane does not obstruct grapple",state.grip and not state.grip.release)
    check("grapple exits swimming cleanly",stopCount==1 and setMode==3 and not swimPawn["Is Player Swimming?"]
        and not swimPawn["Can Player Swim in Current Water Volume?"] and state.swimRestore)
    check("grapple water breach lifts and triggers fx",
        swimPawn.CharacterMovement.Velocity.Z>=380 and (state.waterBreachUntil or 0)>state.time
        and splashCount==1 and vfxCount==1)
    G.restoreWater(swimPawn,state)
    check("restoreWater re-enables swimming",swimPawn["Can Player Swim in Current Water Volume?"]==true and not state.swimRestore)
    W.fxAt,W.vfx=oldFxAt,oldVfx
end
-- The crosshair tint. The widget outlives the run, so it must go back as it was.
do
    local HUD=require("hud")
    local yes=function() return true end
    local tint={R=0.9,G=0.8,B=0.7,A=1}
    local image={IsValid=yes,Brush={TintColor={SpecifiedColor=tint}}}
    function image:SetBrushTintColor(c) self.Brush.TintColor=c end
    local function shown() return image.Brush.TintColor.SpecifiedColor end
    local state={hudWidget={IsValid=yes,Crosshair_Pistol_Outer=image}}
    HUD.aim(state,true)
    check("crosshair lights up in reach",shown().R==HUD.READY.R and shown().G==HUD.READY.G)
    HUD.aim(state,false)
    check("crosshair goes back out of reach",shown().R==0.9 and shown().B==0.7)
    HUD.aim(state,true)
    HUD.reset(state)
    check("crosshair is restored when the run ends",shown().R==0.9 and shown().G==0.8 and shown().B==0.7)
end
print(string.format("%d passed, %d failed", pass, fail))
return fail
