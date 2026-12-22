-- The Scrape: the Harbor Lantern. The lamp on top of the Crown walks one hard
-- beam round the bay, and the beam is the whole rule: the light is the target.
--   sweep   the beam circles on the water. Stay out of it and nothing happens
--   hold    it found you. It drags after you, slower than a good swing
--   lock    the pool stops dead and burns white. Fuel bottles are in the air
--           and every one of them lands inside the pool
--   dark    shoot the lens and the bay goes dark: no beam, no flak from the
--           deck searchlights, until it strikes again
-- It hunts the open approach. Once you are on the ship its own hull is in the way.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Life=require("colossus_life")
local v,add,len,unit=W.v,W.add,W.len,W.unit

local Lantern={}
Lantern.OFF=v(-920,-20,14860)
Lantern.HP=120
Lantern.POOL=900        -- radius of the light, and of the barrage
Lantern.CATCH=0.35      -- continuous light before it commits to you
Lantern.HOLD=1.7        -- aiming, still following
Lantern.FLIGHT=1.6      -- lock to first landing: the time you have to leave
Lantern.SHELLS=3
Lantern.GAP=0.34
Lantern.BLAST=500
Lantern.DAMAGE=18
Lantern.CHASE=1700      -- cm/s of the pool. A swing beats it, a sprint does not
Lantern.TURN=9          -- degrees a second on patrol
Lantern.DARK=16
Lantern.REST=6.5
Lantern.RANGE=36000

local WARM={1.0,.66,.34}
local HOT={1.0,.90,.74}

local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function alive(m) return m.stage=="hunt" and not m.impervious and not m.wake end

function Lantern.build(m,p,keep)
    local la={phase="sweep",yaw=70,age=0,hp=Lantern.HP,maxHp=Lantern.HP,rest=4,lit=1,shells={},blasts={},fires={},caught=0}
    m.lantern=la
    la.lit=0
    if not m.lens then return la end
    la.beam=Fx.make(m,"Beam",{parent=false,set={R0=230,Ref=520,Haze=.000010}})
    local spot=W.spot(p,m:getDeckPoint(Lantern.OFF),{},{R=1,G=.78,B=.5,A=1},60000,0,4,2.6)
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
        if m.lens then m:alias(m.lens,function() return true end,function() return target end) end
    end
    if m.spawnTransient and m.fxClass and next(m.fxClass) then
        for i=1,Lantern.SHELLS do
            local a=m.spawnTransient("bottle",m:toWorld(v(0,0,-6000)),{},v(90,90,200),"yellow",false)
            if W.valid(a) then
                a:SetActorHiddenInGame(true)
                m.fxActors[#m.fxActors+1]=a
                la.shells[i]={actor=a,trail=Fx.make(m,"Ember",{parent=a,pos=a:K2_GetActorLocation(),hidden=true,
                    set={Rise=120,Spread=60,Size=20,Swirl=90,Density=.8,Heat={26,26,26}}})}
            end
        end
    end
    for i=1,Lantern.SHELLS do
        la.fires[i]=Fx.make(m,"Plume",{parent=false,hidden=true,set={Loop=0,Stagger=.22,Density=.8,Rise=1900,Spread=330,Size0=330,Size1=1250,
            Swirl=220,Opacity=.9,FadePow=1.3,HeatFall=6.5,Heat={11,11,11},Erode=.5,Glow={.5,.18,.03}}})
    end
    return la
end

function Lantern.busy(m)
    local la=m.lantern
    return la~=nil and (la.phase=="lock" or la.phase=="hold" and la.claimed)
end

-- Anything that interrupts the ship interrupts the barrage. Bottles in the air still fall.
function Lantern.cancel(m)
    local la=m.lantern
    if not la or la.phase=="dark" then return end
    if la.phase~="sweep" then la.phase="sweep" la.age=0 la.rest=math.max(la.rest,Lantern.REST*.6) end
    la.claimed=nil
    la.caught=0
end

function Lantern.reset(m)
    local la=m.lantern
    if not la then return end
    la.phase,la.age,la.rest,la.yaw,la.lit,la.caught="sweep",0,4,70,1,0
    la.claimed,la.at,la.reach=nil,nil,nil
    if m.fresh then la.lit=0 end
    la.blasts={}
    local k=(m.config and m.config.hpScale) or 1
    la.maxHp=math.floor(Lantern.HP*k+.5)
    la.hp=la.maxHp
    if la.info then la.info.hp,la.info.maxHp=la.hp,la.maxHp end
    for _,s in ipairs(la.shells) do s.fly=nil s.actor:SetActorHiddenInGame(true) if s.trail then s.trail:show(false) end end
    for _,f in pairs(la.fires) do f.left=nil f:show(false) end
end

function Lantern.clear(m) m.lantern=nil end

function Lantern.hit(p,m,damage,weapon,point,charge)
    local la=m.lantern
    if not la or la.phase=="dark" then return false end
    la.hp=math.max(0,la.hp-damage)
    la.info.hp=la.hp
    local wp=point or m:getDeckPoint(Lantern.OFF)
    W.vfx(p,"sparks",wp,2.4)
    W.fxAt(p,"ring",wp,.8,.8,"lantern_hit")
    la.jolt=1
    m:feedbackHit(p,wp,"HARBOR LANTERN",la.hp,la.maxHp,la.hp==0)
    if la.hp==0 then
        Lantern.cancel(m)
        la.phase,la.age,la.caught="dark",0,0
        W.vfx(p,"mechBoom",wp,3)
        W.vfx(p,"sparks",add(wp,v(0,0,-200)),4)
        W.fxAt(p,"gear",wp,.6,.9,"lantern_out")
        W.fxAt(p,"mechDamage",wp,.6,.9,"lantern_break")
        Life.scare(m,1)
        if m.stats then m.stats.lanternBroken=(m.stats.lanternBroken or 0)+1 end
        if m.rewardSiphon then m:rewardSiphon(p,20,"lantern") end
        m:announce("LANTERN OUT — THE SHIP IS BLIND. MOVE.",3)
    end
    return weapon=="coil" and (charge or 0)>=.45
end

local function throw(m,la,p,from)
    local ring=la.salvo or 0
    for i,s in ipairs(la.shells) do
        local a=(i+ring*.37)*2*math.pi/Lantern.SHELLS
        local off=i==1 and 0 or .46*la.pool
        s.fly={from=add(from,v(0,0,300)),to=add(la.at,v(off*math.cos(a),off*math.sin(a),0)),age=-(i-1)*Lantern.GAP,spin=i*50}
    end
    la.salvo=ring+1
end

-- Promise the ground under the light. Everything that follows lands inside it.
function Lantern.fire(m,p,at)
    local la=m.lantern
    local from=la.from or m:getDeckPoint(Lantern.OFF)
    la.at=at
    la.phase,la.age,la.pool="lock",0,Lantern.POOL
    throw(m,la,p,from)
    W.fxAt(p,"distantCannon",from,.8,1,"lantern_fire")
    W.fxAt(p,"missileFire",from,.6,.8,"lantern_throw")
end

local function land(m,la,p,pos,s,i,runState)
    local to=s.fly.to
    s.fly=nil
    s.actor:SetActorHiddenInGame(true)
    if s.trail then s.trail:show(false) end
    local fire=la.fires[i]
    if fire then fire:burst(to,3.6) else W.vfx(p,"megaBoom",to,1.6) end
    W.vfx(p,"mechBoom",to,2.2)
    W.vfx(p,"excavate",to,1.8)
    W.fxAt(p,"explosion",to,.62+.06*i,.95,"lantern_shell_"..i)
    if to.Z<seaZ(m)+160 then Life.splash(m,to,.35) end
    require("colossus_hazards").strikeDefenders(p,m,to,Lantern.BLAST,460,160,900,"lantern")
    if not pos then return end
    local d=add(pos,to,-1)
    if len(d)<Lantern.BLAST and math.abs(d.Z)<420 then
        local away=unit(v(d.X,d.Y,0))
        if len(away)<.1 then away=v(1,0,0) end
        Lantern.hurt(p,m,pos,to,Lantern.DAMAGE,add(v(0,0,420),away,560))
    end
    if runState and len(d)<9000 then runState.dip=math.max(runState.dip or 0,(1-len(d)/9000)*2.6) end
end

function Lantern.hurt(p,m,pos,source,amount,impulse)
    local tools=p and p.BP_PlayerTools
    if not tools or (tools["Current Player Health"] or 0)<=0 then return end
    local dmg=amount*(m.damageTakenMult or 1)
    tools["Current Player Health"]=math.max(0,tools["Current Player Health"]-dmg)
    if m.stats then m.stats.damageTaken=(m.stats.damageTaken or 0)+dmg end
    if tools["Play Damage Visual Effects"] then pcall(tools["Play Damage Visual Effects"],tools,pos,source,1) end
    if p.CharacterMovement then p.CharacterMovement:SetMovementMode(3,0) p.CharacterMovement.Velocity=impulse end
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

local function sees(m,p,la,from,pos)
    if (m.time or 0)>=(la.lookAt or 0) then
        la.lookAt=(m.time or 0)+.16
        local dir=unit(add(pos,from,-1))
        la.clear=not W.hit(p,add(from,dir,1300),add(pos,v(0,0,40)),nil,{p,la.target,m.lens})
    end
    return la.clear
end

function Lantern.tick(m,p,pos,dt,runState)
    local la=m.lantern
    if not la or dt<=0 then return end
    local from=m:getDeckPoint(Lantern.OFF)
    la.from=from
    local sea=seaZ(m)
    local gone=m.lensHidden or m.stage=="escaped" or m.stage=="failed" or m.stage=="collapse"
    local fighting=alive(m)
    la.age=la.age+dt
    la.rest=math.max(0,la.rest-dt)
    local boss=require("colossus_boss")
    if la.phase=="dark" then
        -- Dead for a while, then it stutters back on like any arc lamp.
        local left=Lantern.DARK-la.age
        la.lit=left<1.6 and (math.sin(m.time*31)*math.sin(m.time*17)>(left/1.6-.55) and .7 or 0) or math.max(0,.6-la.age*2.4)*(math.sin(m.time*60)>0 and 1 or 0)
        if left<=0 then
            la.phase,la.age,la.lit,la.rest="sweep",0,1,3
            la.hp=la.maxHp
            if la.info then la.info.hp=la.hp end
            W.fxAt(p,"alarm",from,.6,.7,"lantern_relit")
        end
    else
        local asleep=m.wake and m.wake<4.6
        la.lit=la.lit+(((gone or asleep) and 0 or 1)-la.lit)*(1-math.exp(-dt*3))
    end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or nil
    local aboard=q~=nil and math.abs(q.X)<9800 and math.abs(q.Y)<6800 and q.Z>-3200
    local prey=fighting and not gone and pos and not aboard and len(add(pos,from,-1))<Lantern.RANGE and not boss.eyeTurn(m)

    -- Patrol: a slow circle, breathing in and out over the water.
    la.yaw=(la.yaw+dt*Lantern.TURN)%360
    local hull=m:getHullFrame()
    -- It walks the water at the range where it last had something to look at.
    local want=14500+5200*math.sin(m.time*.21)
    if prey then want=clamp(math.sqrt((pos.X-hull.X)^2+(pos.Y-hull.Y)^2),8000,24000) end
    la.reach=la.reach and la.reach+(want-la.reach)*(1-math.exp(-dt*.35)) or want
    local reach=la.reach
    local a=math.rad(la.yaw)
    local path=v(hull.X+reach*math.cos(a),hull.Y+reach*math.sin(a),prey and math.max(sea,pos.Z-90) or sea)
    if not la.at then la.at=path end
    local pool=Lantern.POOL
    if la.phase=="sweep" or la.phase=="dark" then
        local d=add(path,la.at,-1)
        la.at=add(la.at,d,math.min(1,9000*dt/math.max(1,len(d))))
        -- The ground under the pool, so a beam on the beach is a beam on the beach.
        if la.phase=="sweep" then
            if prey and la.rest<=0 and Lantern.inside(from,la.at,pool*1.05,pos) and sees(m,p,la,from,pos) then
                la.caught=la.caught+dt
                if la.caught>=Lantern.CATCH then
                    la.phase,la.age,la.lost,la.claimed="hold",0,0,nil
                    la.at=W.copy(pos)
                    W.fxAt(p,"mechTrack",from,.55,.95,"lantern_find")
                    W.fxAt(p,"foghorn",from,1.12,.9,"lantern_horn")
                    if m.stats then m.stats.lanternCaught=(m.stats.lanternCaught or 0)+1 end
                    if not la.told then la.told=true m:announce("THE LANTERN HAS YOU — LEAVE THE LIGHT OR SHOOT THE LENS",3) end
                end
            else la.caught=0 end
        end
    elseif la.phase=="hold" then
        local see=prey and sees(m,p,la,from,pos)
        if see then
            local d=add(pos,la.at,-1)
            la.at=add(la.at,d,math.min(1,Lantern.CHASE*dt/math.max(1,len(d))))
            la.lost=Lantern.inside(from,la.at,pool,pos) and 0 or la.lost+dt
        else la.lost=la.lost+dt end
        if not la.claimed and see and la.lost==0 and boss.claim(m,"lantern",la) then
            la.claimed=true
            la.age=0
        end
        if la.lost>1.1 or not la.claimed and la.age>5 then
            la.claimed=nil
            la.phase,la.age,la.rest,la.caught="sweep",0,Lantern.REST*.5,0
        elseif la.claimed and la.age>=Lantern.HOLD and la.lost==0 then
            local foot=W.hit(p,pos,add(pos,v(0,0,-9000)))
            la.at=foot and W.copy(foot) or v(pos.X,pos.Y,math.min(pos.Z,sea))
            if la.at.Z<sea then la.at.Z=sea end
            Lantern.fire(m,p,la.at)
        end
    elseif la.phase=="lock" then
        if la.age>=Lantern.FLIGHT+Lantern.GAP*(Lantern.SHELLS-1)+.35 then
            la.claimed=nil
            la.phase,la.age,la.rest,la.caught="sweep",0,Lantern.REST,0
        end
    end

    for i,s in ipairs(la.shells) do
        local f=s.fly
        if f then
            f.age=f.age+dt
            local u=f.age/Lantern.FLIGHT
            if u>=1 then land(m,la,p,pos,s,i,runState)
            elseif u>=0 then
                local d=add(f.to,f.from,-1)
                local at=add(add(f.from,d,u),v(0,0,1),5200*4*u*(1-u)*.5)
                s.actor:K2_SetActorLocationAndRotation(at,{Pitch=(f.spin+f.age*310)%360,Yaw=f.spin*3,Roll=f.age*140},false,{},true)
                if u>0 then s.actor:SetActorHiddenInGame(false) if s.trail then s.trail:show(true) s.trail:run(dt,1.6) end end
            end
        end
    end
    for _,f in pairs(la.fires) do if f:age(dt) then f:vec("Shade",.03,.027,.026) f:vec("SunCol",.10,.07,.05) end end

    -- Light: patrol amber, white and hard on the spot it has promised to hit.
    local hot=la.phase=="lock" and 1 or la.phase=="hold" and .35 or 0
    la.hot=(la.hot or 0)+(hot-(la.hot or 0))*(1-math.exp(-dt*7))
    if la.jolt then la.jolt=la.jolt-dt*3 if la.jolt<=0 then la.jolt=nil end end
    local flick=la.jolt and (.35+.65*math.abs(math.sin(m.time*47))) or 1
    local power=la.lit*flick
    local axis=add(la.at,from,-1)
    local dist=len(axis)
    local n=unit(axis)
    local rot={Pitch=math.deg(math.asin(clamp(n.Z,-1,1))),Yaw=math.deg(math.atan(n.Y,n.X)),Roll=0}
    la.dir=n
    local tan=pool/dist
    if la.beam then
        la.beam:show(power>.02)
        if la.beam.on then
            local long=dist*1.12
            la.beam:move(from,rot)
            local wide=(230+long*tan)*1.12/100
            if not la.wide or math.abs(la.wide-wide)>.02 or math.abs(la.long-long)>50 then
                la.wide,la.long=wide,long
                la.beam.actor:SetActorScale3D(v(long/100,wide,wide))
            end
            la.beam:set("Length",long) la.beam:set("Tan",tan)
            la.beam:vec("Axis",n.X,n.Y,n.Z)
            la.beam:vec("Drift",m.time*210,m.time*70,0)
            local g=power*(1.5+2.6*la.hot)
            la.beam:vec("Col",g*(WARM[1]+(HOT[1]-WARM[1])*la.hot),g*(WARM[2]+(HOT[2]-WARM[2])*la.hot),g*(WARM[3]+(HOT[3]-WARM[3])*la.hot))
        end
    end
    local c=la.spot and W.valid(la.spot) and la.spot.SpotLightComponent or nil
    if W.valid(c) then
        la.spot:K2_SetActorLocationAndRotation(from,rot,false,{},true)
        local cone=math.deg(math.atan(tan))
        c:SetOuterConeAngle(math.max(1,cone))
        c:SetInnerConeAngle(math.max(.8,cone*.86))
        c:SetIntensity(power*(5+13*la.hot)*(dist/100)^2)
    end
    if m.lensRot then
        local _,hr=m:getHullFrame()
        m.lensRot.Yaw=(rot.Yaw-hr.Yaw)%360
    end
end

return Lantern
