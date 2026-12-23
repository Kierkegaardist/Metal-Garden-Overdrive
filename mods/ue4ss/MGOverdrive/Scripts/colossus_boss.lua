-- Overdrive: The Colossus — Living Boss Director & Interactive Body Mechanics.
-- Turns the 200 m walking shipyard into an active, escalating 4-Act boss fight with
-- unmistakable 3D diegetic visual tells (readable even with HUD hidden):
--   1. Bow Harbor Eye (colossus_eye.lua): a lamp that focuses, boils a line across the route, then cuts it.
--   2. Keel Bell Toll: three hammer blows. On the third everything touching the ship is thrown off it, lines included.
--      Let go on the beat. It answers whoever stays on the ship too long, and it always rings the ship to its feet.
--   3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous billowing 3-fan exhaust plumes & warm turbine glow.
--   4. Swinging Bow Clamshell Grab: a worn pale collar on the swinging 42 m bow grapple mount (0 extra moving roots).
--   5. Kinetic Slingshot Boosts & Overheat Rage escalation across Acts I-IV.
local W=require("world")
local L=require("colossus_loco")
local Vents=require("colossus_vents")
local Hazards=require("colossus_hazards")
local Warden=require("colossus_warden")
local Eye=require("colossus_eye")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Boss={}

Boss.BOW_EYE_OFF=Eye.OFF
Boss.BOW_EYE_HP=Eye.HP
Boss.ACTOR_BUDGET=16
Boss.BEAT=0.8              -- rattle, lift, slam
Boss.TOLL=2.4              -- the third blow
Boss.GRACE=0.12            -- let go this much early or late and it still counts
Boss.TOUCH=7               -- seconds on the ship before it tolls at you
Boss.FORGET=0.08           -- of a second forgotten for each second off it: swinging from hook to hook is still riding it
Boss.REST=14               -- from one third blow to the next, at the very least
Boss.UPRIGHT=0.35          -- standing up, the third blow lands this long after the hull is level
Boss.TOLL_DAMAGE=18
Boss.TOLL_MORE=8           -- on top, for each one in a row you did not let go of
Boss.TOLL_MOST=34
Boss.OVERHEAD=4            -- longest the first deck toll waits for something above to hook
Boss.KEEL=v(0,0,-2900)
Boss.KEEL_WATTS=60000
Boss.SEAM=v(660,600,0)     -- hatch lattice, fixed to the hull
Boss.PIT_WATTS=42000       -- furnace light through an open hatch
Boss.PIT_REACH=1300
Boss.BOW_HOLD=3.6          -- the cut has cooled before anything else may start
Boss.FIRST_BOW_HOLD=5.0
Boss.LOOK_LIMIT=5.0        -- longest wait for a first Eye that never acquires
Boss.WARDEN_HOLD=2.0

local BELL_WARN_COL={R=1.0,G=0.45,B=0.13,A=1}
local BELL_TOLL_COL={R=1.0,G=0.66,B=0.32,A=1}
local STERN_GLOW_COL={R=1.0,G=0.42,B=0.08,A=1}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function enableCol(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function setLight(a,intensity,color)
    if not W.valid(a) then return end
    local c=a.PointLightComponent
    if not W.valid(c) then return end
    if c.SetIntensity then pcall(c.SetIntensity,c,intensity) end
    if color and c.SetLightColor then pcall(c.SetLightColor,c,color,false) end
end
local hush
local function clearSlot(slot)
    if not slot then return end
    for i=#slot,1,-1 do W.destroy(slot[i]) slot[i]=nil end
    if slot.rope then W.destroy(slot.rope) slot.rope=nil end
    if slot.actor then W.destroy(slot.actor) slot.actor=nil end
end


function Boss.build(m,p,fixed,linked,keep)
    local hp,hr=m:getHullFrame()
    local b={
        act=1,
        -- 1. Bow Harbor Eye state is seeded by Eye.build.
        eyeBlinded=false,
        eyePhase="idle",
        eyeAge=0,
        eyeCooldown=1.25,
        -- 2. Great Bell Toll deck-wide shockwave attack & contracting floor warning ring.
        bellPhase="idle",
        bellAge=0,
        bellBeat=0,
        bellSites={},
        bellSeams={},
        bellLips={},
        bellBlastAge=nil,
        -- 3. Stern Exhaust Turbine jetwash plumes & glow.
        sternFxAt=0,
        sternPlumeAt=0,
        -- 4. Overdrive damage window earned from skillful Bell Toll dodges.
        overdriveUntil=0,
        overdriveMult=1.35,
        -- 5. Swinging bow clamshell grab grapple mount + glowing lantern beacon.
        grabMount=nil,
        actorCount=0,
    }
    local function track(a)
        if keep and W.valid(a) then keep(a) end
        if W.valid(a) then b.actorCount=b.actorCount+1 end
        return a
    end
    Eye.build(m,p,b,fixed,track)

    -- Keel Great Bell resonance flare light (attached to hullRoot at keel bell hinge, 0 movers).
    local bellLightWp=L.localToWorld(Boss.KEEL,hp,hr)
    local bellLight=track(W.lamp(p,bellLightWp,BELL_WARN_COL,9600,0))
    if W.valid(bellLight) and m.hullRoot and bellLight.K2_AttachToActor then
        bellLight:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    b.bellLight=bellLight

    -- Stern Exhaust Turbine warm exhaust glow behind the 3 spinning stern fans (0 movers).
    local sternLightOff=v(-9850,0,-800)
    local sternLightWp=L.localToWorld(sternLightOff,hp,hr)
    local sternLight=track(W.lamp(p,sternLightWp,STERN_GLOW_COL,6200,26000))
    if W.valid(sternLight) and m.hullRoot and sternLight.K2_AttachToActor then
        sternLight:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    b.sternLight=sternLight

    -- Worn yellow collar on the dark block, riding the swinging
    -- 42 m bow grab (0 movers). The catch volume is the size of the band.
    if W.valid(m.grab) and linked then
        local grabPos=m.grab.K2_GetActorLocation and m.grab:K2_GetActorLocation() or m:getDeckPoint(v(12350,0,2830))
        local collar=linked(m.grab,grabPos,hr,v(0,0,-3400),v(760,760,300),"iron","grab_mount",nil,true)
        if W.valid(collar) then
            hide(collar,true)
            b.grabMount=collar
            b.actorCount=b.actorCount+1
        end
        for _,ring in ipairs({{v(752,752,120),"yellow"}}) do
            local band=linked(m.grab,grabPos,hr,v(0,0,-3400),ring[1],ring[2],nil,nil,true,"CatchBand")
            if W.valid(band) then
                b.grabBand=band
                b.actorCount=b.actorCount+1
            end
        end
    end
    m.boss=b
    return b
end

function Boss.reset(m)
    local b=m and m.boss
    if not b then return end
    b.act=1
    b.lastBroken=0
    b.recoverUntil=0
    b.reelUntil=0
    b.threat=nil
    b.waiting={}
    b.beat=0
    Eye.reset(m,b)
    hush(b)
    b.bellBlastAge=nil
    setLight(b.sternLight,26000,STERN_GLOW_COL)
    b.tolls=0
    b.bellAnchor=nil
    b.overheadAt=nil
    b.owed,b.rose=nil,nil
    b.struck,b.thrown,b.dodged,b.stuck=nil,nil,nil,0
    b.wardenHold=0
    b.bowHold=0
    b.bowTaught=false
    b.lookAt,b.lookFrom=nil,nil
    b.inBow=false
    b.sternFxAt=0
    b.sternPlumeAt=0
    b.overdriveUntil=0
    if m.stats then
        m.stats.bowEyeBlinded=false
        m.stats.bellDodges=0
        m.stats.bellTolls=0
        m.stats.sternLaunches=0
    end
end

function Boss.clear(m)
    local b=m and m.boss
    if not b then return end
    Eye.clear(b)
    clearSlot(b.bellSeams)
    clearSlot(b.bellLips)
    m.boss=nil
end

function Boss.overdriveMultiplier(m)
    local b=m and m.boss
    if b and (m.time or 0)<(b.overdriveUntil or 0) then
        return b.overdriveMult or 1.35
    end
    return 1.0
end

function Boss.hitBowEye(p,m,part,damage,weapon,point,charge)
    return Eye.hit(p,m,damage,weapon,point,charge)
end

-- One clock for the striker, the seams and the blow. Everything a toll
-- shows is a function of its age, so nothing can drift apart.
function Boss.toll(age)
    local t=math.max(0,math.min(Boss.TOLL,age))
    local function ease(x) x=math.max(0,math.min(1,x)) return x*x*(3-2*x) end
    local drop=math.max(0,(t-2.05)/(Boss.TOLL-2.05))
    local slam=math.max(0,math.min(1,(Boss.TOLL-t)/0.12))
    return {
        beat=math.min(3,1+math.floor(t/Boss.BEAT+1e-6)),
        pull=14*ease(t/2.05)*(1-drop*drop),                    -- striker, degrees
        lift=(10*ease((t-0.8)/0.35)+16*ease((t-1.6)/0.35))*slam, -- hatch, degrees
        rattle=t<Boss.BEAT and math.sin(t*46)*(0.4+0.6*t/Boss.BEAT) or 0,
        strike=t>=Boss.TOLL,
    }
end

-- What the keel hammer leaves for the lamps. Each blow drags the whole ship's
-- supply down, deeper than the last, so the count reaches you whichever way
-- you face. The strike kills it for a moment and it comes back too bright.
Boss.SETTLE=0.45
function Boss.sag(m)
    local b=m and m.boss
    if not b then return 1 end
    if b.bellPhase=="windup" then
        local t=math.min(b.bellAge,Boss.TOLL-1e-3)
        local n=math.floor(t/Boss.BEAT)
        return 1-(0.62+0.13*n)*math.exp(-math.max(0,t-n*Boss.BEAT-0.22)*6)
    end
    local s=b.bellBlastAge
    if not s then return 1 end
    return s<0.09 and 0.04 or 1+0.7*(1-math.min(1,s/Boss.SETTLE))
end

-- True from the first beat to the end of the strike.
function Boss.phrase(m)
    local b=m and m.boss
    return b~=nil and (b.bellPhase=="windup" or b.bellBlastAge~=nil)
end

local function hullPart(m,actor)
    local info=W.valid(actor) and actor.GetAddress and m.tracked[actor:GetAddress()]
    return info and (info.isHullChild or info.role=="hull") and info or nil
end

-- Is any part of this player on the ship? Boots on a deck, a leg, a landing or the
-- undercarriage, or a line hooked into any of it. The water and the cliffs are not the ship.
function Boss.touching(m,p,pos,ground)
    if not pos then return false end
    if m.hooked then
        -- The hook knows what it bit. Only what belongs to the ship has a mount.
        local g=m.lastRunState and m.lastRunState.grip
        if not g or g.mount then return true end
    end
    if not ground then return false end
    local cap=p and p.CapsuleComponent
    local h=cap and cap.GetScaledCapsuleHalfHeight and cap:GetScaledCapsuleHalfHeight() or 90
    local pt,_,actor=W.hit(p,pos,add(pos,v(0,0,-(h+90))))
    local info=pt and W.valid(actor) and actor.GetAddress and m.tracked[actor:GetAddress()]
    return info and not info.role:find("^grab_down") and true or false
end

-- The upper-deck surface somebody stands on, in hull space. Water, cliffs,
-- legs, hoists, the undercarriage and the boiler shafts all return nil.
function Boss.footing(m,p,pos)
    if not pos then return end
    local cap=p and p.CapsuleComponent
    local h=cap and cap.GetScaledCapsuleHalfHeight and cap:GetScaledCapsuleHalfHeight() or 90
    local pt,_,actor=W.hit(p,pos,add(pos,v(0,0,-(h+90))))
    local part=pt and hullPart(m,actor)
    if not part then return end
    local q=L.worldToLocal(pt,m:getHullFrame())
    if q.Z<-20 or math.abs(q.X)>8500 or math.abs(q.Y)>6800 then return end
    return add(q,v(0,0,4)),part.role
end

-- Something on the ship to hook, high in the current view. Four rays a call.
function Boss.overhead(m,p,pos,index)
    local cam=p.Controller and p.Controller.PlayerCameraManager
    local yaw=cam and cam.GetCameraRotation and cam:GetCameraRotation().Yaw or 0
    local eye=add(pos,v(0,0,60))
    for k=0,3 do
        local n=(index or 0)*4+k
        local a=math.rad(yaw+({0,-22,22,-40,40})[n%5+1])
        local e=math.rad(({38,52,28,66})[math.floor(n/5)%4+1])
        local dir=v(math.cos(a)*math.cos(e),math.sin(a)*math.cos(e),math.sin(e))
        local pt,_,actor=W.hit(p,eye,add(eye,dir,9000))
        if pt and pt.Z-pos.Z>450 and W.valid(actor) and m.tracked[actor:GetAddress()] then return W.copy(pt) end
    end
end

-- The seams belong to the ship. They sit on a lattice in hull space and stay
-- where they are for the whole phrase, whatever the player does.
local HATCH=v(150,300,9)
local function deckAt(m,p,x,y,z)
    local hp,hr=m:getHullFrame()
    local pt,_,actor=W.hit(p,L.localToWorld(v(x,y,z+230),hp,hr),L.localToWorld(v(x,y,z-60),hp,hr))
    if not pt or not hullPart(m,actor) then return end
    local q=L.worldToLocal(pt,hp,hr)
    return math.abs(q.Z-z)<14 and q or nil
end
-- The regular grid crosses the three steam doors on each quay. Set those
-- columns into the narrow land between doors before surveying the corners.
local function seamX(x,y,z)
    local side=y<0 and -1 or 1
    if math.abs(z-Vents.DECK)>20 or math.abs(y*side-Vents.Y)>Vents.SIZE.Y/2+160 then return x end
    for i,lid in ipairs(Vents.LIDS) do
        if math.abs(x*side-lid)<Vents.SIZE.X/2+85 then
            local nextLid=Vents.LIDS[i+1]
            return side*(nextLid and (lid+nextLid)/2 or lid+Vents.SIZE.X/2+110)
        end
    end
    return x
end
function Boss.survey(m,p,foot)
    local sites,near={},{}
    local ox=math.floor(foot.X/Boss.SEAM.X+0.5)
    local oy=math.floor(foot.Y/Boss.SEAM.Y+0.5)
    for i=-3,3 do for j=-2,2 do
        local x,y=(ox+i)*Boss.SEAM.X,(oy+j)*Boss.SEAM.Y
        x=seamX(x,y,foot.Z)
        near[#near+1]={x=x,y=y,i=ox+i,j=oy+j,d=(x-foot.X)^2+(y-foot.Y)^2}
    end end
    table.sort(near,function(a,c) return a.d<c.d end)
    local hatches=0
    for _,s in ipairs(near) do
        local q=deckAt(m,p,s.x,s.y,foot.Z-4)
        if q then
            -- Neighbours open opposite ways, so some gap always faces the player.
            local site={off=q,out=(s.i+s.j)%2==0 and 1 or -1}
            -- A hatch needs flat deck under every corner.
            if hatches<8 then
                local flat=true
                for _,c in ipairs({{-85,-160},{85,-160},{-85,160},{85,160}}) do
                    flat=flat and deckAt(m,p,s.x+c[1],s.y+c[2],foot.Z-4)~=nil
                end
                if flat then hatches=hatches+1 site.hatch=hatches end
            end
            sites[#sites+1]=site
        end
    end
    return sites
end

local function place(m,slot,i,p,pos,rot,size,mat)
    local a=slot[i]
    if not W.valid(a) then
        if mat=="deck" and m.lockPlate then
            slot[i]=m.spawnTransient("LockPlate",pos,rot,size,mat,false)
            return
        end
        if mat=="metalBlack" and m.pitGrate then
            slot[i]=m.spawnTransient("dressPit",pos,rot,size,mat,false)
            return
        end
        slot[i]=W.box(p,pos,size,mat,false,false,rot)
        if m.dressHatch then m.dressHatch(slot[i],mat) end
    elseif a.K2_SetActorLocationAndRotation then
        a:K2_SetActorLocationAndRotation(pos,rot,false,{},true)
    end
end
local function drawSeams(m,b,p,pose)
    local hp,hr=m:getHullFrame()
    -- Air gets to the coals as the lid climbs. The slam chokes them.
    local Power=require("colossus_power")
    Power.coals(m,Power.EMBER*(pose.sink and 1-pose.sink/16 or (.12+.88*math.min(1,pose.lift/26))*(.9+.1*math.sin((m.time or 0)*9))))
    for _,s in ipairs(b.bellSites) do
        if s.hatch then
            local a=math.rad(pose.lift)
            local half=HATCH.X/2
            local sink=pose.sink or 0
            local hinge=add(s.off,v(s.out*half,0,1+0.9*pose.rattle-sink))
            place(m,b.bellSeams,s.hatch,p,L.localToWorld(add(s.off,v(0,0,0.6-sink)),hp,hr),hr,v(HATCH.X+16,HATCH.Y+16,3),"metalBlack")
            local mid=add(hinge,v(-s.out*half*math.cos(a),0,half*math.sin(a)))
            place(m,b.bellLips,s.hatch,p,L.localToWorld(mid,hp,hr),
                L.composeRot(hr,{Pitch=-s.out*pose.lift,Yaw=0,Roll=0.7*pose.rattle}),HATCH,"deck")
        end
    end
end
-- The furnace deck below shows through the open hatch you are looking at. The
-- light moves on a beat, while the lamps are down.
local function openPit(m,b,p,pos)
    local cam=p.Controller and p.Controller.PlayerCameraManager
    local yaw=math.rad(cam and cam.GetCameraRotation and cam:GetCameraRotation().Yaw or 0)
    local best,score
    for _,s in ipairs(b.bellSites) do
        if s.hatch then
            local d=add(m:getDeckPoint(s.off),pos,-1)
            local n=math.max(1,math.sqrt(d.X*d.X+d.Y*d.Y))
            local k=n-700*(d.X*math.cos(yaw)+d.Y*math.sin(yaw))/n
            if not score or k<score then best,score=s,k end
        end
    end
    b.bellPit=best
    local c=W.valid(b.bellLight) and b.bellLight.PointLightComponent
    if best and W.valid(c) then
        if c.SetAttenuationRadius then c:SetAttenuationRadius(Boss.PIT_REACH) end
        if c.SetVolumetricScatteringIntensity then c:SetVolumetricScatteringIntensity(0.25) end
        if c.SetSpecularScale then c:SetSpecularScale(0.2) end
        if b.bellLight.K2_SetActorLocation then
            b.bellLight:K2_SetActorLocation(m:getDeckPoint(add(best.off,v(-best.out*96,0,88))),false,{},true)
        end
    end
end
-- Steam rolls out of the open side of every lid, one hatch after another, and
-- thickens as they climb.
local function leak(m,b,p,pose)
    if pose.lift<2 or (m.time or 0)<(b.leakAt or 0) then return end
    b.leakAt=(m.time or 0)+0.04
    b.leak=(b.leak or 0)%8+1
    for _,s in ipairs(b.bellSites) do
        if s.hatch==b.leak then
            W.jet(p,"vapor",m:getDeckPoint(add(s.off,v(-s.out*62,((b.leak*53)%3-1)*85,14))),0.55+0.03*pose.lift,4.5)
        end
    end
end
-- Beat one leaks along the seams, beat two throws the loose grit up.
local function breathe(m,b,p,beat)
    local hp,hr=m:getHullFrame()
    for i,s in ipairs(b.bellSites) do
        if i<=20 then
            local wp=L.localToWorld(add(s.off,v(-60,0,8)),hp,hr)
            if beat==1 then W.jet(p,"plume",wp,0.16,1.5)
            elseif beat==2 then W.jet(p,"plume",add(wp,v(0,0,35)),0.34,2.2) end
        end
    end
end

-- Lose the phrase without a strike.
hush=function(b)
    if b.bellPhase=="windup" and b.bellTell then b.bellTell.over=true end
    b.bellTell,b.due=nil,nil
    b.bellPhase="idle"
    b.bellAge=0
    b.bellBeat=0
    b.bellSites={}
    clearSlot(b.bellSeams)
    clearSlot(b.bellLips)
    setLight(b.bellLight,0,BELL_WARN_COL)
end

-- The keel itself flares when nobody is on the deck to see the hatches.
local function openKeel(m,b)
    local a=b.bellLight
    local c=W.valid(a) and a.PointLightComponent
    if not W.valid(c) then return end
    if c.SetAttenuationRadius then c:SetAttenuationRadius(9600) end
    if a.K2_SetActorLocation then a:K2_SetActorLocation(m:getDeckPoint(Boss.KEEL),false,{},true) end
end

-- Off the ship, out over the nearer side, and clear of whatever was underfoot or overhead.
local function throwOff(m,pos)
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(pos,hp,hr)
    local side=q.Y>=0 and 1 or -1
    local ends=math.max(0,math.min(1,(math.abs(q.X)-6000)/2500))
    local fwd=L.localToWorld(v(1,0,0),v(0,0,0),{Pitch=0,Yaw=hr.Yaw,Roll=0})
    local right=v(-fwd.Y,fwd.X,0)
    local out=unit(add(v(fwd.X*ends*(q.X>=0 and 1 or -1),fwd.Y*ends*(q.X>=0 and 1 or -1),0),right,side*(1-.75*ends)))
    return add(v(0,0,q.Z>-400 and 700 or 60),out,1500)
end

-- Whoever is off the ship for one instant of the grace around the blow has let go.
local function judge(m,b,p,pos,on,dt,runState)
    if not on then
        b.due=nil
        if b.felt then
            b.stuck=0
            b.overdriveUntil=(m.time or 0)+4.0
            if m.stats then m.stats.bellDodges=(m.stats.bellDodges or 0)+1 end
            if m.rewardSiphon then m:rewardSiphon(p,10,"bell_dodge") end
            if m.announce and not b.dodged then m:announce("LET GO IN TIME! OVERDRIVE +35% DMG (4s)",2.4) end
            b.dodged=true
            print("[Colossus] player dodged Great Bell Toll -> Overdrive 4s\n")
        end
        return
    end
    b.due=b.due-dt
    if b.due>1e-6 then return end
    b.due=nil
    if Threat.hit(p,m,pos,{kind="toll",damage=math.min(Boss.TOLL_MOST,Boss.TOLL_DAMAGE+Boss.TOLL_MORE*(b.stuck or 0)),
        source=m:toWorld(m.loco.bellHinge),impulse=throwOff(m,pos)}) then
        b.stuck=(b.stuck or 0)+1
        if b.struck then b.struck.hit=true end
        if runState then runState.dip=math.max(runState.dip or 0,4) end
        if m.announce and not b.thrown then m:announce("THROWN OFF — LET GO ON THE THIRD BLOW",2.8) end
        b.thrown=true
    end
end

-- bellAge: while idle, the seconds of touching the ship the bell has counted. It starts
-- below zero after a toll, and runs back down while you stay off. In a toll, its age.
local function tickBellToll(m,b,p,pos,ground,dt,runState)
    local h=m.hunt or {phase="stand"}
    local on=Boss.touching(m,p,pos,ground)
    if b.bellBlastAge then
        b.bellBlastAge=b.bellBlastAge+dt
        local u=math.min(1,b.bellBlastAge/Boss.SETTLE)
        setLight(b.bellLight,(#b.bellSites>0 and Boss.PIT_WATTS or Boss.KEEL_WATTS)*2*(1-u)^2,BELL_TOLL_COL)
        if b.bellPhase=="idle" then
            -- Slammed shut, still jumping on their hinges, then flush with the deck.
            if u<1 then drawSeams(m,b,p,{lift=0,rattle=3*(1-u)*math.sin(b.bellBlastAge*70),sink=16*u*u*u})
            else
                local age=b.bellAge
                hush(b)
                b.bellAge=age
            end
        end
        if u==1 then b.bellBlastAge=nil end
    end
    if b.due then judge(m,b,p,pos,on,dt,runState) end
    -- A ship on its way down has no arm free for the hammer. It owes you one for later.
    if h.phase=="rise" then
        if not b.rose then b.rose=true b.owed=true end
    elseif h.phase~="stand" then b.rose,b.owed=nil,nil
    else b.rose=nil end
    -- Nor a bell that has been cut loose.
    if (L.crashing(m.loco) or h.phase=="won") and b.bellPhase=="windup" then
        hush(b)
        if b.threat and b.threat.kind=="bell" then b.threat=nil end
    end
    if b.bellPhase=="idle" then
        if b.bellAge<0 then b.bellAge=math.min(0,b.bellAge+dt)
        elseif h.phase=="stand" then b.bellAge=on and b.bellAge+dt or math.max(0,b.bellAge-Boss.FORGET*dt) end
        if not Hunt.has(m,"toll") then b.owed=nil return end
        local foot
        if b.owed then
            -- The third blow lands just as the hull comes level.
            local up=m.loco
            if up.kneelTarget~=0 or up.kneel*L.STAND_TIME>Boss.TOLL-Boss.UPRIGHT then return end
        else
            if h.phase~="stand" or not on or b.bellAge<Boss.TOUCH then return end
        end
        foot=ground and Boss.footing(m,p,pos) or nil
        -- The first one on the deck waits a moment for a view with something overhead to hook.
        if foot and not b.owed and (b.tolls or 0)==0 and not b.bellAnchor then
            b.scan=(b.scan or 0)+1
            b.overheadAt=b.overheadAt or (m.time or 0)+Boss.OVERHEAD
            b.bellAnchor=Boss.overhead(m,p,pos,b.scan)
            if not b.bellAnchor and (m.time or 0)<b.overheadAt then return end
        end
        if Boss.claim(m,"bell") then
            hush(b)
            b.bellBlastAge=nil
            b.owed=nil
            b.bellPhase="windup"
            b.felt,b.free=on,-1
            if foot then b.bellSites=Boss.survey(m,p,foot) else openKeel(m,b) end
            b.bellTell=Threat.warn(m,{kind="toll",answer="letgo",lands=Boss.TOLL,radius=9000,power=1,
                at=function() return m:toWorld(m.loco.bellHinge) end})
            if m.announce and (b.tolls or 0)==0 then m:announce("THE KEEL BELL — LET GO ON THE THIRD BLOW",2.5) end
        end
    end
    if b.bellPhase~="windup" then return end
    b.bellAge=b.bellAge+dt
    if on then b.felt=true else b.free=b.bellAge end
    local pose=Boss.toll(b.bellAge)
    local bp=m:toWorld(m.loco.bellHinge)
    if not pose.strike then
        if pose.beat~=b.bellBeat then
            b.bellBeat=pose.beat
            -- Three hammer blows, each harder and lower than the last.
            W.fxAt(p,"creak",bp,0.64-0.06*pose.beat,0.8,"bell_toll_windup")
            -- The hammer draws back in silence, so what you count is one, two, three.
            if pose.beat>1 then
                W.fxAt(p,"heavyDoor",bp,1.12-0.14*pose.beat,0.55+0.14*pose.beat,"bell_toll_beat")
                if runState then runState.dip=math.max(runState.dip or 0,0.5+0.4*pose.beat) end
            end
            if #b.bellSites>0 then
                breathe(m,b,p,pose.beat)
                openPit(m,b,p,pos)
            else
                W.vfx(p,"steam",bp,2.2+.8*pose.beat)
            end
        end
        setLight(b.bellLight,(#b.bellSites>0 and Boss.PIT_WATTS or Boss.KEEL_WATTS)*pose.lift/26*(0.88+0.12*math.sin(b.bellAge*31)),BELL_WARN_COL)
        leak(m,b,p,pose)
        drawSeams(m,b,p,pose)
        return
    end
    -- Only a completed toll transfers momentum into the return swing.
    m.loco.bellVel=math.max(-14,m.loco.bellVel-9)
    W.fxAt(p,"bell",bp,0.56,1.0,"boss_bell_toll")
    W.fxAt(p,"ring",bp,0.38,0.85,"boss_bell_overtone")
    W.fxAt(p,"impactLarge",bp,0.62,0.90,"boss_bell_impact")
    for i,s in ipairs(b.bellSites) do
        if i<=12 then W.jet(p,"dustWide",m:getDeckPoint(s.off),1.5,2.6) end
        if s.hatch then W.vfx(p,"sparks",m:getDeckPoint(add(s.off,v(-s.out*75,0,10))),0.8) end
    end
    if #b.bellSites==0 then
        -- The blow runs through the whole hull: dust jumps off the keel from end to end.
        for i=-2,2 do W.jet(p,"dustWide",m:getDeckPoint(v(i*2600,0,-2900)),4,2.6) end
    end
    Threat.land(b.bellTell)
    b.struck,b.bellTell=b.bellTell,nil
    local late=b.bellAge-Boss.TOLL
    b.due=Boss.GRACE-late
    b.bellPhase="idle"
    b.bellAge=Boss.TOUCH-(Boss.REST-Boss.TOLL)
    b.bellBeat=0
    b.tolls=(b.tolls or 0)+1
    b.bellBlastAge=0
    setLight(b.bellLight,(#b.bellSites>0 and Boss.PIT_WATTS or Boss.KEEL_WATTS)*2,BELL_TOLL_COL)
    if runState then runState.dip=math.max(runState.dip or 0,3.6) end
    judge(m,b,p,pos,on and Boss.TOLL-b.free>Boss.GRACE,0,runState)
end

-- 3. Stern Exhaust Turbine Jetwash: live 35 m wind tunnel catapult with continuous visible exhaust plumes.
local function tickSternJetwash(m,b,p,pos,q,dt,runState)
    local dm=m.dismantle
    local driveDown=dm and dm.byId and dm.byId.drive and dm.byId.drive.destroyed
    local power=driveDown and 0.55 or 1.0
    -- Modulate stern exhaust glow to reflect Drive Turbine health.
    setLight(b.sternLight,(driveDown and 10000 or 26000)*(0.88+0.12*math.sin((m.time or 0)*7)),STERN_GLOW_COL)

    -- Continuous billowing 3-fan exhaust plumes whenever player is within 220 m of the stern,
    -- curving aft and upward along the exact catapult corridor so the updraft is unmistakable!
    if (m.time or 0)>=(b.sternPlumeAt or 0) then
        b.sternPlumeAt=(m.time or 0)+(driveDown and 0.72 or 0.42)
        local sternCenter=m:getDeckPoint(v(-10400,0,-700))
        if not pos or len(add(pos,sternCenter,-1))<22000 then
            for _,fy in ipairs({-1320,0,1320}) do
                local p1=m:getDeckPoint(v(-9900,fy,-780))
                local p2=m:getDeckPoint(v(-11400,fy,-320))
                W.vfx(p,"steam",p1,1.9*power)
                W.vfx(p,"bayMist",p2,2.2*power)
            end
        end
    end

    if not pos or not q then return end
    if q.X<-9100 and q.X>-13200 and math.abs(q.Y)<2100 and q.Z>-1750 and q.Z<450 then
        local _,hr=m:getHullFrame()
        local fwd,_,up=L.rotBasis(hr)
        local cm=p and p.CharacterMovement
        if cm then
            local vel=W.copy(cm.Velocity)
            -- Blast aft (-fwd) and high upward (+up) so players can slingshot up onto aft decks!
            local pushAft=1450*power
            local pushUp=1680*power
            vel.X=vel.X+(-fwd.X*pushAft-vel.X)*math.min(1,dt*4.5)
            vel.Y=vel.Y+(-fwd.Y*pushAft-vel.Y)*math.min(1,dt*4.5)
            vel.Z=math.max(vel.Z,pushUp)
            cm:SetMovementMode(3,0)
            cm.Velocity=vel
        end
        if runState then
            runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.8)
            runState.dip=math.max(runState.dip or 0,1.1*power)
        end
        if (m.time or 0)>=(b.sternFxAt or 0) then
            b.sternFxAt=(m.time or 0)+0.45
            W.vfx(p,"steam",pos,2.2)
            W.fxAt(p,"hiss",pos,0.75,0.68,"stern_jetwash")
            if m.stats then m.stats.sternLaunches=(m.stats.sternLaunches or 0)+1 end
        end
    end
end

-- While the Eye owns the water in front of the bow, nothing else starts there.
-- The hold only covers the bow, so a flank or stern climb is never stalled.
function Boss.eyeTurn(m)
    local b=m and m.boss
    if not b or b.eyeBlinded or not b.inBow or not Hunt.has(m,"eye") then return false end
    local now=m.time or 0
    if b.threat and b.threat.kind=="eye" or now<(b.bowHold or 0) then return true end
    return not b.bowTaught and b.lookAt~=nil and now-b.lookAt<0.5 and now-b.lookFrom<Boss.LOOK_LIMIT
end

-- Eye and Bell get first refusal each tick. Other weapons queue by source,
-- keeping their place only while still in range and ready to fire.
local CALLED={bell="toll"}
function Boss.claim(m,kind,source)
    local b=m.boss
    if not b then return true end
    if m.wake then return false end
    local now=m.time or 0
    if not Hunt.has(m,CALLED[kind] or kind) then return false end
    -- Pressure does not queue. It only rests while the ship reels from a broken part.
    if Threat.PRESSURE[kind] and not m.hunt.all then return now+1e-6>=(b.reelUntil or 0) end
    local beat=b.beat or 0
    if kind~="eye" and kind~="bell" and Boss.eyeTurn(m) then return false end
    if kind=="warden" and now<(b.wardenHold or 0) then return false end
    if source then
        b.waiting=b.waiting or {}
        local ticket=b.waiting[source]
        if not ticket or ticket.seen<beat-1 then
            b.serial=(b.serial or 0)+1
            ticket={order=b.serial}
            b.waiting[source]=ticket
        end
        ticket.seen=beat
        for _,other in pairs(b.waiting) do
            if other.seen>=beat-1 and other.order<ticket.order then return false end
        end
    end
    if b.threat or now+1e-6<(b.recoverUntil or 0) then return false end
    if source then b.waiting[source]=nil end
    b.threat={kind=kind,source=source,start=now}
    return true
end

local function advanceThreat(m,b)
    b.beat=(b.beat or 0)+1
    local t=b.threat
    if Warden.missilesActive(m) then
        if not t or t.kind~="warden" then
            -- Native attacks cannot be unscheduled. Clear the competing tell
            -- before its damage tick and let the salvo own this turn.
            if t then
                Hazards.cancelAttacks(m)
                if t.kind=="eye" then Eye.release(b,1.5) end
                if t.kind=="bell" then
                    hush(b)
                    b.bellBlastAge=nil
                end
            end
            b.waiting[m.warden]=nil
            b.threat={kind="warden",source=m.warden,start=m.time,native=true}
        end
        return
    end
    if not t then return end
    local k,s=t.kind,t.source
    -- Follow actual phases so drive damage and power modifiers cannot
    -- shorten a reservation. Native salvos have no Lua completion event.
    if k=="eye" and (b.eyePhase=="charge" or b.eyePhase=="fire")
        or k=="bell" and (b.bellPhase=="windup" or b.bellBlastAge)
        or k=="crane" and (s.phase=="windup" or s.phase=="sweep")
        or k=="swat" and m.swat and (m.swat.phase=="wind" or m.swat.phase=="strike")
        or k=="lance" and s and (s.phase=="stare" or s.phase=="lance")
        or k=="hand" and s and (s.phase=="rear" or s.phase=="throw" and not s.told)
        or k=="steam" and (s.phase=="telegraph" or s.phase=="purge")
        or k=="flak" and #m.hazards.flaks>0
        or k=="shake" and m.shake and require("colossus_shake").active(m)
        or k=="lantern" and m.lantern and (m.lantern.phase=="lock" or m.lantern.phase=="hold")
        or k=="warden" and not t.native and s.alive and m.time-t.start<3.2 then return end
    b.threat=nil
    if k=="bell" then b.wardenHold=m.time+Boss.WARDEN_HOLD end
    if k=="eye" then
        b.bowHold=m.time+(b.bowTaught and Boss.BOW_HOLD or Boss.FIRST_BOW_HOLD)
        b.bowTaught=true
    end
    b.recoverUntil=math.max(b.recoverUntil or 0,m.time+(b.act>=4 and 0.55 or 0.85))
end

function Boss.tick(m,p,pos,ground,dt,runState)
    local b=m and m.boss
    if not b or dt<=0 then return end
    if m.stage=="collapse" or m.stage=="escaped" or m.stage=="failed" then
        if not b.eyeBlinded and b.eyePhase~="idle" then Eye.release(b,1.25) end
        hush(b)
        b.bellBlastAge=nil
        b.threat=nil
        b.act=5
        return
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    b.inBow=q~=nil and q.X>8500
    b.act=m.hunt and m.hunt.act or 1
    advanceThreat(m,b)
    -- Match the hull stagger. Breaking a system buys a safe reposition,
    -- even on the last frame of a charge or toll.
    local broken=m.dismantle and m.dismantle.broken or 0
    if broken>(b.lastBroken or 0) then
        Hazards.cancelAttacks(m)
        b.waiting={}
        local t=b.threat
        if not t or t.kind~="warden" then b.threat=nil end
        b.recoverUntil=(m.time or 0)+2.0
        b.reelUntil=b.recoverUntil
        if not b.eyeBlinded then Eye.release(b,2.0) end
        hush(b)
        b.bellAge=Boss.TOUCH-2     -- it answers sabotage soon after the stagger
        b.bellBlastAge=nil
    end
    b.lastBroken=broken
    if Hunt.has(m,"eye") then Eye.tick(m,b,p,pos,q,ground,dt,runState,Boss.claim)
    else Eye.sleep(b) end
    tickBellToll(m,b,p,pos,ground,dt,runState)
    tickSternJetwash(m,b,p,pos,q,dt,runState)
end

return Boss
