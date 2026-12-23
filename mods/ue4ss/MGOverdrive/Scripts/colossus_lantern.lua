-- The Scrape: the Harbor Lantern. The lamp on top of the Crown is the ship's one gaze.
-- It never hurts anybody. It finds you, and the guns do the rest (colossus_hazards.lua).
--   sweep   the beam walks the bay, or searches the place where it last had you.
--           A clear line to you pulls it round
--   hold    it has you. The light goes hard and white and keeps up with any flier.
--           Only the ship's own steel between you and it breaks the hold
--   dark    shoot the lens and the ship is blind until it strikes again
-- In Act 3 it has nothing left to reach you with, so it stares until you burn (hq/plans/act3.md):
--   stare   a hold turns into this. The iris opens, the beam narrows on you and goes red-hot.
--           Steel in between spoils it, and an open iris is the one time the lens can be hurt
--   lance   the burn. It strikes beside you and comes after you, slower than anybody on the hook
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Lantern={}
Lantern.OFF=v(-920,-20,14860)
Lantern.HP=120
Lantern.POOL=900        -- radius of the light
Lantern.CATCH=0.45      -- continuous light before it has you
Lantern.MEMORY=1.5      -- it keeps you this long without a clear line: a leg or a rib going by
                        -- does not lose it, staying behind steel does
Lantern.LOOK=0.17       -- seconds between rays, so at most six a second
Lantern.SEEK=10000      -- cm/s of the pool while it swings round to you
Lantern.CHASE=10        -- hold: how hard the pool is tied to you. 24 m/s trails it by 2.4 m
Lantern.SEARCH=3.5      -- seconds spent looking where it lost you
Lantern.TURN=9          -- degrees a second on patrol
Lantern.DARK=16
Lantern.REST=3.5
Lantern.RANGE=36000
-- The lamp stands on the Crown, and the eaves under it hide the decks and the legs. Its own
-- house never shades it: a line of sight starts where it has left the Crown behind.
-- Everything further out does: hull, bell towers, arches, legs, rock.
Lantern.CROWN=3000

-- Act 3.
Lantern.FIRST=1.2       -- seconds of hold before it stares
Lantern.PAUSE=2.6       -- and between a lance and the next stare. One shell goes in here
Lantern.CHARGE=2.2      -- the stare, and the whole of the warning
Lantern.CHARGE_ANGRY=1.7
Lantern.LANCE=1.2       -- seconds it burns
Lantern.SPOIL=.35       -- this long behind steel and the charge is lost. Two rays, so a cable never does it
Lantern.TRAIL=900       -- the beam hangs this far behind you when it strikes, so turning late still works
Lantern.PURSUIT=1500    -- cm/s across the beam. Drifting is slower than this, the hook is faster
Lantern.BURN=280        -- radius of the burning beam: what is drawn is what hurts
Lantern.DAMAGE=45
Lantern.SOFT=.80        -- how much of the glare is gone while the iris is open
Lantern.MEND=4          -- health a second the lens wins back while the iris is shut
Lantern.IRIS=2.2        -- openings a second
Lantern.AIM=650         -- a shot this close to the middle of the lamp counts
Lantern.GLASS={v(6.2,6.2,8.2),v(13,13,13)}   -- the hidden catch volume, and its size in Act 3

-- Cold light is looking for you. Warm light is what hurts.
local PATROL={.60,.72,.92}
local HARD={.92,.97,1.0}
local RED={1.45,.017,.0145}      -- times 4.1 at full power: shade 6,.07,.06, the red of every attack

local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
-- Between two acts it looks for nobody.
local function alive(m) return m.stage=="hunt" and not m.impervious and not m.wake and not (m.hunt and m.hunt.phase=="turn") end

-- The fight of Act 3 is on.
local function third(m)
    local h=m.hunt
    return h~=nil and h.act==3 and h.phase=="hunt3"
end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end

function Lantern.build(m,p,keep)
    local la={phase="sweep",yaw=70,age=0,hp=Lantern.HP,maxHp=Lantern.HP,rest=4,lit=0,caught=0,iris=0,charge=0}
    m.lantern=la
    require("colossus_hazards").arm(m)
    if not m.lens then return la end
    la.beam=Fx.make(m,"Beam",{parent=false,set={R0=230,Ref=520,Haze=.000010}})
    local spot=W.spot(p,m:getDeckPoint(Lantern.OFF),{},{R=.80,G=.90,B=1,A=1},60000,0,4,2.6)
    if W.valid(spot) then
        m.fxActors=m.fxActors or {}
        m.fxActors[#m.fxActors+1]=spot
        la.spot=spot
        local c=spot.SpotLightComponent
        if W.valid(c) then
            if c.SetIntensityUnits then c:SetIntensityUnits(1) end
            if c.SetVolumetricScatteringIntensity then c:SetVolumetricScatteringIntensity(0) end
        end
    end
    -- One hidden catch volume the size of the lamp house glass.
    local hp,hr=m:getHullFrame()
    local target=keep(W.box(p,L.localToWorld(Lantern.OFF,hp,hr),v(620,620,820),"iron",true,true,hr))
    if W.valid(target) then
        target:SetActorHiddenInGame(true)
        target:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        m:registerActor(target,"lantern",true,Lantern.OFF)
        la.info=m.tracked[target:GetAddress()]
        la.info.kind="lantern"
        la.info.hp,la.info.maxHp=Lantern.HP,Lantern.HP
        la.target=target
        m:alias(m.lens,function() return true end,function() return target end)
        -- The belfry stands round the lamp like a cage, and from the water its stone is in the way of
        -- nearly every shot. In Act 3 the lamp sees past its own crown, so a shot aimed true at it does too.
        local cage=m.zone4 and m.zone4.spire
        if W.valid(cage) then
            local z=require("colossus_zone4")
            local foot=v(z.SUMMIT.x,z.SUMMIT.y,z.SUMMIT_Z)
            m:alias(cage,function(q) return Lantern.aimed(m,add(q,foot)) end,function() return target end)
            local list=m.aliases and m.aliases[cage:GetAddress()]
            if list then table.insert(list,1,table.remove(list)) end      -- before the bell in the same casting
        end
    end
    return la
end

-- Was the shot that struck the crown at this hull point on its way to the lamp?
function Lantern.aimed(m,q)
    local la=m.lantern
    if not la or not la.big or la.phase=="dark" or not la.viewer then return false end
    local dx,dy=q.X-Lantern.OFF.X,q.Y-Lantern.OFF.Y
    if dx*dx+dy*dy>Lantern.CROWN^2 then return false end
    local eye=la.viewer
    local cam=la.p and la.p.Controller and la.p.Controller.PlayerCameraManager
    if W.valid(cam) and cam.GetCameraLocation then eye=cam:GetCameraLocation() end
    local dir=unit(add(m:getDeckPoint(q),eye,-1))
    local d=add(m:getDeckPoint(Lantern.OFF),eye,-1)
    local along=dot(d,dir)
    return along>0 and len(add(d,dir,-along))<Lantern.AIM
end

-- The guns ask this and nothing else.
function Lantern.holds(m)
    local la=m.lantern
    return la~=nil and (la.phase=="hold" or la.phase=="stare")
end
-- Would something landing in sec seconds fall into the lance?
function Lantern.crowds(m,sec)
    local la=m.lantern
    return la~=nil and (la.phase=="lance" or la.phase=="stare" and la.span-la.age<sec+.4)
end
-- May a shot hurt the lens now?
function Lantern.open(m)
    local la=m.lantern
    if not la then return false end
    if m.hunt and m.hunt.act==3 and not m.hunt.all then return third(m) and la.phase~="dark" and la.iris>.5 end
    return true
end
-- Seconds until the ship sees again. Only in the fight of Act 3, and not once it is out for good.
function Lantern.blind(m)
    local la=m.lantern
    if not la or la.out or la.phase~="dark" or not third(m) then return nil end
    return math.max(0,Lantern.DARK-la.age)
end

-- The charge or the burn is over, whatever ended it.
local function calm(la,wait)
    if la.tell and not la.tell.landed then la.tell.over=true end
    la.tell,la.rel,la.burnLen,la.hid=nil,nil,nil,0
    la.wait=wait
end

-- Anything that interrupts the ship shakes the beam off.
function Lantern.cancel(m)
    local la=m.lantern
    if not la or la.phase=="dark" then return end
    if la.phase~="sweep" then la.phase,la.age="sweep",0 end
    calm(la,Lantern.FIRST)
    la.charge=0
    la.rest=math.max(la.rest,Lantern.REST)
    la.caught,la.search=0,nil
end

function Lantern.reset(m)
    local la=m.lantern
    if not la then return end
    la.phase,la.age,la.rest,la.yaw,la.lit,la.caught="sweep",0,4,70,1,0
    la.at,la.reach,la.search,la.seen,la.lookAt,la.clear,la.jolt=nil,nil,nil,nil,nil,nil,nil
    if m.fresh then la.lit=0 end
    if m.stats then m.stats.stares,m.stats.lances=0,0 end
    calm(la,Lantern.FIRST)
    la.iris,la.charge,la.struck,la.out,la.act=0,0,false,nil,nil
    la.aim,la.back,la.last,la.viewer,la.ringAt,la.touchAt=nil,nil,nil,nil,nil,nil
    local k=(m.config and m.config.hpScale) or 1
    la.maxHp=math.floor(Lantern.HP*k+.5)
    la.hp=la.maxHp
    if la.info then la.info.hp,la.info.maxHp=la.hp,la.maxHp end
end

function Lantern.clear(m) m.lantern=nil end

-- Shut iris: the shot rings off, and you hear that it did however far off you are.
function Lantern.ring(p,m,point)
    local la=m.lantern
    local now=m.time or 0
    if not la or la.phase=="dark" or now<(la.ringAt or 0) then return end
    la.ringAt=now+.1
    W.vfx(p,"sparks",point or m:getDeckPoint(Lantern.OFF),1.6)
    W.fx(p,"ring",.52,.42,"lantern_shut",.1)
    m:feedbackHit(p,point,"IRIS SHUT",nil,nil,false)
end

function Lantern.hit(p,m,damage,weapon,point,charge)
    local la=m.lantern
    if not la or la.phase=="dark" then return false end
    if not Lantern.open(m) then Lantern.ring(p,m,point) return false end
    la.hp=math.max(0,la.hp-damage)
    if la.info then la.info.hp=la.hp end
    local wp=point or m:getDeckPoint(Lantern.OFF)
    W.vfx(p,"sparks",wp,2.4)
    W.fxAt(p,"ring",wp,.8,.8,"lantern_hit")
    la.jolt=1
    m:feedbackHit(p,wp,"HARBOR LANTERN",la.hp,la.maxHp,la.hp==0)
    if la.hp==0 then
        Lantern.cancel(m)
        la.phase,la.age="dark",0
        W.vfx(p,"mechBoom",wp,3)
        W.vfx(p,"sparks",add(wp,v(0,0,-200)),4)
        W.fxAt(p,"gear",wp,.6,.9,"lantern_out")
        W.fxAt(p,"mechDamage",wp,.6,.9,"lantern_break")
        Life.scare(m,1)
        if m.stats then m.stats.lanternBroken=(m.stats.lanternBroken or 0)+1 end
        if m.rewardSiphon then m:rewardSiphon(p,20,"lantern") end
        m:announce(third(m) and "IT IS BLIND — CLIMB ITS BACK" or "LANTERN OUT — THE GUNS ARE BLIND. MOVE.",3)
    end
    return weapon=="coil" and (charge or 0)>=.45
end

-- The wreck's fires and falling plates still call this. Threat.hit only works while the
-- hunt is on, so what burns you after it is taken off here.
function Lantern.hurt(p,m,pos,source,amount,impulse)
    if m.stage=="hunt" then return Threat.hit(p,m,pos,{kind="wreck",damage=amount,source=source,impulse=impulse}) end
    local tools=p and p.BP_PlayerTools
    if m.impervious or not tools or (tools["Current Player Health"] or 0)<=0 then return false end
    local dmg=amount*(m.damageTakenMult or 1)
    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-dmg)
    if m.stats then m.stats.damageTaken=(m.stats.damageTaken or 0)+dmg end
    if tools["Play Damage Visual Effects"] then pcall(tools["Play Damage Visual Effects"],tools,pos,source,1) end
    if p.CharacterMovement then p.CharacterMovement:SetMovementMode(3,0) p.CharacterMovement.Velocity=impulse end
    return true
end

-- True while pos stands in the light cone. The same number draws the pool.
function Lantern.inside(from,at,pool,pos)
    local axis=add(at,from,-1)
    local reach=len(axis)
    if reach<1 then return false end
    local n=unit(axis)
    local d=add(pos,from,-1)
    local a=d.X*n.X+d.Y*n.Y+d.Z*n.Z
    if a<=0 or a>reach*1.12 then return false end
    return len(add(d,n,-a))<pool*a/reach
end

-- Where the line of sight to pos starts.
function Lantern.eye(from,pos)
    local d=add(pos,from,-1)
    local flat=math.sqrt(d.X^2+d.Y^2)
    if flat>Lantern.CROWN+200 then return add(from,d,Lantern.CROWN/flat) end
    local n=len(d)
    return add(from,d,math.min(1,1300/math.max(1,n)))
end

local function sees(m,p,la,from,pos)
    local now=m.time or 0
    if now>=(la.lookAt or 0) then
        la.lookAt=now+(la.phase=="lance" and .08 or Lantern.LOOK)
        la.clear=not W.hit(p,Lantern.eye(from,pos),add(pos,v(0,0,40)),nil,{p,la.target,m.lens})
    end
    return la.clear
end

-- The point where the beam passes the player: on the plane through pos, square to the line of sight.
local function pass(from,at,pos,n)
    local d=add(at,from,-1)
    local along=dot(d,n)
    if along<len(d)*.3 then return W.copy(pos) end
    return add(from,d,dot(add(pos,from,-1),n)/along)
end
-- Which side of you the beam hangs on: behind your course across it. Hanging still, below you.
local function behind(m,la,n,dt)
    local vel=Threat.velocity(m)
    local a=add(vel,n,-dot(vel,n))
    local want
    if len(a)>300 then want=unit(v(-a.X,-a.Y,-a.Z))
    elseif la.back then want=la.back
    else want=add(v(0,0,-1),n,n.Z) want=len(want)>.05 and unit(want) or v(1,0,0) end
    local b=la.back and add(la.back,add(want,la.back,-1),1-math.exp(-dt*12)) or want
    b=add(b,n,-dot(b,n))
    la.want=want
    la.back=len(b)>.2 and unit(b) or want
    return la.back
end

local function stare(m,p,la)
    local span=m.hunt.angry and Lantern.CHARGE_ANGRY or Lantern.CHARGE
    la.phase,la.age,la.span,la.charge,la.hid,la.struck,la.back,la.last="stare",0,span,0,0,false,nil,nil
    la.tell=Threat.warn(m,{kind="lance",answer="fast",lands=span,radius=Lantern.BURN,power=1,
        at=function() return la.aim or la.at end})
    W.fxAt(p,"heavyDoor",la.from,1.5,.8,"lantern_iris")
    if m.stats then m.stats.stares=(m.stats.stares or 0)+1 end
end
local function spoil(p,la,now)
    la.phase,la.age,la.charge,la.seen="hold",0,0,now-la.hid
    calm(la,Lantern.FIRST)
    W.fxAt(p,"hiss",la.from,.7,.8,"lantern_spoilt")
end

-- One frame of Act 3's charge or burn. The beam is la.from to la.at.
local function burn(m,p,la,pos,dt,see)
    local from=la.from
    local n=unit(add(pos,from,-1))
    local now=m.time or 0
    if la.phase=="stare" then
        la.charge=math.min(1,la.age/la.span)
        local goal=add(pos,behind(m,la,n,dt),Lantern.TRAIL*la.charge)
        la.at=add(la.at,add(goal,la.at,-1),1-math.exp(-dt*Lantern.CHASE))
        la.aim=la.at
        la.hid=see and 0 or la.hid+dt
        if la.hid>=Lantern.SPOIL then spoil(p,la,now) return end
        if la.age<la.span then return end
        -- However you turned in the last moment, it never strikes on top of you.
        local at=pass(from,la.at,pos,n)
        local gap=add(at,pos,-1)
        -- And never ahead of you, where you are only just going.
        if dot(gap,la.want)<len(gap)*.3 then gap=la.want end
        la.at=len(gap)<Lantern.TRAIL and add(pos,unit(gap),Lantern.TRAIL) or at
        la.phase,la.age,la.charge,la.rel,la.traceAt="lance",0,1,nil,0
        Threat.land(la.tell,false)
        W.fxAt(p,"explosion",from,1.5,1,"lance_fire")
        W.fxAt(p,"metalScreech",pos,.62,.8,"lance_burn")
        if m.stats then m.stats.lances=(m.stats.lances or 0)+1 end
    end
    if see then la.last=W.copy(pos) end
    local to=la.last or pos
    local at=pass(from,la.at,to,unit(add(to,from,-1)))
    local d=add(to,at,-1)
    local far=len(d)
    la.at=far>1 and add(at,d,math.min(1,Lantern.PURSUIT*dt/far)) or at
    -- Closest it came to you during this frame, so a slow frame cannot jump over you.
    local rel=add(pos,pass(from,la.at,pos,n),-1)
    local old=la.rel or rel
    la.rel=rel
    local s=add(rel,old,-1)
    local ss=dot(s,s)
    local u=ss>1 and clamp(-dot(old,s)/ss,0,1) or 1
    if not la.struck and len(add(old,s,u))<Lantern.BURN and now>=(la.touchAt or 0) then
        la.touchAt=now+.05
        if not W.hit(p,Lantern.eye(from,pos),add(pos,v(0,0,40)),nil,{p,la.target,m.lens}) then
            local vel=Threat.velocity(m)
            local out=len(rel)>20 and unit(rel) or v(0,0,1)
            la.struck=Threat.hit(p,m,pos,{kind="lance",damage=Lantern.DAMAGE,source=from,
                impulse=v(vel.X*.35+out.X*800,vel.Y*.35+out.Y*800,vel.Z*.2+out.Z*400+350)})
            if la.struck then
                la.tell.hit=true
                W.vfx(p,"sparks",add(pos,out,-250),2.4)
                W.fxAt(p,"hiss",pos,.6,1,"lance_hit")
            end
        end
    end
    -- Where it burns: the first steel, or the sea.
    local dir=unit(add(la.at,from,-1))
    if now>=la.traceAt then
        la.traceAt=now+.07
        local sea=seaZ(m)
        local reach=dir.Z<-.02 and math.min(60000,(from.Z-sea)/-dir.Z) or 30000
        local start=Lantern.eye(from,add(from,dir,reach))
        local hit=W.hit(p,start,add(from,dir,reach),nil,{p,la.target,m.lens})
        la.burnLen=hit and len(add(hit,from,-1)) or reach
        la.sparkN=(la.sparkN or 0)+1
        if la.sparkN%2==0 then W.vfx(p,hit and "sparks" or "steam",add(from,dir,la.burnLen-60),2.6) end
    end
    la.aim=add(from,dir,la.burnLen)
    if la.age>=Lantern.LANCE then
        la.phase,la.age,la.seen,la.last="hold",0,now,nil
        la.at=pass(from,la.at,pos,n)
        calm(la,Lantern.PAUSE)
    end
end

-- What is different about the lamp from act to act.
local function turn(m,la)
    local h=m.hunt
    local act=h and h.act or 1
    if act~=la.act then
        la.act=act
        la.big=act==3
        if W.valid(la.target) and la.target.SetActorScale3D and la.sized~=la.big then
            la.target:SetActorScale3D(Lantern.GLASS[la.big and 2 or 1])
            la.sized=la.big
        end
        if act==3 then
            -- Every lamp on the ship has died. This one comes back.
            la.hp=la.maxHp
            if la.info then la.info.hp=la.hp end
            if la.phase=="dark" then la.age=math.max(la.age,Lantern.DARK-1.6) end
        end
    end
    if act==3 and not la.out and (h.phase=="won" or h.dead.lantern) then
        Lantern.cancel(m)
        la.phase,la.age,la.out,la.iris,la.charge="dark",0,true,0,0
    end
end

function Lantern.tick(m,p,pos,dt,runState)
    local la=m.lantern
    if not la or dt<=0 then return end
    local from=m:getDeckPoint(Lantern.OFF)
    la.from=from
    la.p,la.viewer=p,pos and add(pos,v(0,0,60))
    turn(m,la)
    local now=m.time or 0
    local sea=seaZ(m)
    local gone=m.lensHidden or m.stage=="escaped" or m.stage=="failed" or m.stage=="collapse"
    la.age=la.age+dt
    la.rest=math.max(0,la.rest-dt)
    if la.phase=="dark" then
        -- Dead for a while, then it stutters back on like any arc lamp.
        local left=Lantern.DARK-la.age
        la.lit=left<1.6 and (math.sin(m.time*31)*math.sin(m.time*17)>(left/1.6-.55) and .7 or 0) or math.max(0,.6-la.age*2.4)*(math.sin(m.time*60)>0 and 1 or 0)
        if la.out then la.lit=math.max(0,.6-la.age*.5)*(math.sin(m.time*60)>0 and 1 or 0)
        elseif left<=0 then
            la.phase,la.age,la.lit,la.rest="sweep",0,1,la.big and 1.5 or 3
            la.hp=la.maxHp
            if la.info then la.info.hp=la.hp end
            W.fxAt(p,"alarm",from,.6,.7,"lantern_relit")
        end
    else
        local asleep=m.wake and m.wake<4.6
        la.lit=la.lit+(((gone or asleep) and 0 or 1)-la.lit)*(1-math.exp(-dt*3))
    end
    local tools=p and p.BP_PlayerTools
    local prey=la.phase~="dark" and alive(m) and not gone and pos and la.rest<=0
        and (not tools or (tools["Current Player Health"] or 0)>0)
        and Hunt.has(m,"lantern") and len(add(pos,from,-1))<Lantern.RANGE
    local see=prey and sees(m,p,la,from,pos)

    -- Patrol: a slow circle, breathing in and out over the water.
    la.yaw=(la.yaw+dt*Lantern.TURN)%360
    local hull=m:getHullFrame()
    -- It walks the water at the range where it last had something to look at.
    local want=14500+5200*math.sin(m.time*.21)
    -- Act 3 begins: it turns to you, and only looks.
    local greet=la.big and m.hunt.phase=="turn" and pos and not m.wake
    if prey then want=clamp(math.sqrt((pos.X-hull.X)^2+(pos.Y-hull.Y)^2),8000,24000) end
    la.reach=la.reach and la.reach+(want-la.reach)*(1-math.exp(-dt*.35)) or want
    local a=math.rad(la.yaw)
    local goal=v(hull.X+la.reach*math.cos(a),hull.Y+la.reach*math.sin(a),sea)
    if la.search then
        -- It has just lost you, so it works over the place.
        la.search.left=la.search.left-dt
        local s=la.search
        goal=add(s.pos,v(1100*math.cos(now*2.1),1100*math.sin(now*1.7),500*math.sin(now*1.3)))
        if s.left<=0 then la.search=nil end
    end
    if greet then goal=pos end
    if not la.at then la.at=goal end
    local pool=Lantern.POOL
    if la.phase=="stare" or la.phase=="lance" then
        if prey and third(m) then burn(m,p,la,pos,dt,see)
        else
            la.phase,la.age,la.caught,la.charge="sweep",0,0,0
            calm(la,Lantern.FIRST)
        end
    elseif la.phase=="hold" then
        if see then
            la.at=add(la.at,add(pos,la.at,-1),1-math.exp(-dt*Lantern.CHASE))
            if Lantern.inside(from,la.at,pool,pos) then la.seen=now end
        end
        if not prey or now-la.seen>Lantern.MEMORY then
            la.search={pos=W.copy(la.at),left=Lantern.SEARCH}
            la.phase,la.age,la.caught="sweep",0,0
            W.fxAt(p,"gear",from,.8,.7,"lantern_lost")
        elseif third(m) then
            if see then la.wait=math.max(0,(la.wait or Lantern.FIRST)-dt) end
            if see and la.wait<=0 and require("colossus_boss").claim(m,"lance",la) then stare(m,p,la) end
        end
    else
        if see then goal=pos end
        local d=add(goal,la.at,-1)
        la.at=add(la.at,d,math.min(1,(greet and 5000 or Lantern.SEEK)*dt/math.max(1,len(d))))
        if see and la.phase=="sweep" and Lantern.inside(from,la.at,pool,pos) then
            la.caught=la.caught+dt
            if la.caught>=Lantern.CATCH then
                la.phase,la.age,la.seen,la.search="hold",0,now,nil
                la.wait=Lantern.FIRST
                W.fxAt(p,"mechTrack",from,.55,.95,"lantern_find")
                W.fxAt(p,"foghorn",from,1.12,.9,"lantern_horn")
                if m.stats then m.stats.lanternCaught=(m.stats.lanternCaught or 0)+1 end
                if not la.told then la.told=true m:announce("THE LANTERN HAS YOU — PUT THE SHIP BETWEEN YOU, OR SHOOT THE LENS",3.5) end
            end
        else la.caught=0 end
    end

    local open=la.phase=="stare" or la.phase=="lance"
    la.iris=clamp(la.iris+(open and dt or -dt)*Lantern.IRIS,0,1)
    if la.phase~="dark" and not open then la.charge=math.max(0,la.charge-dt*4) end
    if la.big and la.phase~="dark" and la.iris<=.5 and la.hp<la.maxHp then
        la.hp=math.min(la.maxHp,la.hp+Lantern.MEND*dt)
        if la.info then la.info.hp=la.hp end
    end

    -- Light: dim and cold on patrol, hard and white on you, red-hot and thin when it burns.
    local hot=la.phase=="lance" and 1 or (la.phase=="hold" or la.phase=="stare") and .85 or greet and .6 or la.caught>0 and .4 or 0
    la.hot=(la.hot or 0)+(hot-(la.hot or 0))*(1-math.exp(-dt*9))
    if la.jolt then la.jolt=la.jolt-dt*3 if la.jolt<=0 then la.jolt=nil end end
    local flick=la.jolt and (.35+.65*math.abs(math.sin(m.time*47))) or 1
    -- The silence as Act 3 begins: every lamp dies, and colossus_tells.lua says when this one strikes again.
    local eye=la.big and m.hunt.phase=="turn" and m.signal and m.signal.eye or 1
    local power=la.lit*flick*eye
    la.power=power
    local axis=add(la.at,from,-1)
    local dist=math.max(1,len(axis))
    local n=unit(axis)
    local rot={Pitch=math.deg(math.asin(clamp(n.Z,-1,1))),Yaw=math.deg(math.atan(n.Y,n.X)),Roll=0}
    la.dir=n
    local red=la.charge^1.5
    if la.charge>0 then
        pool=pool+(Lantern.BURN-pool)*la.charge
        if la.phase=="lance" then dist=la.burnLen or dist end
    end
    local tan=pool/dist
    if la.beam then
        la.beam:show(power>.02)
        if la.beam.on then
            local long=la.phase=="lance" and dist or dist*1.12
            la.beam:move(from,rot)
            -- Drawn 230 wider than the light. That margin goes as it narrows: a burn is as thin as it hurts.
            if la.charge>0 then
                local r=pool+230*(1-la.charge)
                tan=(r-230)/dist
            end
            local wide=(230+long*math.max(0,tan))*1.12/100
            if not la.wide or math.abs(la.wide-wide)>.02 or math.abs(la.long-long)>50 then
                la.wide,la.long=wide,long
                la.beam.actor:SetActorScale3D(v(long/100,wide,wide))
            end
            la.beam:set("Length",long) la.beam:set("Tan",tan)
            la.beam:vec("Axis",n.X,n.Y,n.Z)
            la.beam:vec("Drift",m.time*210,m.time*70,0)
            local g=power*(1.5+2.6*la.hot)
            -- In Act 3 you have to look into it. While it stares it leaves you the iris and the ship to see.
            if la.big and la.phase~="lance" then g=g*(1-Lantern.SOFT*math.max(la.phase=="hold" and .7 or 0,la.iris)) end
            local cr,cg,cb=PATROL[1]+(HARD[1]-PATROL[1])*la.hot,PATROL[2]+(HARD[2]-PATROL[2])*la.hot,PATROL[3]+(HARD[3]-PATROL[3])*la.hot
            if red>0 then cr,cg,cb=cr+(RED[1]-cr)*red,cg+(RED[2]-cg)*red,cb+(RED[3]-cb)*red end
            la.beam:vec("Col",g*cr,g*cg,g*cb)
        end
    end
    local c=la.spot and W.valid(la.spot) and la.spot.SpotLightComponent or nil
    if W.valid(c) then
        W.place(la.spot,from,rot)
        local cone=math.deg(math.atan(pool/dist))
        if not la.cone or math.abs(la.cone-cone)>.005 then
            la.cone=cone
            c:SetOuterConeAngle(math.max(1,cone))
            c:SetInnerConeAngle(math.max(.8,cone*.86))
        end
        -- Only as many colours as the eye can tell apart.
        local step=math.floor(red*12+.5)
        if step~=(la.step or 0) then
            la.step=step
            local k=step/12
            c:SetLightColor({R=.8+.2*k,G=.9-.84*k,B=1-.95*k,A=1},false)
        end
        c:SetIntensity(power*(5+13*la.hot)*(dist/100)^2)
    end
    if m.lensRot then
        local _,hr=m:getHullFrame()
        m.lensRot.Yaw=(rot.Yaw-hr.Yaw)%360
    end
end

return Lantern
