-- The Scrape: the ship's own electricity. Every lit window belongs to one of
-- eight circuits, so the lamps tell you how much of the machine is still alive.
--   wake    the ship is found asleep on its knees. The boilers catch, the lights
--           climb from the pads to the Crown, the Lantern strikes, the horn goes
--           and it stands up
--   break   losing a system surges and drops every lamp. That circuit stays dead
--   fall    the last ones go out from the Crown down as the hull rolls over
--   turn    Act 2 begins: all out, then on again from the stern to the bow, hard and white now
--   dead    no cooling heart: the lamps burn blue and low. No drive heart: they falter, and so do the engines
--   blind   Act 3: the lens is out and so is every lamp. A few of the lights are lent to the way up, in gold
--   heart   while one is bare the ship is starved: every lamp drops and answers its beat
local W=require("world")
local L=require("colossus_loco")
local v,add=W.v,W.add

local Power={}
Power.ORDER={"leg1","leg4","leg3","leg2","mid","aft","fore","crown"}
Power.WAKE=11
Power.STAND=5.0      -- when it starts to rise
-- What goes dark with each system.
Power.CIRCUIT={tracking={"fore"},cooling={"mid"},hoist={"aft"},drive={"leg1","leg2","leg3","leg4"}}
Power.GLOW=15
Power.GLASS=.27     -- the big fixtures are dirty glass: low enough that the dirt shows
Power.EMBER=.55      -- the coals under the bell hatches, wide open
Power.WATTS=24000
Power.LIGHTS=16
Power.REACH=1900
Power.FLOOD=3000     -- the work lamps under the keel
Power.SMASHED=24     -- burnt-out lamps kept on show at once
-- Gold belongs to an open heart (colossus_tells.lua), so the ship's own lamps burn pale: old
-- tungsten, nearly white. The walk-round with no fight in it keeps its amber.
Power.HUE={
    pale={glow={1,.74,.54},gain=.62,lamp={R=1,G=.78,B=.58,A=1}},
    amber={glow={1,.52,.19},gain=1,lamp={R=1,G=.60,B=.27,A=1}},
    hard={glow={1,.93,.86},gain=.72,lamp={R=1,G=.94,B=.88,A=1}},     -- Act 2
    way={lamp={R=1,G=.70,B=.20,A=1}},                                -- the way to an open heart
    cold={glow={.34,.62,1},gain=.40,lamp={R=.42,G=.68,B=1,A=1}},     -- and with no cooling heart
}
Power.MOOD={.75,.9,1,1}   -- how much of its light the ship spends in each act
Power.STARVED={gap=.45,dark=.04,low=.30,beat=.26}  -- a heart is bare: out for a moment, then low and beating

Power.FALTER={every=2.7,out=.42,low=.18}           -- no drive heart: this often, for this long, down to this
Power.WAY={watts=95000,reach=3600}                 -- a lamp on the way up, at its brightest
Power.OUT=5                                        -- seconds until the last lamp goes when the ship is beaten
-- Where each circuit sits along the hull, in the order the light comes back: 0 stern, 3 bow.
Power.ALONG={aft=0,mid=1,fore=2,crown=3}

local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
-- Has this heart been cut out in the act that is on now?
local function gone(m,id)
    local h=m.hunt
    local o=h and (h.act or 1)>=2 and h.byId and h.byId[id]
    return o and o.dead or false
end
Power.gone=gone
-- 1, or lower while a ship with no drive heart loses its breath.
function Power.breath(m)
    if m.impervious or not gone(m,"drive") then return 1 end
    local k=Power.FALTER
    local s=(m.time or 0)%k.every
    return s<k.out and (s<.07 and .6 or k.low) or 1
end

function Power.group(m,key,pos)
    if key=="dressPit" then return "pit" end   -- the coals under the bell hatches
    if key=="foot" or key=="lower" or key=="upper" or key=="kneeDeck" or key=="dressKnee" then
        local best,near=1,1e12
        for i,leg in ipairs(m.loco.legs) do
            local w=m:toWorld(leg.anklePos)
            local d=(w.X-pos.X)^2+(w.Y-pos.Y)^2
            if d<near then best,near=i,d end
        end
        return "leg"..best
    end
    local q=L.worldToLocal(pos,m:getHullFrame())
    if key=="crown" or q.Z>2500 then return "crown" end
    return q.X>2600 and "fore" or q.X<-2600 and "aft" or "mid"
end

local function paint(c,k)
    if c.sent and math.abs(c.sent-k)<.012*math.max(1,c.sent) then return end
    c.sent=k
    local hue=c.hue or Power.HUE.pale
    local function tint(mid,g)
        W.tint(mid,hue.glow[1]*g,hue.glow[2]*g,hue.glow[3]*g)
    end
    local g=Power.GLOW*hue.gain*k
    if W.valid(c.mid) and c.mid.SetVectorParameterValue then tint(c.mid,g) end
    if W.valid(c.glass) then tint(c.glass,g*Power.GLASS) end
end

-- Pale in the fight, amber on the walk-round. Sent once when it changes.
local function dye(m)
    local hue=m.impervious and Power.HUE.amber or gone(m,"cooling") and Power.HUE.cold
        or m.hunt and not m.hunt.all and (m.hunt.act or 1)>=2 and Power.HUE.hard or Power.HUE.pale
    if m.lampHue==hue then return end
    m.lampHue=hue
    for name,c in pairs(m.circuits or {}) do
        if name~="pit" then c.hue,c.sent=hue,nil paint(c,c.level) end
    end
    for _,l in ipairs(m.dressLamps or {}) do
        if W.valid(l.comp) and l.comp.SetLightColor then l.comp:SetLightColor(hue.lamp,false) end
    end
end

-- The coals are fire, not a lamp: the bell feeds them while everything else sags.
function Power.coals(m,k)
    local c=m.circuits and m.circuits.pit
    if not c then return end
    c.level=k
    if W.valid(c.mid) and c.mid.SetVectorParameterValue then
        -- Dull red at first, orange once the air gets in.
        c.mid:SetVectorParameterValue(FName("Color Tint"),{R=k,G=k*(.10+.16*math.min(1,k/Power.EMBER)),B=.02*k,A=1})
    end
end

-- Hands a mesh slot to its circuit. One dynamic material per circuit for the small
-- lamps and, when the kit has it, one of dirty glass for the ship's own big windows.
function Power.bind(m,actor,comp,slot,key,base,glass)
    if not comp.CreateDynamicMaterialInstance or not W.valid(base) then return false end
    m.circuits=m.circuits or {}
    local name=Power.group(m,key,actor:K2_GetActorLocation())
    local c=m.circuits[name]
    local kind=W.valid(glass) and not key:find("^dress") and "glass" or "mid"
    if c and W.valid(c[kind]) then comp:SetMaterial(slot,c[kind]) return true end
    local mid=comp:CreateDynamicMaterialInstance(slot,kind=="glass" and glass or base,FName("None"))
    if not W.valid(mid) then return false end
    c=c or {level=1}
    c[kind],c.sent=mid,nil
    m.circuits[name]=c
    paint(c,c.level)
    return true
end

-- Caged lamps, pipe runs, festoons and chains on the real walls of the decks,
-- and the light those lamps throw. They hang from the ship's circuits too.
Power.DRESS={dressFore=v(4400,0,0),dressMid=v(0,0,0),dressAft=v(-4400,0,0),dressCrown=v(-400,0,4300),dressKeel=v(0,0,-2800)}
function Power.build(m,p,classes)
    m.dressLamps={}
    m.lampHue=nil
    if not (m.fxClass and next(m.fxClass)) then return end
    m.fxActors=m.fxActors or {}
    local hp,hr=m:getHullFrame()
    local function ride(a)
        m.fxActors[#m.fxActors+1]=a
        a:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    local hung=false
    for key,off in pairs(Power.DRESS) do
        if classes[key] then
            local a=m.spawnTransient(key,L.localToWorld(off,hp,hr),hr,nil,"iron")
            if W.valid(a) then ride(a) hung=true m:registerActor(a,"dress",true,off) end
        end
    end
    if not hung then return end
    -- There are far more lamps than lights. The lights go where you are.
    local list=require("colossus_dress")
    m.dressSpots={table.unpack(list)}
    m.rideSpots={}
    -- The catwalks swing and the hoists climb, so the
    -- lamps on those are found again every frame.
    local decks={}
    for _,route in pairs(m.zone and m.zone.routes or {}) do
        decks[#decks+1]={route.bridge,"dressBridge",list.bridge,"mid"}
        decks[#decks+1]={route.hoist,"dressHoist",list.hoist,route.hoist and (route.hoist.side>0 and "fore" or "aft")}
    end
    for _,d in ipairs(decks) do
        local deck=d[1] and d[1].actor
        local class,spots,circuit=d[2],d[3],d[4]
        if classes[class] and spots and W.valid(deck) then
            local at,rot=deck:K2_GetActorLocation(),deck:K2_GetActorRotation()
            local a=m.spawnTransient(class,at,rot,nil,"iron")
            if W.valid(a) then
                m:registerActor(a,"dress",false)
                m.fxActors[#m.fxActors+1]=a
                a:K2_AttachToActor(deck,FName("None"),1,1,1,false)
                for _,s in ipairs(spots) do
                    local spot={s[1],s[2],s[3],circuit,s[5],s[6],s[7],s[8],s[9],deck=deck,at=v(s[1],s[2],s[3]),bulb=v(s[6],s[7],s[8])}
                    m.dressSpots[#m.dressSpots+1]=spot
                    m.rideSpots[#m.rideSpots+1]=spot
                end
            end
        end
    end
    Power.ride(m)
    for i=1,math.min(Power.LIGHTS,#m.dressSpots) do
        local a=W.lamp(p,L.localToWorld(v(0,0,0),hp,hr),Power.HUE.pale.lamp,Power.REACH,0)
        if W.valid(a) then
            ride(a)
            m.dressLamps[#m.dressLamps+1]={comp=a.PointLightComponent}
        end
    end
end

-- Where the lamps on the moving decks are now, in hull space. Give it a set of decks
-- to bring only those up to date.
function Power.ride(m,only)
    if #(m.rideSpots or {})==0 then return end
    local hp,hr=m:getHullFrame()
    local deck,o,x,y,z
    for _,s in ipairs(m.rideSpots) do
        if only and not only[s.deck] then goto skip end
        if s.deck~=deck then
            if not W.valid(s.deck) then return end
            deck=s.deck
            -- The deck's own frame seen from the hull: its origin and three axes.
            local at,rot=W.copy(deck:K2_GetActorLocation()),deck:K2_GetActorRotation()
            rot={Pitch=rot.Pitch,Yaw=rot.Yaw,Roll=rot.Roll}
            o=L.worldToLocal(at,hp,hr)
            local function axis(p) return add(L.worldToLocal(L.localToWorld(p,at,rot),hp,hr),o,-1) end
            x,y,z=axis(v(1,0,0)),axis(v(0,1,0)),axis(v(0,0,1))
        end
        local a,b=s.at,s.bulb
        s[1]=o.X+x.X*a.X+y.X*a.Y+z.X*a.Z
        s[2]=o.Y+x.Y*a.X+y.Y*a.Y+z.Y*a.Z
        s[3]=o.Z+x.Z*a.X+y.Z*a.Y+z.Z*a.Z
        s[6]=o.X+x.X*b.X+y.X*b.Y+z.X*b.Z
        s[7]=o.Y+x.Y*b.X+y.Y*b.Y+z.Y*b.Z
        s[8]=o.Z+x.Z*b.X+y.Z*b.Y+z.Z*b.Z
        ::skip::
    end
end

-- Hand each light to one of the nearest lamps. A lamp loses its light only
-- after fading out, because its share runs to zero at the edge of the set.
function Power.assign(m,q)
    local near={}
    for i,s in ipairs(m.dressSpots) do
        if not (m.smashed and m.smashed[i]) then
            near[#near+1]={i=i,d=math.sqrt((s[1]-q.X)^2+(s[2]-q.Y)^2+(1.6*(s[3]-q.Z))^2)}
        end
    end
    table.sort(near,function(a,b) return a.d<b.d end)
    local n=0
    for _,l in ipairs(m.dressLamps) do if not l.way then n=n+1 end end
    m.lampEdge=near[n+1] and near[n+1].d or math.huge
    local want={}
    for i=1,math.min(n,#near) do want[near[i].i]=true end
    local free={}
    for _,l in ipairs(m.dressLamps) do
        if l.way then      -- lent out
        elseif l.spot and want[l.spot] then want[l.spot]=nil else free[#free+1]=l end
    end
    for i=1,math.min(n,#near) do
        local k=near[i].i
        if want[k] then
            local l=table.remove(free)
            local s=m.dressSpots[k]
            l.spot,l.circuit,l.seed=k,s[4],k
            l.at=v(s[1],s[2],s[3])
            W.poseLight(l.comp,l.at)
            local reach=s[5] and Power.FLOOD or Power.REACH
            if l.reach~=reach and l.comp.SetAttenuationRadius then l.reach=reach l.comp:SetAttenuationRadius(reach) end
        end
    end
end

-- Act 3, blind: these lights go to the points that lead up to the heart (m.signal.way), and come back after.
local function lead(m,way)
    for i,l in ipairs(m.dressLamps or {}) do
        local q=way and way.points[i]
        if q then
            if l.way~=q then
                if not l.way and l.comp.SetLightColor then l.comp:SetLightColor(Power.HUE.way.lamp,false) end
                l.way,l.spot,l.at=q,nil,q
                W.poseLight(l.comp,q)
                if l.reach~=Power.WAY.reach and l.comp.SetAttenuationRadius then l.reach=Power.WAY.reach l.comp:SetAttenuationRadius(l.reach) end
            end
            local want=Power.WAY.watts*(way.level[i] or 0)
            if l.sent~=want then l.sent=want l.comp:SetIntensity(want) end
        elseif l.way then
            l.way,l.sent=nil,0
            l.comp:SetIntensity(0)
            if l.comp.SetLightColor then l.comp:SetLightColor((m.lampHue or Power.HUE.pale).lamp,false) end
            m.lampsAt=0
        end
    end
end

-- Any lamp can be shot out, and stays out. The glass is part of one big mesh, so
-- a sooty shell goes over the bulb and the light goes to the next lamp along.
function Power.shoot(m,p,eye,point,weapon)
    if not eye or not point or not m.dressSpots or #(m.dressLamps or {})==0 then return end
    Power.ride(m)
    local hp,hr=m:getHullFrame()
    local a,b=L.worldToLocal(eye,hp,hr),L.worldToLocal(point,hp,hr)
    local d=add(b,a,-1)
    local len=W.len(d)
    if len<1 then return end
    d=v(d.X/len,d.Y/len,d.Z/len)
    local best,near
    for i,s in ipairs(m.dressSpots) do
        if s[6] and not (m.smashed and m.smashed[i]) then
            local x,y,z=s[6]-a.X,s[7]-a.Y,s[8]-a.Z
            local t=x*d.X+y*d.Y+z*d.Z
            if t>0 and t<len+30 and (not near or t<near) then
                local off=math.sqrt(math.max(0,x*x+y*y+z*z-t*t))
                if off<(weapon=="shotgun" and 34 or 12)+s[9]*.5 then best,near=i,t end
            end
        end
    end
    if not best then return end
    local s=m.dressSpots[best]
    m.smashed=m.smashed or {}
    m.smashed[best]=true
    m.lampsAt=0
    local at=L.localToWorld(v(s[6],s[7],s[8]),hp,hr)
    W.vfx(p,"sparks",at,1.5)
    W.fxAt(p,"spark",at,1,.9,"lamp_out",.05)
    W.fxAt(p,"blast",at,1.7,.34,"lamp_pop",.05)
    m.soot=m.soot or {}
    local n=(m.sootAt or 0)%Power.SMASHED+1
    m.sootAt=n
    local size=v((s[9]+3)/100,(s[9]+3)/100,(s[9]*1.05+14)/100)
    local shell=m.soot[n]
    if not W.valid(shell) then
        shell=W.box(p,at,v(100,100,100),"metalBlack",false,false,hr)
        m.soot[n]=shell
        m.fxActors=m.fxActors or {}
        m.fxActors[#m.fxActors+1]=shell
        shell:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
    if s.deck or m.sootRode then
        m.sootRode=true
        shell:K2_AttachToActor(s.deck or m.hullRoot,FName("None"),1,1,1,false)
    end
    shell:SetActorHiddenInGame(false)
    shell:K2_SetActorLocationAndRotation(at,hr,false,{},true)
    shell:SetActorScale3D(size)
    if m.stats then m.stats.lampsShot=(m.stats.lampsShot or 0)+1 end
    return best
end

function Power.reset(m)
    m.smashed=nil
    m.sootAt=0
    for _,a in ipairs(m.soot or {}) do if W.valid(a) then a:SetActorHiddenInGame(true) end end
    m.power=1
    m.surge=nil
    m.lampsBroken=0
    m.heartsOut=nil      -- counted on the first tick: a checkpoint starts with some already out
    m.lampsAt=0
    lead(m,nil)
    m.wake=nil
    if m.fresh and m.fxClass and next(m.fxClass) and not Power.skipWake then
        m.wake=0
        m.power=0
        local k=m.loco
        k.kneel,k.kneelTarget=1,1
        m.lastKneelTarget=1
        for _,c in pairs(m.circuits or {}) do c.level=0 paint(c,0) end
    else
        for _,c in pairs(m.circuits or {}) do c.level=1 paint(c,1) end
    end
    m.fresh=nil
end

function Power.asleep(m) return m.wake~=nil and m.wake<Power.STAND+4 end

-- 0..1: how far a lamp group has come up at this point of the waking.
function Power.waking(t,index) return Power.strike(t-2.0-(index-1)*.30) end
-- One group coming on, t seconds after its breaker closed.
function Power.strike(t)
    local u=clamp(t/.5,0,1)
    if u<=0 or u>=1 then return u end
    -- Contactors bounce before they hold.
    return u<.25 and .8 or u<.45 and .05 or u<.6 and .9 or u<.72 and .25 or 1
end

local function wake(m,p,dt)
    m.wake=m.wake+dt
    local t=m.wake
    local hull=m:toWorld(m.loco.hullPos)
    local b=m.boss
    if b then b.recoverUntil=math.max(b.recoverUntil or 0,(m.time or 0)+.5) b.bellAge=0 b.eyeAge=0 end
    local function cue(mark) return t>=mark and t-dt<mark end
    if cue(1.2) then
        W.fxAt(p,"machineFar",hull,.55,1,"wake_turn")
        W.fxAt(p,"stoneShake",hull,.6,.8,"wake_shake")
        m.loco.staggerT=0
    end
    for i=1,#Power.ORDER do
        if cue(2.0+(i-1)*.30) then W.fxAt(p,"heavyDoor",hull,.9+.07*i,.75,"wake_breaker",0) end
    end
    if cue(4.6) then W.fxAt(p,"mechTrack",m:getDeckPoint(v(-920,-20,14860)),.6,.9,"wake_lantern") end
    if cue(Power.STAND) then
        W.fxAt(p,"foghorn",hull,.62,1,"wake_horn")
        W.fxAt(p,"horn",hull,.5,.8,"wake_horn2")
        require("colossus_life").scare(m,1.3)
        m:setKneel(false)
        -- Thirty years of rust and nesting come off the belly.
        for _,o in ipairs({v(4200,-1800,-2700),v(4200,1800,-2700),v(0,-2300,-2800),v(0,2300,-2800),v(-4200,-1800,-2700),v(-4200,1800,-2700)}) do
            W.vfx(p,"fallingDirt",m:getDeckPoint(o),7)
            W.vfx(p,"excavate",m:getDeckPoint(o),3)
        end
    end
    if t>Power.STAND and t<Power.STAND+4.5 and math.floor(t/.9)~=math.floor((t-dt)/.9) then
        local n=math.floor(t/.9)
        W.vfx(p,"steam",m:getDeckPoint(v(({4800,-4800})[n%2+1],({-3900,3900})[math.floor(n/2)%2+1],-2300)),5)
        W.fxAt(p,"hiss",hull,.5,.9,"wake_steam")
    end
    if t>=Power.WAKE then m.wake=nil end
end

function Power.tick(m,p,dt,pos)
    if dt<=0 then return end
    local dm=m.dismantle
    local broken=dm and dm.broken or 0
    if m.wake then wake(m,p,dt) end
    if broken>(m.lampsBroken or 0) then
        m.surge=0
        if m.lantern then m.lantern.jolt=1.6 end
        require("colossus_life").scare(m,1.2)
        local hull=m:toWorld(m.loco.hullPos)
        W.fxAt(p,"foghorn2",hull,.78,1,"power_cry")
        W.fxAt(p,"metalScreech",hull,.7,.8,"power_screech")
        for _,o in ipairs({v(5400,-3300,-600),v(1800,3300,-600),v(-1800,-3300,-600),v(-5400,3300,-600)}) do W.vfx(p,"steam",m:getDeckPoint(o),4.6) end
    end
    m.lampsBroken=broken
    -- A heart cut out is the same blow to the supply. Its own noise is enough.
    local out=0
    for _,o in ipairs(m.hunt and m.hunt.hearts or {}) do if o.dead and o.kind~="tendon" then out=out+1 end end
    if out>(m.heartsOut or out) then
        m.surge=0
        if m.lantern then m.lantern.jolt=1.6 end
    end
    m.heartsOut=out
    dye(m)
    if m.surge then m.surge=m.surge+dt if m.surge>2.4 then m.surge=nil end end
    local dead={}
    for id,names in pairs(Power.CIRCUIT) do
        local sys=dm and dm.byId and dm.byId[id]
        if sys and sys.destroyed or gone(m,id) then for _,n in ipairs(names) do dead[n]=true end end
    end
    local fall=m.collapse and m.collapse.active and (m.loco.collapseProgress or 0) or m.stage=="escaped" and 1 or 0
    local now=m.time or 0
    local hunt=m.hunt
    -- Both hearts out: it dies the way it dies in the fall, only slower.
    if fall==0 and hunt and (hunt.act or 1)>=2 and hunt.phase=="won" and not m.impervious then
        m.outAt=m.outAt or now
        fall=clamp((now-m.outAt)/Power.OUT,.001,1)
    else m.outAt=nil end
    local breath=Power.breath(m)
    local signal=m.signal
    local quiet=signal and (signal.still or 0)>.05
    if breath<1 and (m.breathed or 1)==1 and fall==0 and not quiet then
        W.fxAt(p,"machineFar",m:toWorld(m.loco.hullPos),.36,1,"drive_falter",1,"tell")
    end
    m.breathed=breath
    local sum=0
    local sag=require("colossus_boss").sag(m)
    if require("colossus_tells").count(m)==0 then sag=1 end   -- three dips for three blows, no more
    if not m.impervious and m.hunt and not m.hunt.all then sag=sag*(Power.MOOD[m.hunt.act] or 1) end
    -- Act 3 has its hand on the main switch: the turn, the blindness, and coming back from it.
    local main=signal and not m.wake and signal.lamps or 1
    if main~=1 then sag=sag*main
    elseif signal and signal.openAge then
        -- Steps of a twenty-fifth: smooth to the eye, and most frames send nothing.
        local s=Power.STARVED
        sag=sag*(signal.openAge<s.gap and s.dark or math.floor((s.low+s.beat*(signal.swell or 0))*25+.5)/25)
    end
    for i,name in ipairs(Power.ORDER) do
        local c=m.circuits and m.circuits[name]
        local want=1
        if m.wake then want=Power.waking(m.wake,i)
        elseif signal and signal.turn and fall==0 then
            local n=Power.ALONG[name]
            if not n then n=m.loco.legs[tonumber(name:match("%d"))].spec.hip.X<0 and 0 or 2 end
            local look=require("colossus_tells").LOOK.turn
            want=dead[name] and .015 or Power.strike(signal.turn-look.dark-n*look.step)
        elseif fall>0 then
            local out=.12+.10*(#Power.ORDER-i)
            want=fall>out and 0 or (math.sin(now*37+i*5)*math.sin(now*23+i)>-.25 and 1 or .12)
        elseif dead[name] then
            -- A cut circuit still arcs now and then.
            local s=(now*.37+i*.31)%1
            want=s<.035 and .5 or .015
        end
        if m.surge then
            local s=m.surge
            local k=s<.14 and 2.6 or s<.62 and .02 or (math.sin(s*41+i*2)>.9-1.1*(s-.62) and 1 or .12)
            want=want*k
        end
        want=want*sag*breath
        sum=sum+want
        if c then
            c.level=want
            paint(c,want)
        end
    end
    m.power=sum/#Power.ORDER
    local q=pos and m.dressSpots and #m.dressLamps>0 and L.worldToLocal(pos,m:getHullFrame()) or nil
    lead(m,signal and signal.way)
    if q and now>=(m.lampsAt or 0) then
        m.lampsAt=now+.2
        Power.ride(m)
        Power.assign(m,q)
    elseif q then
        -- Between hand-outs only the decks that hold a light need following.
        local lit
        for _,l in ipairs(m.dressLamps or {}) do
            local s=l.spot and m.dressSpots[l.spot]
            if s and s.deck then lit=lit or {} lit[s.deck]=true end
        end
        if lit then Power.ride(m,lit) end
    end
    for _,l in ipairs(m.dressLamps or {}) do
        local s=l.spot and m.dressSpots[l.spot]
        if s then
        -- Half a centimetre of a lamp's own movement does not show in its light.
        local o=l.at
        if s.deck and q and (not o or math.abs(o.X-s[1])+math.abs(o.Y-s[2])+math.abs(o.Z-s[3])>.5) and W.valid(l.comp) then
            l.at=v(s[1],s[2],s[3])
            W.poseLight(l.comp,l.at)
        end
        local c=m.circuits and m.circuits[l.circuit]
        local k=c and c.level or m.power
        -- A tired filament breathes. A dead circuit leaves one emergency lamp in three.
        k=k*(.93+.07*math.sin(now*7.3+l.seed*2.1)*math.sin(now*2.9+l.seed))
        if dead[l.circuit] and l.seed%3==0 and not m.surge then
            -- Beaten, the ship does not even have those.
            k=math.max(k,.35*math.min(1,main)*(m.outAt and 1-fall or 1))
        end
        if q then
            local d=math.sqrt((s[1]-q.X)^2+(s[2]-q.Y)^2+(1.6*(s[3]-q.Z))^2)
            l.share=clamp((m.lampEdge-d)/(.22*m.lampEdge+1),0,1)
        end
        local want=m.smashed and m.smashed[l.spot] and 0 or Power.WATTS*(s[5] or 1)*k*(l.share or 1)
        if not l.sent or math.abs(l.sent-want)>.01*Power.WATTS or want==0 and l.sent~=0 then
            l.sent=want
            if W.valid(l.comp) then l.comp:SetIntensity(want) end
        end
        end
    end
end

return Power
