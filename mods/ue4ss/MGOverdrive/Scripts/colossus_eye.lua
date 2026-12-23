-- The Scrape: Bow Eye. A harbor lamp that focuses until it cuts.
-- One resolved strike per tick drives the light, the steam and the damage, so
-- the player is only ever hurt by something they can see touching the world:
--   seek   the lamp hunts the ground under the player and its pool narrows
--   lock   the pool stops following and scouts the line it will cut. The
--          ground starts to smoulder or boil wherever it passed
--   cut    the focused light travels that line. Cover stops it
--   scar   the cut stays hot under bare feet for a few seconds
local W=require("world")
local L=require("colossus_loco")
local Hazards=require("colossus_hazards")
local Threat=require("colossus_threat")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Eye={}

-- Prow pivot + sounder axis + 227 cm along the downward optical axis.
Eye.OFF=v(10285,0,-727)
Eye.HP=160
Eye.CHARGE=2.4
Eye.LOCK=1.4           -- the dial's third ring lights here
Eye.CUT=1.5
Eye.HALF=1400          -- half the length of a cut
Eye.RANGE=26000
Eye.BURN=250           -- reach of the boil around the impact
Eye.SHAFT=110          -- reach of the light itself
Eye.DAMAGE=30          -- once per cut
Eye.SCAR_TIME=3.5
Eye.SCAR_DAMAGE=6
Eye.POINTS=9
Eye.HAZE=2.0
-- Candelas at the glass for seek, lock and cut.
Eye.LAMP={seek=90000,lock=320000,cut=1800000}

local WARM={R=1.0,G=0.45,B=0.10,A=1}
local HOT={R=1.0,G=0.70,B=0.36,A=1}
local ACTIVE_COOLDOWN={calm=11.5,angry=8.5}

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function flat(a) return v(a.X,a.Y,0) end
local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function tracked(m,actor)
    return W.valid(actor) and actor.GetAddress and m.tracked[actor:GetAddress()]~=nil
end
-- The light starts deep in the prow, so its own housing never stops it.
local function socket(m,b,p)
    local list={p}
    for _,a in ipairs({b.eyeActor or false,m.prow or false,m.leaves and m.leaves[1].actor or false,m.leaves and m.leaves[2].actor or false}) do
        if a and W.valid(a) then list[#list+1]=a end
    end
    return list
end
-- Spill on the rim. The glass itself is lit in Colossus:showDial from eyeHeat.
local function glow(b,intensity)
    local c=W.valid(b.eyeLight) and b.eyeLight.PointLightComponent
    if W.valid(c) and c.SetIntensity then c:SetIntensity(math.max(0,intensity)*0.3) end
    b.eyeHeat=math.max(0,intensity)/110000
end
local AXIS=v(math.cos(0.32),0,-math.sin(0.32))
-- Splinters left in the socket: length, turn about the glass, offset.
local CRACKS={{170,204,118},{185,252,122},{140,294,100},{165,334,114}}

-- The lamp is a spotlight, so the pool on the ground is the footprint.
local function aim(b,from,to,cone,intensity,color)
    local a=b.eyeSpot
    if not W.valid(a) then return end
    local c=a.SpotLightComponent
    if not W.valid(c) then return end
    if to and a.K2_SetActorLocationAndRotation then
        local d=add(to,from,-1)
        a:K2_SetActorLocationAndRotation(from,{
            Yaw=math.deg(math.atan(d.Y,d.X)),
            Pitch=math.deg(math.atan(d.Z,math.sqrt(d.X*d.X+d.Y*d.Y))),Roll=0},false,{},true)
    end
    if c.SetOuterConeAngle then
        c:SetOuterConeAngle(cone)
        c:SetInnerConeAngle(cone*0.72)
    end
    if color then c:SetLightColor(color,false) end
    c:SetIntensity(intensity)
end

local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end

-- First surface along the light, or the bay. Nil when it leaves the map.
function Eye.strike(m,b,p,from,to)
    local dir=unit(add(to,from,-1))
    local sea=seaZ(m)
    local range,water=Eye.RANGE,false
    if dir.Z<-0.02 then
        local reach=(from.Z-sea)/-dir.Z
        if reach>0 and reach<=range then range,water=reach,true end
    end
    local finish=add(from,dir,range)
    local pt,normal,actor=W.hit(p,from,add(finish,dir,20),nil,socket(m,b,p))
    if pt then
        return {pos=W.copy(pt),normal=normal or v(0,0,1),actor=actor,water=math.abs(pt.Z-sea)<40}
    end
    if water then return {pos=finish,normal=v(0,0,1),water=true} end
end

-- Aim at what the player stands over, never at the airborne pawn.
local function footing(m,p,pos)
    local pt=W.hit(p,pos,add(pos,v(0,0,-14000)))
    if pt then return W.copy(pt) end
    return v(pos.X,pos.Y,math.min(pos.Z,seaZ(m)))
end

-- The line crosses the player's route at right angles to the light. It comes
-- from behind their sideways motion, so running along it is the wrong answer
-- and pushing in, backing out or leaving the ground are the right ones.
function Eye.plan(m,b,p,from,pos)
    local centre=footing(m,p,pos)
    local away=unit(flat(add(centre,from,-1)))
    if len(away)<0.5 then return nil end
    local side=v(-away.Y,away.X,0)
    local vel=p and p.CharacterMovement and p.CharacterMovement.Velocity
    if vel and vel.X*side.X+vel.Y*side.Y<0 then side=v(-side.X,-side.Y,0) end
    local path={start=add(centre,side,-Eye.HALF),finish=add(centre,side,Eye.HALF),points={}}
    for i=1,Eye.POINTS do
        local u=(i-1)/(Eye.POINTS-1)
        local s=Eye.strike(m,b,p,from,add(path.start,add(path.finish,path.start,-1),u))
        if s then s.u=u path.points[#path.points+1]=s end
    end
    return #path.points>0 and path or nil
end

function Eye.release(b,cooldown)
    b.eyePhase="idle"
    b.eyeAge=0
    b.eyeCooldown=cooldown
    b.eyeTarget=nil
    b.eyeLost=nil
    b.eyePath=nil
    b.eyeImpact=nil
    if b.eyeTell and not b.eyeTell.landed then b.eyeTell.over=true end
    b.eyeTell=nil
    aim(b,nil,nil,9,0)
    glow(b,22000)
end

function Eye.clear(b)
    b.eyeScar={}
    if b.eyeTell and not b.eyeTell.landed then b.eyeTell.over=true end
    b.eyeTell=nil
end

-- Not its act yet: a pilot light behind the glass, and it looks at nobody.
function Eye.sleep(b)
    if b.eyeBlinded or b.eyeAsleep then return end
    Eye.clear(b)
    Eye.release(b,1.25)
    b.lookAt,b.lookFrom=nil,nil
    glow(b,7000)
    b.eyeAsleep=true
end

function Eye.build(m,p,b,fixed,track)
    local hp,hr=m:getHullFrame()
    b.eyeOff=Eye.OFF
    b.eyeHp,b.eyeMaxHp=Eye.HP,Eye.HP
    b.eyeScar={}
    -- Hidden target seated on the visible glass.
    local target=fixed(Eye.OFF,v(360,520,520),"iron","bow_eye",nil,true)
    if W.valid(target) then
        hide(target,true)
        local info=m.tracked[target:GetAddress()]
        if info then
            info.hp,info.maxHp=Eye.HP,Eye.HP
            info.kind="bow_eye"
            info.obj=b
            b.eyeInfo=info
        end
        b.eyeActor=target
        if m.prow then m:alias(m.prow,function(q)
            local d=add(q,v(Eye.OFF.X-6600,Eye.OFF.Y,Eye.OFF.Z),-1)
            return d.X>-260 and len(d)<540
        end,function() return target end) end
        if target.StaticMeshComponent and target.StaticMeshComponent.SetCastShadow then target.StaticMeshComponent:SetCastShadow(false) end
        b.actorCount=b.actorCount+1
    end
    b.eyeCracks={}
    for i,c in ipairs(CRACKS) do
        local a=math.rad(c[2])
        -- In the plane of the glass: across is hull Y, up tilts with the optic.
        local at=add(add(Eye.OFF,AXIS,2),v(math.sin(0.32)*math.sin(a),math.cos(a),math.cos(0.32)*math.sin(a)),c[3])
        local shard=fixed(at,v(9,c[1],10),"hullLight",nil,{Pitch=-18.335,Yaw=0,Roll=-c[2]},false,"GlassTooth")
        if W.valid(shard) then
            hide(shard,true)
            b.eyeCracks[i]=shard
            b.actorCount=b.actorCount+1
        end
    end
    local function ride(a)
        if W.valid(a) and m.hullRoot and a.K2_AttachToActor then
            a:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
        end
        return a
    end
    b.eyeLight=ride(track(W.lamp(p,L.localToWorld(add(Eye.OFF,v(115,0,-38)),hp,hr),WARM,7200,22000)))
    b.eyeSpot=ride(track(W.spot(p,L.localToWorld(add(Eye.OFF,v(60,0,-20)),hp,hr),hr,WARM,30000,0,9,6)))
    local lamp=W.valid(b.eyeSpot) and b.eyeSpot.SpotLightComponent
    if W.valid(lamp) and lamp.SetIntensityUnits then
        lamp:SetIntensityUnits(1) -- candelas, the only unit that survives 130 m
        lamp:SetVolumetricScatteringIntensity(Eye.HAZE)
        lamp:SetCastShadows(true) -- cover that stops the cut also stops the light
    end
end

function Eye.reset(m,b)
    local hpScale=(m.config and m.config.hpScale) or 1.0
    b.eyeMaxHp=math.floor(Eye.HP*hpScale+0.5)
    b.eyeHp=b.eyeMaxHp
    b.eyeBlinded=false
    b.eyeAsleep=nil
    b.eyeRecoil=nil
    b.eyeFxAt=nil
    b.eyeSmokeAt=0
    Eye.clear(b)
    Eye.release(b,1.25)
    if b.eyeInfo then b.eyeInfo.hp,b.eyeInfo.maxHp=b.eyeMaxHp,b.eyeMaxHp end
    if W.valid(b.eyeActor) and b.eyeActor.SetActorEnableCollision then b.eyeActor:SetActorEnableCollision(true) end
    for _,a in ipairs(b.eyeCracks or {}) do hide(a,true) end
end

-- A hit knocks the lamp out of focus. The pool visibly opens again, and a
-- line that was already boiling goes quiet if the charge falls behind the lock.
function Eye.hit(p,m,damage,weapon,point,charge)
    local b=m and m.boss
    if not b or b.eyeBlinded then return false end
    local piercing=weapon=="coil" and (charge or 0)>=0.45
    local dealt=damage*(piercing and 1.5 or 1.0)
    b.eyeHp=math.max(0,b.eyeHp-dealt)
    if b.eyeInfo then b.eyeInfo.hp=b.eyeHp end
    local wp=point or m:getDeckPoint(b.eyeOff)
    local now=m.time or 0
    if now>=(b.eyeFxAt or 0) then
        b.eyeFxAt=now+0.065
        W.vfx(p,"sparks",wp,1.5)
        W.vfx(p,"mechDmg",wp,1.1)
        W.fxAt(p,"mechDamage",wp,0.85,0.85,"bow_eye_hit")
    end
    if m.feedbackHit then m:feedbackHit(p,wp,"BOW HARBOR EYE",b.eyeHp,b.eyeMaxHp,piercing or b.eyeHp<=0) end
    if b.eyeHp<=0 then
        Eye.release(b,0)
        b.eyeBlinded=true
        b.eyeRecoil=nil
        b.eyePhase="blinded"
        b.eyeScar={}
        if b.eyeInfo then b.eyeInfo.revision=(b.eyeInfo.revision or 0)+1 end
        if W.valid(b.eyeActor) and b.eyeActor.SetActorEnableCollision then b.eyeActor:SetActorEnableCollision(false) end
        for _,a in ipairs(b.eyeCracks or {}) do hide(a,false) end
        glow(b,0)
        W.vfx(p,"megaBoom",wp,2.8)
        W.vfx(p,"wallBreak",wp,2.2)
        W.vfx(p,"smoke",wp,1.1)
        W.fxAt(p,"explosion",wp,0.58,1.0,"bow_eye_boom")
        W.fxAt(p,"foghorn2",wp,0.55,1.0,"bow_eye_shriek")
        W.fxAt(p,"stoneShake",wp,0.68,0.90,"bow_eye_shake")
        L.stagger(m.loco,3.5,-3.6,3.2)
        if m.stats then m.stats.bowEyeBlinded=true end
        if m.rewardSiphon then m:rewardSiphon(p,25,"bow_eye") end
        if m.announce then m:announce("BOW EYE SHATTERED — THE BOW IS BLIND",4.2) end
        print("[Colossus] BOW HARBOR EYE shattered via ",weapon or "weapon","\n")
        return piercing
    end
    -- Group pellets into one mechanical recoil.
    local hit=b.eyeRecoil
    if not hit or now-hit.at>=0.065 then
        hit={at=now,strength=0}
        b.eyeRecoil=hit
    end
    hit.strength=math.min(1,hit.strength+math.max(0.28,dealt/80))
    -- A shot wakes the lens without skipping the charge.
    if b.eyePhase=="idle" and now>=(b.recoverUntil or 0) then
        b.eyeCooldown=math.min(b.eyeCooldown,b.eyeAge+0.25)
    end
    if b.eyePhase=="charge" and dealt>=80 then
        b.eyeAge=math.max(0,b.eyeAge-0.6)
        if b.eyeAge<Eye.LOCK then
            b.eyePath=nil
            if b.eyeTell then b.eyeTell.over=true b.eyeTell=nil end
        end
        L.stagger(m.loco,0.7,-0.6,0.6)
    end
    return piercing
end

local function iris(m,b,intensity)
    local hit=b.eyeRecoil
    if hit then
        local t=(m.time or 0)-hit.at
        if t<0 or t>=0.52 then
            b.eyeRecoil=nil
        else
            local flash=math.max(0,1-t/0.07)*hit.strength
            local close=math.sin(t*math.pi/0.26)*math.exp(-5*t)*hit.strength
            intensity=intensity*(1-1.08*close)+65000*flash
        end
    end
    glow(b,intensity)
end

local function segment(a,c,x)
    local d=add(c,a,-1)
    local n=d.X*d.X+d.Y*d.Y+d.Z*d.Z
    local r=add(x,a,-1)
    local u=n>1 and clamp((r.X*d.X+r.Y*d.Y+r.Z*d.Z)/n,0,1) or 0
    return add(a,d,u)
end

-- pos is the capsule centre, 90 cm above the soles.
function Eye.touches(p,from,last,s,pos)
    if len(add(pos,segment(from,s.pos,pos),-1))<=Eye.SHAFT then return true end
    -- Bridge the frame's travel, but never across a jump between two surfaces.
    local near=last and len(add(last,s.pos,-1))<400 and segment(last,s.pos,pos) or s.pos
    local feet=pos.Z-90-near.Z
    if feet<(s.water and -260 or -120) or feet>220 or len(flat(add(pos,near,-1)))>Eye.BURN then return false end
    return s.water or not W.hit(p,add(near,s.normal,45),pos)
end

local function boil(p,s,power)
    if s.water then
        W.vfx(p,"vapor",s.pos,1.4*power)
    else
        W.vfx(p,"steam",s.pos,0.75*power)
    end
end

local function tickScars(m,b,p,pos,ground)
    local now=m.time or 0
    local burning=false
    for i=#b.eyeScar,1,-1 do
        local s=b.eyeScar[i]
        if now>=s.untilT then
            table.remove(b.eyeScar,i)
        else
            if now>=s.nextFx then
                s.nextFx=now+0.7
                boil(p,s,0.45+0.75*(s.untilT-now)/Eye.SCAR_TIME)
            end
            -- Boiling water burns swimmers, who never count as grounded.
            if pos and (ground or s.water) then
                local feet=pos.Z-90-s.pos.Z
                if feet>(s.water and -260 or -60) and feet<(ground and 90 or 20) and len(flat(add(pos,s.pos,-1)))<210 then burning=s end
            end
        end
    end
    if burning and now>=(b.eyeScarAt or 0) then
        b.eyeScarAt=now+0.5
        Threat.hit(p,m,pos,{kind="eye",damage=Eye.SCAR_DAMAGE,source=burning.pos,tick=true})
        W.fxAt(p,"hiss",burning.pos,1.15,0.5,"bow_eye_scar")
    end
end

local function cut(m,b,p,from,pos,runState)
    local now=m.time or 0
    local path=b.eyePath
    local u=clamp(b.eyeAge/Eye.CUT,0,1)
    local s=Eye.strike(m,b,p,from,add(path.start,add(path.finish,path.start,-1),u))
    if not s then
        -- Open sky. No surface, no burn, no light on anything.
        b.eyeImpact=nil
        aim(b,nil,nil,2.2,0)
        return
    end
    local last=b.eyeImpact and b.eyeImpact.pos
    b.eyeImpact=s
    b.eyeTarget=s.pos
    aim(b,from,s.pos,2.2,Eye.LAMP.cut,HOT)
    if not tracked(m,s.actor) and (not b.eyeScarFrom or len(add(s.pos,b.eyeScarFrom,-1))>300) then
        b.eyeScarFrom=s.pos
        b.eyeScar[#b.eyeScar+1]={pos=s.pos,water=s.water,untilT=now+Eye.SCAR_TIME,nextFx=now+0.25}
    end
    if now>=(b.eyeBurnAt or 0) then
        b.eyeBurnAt=now+0.10
        W.vfx(p,"vapor",s.pos,s.water and 2.6 or 1.6)
        if s.water then W.vfx(p,"dustWide",s.pos,1.1)
        else W.vfx(p,"sparks",s.pos,1.7) W.vfx(p,"excavate",s.pos,0.8) end
        W.fxAt(p,s.water and "waterSplash" or "debris",s.pos,s.water and 1.15 or 1.3,0.7,"bow_eye_boil",0.3)
        W.fxAt(p,"hiss",s.pos,0.62,0.95,"bow_eye_hiss",0.3)
    end
    if now>=(b.eyeCrewAt or 0) then
        b.eyeCrewAt=now+0.24
        Hazards.strikeDefenders(p,m,s.pos,420,420,160,1100,"bow_eye")
    end
    if pos and not b.eyeStruck and Eye.touches(p,from,last,s,pos) then
        b.eyeStruck=true
        Threat.hit(p,m,pos,{kind="eye",damage=Eye.DAMAGE,source=s.pos,impulse=add(v(0,0,460),unit(flat(add(pos,from,-1))),920)})
        if runState then runState.dip=math.max(runState.dip or 0,2.8) end
    end
end

function Eye.tick(m,b,p,pos,q,ground,dt,runState,claim)
    b.eyeAsleep=nil
    local from=m:getDeckPoint(b.eyeOff)
    local now=m.time or 0
    tickScars(m,b,p,pos,ground)
    if b.eyeBlinded then
        -- The wound stays readable from 150 m for the rest of the climb.
        if now>=(b.eyeSmokeAt or 0) then
            b.eyeSmokeAt=now+2.3
            if not pos or len(add(pos,from,-1))<26000 then
                W.vfx(p,"smoke",m:getDeckPoint(add(b.eyeOff,v(-240,360,560))),0.75)
                if math.floor(now)%3==0 then W.vfx(p,"sparks",from,1.0) end
            end
        end
        return
    end
    local seen=false
    if pos and q then
        local dist=len(add(pos,from,-1))
        seen=q.X>8500 and b.bellPhase=="idle" and not b.bellBlastAge
            and dist>900 and dist<22000 and math.abs(q.Y)<12500
    end
    if b.eyePhase=="idle" then
        local breath=math.sin(now*2.4)
        iris(m,b,22000*(0.82+0.28*breath))
        b.eyeAge=b.eyeAge+dt
        local cd=b.act>=3 and ACTIVE_COOLDOWN.angry or ACTIVE_COOLDOWN.calm
        local ready=b.eyeAge>=math.min(b.eyeCooldown,cd)
        local clear=seen and (ready or not b.bowTaught) and not W.hit(p,from,pos,nil,socket(m,b,p))
        if clear and not b.bowTaught then
            b.lookAt=now
            b.lookFrom=b.lookFrom or now
        end
        if clear and ready and claim(m,"eye") then
            b.eyePhase="charge"
            b.eyeAge=0
            b.eyeTarget=footing(m,p,pos)
            W.fxAt(p,"foghorn",from,0.88,0.82,"bow_eye_charge_horn")
            W.fxAt(p,"gear",from,0.7,0.85,"bow_eye_focus")
            if m.announce then m:announce("BOW EYE FOCUSING — SHOOT THE LENS",2.0) end
        end
    elseif b.eyePhase=="charge" then
        if not b.eyePath then
            -- It only hunts what it can see. Once locked it no longer needs to.
            if not seen or W.hit(p,from,pos,nil,socket(m,b,p)) then
                b.eyeLost=(b.eyeLost or 0)+dt
                if not seen or b.eyeLost>=0.25 then
                    b.threat=nil
                    Eye.release(b,1.5)
                end
                return
            end
            b.eyeLost=nil
            local goal=footing(m,p,pos)
            b.eyeTarget=add(b.eyeTarget,add(goal,b.eyeTarget,-1),1-math.exp(-dt*3.2))
        end
        b.eyeAge=b.eyeAge+dt
        local u=clamp(b.eyeAge/Eye.CHARGE,0,1)
        if b.eyeAge>=Eye.LOCK and not b.eyePath then
            b.eyePath=Eye.plan(m,b,p,from,pos)
            if not b.eyePath then
                b.threat=nil
                Eye.release(b,1.5)
                return
            end
            b.eyeSimmerAt=0
            b.eyeTell=Threat.warn(m,{kind="eye",answer="leave",lands=Eye.CHARGE-b.eyeAge,radius=Eye.HALF,power=1,
                at=add(b.eyePath.start,add(b.eyePath.finish,b.eyePath.start,-1),.5)})
            W.fxAt(p,"steamValve",from,0.6,0.95,"bow_eye_lock")
            W.fxAt(p,"hiss",b.eyeTarget,0.8,0.8,"bow_eye_simmer")
            if m.announce then m:announce("THE LINE IS BOILING — CROSS IT OR SWING",1.8) end
        end
        iris(m,b,28000+60000*u*u)
        if b.eyePath then
            -- The lamp swings to where the cut begins while the line heats up.
            local k=clamp((b.eyeAge-Eye.LOCK)/(Eye.CHARGE-Eye.LOCK),0,1)
            -- Out to the far end, then back through the player to the start.
            local at=k<0.3 and 0.5+k/0.6 or 1-(k-0.3)/0.7
            local near,gap=nil,9
            for _,s in ipairs(b.eyePath.points) do
                local d=math.abs(s.u-at)
                if d<gap then near,gap=s,d end
                if d<0.09 then s.hot=true end
            end
            b.eyeTarget=add(b.eyeTarget,add(near.pos,b.eyeTarget,-1),1-math.exp(-dt*16))
            aim(b,from,b.eyeTarget,3.4-1.2*k,Eye.LAMP.seek+(Eye.LAMP.lock-Eye.LAMP.seek)*k,WARM)
            if now>=b.eyeSimmerAt then
                b.eyeSimmerAt=now+0.2
                for _,s in ipairs(b.eyePath.points) do
                    if s.hot then boil(p,s,1.0+0.5*k) end
                end
            end
            if b.eyeAge>=Eye.CHARGE then
                b.eyePhase="fire"
                b.eyeAge=0
                Threat.land(b.eyeTell)
                b.eyeBurnAt,b.eyeCrewAt=0,0
                b.eyeStruck,b.eyeImpact,b.eyeScarFrom=false,nil,nil
                W.fxAt(p,"blast",from,0.58,0.95,"bow_eye_fire")
            end
        else
            aim(b,from,b.eyeTarget,9-5.6*b.eyeAge/Eye.LOCK,Eye.LAMP.seek*(0.5+0.5*b.eyeAge/Eye.LOCK),WARM)
        end
    elseif b.eyePhase=="fire" then
        b.eyeAge=b.eyeAge+dt
        iris(m,b,110000)
        cut(m,b,p,from,pos,runState)
        if b.eyeAge>=Eye.CUT then
            Eye.release(b,b.act>=3 and ACTIVE_COOLDOWN.angry or ACTIVE_COOLDOWN.calm)
        end
    end
end

return Eye
