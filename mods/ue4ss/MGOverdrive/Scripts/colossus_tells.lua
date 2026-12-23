-- The Scrape: how it tells you. Owner: Read (hq/plans/hunt-contract.md).
--   heart   the one gold thing on the ship. Dark when shut; open, it beats: a light that swells
--           on the sea and the hull, a gold shaft down to the water, sparks climbing both flanks,
--           glints on the sea under it, thick in the middle, and a double thump
--   tendon  the same gold, small: glass, sparks and a thin shaft on the heart that hangs out of a
--           knee. It borrows the lamp of the lock that was shot off it
--   locks   ORANGE and steady while a shot can hurt it: lamp, beam and embers. Dark when shut. The
--           open one nearest you burns at full, the others at half. Never beats
--   tells   every warning in m.tells. One look and one sound for each kind, sound first, drawn
--           exactly where it will hurt. Who fires it draws the blow; this only draws the warning
--   ribs    Act 2. Shut is dark. Breathing: steam, and the very orange of a knee lock. Bare: a gold
--           shaft straight out of the flank, seen from far off. The last four seconds it narrows and stutters
--   hand    Act 2. A red-hot line from the grab to where it will bite, and red light on your own hands from
--           the side it comes from. Stuck, it goes white, and gold leaks round the door it is in
--   heat    Act 2. The plate you hang from glows, dull red to white, and the glow climbs your line to you
--   turn    Act 2 starts: every lamp out, then on again from the stern to the bow, a cry, and the grab stirs
--           Act 2 has no knee locks, so their four lamps are lent out: two ribs, the hand, the heat
--   turn 3  the last heart of Act 2 dies: dark, silence, then the one lamp on the Crown, and it looks at you
--   iris    Act 3. Open it is ORANGE: a ring round the lens, embers, the lamp house lit. Your hands go white to red
--   lance   the place it burns glows, lit red and hissing
--   dark    the lens bursts and every lamp goes. Gold runs up the hull to the heart on its back
--   thrash  groaning, rust and red light on the side that is coming
--           Act 3 borrows it all from Act 2: rib lamps for heart and iris, hand lamp, heat lamp for the burn
--   lessons the first of each kind also says the answer, once a session
-- One rule for the colours: orange, shoot. Gold, cut. Red or white hot is coming at you.
-- Everything is built once and reused. Nothing here moves or changes unless it has to.
-- m.signal is what the lamps, the weather and the HUD read: see the end of Tells.tick.
local W=require("world")
local L=require("colossus_loco")
local Fx=require("colossus_fx")
local Threat=require("colossus_threat")
local Hunt=require("colossus_hunt")
local v,add,len=W.v,W.add,W.len

local Tells={}
Tells.ACTORS=6            -- lights: one heart, four knees, one warning. The rest are fx swarms

-- Every number of every look. Colours are light, not paint: above 1 it glows.
Tells.LOOK={
    heart={
        light={1,.70,.20}, radius=12000, rest=130000, swell=420000,   -- the light in the heart
        flare=2.2, flareTime=2.0,       -- it opens brighter than it beats
        skin={rest=3.5,swell=15},       -- its glass. Shut it is black
        halo={size=170,grow=520,heat=9},
        shaft={r0=130,tan=.42,rest=.9,swell=3.4,ref=520},
        sparks={rise=2600,spread=420,size=26,density=.8,heat={18,30,20}},
        flank={out=5300,rise=12500,spread=460,size=46,density=.95,heat={26,44,30},rate=.16},
        -- Light on moving water: two discs of small dashes that come and go, one inside the other.
        glint={shade={9,6.1,1.5},life=1.1,out=260,rest=.35,
            {radius=1900,size=17,density=1},{radius=5600,size=20,density=.9}},
        dub=.30, dubSize=.62,           -- the second thump: when in the beat, how strong
        hurt=.35,                       -- seconds it stutters after a hit
        burst={radius=700,out=5200,up=2600,life=2.6,size=90,shade={9,6,1.3},light=1600000,fade=1.1},
    },
    -- The small gold: what differs from the heart above.
    tendon={
        radius=5200, rest=50000, swell=150000,
        halo={size=70,grow=200},
        shaft={r0=55,tan=.10,ref=200},
        sparks={rise=1100,spread=170,size=20},
        burst={radius=250,out=2600,up=1500,size=46,life=1.8,light=600000},
        pitch=1.5, volume=.5,           -- a lighter, quicker-sounding thump
    },
    lock={
        light={1,.47,.05}, radius=3600, watts=90000,
        beam={col={9.0,4.2,.40},length=3200,r0=60,tan=.20,ref=150,dip=-32},   -- up and out, clear of the hull
        embers={rise=1700,spread=210,size=38,density=.8,heat={30,18,6},rate=.42},
        far=.55,                        -- the open ones that are not the nearest
        ajar=.35,                       -- on its way open, not yet to be hurt
        flare=1.0, flareTime=.6,        -- it opens brighter than it burns
        keep=.8,                        -- another knee must be this much nearer to take over
        roll=.35,                       -- they light up one after another: one, two, three, four
        off=.28,
    },
    flak={
        open=.8,                        -- the ring starts this many radii wider than the burst
        ring={size=17,rush=1500,life=.30,density=.62,shade={6,.07,.06},opacity=1},
        core={size0=22,size1=70,spread=60,density=.45,heat={34,5,3},rate=1.5},
        line={width=16,size=9,speed=3200,life=.32,density=.20,from=350,shade={7,.6,.10},opacity=.85},
        turn={1,.66,.42},               -- three at once: the next to burst is the brightest
        step=1.13,                      -- and each one of a salvo clicks a little higher
        missed=.22,                     -- how much of it is left once your course is clear of it
        lead=.08,
    },
    stomp={
        -- A hard line of dashes where it stops being safe, and glints filling it from the foot out.
        edge={shade={8,.30,.07},size=38,density=1,out=300,life=.5}, fill={shade={6,.24,.06},size=22,density=1,out=220,life=.7},
        spray={size=52,up=620,up2=1250,life=1.0,density=.6,opacity=.8,shade={2.2,.26,.10}},
        lamp={watts=150000,radius=5200,height=420},
        reach=16000,                    -- further off than this it is not your problem
        lead=.12,
    },
    toll={
        gap=.8,                         -- between the three beats. An attack may say w.beat
        sky={.30,.46,.74}, back=4.5,    -- how far the daylight drops on each, and how fast it returns
        dip={1.0,1.7,3.4},
        lamp={watts={50000,90000,260000},radius=4200,fade=.45},
        pick={.36,.24,.12},             -- three ticks run up to the third beat, and to no other
    },
    -- Steam at a knee: a white hot lane along its line, thin at first, as wide as the blow when it comes.
    blast={
        lane={size=20,speed=5200,life=.30,density=.85,shade={8,8.6,9.4},thin=.18},
        core={size0=30,size1=130,spread=80,density=.7,heat={26,52,162},rate=1.6},
        length=5200, width=430, lead=.08,   -- as far as the steam goes, and its width half way out
    },
    -- A leg coming round: dashes streaming down the path of the foot, the way it will go.
    swat={
        lane={size=34,speed=6500,life=.34,density=.95,shade={5,.06,.05},wide=.55},
        lamp={watts=170000,radius=5200},
        seen=.4, lead=.10,
        rush={every=.17,pitch={.42,.95},volume={.35,1.0}},
    },
    -- A bullet on gold: cold, and off it goes.
    bounce={size=7,radius=18,up=2300,out=900,life=.42,density=.32,shade={2.6,5.4,10},every=.06},
    red={1,.10,.03},
    rib={
        light={1,.70,.20}, radius=11000, rest=150000, swell=420000, out=420,
        shaft={length=7000,r0=190,tan=.13,ref=420,dip=12,rest=1.4,swell=4.2},
        sparks={rise=2300,spread=420,size=34,density=.95,heat={26,44,30}},
        halo={size=240,grow=760,heat=12},
        steam={Rise=1700,Spread=190,Size0=110,Size1=760,Swirl=260,Opacity=.5,FadePow=1.2,Erode=.55}, blow=1300, above=260,
        last=4, blink={2,6}, dim=.10,   -- the end of it: blinks a second, first and last, and what is left between them
        leak=.42,                       -- how bright the crack is while the grab is still in the door
        burst={radius=600,out=4600,up=2200,life=2.4,size=80,light=1400000},
    },
    hand={
        lane={size=62,wide=430}, seen=.45, lead=.10, rear=1.3,
        beam={col={9,.14,.08},r0=150,tan=.012,ref=230,low=.30},
        ring={radius=640,open=1.4,size=46,rush=1500,life=.34,density=.9,shade={6,.07,.06}},
        core={spread=420,size0=40,size1=150,heat={20,.7,.6},white={26,52,162},rate=1.4},
        near={gap=270,up=30,watts=70000,radius=1700},      -- on your hands, from its side
        strike={watts=190000,radius=6000},
        stuck={watts=260000,radius=5200,light={.86,.93,1},sparks=.4,time=1.5},
        rush={every={.26,.10},pitch={.36,.90},volume={.45,1.0}},
        reach=2200,                     -- a door this near the buckets is the one they are in
    },
    heat={
        from=.04, steps=12,
        patch={r0=130,r1=520,size=15,life=.5,density=1}, stand=1.5,
        fuse={wide=7,size=6,speed=900,life=.4,density=.9},
        lamp={watts={14000,170000},radius=2800},
        hiss={every=.30,pitch={.62,1.70},volume={.16,1.0}},
    },
    turn3={
        time=5.0, out=.16, eye=2.0, look=2.8, back=3.8,     -- lamps out, silence, the eye strikes, it looks, the rest follow
        watts=1100000, radius=9000, hands=52000, sky=.55,
    },
    eye={
        steps=16, hands=70000,
        out=2800, radius=720, angle=.075, shut=.45,         -- the ring: cm, or this share of the distance if that is more
        ring={size=70,grain=.0085,out=330,life=.5,density=1,shade={9,1.1,.12}}, rim=.80,     -- redder than a lock: it burns in front of a white lamp
        embers={rise=2600,spread=300,size=44,grain=.0040,density=.9,heat={30,18,6},rate=.45},
        watts=420000, lampRadius=6000,
        hiss={every={.30,.07},pitch={.60,1.90},volume={.45,1.0}},
    },
    lance={
        shade={6,.07,.06}, radius=280, ember=190,           -- as wide as the burn (Lantern.BURN)
        sky=30000,                                          -- how long colossus_lantern.lua makes a burn that meets nothing
        keep=700,                                           -- nothing is drawn this near your eye
        lamp={watts=260000,radius=5200}, hiss=.11,
    },
    dark={
        flash=.14, surge=2.2, watts=2400000, radius=16000, fade=1.2, cry=.45, stir=1.6, sky=.50,
        burst={radius=700,out=5600,up=2900,life=3.0,size=95,shade={8,8.6,9.4}},
    },
    way={
        after=.7, step=.16, pace=.9, low=.35, wide=70,
        lane={size=30,speed=2600,life=.6,density=.9,shade={9,6.1,1.5}},
    },
    sight={
        light={1,.70,.20}, radius=12000, rest=190000, swell=480000, out=500,
        shaft={length=11000,r0=230,tan=.085,ref=520,rest=1.6,swell=4.4},
        over={length=8000,r0=190,tan=.13,ref=420,dip=10},
        sparks={rise=3600,spread=480,size=44,density=.95,heat={26,44,30}},
        halo={size=280,grow=900,heat=12},
        last=4, blink={2,7}, dim=.10,
        burst={radius=700,out=5600,up=3200,life=3.0,size=95,light=2400000},
    },
    thrash={
        out=5600, watts=230000, radius=7500,
        groan={every={.34,.14},pitch={.42,.85},volume={.6,1.0}},
    },
    turn={
        time=4.8, dark=.9, step=.22,    -- lamps out until here, then one stretch of the ship after another
        cry=2.1, stir=2.6, every=.55, sky=.55, watts=150000, eye=.16,
    },
}
-- key, pitch, volume. One sound for each kind, and it comes before the picture.
Tells.SOUND={
    lub={"mechStep",.44,1.0}, dub={"mechStep",.56,.72}, chest={"bell",.30,.30},
    lock={"heavyDoor",1.25,.55},
    flak={"mechTrack",1.45,.85},
    stomp={"creak3",.40,1.0},
    swat={"metalScreech",.50,.5}, rush={"air",1,1},
    bounce={"ring",.46,.55},
    hand={"hoist",.55,1.0}, winch={"gear",.50,.9}, stuck={"metalScreech",.80,.8},
    breath={"hiss",.62,.8}, last={"mechStep",1.5,.6}, heat={"hiss",1,1},
    cry={{"foghorn2",.50,1.0},{"roar",.42,.9}}, stir={"creak3",.55,1.0}, sag={"machineFar",.45,1.0}, relay={"heavyDoor",.80,.8},
    look={{"foghorn",.72,1.0},{"mechTrack",.45,1.0}},
    burst={{"explosion",.62,1.0},{"mechDeath",.70,1.0}},
    lean={"gear",.42,1.0}, groan={"creak2",1,1},
    toll={{"bell",.74,.55},{"bell",.64,.75},{"bell",.50,1.0}}, pick={"ring",{.95,1.12,1.32},.34},
}
Tells.LESSON={
    flak="CHANGE COURSE",stomp="GET OFF THE WATER",toll="LET GO ON THREE",heart="CUT IT AT SPEED",
    tendon="CUT THE GOLD",kneeblast="MOVE ASIDE",swat="TURN AWAY",
    latch="SHOOT THE LATCH",rib="CUT THE GOLD",hand="TURN LATE",heat="KEEP MOVING",
    iris="SHOOT THE OPEN EYE",lance="TURN HARD OR HIDE",sight="CLIMB TO THE GOLD",shake="HOOK ON AND HOLD",
}
Tells.RANK={iris=3,lance=3,sight=4,shake=2,flak=1,kneeblast=1,latch=1,heat=2,rib=3,hand=4,stomp=2,swat=2,tendon=3,heart=3,toll=4}   -- a bigger lesson may talk over a smaller one
Tells.LESSON_TIME=2.4
Tells.FLAKS=6             -- marks in the air at once: two salvos of three
Tells.QUIET=1.4           -- no lightning this close to a set piece landing
Tells.HUSH=4              -- nor this soon after a heart opens

local taught={}
function Tells.newSession() taught={} end

local LOOK,SOUND=Tells.LOOK,Tells.SOUND
local hideAct3          -- further down, with the rest of Act 3
local LEVEL={Pitch=0,Yaw=0,Roll=0}
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function rgb(c) return {R=c[1],G=c[2],B=c[3],A=1} end
local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end
local function play(p,s,pos,channel,volume,cooldown)
    W.fxAt(p,s[1],pos,s[2],s[3]*(volume or 1),channel,cooldown or .12,"tell")
end

-- A light of ours. Its strength and place are sent only when they change enough to see.
local function light(p,m,keep,c,radius)
    local a=W.lamp(p,m:toWorld(v(0,0,-6000)),rgb(c),radius,0)
    if not W.valid(a) then return end
    keep(a)
    return {actor=a,comp=a.PointLightComponent,sent=0,radius=radius,color=c}
end
local function shine(l,watts)
    if not l or l.sent==watts or watts>0 and math.abs(watts-l.sent)<=.02*math.max(watts,l.sent) then return end
    l.sent=watts
    if W.valid(l.comp) then l.comp:SetIntensity(watts) end
end
local function carry(l,parent,pos)
    if not l or not W.valid(parent) or not l.actor.K2_AttachToActor then return end
    if l.actor.K2_SetActorLocation then l.actor:K2_SetActorLocation(pos,false,{},true) end
    l.actor:K2_AttachToActor(parent,FName and FName("None") or nil,1,1,1,false)
end
local function shift(l,pos,radius)
    if not l then return end
    if l.radius~=radius and W.valid(l.comp) and l.comp.SetAttenuationRadius then
        l.radius=radius
        l.comp:SetAttenuationRadius(radius)
    end
    if l.at and len(add(pos,l.at,-1))<25 then return end
    l.at=W.copy(pos)
    W.place(l.actor,pos,LEVEL)
end
local function spread(l,radius)
    if not l or l.radius==radius then return end
    l.radius=radius
    if W.valid(l.comp) and l.comp.SetAttenuationRadius then l.comp:SetAttenuationRadius(radius) end
end
local function show(h,on) if h then h:show(on) end end
local function hue(l,c)
    if not l or l.color==c then return end
    l.color=c
    if W.valid(l.comp) and l.comp.SetLightColor then l.comp:SetLightColor(rgb(c),false) end
end
-- A point the owner may give as a table or as a function.
local function where(x) if type(x)=="function" then return x() end return x end

-- 0..1 through one beat: a hard thump, a softer one, then dark until the next.
local function thump(x) return x<0 and 0 or math.min(1,x/.04)*math.exp(-6.5*math.max(0,x-.04)) end
function Tells.swell(beat,dub)
    return clamp(math.max(thump(beat),LOOK.heart.dubSize*thump(beat-(dub or LOOK.heart.dub))),0,1)
end

-- The glass of the vessel is wired to the ship's lamps. A heart lights itself.
local function glass(m,o)
    if not W.valid(o.actor) then return {} end
    local c=o.actor.StaticMeshComponent
    if not W.valid(c) or not c.GetNumMaterials or not c.GetMaterial then return {} end
    local wired={}
    for _,k in pairs(m.circuits or {}) do
        for _,mid in pairs({k.mid,k.glass}) do if W.valid(mid) then wired[mid:GetAddress()]=true end end
    end
    local list={}
    for i=0,c:GetNumMaterials()-1 do
        local mat=c:GetMaterial(i)
        if W.valid(mat) and wired[mat:GetAddress()] then
            list[#list+1]=W.glow(c,i,.02,.014,.004)
        end
    end
    return list
end

local function buildTendon(m,o)
    local k,small=LOOK.heart,LOOK.tendon
    local g={o=o,small=true,beat=0,n=0,hp=o.hp,hurt=0,pool={},flanks={}}
    local body=W.valid(o.actor) and o.actor.K2_GetActorLocation and o.actor or nil
    local at=body and W.copy(body:K2_GetActorLocation()) or m:toWorld(v(0,0,-6000))
    g.glass=glass(m,o)
    local function ride(kind,set,rot)
        return Fx.make(m,kind,{parent=body,pos=at,rot=rot or LEVEL,upright=true,hidden=true,set=set})
    end
    g.halo=ride("Plume",{Rise=40,Spread=80,Size0=small.halo.size,Size1=small.halo.grow,Swirl=30,Density=.16,Opacity=.5,FadePow=.9,
        HeatFall=.4,Erode=.2,Wind={0,0,0},Shade={.05,.035,.01},SunCol={0,0,0}})
    g.sparks=ride("Ember",{Rise=small.sparks.rise,Spread=small.sparks.spread,Size=small.sparks.size,Swirl=160,Density=k.sparks.density,
        Heat=k.sparks.heat,Wind={0,0,0}})
    g.shaft=ride("Beam",{R0=small.shaft.r0,Ref=small.shaft.ref,Tan=small.shaft.tan,Haze=.00001,Axis={0,0,-1}},{Pitch=-90,Yaw=0,Roll=0})
    return g
end

local function buildHeart(m,p,keep,o)
    if o.small then return buildTendon(m,o) end
    local k=LOOK.heart
    local g={o=o,beat=0,n=0,hp=o.hp,hurt=0,pool={},flanks={}}
    local body=W.valid(o.actor) and o.actor.K2_GetActorLocation and o.actor or nil
    local at=body and W.copy(body:K2_GetActorLocation()) or m:toWorld(v(0,0,-6000))
    g.light=light(p,m,keep,k.light,k.radius)
    carry(g.light,body,at)
    g.glass=glass(m,o)
    -- These hang in the heart and swing with it, so they cost no moves.
    local function ride(kind,set,rot)
        return Fx.make(m,kind,{parent=body,pos=at,rot=rot or LEVEL,upright=true,hidden=true,set=set})
    end
    g.halo=ride("Plume",{Rise=90,Spread=230,Size0=k.halo.size,Size1=k.halo.grow,Swirl=60,Density=.16,Opacity=.5,FadePow=.9,
        HeatFall=.4,Erode=.2,Wind={0,0,0},Shade={.05,.035,.01},SunCol={0,0,0}})
    g.sparks=ride("Ember",{Rise=k.sparks.rise,Spread=k.sparks.spread,Size=k.sparks.size,Swirl=420,Density=k.sparks.density,
        Heat=k.sparks.heat,Wind={0,0,0}})
    g.shaft=ride("Beam",{R0=k.shaft.r0,Ref=k.shaft.ref,Tan=k.shaft.tan,Haze=.00001,Axis={0,0,-1}},{Pitch=-90,Yaw=0,Roll=0})
    for i=1,2 do
        g.flanks[i]=Fx.make(m,"Ember",{parent=false,hidden=true,wide=3,set={Rise=k.flank.rise,Spread=k.flank.spread,Size=k.flank.size,
            Swirl=520,Density=k.flank.density,Heat=k.flank.heat,Wind={500,160,0}}})
        if g.flanks[i] then g.flanks[i].clock=i*.41 end
        local d=k.glint[i]
        g.pool[i]=Fx.make(m,"Fall",{parent=false,hidden=true,wide=3,set={Loop=1,Fill=1,Radius=d.radius,Life=k.glint.life,Gravity=0,Out=k.glint.out,
            Up=0,Size=d.size,Grow=0,Stretch=.009,Density=d.density,Opacity=k.glint.rest,Shade=k.glint.shade,SunCol=k.glint.shade}})
        if g.pool[i] then g.pool[i].clock=i*.37 end
    end
    return g
end

-- Lamp, beam and leak ride the knee landing, so they walk with the leg and cost no moves.
local function buildLock(m,p,keep,i,parts)
    local k=LOOK.lock
    local cap=parts.knee and parts.knee.actor
    if not W.valid(cap) or not cap.K2_GetActorLocation then return end
    -- Not on the lock itself if it can be helped: that one falls into the sea.
    local deck=parts.deck and W.valid(parts.deck.actor) and parts.deck.actor or W.valid(parts.lower) and parts.lower or cap
    local leg=m.loco.legs[i]
    local side=leg.spec.hip.Y<0 and -1 or 1
    local rot=leg.levelRot
    local at=W.copy(cap:K2_GetActorLocation())
    local s={part=parts.knee,index=i,side=side,level=0,aimAt=0,deck=deck}
    s.light=light(p,m,keep,k.light,k.radius)
    local lamp=L.localToWorld(v(0,side*230,160),at,rot)
    carry(s.light,deck,lamp)
    if deck.K2_GetActorRotation then s.home=L.worldToLocal(lamp,W.copy(deck:K2_GetActorLocation()),deck:K2_GetActorRotation()) end
    local far=(k.beam.r0+k.beam.length*k.beam.tan)*1.12/100
    s.beam=Fx.make(m,"Beam",{parent=deck,hidden=true,pos=L.localToWorld(v(0,side*130,60),at,rot),
        rot=L.composeRot(rot,{Pitch=-k.beam.dip,Yaw=side*90,Roll=0}),scale=v(k.beam.length/100,far,far),
        set={Length=k.beam.length,Tan=k.beam.tan,R0=k.beam.r0,Ref=k.beam.ref,Haze=.00001}})
    s.embers=Fx.make(m,"Ember",{parent=deck,hidden=true,pos=L.localToWorld(v(0,side*120,60),at,rot),set={Rise=k.embers.rise,
        Spread=k.embers.spread,Size=k.embers.size,Swirl=170,Density=k.embers.density,Heat=k.embers.heat,Wind={260,100,0}}})
    if s.embers then s.embers.clock=i*.27%1 end
    return s
end

-- One set for each flank. It is put on its door when that door first does something.
local function buildRib(m,i)
    local k=LOOK.rib
    local r=m.ribs and m.ribs[i]
    local o=r and r.heart
    local g={i=i,o=o,beat=0,n=0,hp=o and o.hp or 0,hurt=0,pool={},flanks={},glass=o and glass(m,o) or {}}
    g.shaft=Fx.make(m,"Beam",{hidden=true,wide=2,set={Haze=.00001}})
    g.sparks=Fx.make(m,"Ember",{hidden=true,set={Swirl=240,Wind={0,0,0}}})
    g.halo=Fx.make(m,"Plume",{upright=true,hidden=true,set={Rise=60,Spread=300,Size0=k.halo.size,Size1=k.halo.grow,Swirl=70,Density=.2,
        Opacity=.5,FadePow=.9,HeatFall=.4,Erode=.2,Wind={0,0,0},Shade={.05,.035,.01},SunCol={0,0,0}}})
    g.steam=Fx.make(m,"Plume",{upright=true,hidden=true,wide=2,set=k.steam})
    return g
end

function Tells.build(m,p,keep)
    local t={hearts={},ribs={},locks={},flaks={},tolls={},blasts={},bounces={},hand={},heat={},eye={},spare={},first=true}
    m.telling=t
    require("arm").prepare(W.pin)      -- the blade that answers a heart, loaded before it is needed
    m.signal={}
    keep=keep or function() end
    for _,o in ipairs(m.hunt and m.hunt.hearts or {}) do
        if o.kind~="rib" and o.kind~="sight" then t.hearts[#t.hearts+1]=buildHeart(m,p,keep,o) end
    end
    for i=1,2 do t.ribs[i]=buildRib(m,i) end
    -- The heart on its back wears what the ribs wore. They are dead by then.
    local a,b,bell=t.ribs[1],t.ribs[2],t.hearts[1]
    t.sight={i=3,look=LOOK.sight,beat=0,n=0,hp=0,hurt=0,pool={},glass={},shaft=a.shaft,sparks=a.sparks,halo=a.halo,over=b.shaft,
        flanks={bell and bell.flanks[1],bell and bell.flanks[2]}}
    local gold=LOOK.heart.burst
    t.shards=Fx.make(m,"Fall",{parent=false,hidden=true,wide=3,set={Loop=0,Stagger=.12,Radius=gold.radius,Fill=1,Life=gold.life,
        Gravity=980,Out=gold.out,Up=gold.up,Size=gold.size,Grow=.2,Stretch=.0011,Opacity=1,Shade=gold.shade,SunCol=gold.shade}})
    for i,parts in ipairs(m.legActors or {}) do t.locks[#t.locks+1]=buildLock(m,p,keep,i,parts) end
    t.warn=light(p,m,keep,LOOK.red,LOOK.stomp.lamp.radius)
    local function loose(kind,set) return Fx.make(m,kind,{parent=false,hidden=true,set=set}) end
    local k=LOOK.flak
    for i=1,Tells.FLAKS do
        t.flaks[i]={n=i,
            ring=loose("Fall",{Loop=1,Fill=0,Radius=900,Life=k.ring.life,Gravity=0,Out=-k.ring.rush,Up=0,Size=k.ring.size,Grow=0,
                Stretch=.0022,Density=k.ring.density,Opacity=k.ring.opacity,Shade=k.ring.shade,SunCol=k.ring.shade}),
            core=loose("Ember",{Rise=30,Spread=k.core.spread,Size=k.core.size0,Swirl=70,Density=k.core.density,Heat=k.core.heat,Wind={0,0,0}})}
    end
    t.line=loose("Fall",{Loop=1,Box=1,Life=k.line.life,Gravity=0,Out=0,Up=k.line.speed,Size=k.line.size,Grow=0,Stretch=.0012,
        Density=k.line.density,Opacity=k.line.opacity,Shade=k.line.shade,SunCol=k.line.shade})
    k=LOOK.stomp
    -- One foot is in the air at a time.
    local function sheet(o,fill)
        return loose("Fall",{Loop=1,Fill=fill,Life=o.life,Gravity=0,Out=o.out,Up=0,Size=o.size,Grow=0,Stretch=.010,Density=o.density,
            Opacity=1,Shade=o.shade,SunCol=o.shade})
    end
    t.stomp={
        edge=sheet(k.edge,.02),
        fill=sheet(k.fill,1),
        spray=loose("Fall",{Loop=1,Fill=.04,Life=k.spray.life,Gravity=980,Out=0,Up=k.spray.up,Drop=60,Size=k.spray.size,Grow=.6,
            Stretch=.0014,Density=k.spray.density,Opacity=k.spray.opacity,Shade=k.spray.shade,SunCol=k.spray.shade})}
    local function lane(o)
        return loose("Fall",{Loop=1,Box=1,Life=o.life,Gravity=0,Out=0,Up=o.speed,Size=o.size,Grow=0,Stretch=.0010,Density=o.density,
            Opacity=0,Shade=o.shade,SunCol=o.shade})
    end
    k=LOOK.blast
    for i=1,2 do
        t.blasts[i]={lanes={lane(k.lane)},core=loose("Ember",{Rise=60,Spread=k.core.spread,Size=k.core.size0,Swirl=90,Density=k.core.density,
            Heat=k.core.heat,Wind={0,0,0}})}
    end
    -- The last knee throws a fan of three. Two fans at once do not happen.
    for i=2,3 do t.blasts[1].lanes[i]=lane(k.lane) end
    t.swat={lane(LOOK.swat.lane),lane(LOOK.swat.lane)}     -- up to the point where it passes you, and on from there
    k=LOOK.hand
    t.hand.beam=loose("Beam",{R0=k.beam.r0,Ref=k.beam.ref,Tan=k.beam.tan,Haze=.00001})
    t.hand.ring=loose("Fall",{Loop=1,Fill=0,Radius=k.ring.radius,Life=k.ring.life,Gravity=0,Out=-k.ring.rush,Up=0,Size=k.ring.size,Grow=0,
        Stretch=.0022,Density=k.ring.density,Opacity=1,Shade=k.ring.shade,SunCol=k.ring.shade})
    k=LOOK.heat
    t.heat.patch=loose("Fall",{Loop=1,Fill=1,Radius=k.patch.r0,Life=k.patch.life,Gravity=0,Out=40,Up=50,Size=k.patch.size,Grow=0,
        Stretch=.004,Density=k.patch.density,Opacity=1})
    t.heat.fuse=loose("Fall",{Loop=1,Box=1,Life=k.fuse.life,Gravity=0,Out=0,Up=k.fuse.speed,Size=k.fuse.size,Grow=0,Stretch=.0014,
        Density=k.fuse.density,Opacity=1})
    -- The only three swarms Act 3 adds.
    k=LOOK.eye
    for _,n in ipairs({"ring","rim"}) do
        t.eye[n]=Fx.make(m,"Fall",{parent=false,hidden=true,wide=3,set={Loop=1,Fill=.02,Radius=k.radius,Life=k.ring.life,Gravity=0,
            Out=n=="ring" and k.ring.out or -k.ring.out,Up=0,Size=k.ring.size,Grow=0,Stretch=.009,Density=k.ring.density,Opacity=1,
            Shade=k.ring.shade,SunCol=k.ring.shade}})
    end
    t.eye.embers=loose("Ember",{Rise=k.embers.rise,Spread=k.embers.spread,Size=k.embers.size,Swirl=260,Density=k.embers.density,
        Heat=k.embers.heat,Wind={0,0,0}})
    k=LOOK.bounce
    for i=1,2 do
        t.bounces[i]=loose("Fall",{Loop=0,Stagger=.05,Radius=k.radius,Fill=1,Life=k.life,Gravity=980,Out=k.out,Up=k.up,Size=k.size,Grow=0,
            Stretch=.0016,Density=k.density,Opacity=1,Shade=k.shade,SunCol=k.shade})
    end
    return t
end

---------------------------------------------------------------- off
local function hideFlak(s) s.w=nil show(s.ring,false) show(s.core,false) end
local function hideBlast(s) s.w,s.from=nil,nil for _,h in ipairs(s.lanes) do h:show(false) end show(s.core,false) end
local function hideSwat(s) s.w=nil show(s[1],false) show(s[2],false) end
local function hideStomp(s) s.w=nil show(s.edge,false) show(s.fill,false) show(s.spray,false) end
local function hideHeart(g)
    g.since,g.lit=nil,nil
    if g.lamp then g.lamp.gold=nil end
    shine(g.light,0)
    for _,h in pairs({g.halo,g.sparks,g.shaft,g.flanks[1],g.flanks[2],g.pool[1],g.pool[2]}) do h.left=nil h:show(false) end
    for _,mid in ipairs(g.glass) do W.tint(mid,.02,.014,.004) end
end
local function hideRib(g)
    hideHeart(g)
    g.mode,g.q,g.sentK,g.narrow=nil,nil,nil,nil
    show(g.steam,false)
end
local function hideHand(t)
    local s=t.hand
    if not s.on then return end
    s.on=nil
    show(s.beam,false) show(s.ring,false)
    show(t.swat[1],false) show(t.swat[2],false)
    if t.blasts[2] then show(t.blasts[2].core,false) end
    shine(t.spare[3],0)
end
local function hideHeat(t)
    local s=t.heat
    if not s.on then return end
    s.on,s.step=nil,nil
    show(s.patch,false) show(s.fuse,false)
    shine(t.spare[4],0)
end
-- Act 2 has no use for the knee locks. Their lamps go to the hull: ribs, hand, heat, in that order.
local function lend(m,t)
    if t.lent then return end
    t.lent=true
    hideSwat(t.swat)
    for _,s in ipairs(t.blasts) do hideBlast(s) end
    for i,s in ipairs(t.locks) do
        s.level,s.sent,s.broke,s.gold,s.flare,s.live=0,nil,nil,nil,0,nil
        show(s.beam,false) show(s.embers,false)
        shine(s.light,0)
        t.spare[i]=s.light
        carry(s.light,m.hullRoot,m:toWorld(m.loco.hullPos))
    end
    for i,g in ipairs(t.ribs) do g.light=t.spare[i] end
    t.sight.light=t.spare[1]
end
local function giveBack(m,t)
    if not t.lent then return end
    t.lent=nil
    for i,s in ipairs(t.locks) do
        local l=s.light
        shine(l,0)
        if l and s.home and W.valid(s.deck) then
            carry(l,s.deck,L.localToWorld(s.home,W.copy(s.deck:K2_GetActorLocation()),s.deck:K2_GetActorRotation()))
        end
        if l then l.at=nil end
        hue(l,LOOK.lock.light)
        spread(l,LOOK.lock.radius)
        t.spare[i]=nil
    end
    for _,g in ipairs(t.ribs) do g.light=nil end
    t.sight.light=nil
    -- What the hand wore goes back too.
    local k=LOOK.blast.core
    local core=t.blasts[2] and t.blasts[2].core
    if core then core:vec("Heat",k.heat[1],k.heat[2],k.heat[3]) core:set("Spread",k.spread) end
    for _,h in ipairs(t.swat) do h:set("Size",LOOK.swat.lane.size) end
end
local function clean(m)
    local t=m.telling
    if not t then return end
    for _,g in ipairs(t.ribs) do
        hideRib(g)
        g.dead,g.hp,g.hurt,g.n,g.beat=nil,g.o and g.o.hp or 0,0,0,0
    end
    hideHand(t) hideHeat(t)
    t.hand.phase,t.leak,t.turn,t.turned=nil,nil,nil,nil
    hideAct3(t)
    local g=t.sight
    hideHeart(g)
    show(g.over,false)
    g.mode,g.q,g.sentK,g.narrow,g.col,g.overWide,g.dead,g.hp,g.hurt,g.n,g.beat=nil,nil,nil,nil,nil,nil,nil,g.o and g.o.hp or 0,0,0,0
    t.acted,t.won=nil,nil
    giveBack(m,t)
    t.first=true
    for _,g in ipairs(t.hearts) do
        hideHeart(g)
        g.dead,g.hp,g.hurt,g.n,g.beat=nil,g.o.hp,0,0,0
        if g.small then g.light,g.lamp=nil,nil end
    end
    for _,s in ipairs(t.locks) do
        s.level,s.sent,s.broke,s.gold,s.flare,s.live=0,nil,nil,nil,0,nil
        shine(s.light,0)
        hue(s.light,LOOK.lock.light)
        spread(s.light,LOOK.lock.radius)
        show(s.beam,false) show(s.embers,false)
    end
    for _,s in ipairs(t.flaks) do hideFlak(s) end
    for _,s in ipairs(t.blasts) do hideBlast(s) end
    for _,h in ipairs(t.bounces) do h.left=nil h:show(false) end
    hideStomp(t.stomp)
    hideSwat(t.swat)
    t.near,t.bounceAt=nil,nil
    if t.shards then t.shards.left=nil t.shards:show(false) end
    show(t.line,false)
    shine(t.warn,0)
    t.tolls,t.flash,t.pulse,t.rollAt={},nil,nil,nil
    t.quiet=true
    m.signal={}
    m.lesson=nil
end
function Tells.reset(m) clean(m) end
function Tells.clear(m) m.telling,m.signal,m.lesson=nil,nil,nil end

-- Three or four words, the first time only. The HUD shows them in place of its line.
function Tells.teach(m,kind)
    local text=Tells.LESSON[kind]
    if not text or taught[kind] then return false end
    local now,on=m.time or 0,m.lesson
    if on and now<on.till and Tells.RANK[on.kind]>=Tells.RANK[kind] then return false end   -- next time, then
    taught[kind]=true
    m.lesson={kind=kind,text=text,till=now+Tells.LESSON_TIME}
    return true
end

-- True while lightning and thunder must hold their peace.
function Tells.hush(m)
    local s=m.signal
    if s and s.openAge and s.openAge<Tells.HUSH then return true end
    if s and (s.still or 0)>.05 then return true end       -- silence is silence
    for _,w in ipairs(m.tells or {}) do
        if w.lane=="set" and not w.over and not w.landed and Threat.left(w)<Tells.QUIET then return true end
    end
    return false
end

-- How many beats of a toll have been felt: 0..3, or nil when nothing tolls. The hammer is
-- already moving before the first one, and that must not look like a beat.
function Tells.count(m)
    for _,w in ipairs(m.tells or {}) do
        if w.kind=="toll" and not w.over then
            return clamp(3-math.ceil(Threat.left(w)/(w.beat or LOOK.toll.gap)-.03),0,3)
        end
    end
end

---------------------------------------------------------------- the heart
local function heartDies(m,dt,g,signal)
    local k=LOOK.heart
    local b=g.small and LOOK.tendon.burst or g.look and g.look.burst or g.i and LOOK.rib.burst or k.burst
    if not g.dead then
        -- Whatever gold was in it goes out over the sea.
        g.dead=0
        hideHeart(g)
        if g.lamp then g.lamp.gold=true end
        local at=g.o.at or m:toWorld(v(0,0,0))
        local shards=m.telling.shards
        if shards then
            shards:set("Radius",b.radius) shards:set("Out",b.out) shards:set("Up",b.up) shards:set("Size",b.size)
            local c=k.burst.shade           -- the last thing to burst may have been the lens
            shards:vec("Shade",c[1],c[2],c[3]) shards:vec("SunCol",c[1],c[2],c[3])
            shards:burst(at,b.life)
        end
    end
    if g.dead>=4 then return end
    g.dead=g.dead+dt
    -- The bar and the weather answer to the bell alone.
    if not g.small then signal.diedAge=g.dead end
    shine(g.light,b.light*math.max(0,1-g.dead/k.burst.fade)^2)
end

-- It swings out on its chain, so the shaft and the sparks at the sides are set again as it settles.
local function placeHeart(m,g,sea)
    local o,k=g.o,g.small and LOOK.tendon or LOOK.heart
    local reach=math.max(300,o.at.Z-sea)
    if g.shaft and (not g.reach or math.abs(reach-g.reach)>50) then
        g.reach=reach
        local wide=(k.shaft.r0+reach*k.shaft.tan)*1.12/100
        g.shaft:set("Length",reach)
        g.shaft.actor:SetActorScale3D(v(reach/100,wide,wide))
    end
    if g.small then return end
    for _,h in pairs(g.pool) do
        if not h.at or len(v(o.at.X-h.at.X,o.at.Y-h.at.Y,0))>60 then h.at=v(o.at.X,o.at.Y,sea+58) h:move(h.at) end
    end
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(o.at,hp,hr)
    for i,h in pairs(g.flanks) do
        local w=L.localToWorld(v(q.X,(i==1 and -1 or 1)*k.flank.out,q.Z),hp,hr)
        w.Z=sea+200
        if not h.at or len(add(w,h.at,-1))>60 then h.at=w h:move(w) end
    end
end

-- The lock is gone, so its lamp is free. It hangs an arm's length away.
local function borrow(m,g)
    for _,s in ipairs(m.telling.locks) do
        local k=m.knees and m.knees[s.index]
        if k and k.tendon==g.o or g.o.id=="knee_"..L.LEGS[s.index].id then
            g.lamp,g.light=s,s.light
            s.gold=true
            hue(s.light,LOOK.heart.light)
            spread(s.light,LOOK.tendon.radius)
            return
        end
    end
end

-- One frame of the beat: its two thumps, heard, and how bright it is now, 0..1.
local function pulse(m,p,pos,dt,g,first)
    local o,k=g.o,LOOK.heart
    local small=g.small and LOOK.tendon
    g.since=g.since+dt
    if o.hp<g.hp-.01 then g.hurt=k.hurt end
    g.hp=o.hp
    g.hurt=math.max(0,g.hurt-dt)
    -- Badly hurt it trips over itself: every third beat the second thump comes too soon.
    local dub=k.dub
    if o.hp<=.5*(o.max or 100) and g.n%3==2 then dub=dub*.55 end
    local beat=o.beat or 0
    local lub=first or beat<g.beat
    local second=not lub and g.beat<dub and beat>=dub
    if lub or second then
        local near=pos and clamp(1.12-len(add(pos,o.at,-1))/20000,.5,1) or .7
        if small then
            if lub then g.n=g.n+1 end
            local snd=lub and SOUND.lub or SOUND.dub
            W.fxAt(p,snd[1],o.at,snd[2]*small.pitch,snd[3]*near*small.volume,lub and "tendon_lub" or "tendon_dub",.12,"tell")
        elseif lub then
            g.n=g.n+1
            play(p,SOUND.lub,o.at,"heart_lub",near)
            play(p,SOUND.chest,o.at,"heart_chest",near)
        else play(p,SOUND.dub,o.at,"heart_dub",near) end
    end
    g.beat=beat
    local swell=Tells.swell(beat,dub)
    if g.hurt>0 then swell=swell*(math.sin((m.time or 0)*83)>0 and 1 or .15) end
    -- Twenty steps from dark to bright look smooth and are a third of the work.
    return math.floor(swell*20+.5)/20
end

local function tickHeart(m,p,pos,dt,g,signal)
    local o,k=g.o,LOOK.heart
    local small=g.small and LOOK.tendon
    if o.dead then return heartDies(m,dt,g,signal) end
    if not o.open or not o.at then
        if g.since then hideHeart(g) end
        return
    end
    local sea=seaZ(m)
    local first=g.since==nil
    if first then
        g.since,g.n,g.beat,g.hp,g.hurt,g.placedAt=0,0,0,o.hp,0,-1
        show(g.halo,true) show(g.sparks,true) show(g.shaft,true)
        show(g.flanks[1],true) show(g.flanks[2],true)
        Tells.teach(m,small and "tendon" or "heart")
        if small then borrow(m,g) end
        show(g.pool[1],true) show(g.pool[2],true)
    end
    local step=pulse(m,p,pos,dt,g,first)
    local watts=small or k
    shine(g.light,(watts.rest+watts.swell*step)*(1+(k.flare-1)*clamp(1-g.since/k.flareTime,0,1)))
    if step~=g.lit then
        g.lit=step
        local s=k.skin.rest+k.skin.swell*step
        for _,mid in ipairs(g.glass) do W.tint(mid,s,.70*s,.18*s) end
        local h=k.halo.heat*(.35+.65*step)
        if g.halo then g.halo:vec("Heat",h,1.45*h,1.1*h) end
        local c=k.shaft.rest+k.shaft.swell*step
        if g.shaft then g.shaft:vec("Col",c,.70*c,.20*c) end
    end
    if g.halo then g.halo:run(dt,.45) end
    if g.sparks then g.sparks:run(dt,.5) end
    for _,h in pairs(g.flanks) do h:run(dt,k.flank.rate) end
    for i,h in pairs(g.pool) do
        h:run(dt,1/k.glint.life)
        h:set("Opacity",k.glint.rest+(1-k.glint.rest)*step)
    end
    if g.since>=g.placedAt then
        g.placedAt=g.since+(g.since<1.2 and .15 or 1)
        placeHeart(m,g,sea)
    end
    if not small and (not signal.openAge or g.since<signal.openAge) then signal.openAge,signal.swell,signal.heart=g.since,step,o end
end

---------------------------------------------------------------- the knee locks
-- How far open it looks. Lit means a shot counts, so the ship's own rule has the last word.
local function lit(m,s)
    local k=m.knees and m.knees[s.index]
    local open=k and k.open
    if Hunt.target(m,s.part) then return math.max(.7,open or 1),true end
    local phase=m.hunt and m.hunt.phase or "stand"
    return phase=="stand" and LOOK.lock.ajar*(open or 0) or 0,false
end
-- The open knee you are nearest to. It does not change hands for a metre or two.
local function nearest(m,t,pos)
    local best,gap,held
    for _,s in ipairs(t.locks) do
        if s.live then
            local d=pos and len(add(m:toWorld(m.loco.legs[s.index].kneePos),pos,-1)) or 0
            if s==t.near then held=d end
            if not gap or d<gap then best,gap=s,d end
        end
    end
    if held and gap>held*LOOK.lock.keep then return t.near end
    return best
end
local function tickLocks(m,p,pos,dt,t)
    local k=LOOK.lock
    local now=m.time or 0
    -- One, two, three, four: they come on as the ship gets up, so you can count them.
    if not t.rollAt then
        if m.wake and m.wake<6 then return end
        t.rollAt=now+.4
    end
    t.flip=not t.flip
    local won=m.hunt and m.hunt.phase=="won"
    t.near=nearest(m,t,pos)
    for n,s in ipairs(t.locks) do
        local part=s.part
        local whole=(part.hp or 0)>0
        local want,can=0,false
        if whole and not won and now>=t.rollAt+(n-1)*k.roll then
            want,can=lit(m,s)
            if can and not s.live then
                s.flare=k.flareTime
                t.near=t.near or s
                -- The shutter is heard by itself. This is added for the one to look at.
                if s==t.near then play(p,SOUND.lock,m:toWorld(m.loco.legs[s.index].kneePos),"lock_lit",1,0) end
            end
            if can and s~=t.near then want=want*k.far end
        end
        s.live=can
        if not whole and s.level>0 and not s.broke then s.broke=k.off end
        if s.broke then
            -- Goes like a bulb: twice as bright, then nothing.
            s.broke=math.max(0,s.broke-dt)
            s.level=s.broke>k.off*.7 and 2.2 or s.broke>0 and .3 or 0
        elseif s.level~=want then s.level=s.level+clamp(want-s.level,-dt*8,dt*10) end
        s.flare=math.max(0,(s.flare or 0)-dt)
        local level=s.level*(1+k.flare*s.flare/k.flareTime)
        level=level<.01 and 0 or level==s.level and level or math.floor(level*16+.5)/16
        if level~=(s.sent or 0) then
            s.sent=level
            if not s.gold then shine(s.light,k.watts*level) end
            show(s.beam,level>.02)
            show(s.embers,level>.4)
            if s.beam and level>.02 then s.beam:vec("Col",k.beam.col[1]*level,k.beam.col[2]*level,k.beam.col[3]*level) end
        end
        if s.beam and s.beam.on and now>=(s.aimAt or 0) then
            s.aimAt=now+.25
            local a=math.rad(k.beam.dip)
            local d=L.localToWorld(v(0,s.side*math.cos(a),-math.sin(a)),v(0,0,0),m.loco.legs[s.index].levelRot)
            s.beam:vec("Axis",d.X,d.Y,d.Z)
        end
        -- Two legs a frame are enough.
        if s.embers and s.embers.on and (n%2==0)==t.flip then s.embers:run(dt*2,k.embers.rate) end
    end
end

---------------------------------------------------------------- warnings
-- The turn that points a swarm's own Z along d.
local function facing(d)
    return {Pitch=math.deg(math.atan(-math.sqrt(d.X*d.X+d.Y*d.Y),d.Z)),Yaw=math.deg(math.atan(d.Y,d.X)),Roll=0}
end

-- A ring of dashes rushing in on the burst point, square to your eye, and a hot fuse in the
-- middle. Fly clear of it and it fades: that is how you know the turn was enough.
local function tickFlaks(m,p,pos,dt,t)
    local k=LOOK.flak
    local soon,when
    for _,s in ipairs(t.flaks) do
        local w=s.w
        if w then
            local left=Threat.left(w)
            local at=not w.over and not w.landed and left>0 and Threat.at(w)
            if not at then hideFlak(s)
            elseif w.age>=k.lead then
                local u=clamp(left/w.lands,0,1)
                local r=w.radius or 500
                local course=Threat.forecast(m,left)
                s.risk=course and clamp(2-len(add(course,at,-1))/r,0,1) or 1
                local seen=k.missed+(1-k.missed)*s.risk
                -- Its place in the row: how many burst before it.
                local n=1
                for _,o in ipairs(t.flaks) do
                    if o.w and o~=s and not o.w.over and not o.w.landed then
                        local l=Threat.left(o.w)
                        if l>0 and (l<left-.02 or l<left+.02 and o.n<s.n) then n=n+1 end
                    end
                end
                seen=seen*(k.turn[n] or k.turn[#k.turn])
                local moved=not s.at or len(add(at,s.at,-1))>10
                local d=pos and add(at,pos,-1) or v(1,0,0)
                n=len(d)
                d=n>1 and v(d.X/n,d.Y/n,d.Z/n) or v(1,0,0)
                -- Turn it only when you would notice, and never while you are inside it.
                local f=s.face
                if moved or n>400 and f.X*d.X+f.Y*d.Y+f.Z*d.Z<.9985 then
                    s.face=d
                    if s.ring then s.ring:move(at,facing(d)) end
                end
                if moved then
                    s.at=W.copy(at)
                    if s.core then s.core:move(at) end
                end
                if s.ring then
                    s.ring:show(true)
                    s.ring:set("Radius",r*(1+k.open*u))
                    s.ring:set("Opacity",k.ring.opacity*seen)
                    s.ring:run(dt,1/k.ring.life)
                end
                if s.core then
                    s.core:show(true)
                    s.core:set("Size",(k.core.size1+(k.core.size0-k.core.size1)*u)*(.4+.6*seen))
                    s.core:run(dt,k.core.rate)
                end
                if s.risk>0 and (not when or left<when) then soon,when=at,left end
            end
        end
    end
    -- The thin line: from just ahead of you to the next burst your course still runs into.
    if not t.line then return end
    local d=soon and pos and add(soon,pos,-1)
    local n=d and len(d) or 0
    if n>k.line.from+300 then
        local long=n-k.line.from
        t.line:show(true)
        t.line:vec("Extent",k.line.width,k.line.width,long/2)
        t.line:move(add(pos,d,(k.line.from+long/2)/n),facing(d))
        t.line:run(dt,1/k.line.life)
    else t.line:show(false) end
end

local function tickStomp(m,p,dt,t)
    local s,k=t.stomp,LOOK.stomp
    local w=s.w
    if not w then return false end
    local left=Threat.left(w)
    local at=not w.over and not w.landed and left>-.05 and Threat.at(w)
    if not at then hideStomp(s) return false end
    if w.age<k.lead then return false end
    local u=clamp(1-left/w.lands,0,1)
    local r=w.radius or 2000
    local sea=v(at.X,at.Y,seaZ(m)+58)
    if not s.at or len(add(sea,s.at,-1))>12 then
        s.at=sea
        for _,h in pairs({edge=s.edge,fill=s.fill,spray=s.spray}) do h:move(sea) end
    end
    if s.edge then s.edge:set("Radius",r) s.edge:show(true) s.edge:run(dt,1/k.edge.life) end
    -- The glints spread out from the foot. When they reach the line, it lands.
    if s.fill then s.fill:set("Radius",math.max(150,r*u)) s.fill:show(true) s.fill:run(dt,1/k.fill.life) end
    if s.spray then
        s.spray:set("Radius",r)
        s.spray:set("Up",k.spray.up+(k.spray.up2-k.spray.up)*math.floor(u*8)/8)
        s.spray:show(true)
        s.spray:run(dt,1/k.spray.life)
    end
    t.flash=nil
    shift(t.warn,add(sea,v(0,0,k.lamp.height)),k.lamp.radius)
    shine(t.warn,k.lamp.watts*(.25+.75*u*u))
    return true
end

-- A lane of dashes from a to b, wide cm to each side.
local function stream(h,a,b,wide,opacity,dt,life)
    if not h then return end
    local d=add(b,a,-1)
    local n=len(d)
    if n<50 then h:show(false) return end
    h:show(true)
    h:vec("Extent",wide,wide,n/2)
    h:set("Opacity",opacity)
    h:move(add(a,d,.5),facing(d))
    h:run(dt,1/life)
end

-- Which knee this steam comes from: its line is kept there, and it turns after you.
local function kneeOf(m,w)
    for _,k in ipairs(m.knees or {}) do
        if k.blast and k.blast.warn==w then return k.blast end
    end
end
-- turned about the upright, for the outer lanes of a fan
local function fanned(d,deg)
    if deg==0 then return d end
    local a=math.rad(deg)
    return v(d.X*math.cos(a)-d.Y*math.sin(a),d.X*math.sin(a)+d.Y*math.cos(a),d.Z)
end
local function tickBlasts(m,p,dt,t)
    local k=LOOK.blast
    for _,s in ipairs(t.blasts) do
        local w=s.w
        if w then
            local b=s.from
            local left=Threat.left(w)
            if not b or w.over or w.landed or left<=-.03 then hideBlast(s)
            elseif w.age>=k.lead then
                local u=clamp(1-left/w.lands,0,1)
                local wide=k.width*(k.lane.thin+(1-k.lane.thin)*u*u)
                local fan=b.fan or 0
                for i,h in ipairs(s.lanes) do
                    if i==1 or fan>0 then
                        stream(h,b.from,add(b.from,fanned(b.dir,(i==2 and -fan or i==3 and fan) or 0),k.length),wide,.35+.65*u,dt,k.lane.life)
                    end
                end
                if s.core then
                    s.core:show(true)
                    s.core:move(b.from)
                    s.core:set("Size",k.core.size0+(k.core.size1-k.core.size0)*u)
                    s.core:run(dt,k.core.rate)
                end
            end
        end
    end
end

-- The whole sweep is drawn at once, so you can see which side of it is clear.
local function tickSwat(m,p,pos,dt,t,lit)
    local s,k,q=t.swat,LOOK.swat,m.swat
    local w=s.w
    if not w then return false end
    local left=Threat.left(w)
    local at=q and not w.over and not w.landed and left>-.05 and (where(q.at) or Threat.at(w))
    if not at then hideSwat(s) return false end
    if w.age<k.lead then return false end
    local u=clamp(1-left/w.lands,0,1)
    local leg=m.loco.legs[q.leg or 0]
    local from=where(q.from) or leg and leg.anklePos and m:toWorld(leg.anklePos)
    local to=where(q.to)
    local wide=(w.radius or 900)*k.lane.wide
    local seen=k.seen+(1-k.seen)*u
    if from then stream(s[1],from,at,wide,seen,dt,k.lane.life) end
    if to then stream(s[2],at,to,wide,seen,dt,k.lane.life) end
    -- Air pushed ahead of it: quicker, higher and louder until it is on you.
    s.rush=(s.rush or 0)-dt
    if s.rush<=0 then
        s.rush=k.rush.every
        local a=k.rush
        W.fxAt(p,SOUND.rush[1],at,a.pitch[1]+(a.pitch[2]-a.pitch[1])*u,a.volume[1]+(a.volume[2]-a.volume[1])*u,"tell_swat_air",0,"tell")
    end
    if lit then return true end
    t.flash=nil
    shift(t.warn,at,k.lamp.radius)
    shine(t.warn,k.lamp.watts*(.2+.8*u*u))
    return true
end

---------------------------------------------------------------- act 2: the ribs
-- What the set on a door shows: "latch" orange, "gold" the heart, "leak" gold through the crack.
local function dress(g,mode)
    if g.mode==mode then return end
    local was=g.mode
    g.mode,g.sentK,g.lit,g.narrow=mode,nil,nil,nil
    local gold,lock=g.look or LOOK.rib,LOOK.lock
    if mode~="latch" then show(g.steam,false) end
    if not mode then
        g.since=nil
        shine(g.light,0)
        for _,h in pairs({g.halo,g.sparks,g.shaft}) do h:show(false) end
        for _,mid in ipairs(g.glass) do W.tint(mid,.02,.014,.004) end
        return
    end
    local orange=mode=="latch"
    if not was or (was=="latch")~=orange then
        hue(g.light,orange and lock.light or gold.light)
        spread(g.light,orange and lock.radius or gold.radius)
        local b,e=orange and lock.beam or gold.shaft,orange and lock.embers or gold.sparks
        if g.shaft then
            g.shaft:set("Length",b.length) g.shaft:set("R0",b.r0) g.shaft:set("Tan",b.tan) g.shaft:set("Ref",b.ref)
        end
        if g.sparks then
            g.sparks:set("Rise",e.rise) g.sparks:set("Spread",e.spread) g.sparks:set("Size",e.size) g.sparks:set("Density",e.density)
            g.sparks:vec("Heat",e.heat[1],e.heat[2],e.heat[3])
        end
        g.q=nil
    end
    show(g.shaft,true)
    show(g.sparks,mode~="leak")
    show(g.halo,mode=="gold")
    show(g.steam,orange)
end

-- It rides the hull. Set again only if the door or the heart has moved on it.
local function placeRib(m,g,at)
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(at,hp,hr)
    local orange=g.mode=="latch"
    local b=orange and LOOK.lock.beam or LOOK.rib.shaft
    local side=q.Y<0 and -1 or 1
    local now=m.time or 0
    if not g.q or len(add(q,g.q,-1))>40 then
        g.q,g.aimAt=q,0
        local function out(y,z) return L.localToWorld(add(q,v(0,side*y,z)),hp,hr) end
        if g.light then g.light.at=nil shift(g.light,out(LOOK.rib.out,60),g.light.radius) end
        if g.shaft then
            g.shaft:move(at,L.composeRot(hr,{Pitch=-b.dip,Yaw=side*90,Roll=0}))
            g.narrow=nil
        end
        if g.sparks then g.sparks:move(out(120,0)) end
        if g.halo then g.halo:move(out(60,0)) end
        if g.steam then g.steam:move(out(80,LOOK.rib.above)) end
    end
    if now>=(g.aimAt or 0) or now<(g.aimAt or 0)-1 then
        g.aimAt=now+.25
        local a=math.rad(b.dip)
        local d=L.localToWorld(v(0,side*math.cos(a),-math.sin(a)),v(0,0,0),hr)
        if g.shaft then g.shaft:vec("Axis",d.X,d.Y,d.Z) end
        local w=LOOK.rib.blow
        if g.steam and orange then g.steam:vec("Wind",d.X*w,d.Y*w,0) end
    end
end
local function width(g,share)
    if g.narrow==share or not g.shaft then return end
    g.narrow=share
    local b=g.mode=="latch" and LOOK.lock.beam or (g.look or LOOK.rib).shaft
    local wide=(b.r0+b.length*b.tan)*1.12/100*share
    g.shaft.actor:SetActorScale3D(v(b.length/100,wide,wide))
end
local function goldRib(g,step,k)
    local r=g.look or LOOK.rib
    shine(g.light,(r.rest+r.swell*step)*k)
    local key=step*k
    if g.sentK==key then return end
    g.sentK=key
    local c=(r.shaft.rest+r.shaft.swell*step)*k
    g.col=c
    if g.shaft then g.shaft:vec("Col",c,.70*c,.20*c) end
    local skin=(LOOK.heart.skin.rest+LOOK.heart.skin.swell*step)*k
    for _,mid in ipairs(g.glass) do W.tint(mid,skin,.70*skin,.18*skin) end
    local h=r.halo.heat*(.35+.65*step)*k
    if g.halo and g.mode=="gold" then g.halo:vec("Heat",h,1.45*h,1.1*h) end
end

-- A bare heart in the hull: gold, beating, and stuttering when its time is nearly up. Returns how bright it is.
local function bare(m,p,pos,dt,t,g,o,left,place,signal,lesson)
    local k=g.look or LOOK.rib
    local first=g.mode~="gold"
    if first then
        g.since,g.n,g.beat,g.hp,g.hurt,g.blink=0,0,0,o.hp,0,0
        dress(g,"gold")
        Tells.teach(m,lesson)
    end
    place(m,g,o.at)
    local step=pulse(m,p,pos,dt,g,first)
    local share=1+(LOOK.heart.flare-1)*clamp(1-g.since/LOOK.heart.flareTime,0,1)
    share=math.floor(share*8+.5)/8
    -- The shutter is coming down: the shaft closes to a slit, and the gold stutters faster and faster.
    local wide=1
    if left and left>0 and left<=k.last then
        local u=1-left/k.last
        local was=g.blink
        g.blink=was+dt*(k.blink[1]+(k.blink[2]-k.blink[1])*u)
        if was==0 or math.floor(g.blink)~=math.floor(was) then
            local s=SOUND.last
            W.fxAt(p,s[1],o.at,s[2]+.5*u,s[3],"rib_last",.05,"tell")
        end
        if g.blink%1>.5 then share=k.dim end
        wide=math.max(.2,math.ceil((1-u)*8)/8)
    else g.blink=0 end
    width(g,wide)
    goldRib(g,step,share)
    if g.halo then g.halo:run(dt,.45) end
    if g.sparks then g.sparks:run(dt,.45) end
    -- The bar goes to the one you are at. The weather answers to the newest.
    if not signal.openAge or g.since<signal.openAge then signal.openAge,signal.swell=g.since,step end
    local gap=pos and len(add(o.at,pos,-1)) or 0
    if not t.gap or gap<t.gap then t.gap,signal.heart=gap,o end
    return share
end

local function tickRib(m,p,pos,dt,t,g,signal)
    local r=m.ribs and m.ribs[g.i]
    local o=r and r.heart
    if o and g.o~=o then g.o,g.hp,g.glass=o,o.hp or 0,glass(m,o) end
    if o and o.dead then
        if not g.dead then g.beat=0 hideRib(g) end
        return heartDies(m,dt,g,signal)
    end
    local at=r and (where(r.at) or o and where(o.at))
    if not at or (m.hunt.phase or "")=="won" then return dress(g,nil) end
    local k=LOOK.rib
    if o and o.open and o.at then
        bare(m,p,pos,dt,t,g,o,r.left,placeRib,signal,"rib")
        return
    end
    if r.door=="breath" then
        local can=not r.info or Hunt.target(m,r.info)
        if g.mode~="latch" then
            dress(g,"latch")
            play(p,SOUND.breath,at,"rib_breath"..g.i,1,.5)
            g.live=nil
        end
        if can and not g.live then
            g.live=true
            play(p,SOUND.lock,at,"rib_latch"..g.i,1,.5)
            Tells.teach(m,"latch")
        end
        placeRib(m,g,at)
        width(g,1)
        local b=LOOK.lock.beam.col
        local level=can and math.max(.7,r.latch or 1) or LOOK.lock.ajar*(r.latch or 0)
        level=math.floor(level*16+.5)/16
        shine(g.light,LOOK.lock.watts*level)
        if g.sentK~=level and g.shaft then g.sentK=level g.shaft:vec("Col",b[1]*level,b[2]*level,b[3]*level) end
        if g.sparks then g.sparks:run(dt,LOOK.lock.embers.rate) end
        if g.steam then g.steam:run(dt,.5) end
        return
    end
    -- The grab is in this door and has not torn it off yet: what is behind it already shows.
    if t.leak==g.i then
        dress(g,"leak")
        placeRib(m,g,at)
        local u=t.leakU
        width(g,.15+.25*math.floor(u*4)/4)
        goldRib(g,.5,k.leak*(math.sin((m.time or 0)*47)>-.4 and 1 or .35)*(.4+.6*math.floor(u*4)/4))
        return
    end
    dress(g,nil)
end

---------------------------------------------------------------- act 2: the hand
local function grabAt(m)
    local an=m.anchor
    local lip=an and where(an.lip)
    if lip then return lip end
    local a=m.grab
    if W.valid(a) and a.K2_GetActorLocation then return add(W.copy(a:K2_GetActorLocation()),v(0,0,-3600)) end
    return m:getDeckPoint(v(12350,0,-900))
end
local function handWarn(m)
    for _,w in ipairs(m.tells or {}) do if w.kind=="hand" and not w.over and not w.landed then return w end end
end
-- The hot line itself: whole from any side, where dashes alone could be missed.
local function ray(h,a,b,level)
    if not h then return end
    local d=add(b,a,-1)
    local n=len(d)
    if n<200 or level<=0 then h:show(false) return end
    local k=LOOK.hand.beam
    d=v(d.X/n,d.Y/n,d.Z/n)
    if not h.long or math.abs(h.long-n)>.01*n then
        h.long=n
        h:set("Length",n)
        local wide=(k.r0+n*k.tan)*1.12/100
        h.actor:SetActorScale3D(v(n/100,wide,wide))
    end
    h:vec("Axis",d.X,d.Y,d.Z)
    h:vec("Col",k.col[1]*level,k.col[2]*level,k.col[3]*level)
    h:move(a,{Pitch=math.deg(math.asin(clamp(d.Z,-1,1))),Yaw=math.deg(math.atan(d.Y,d.X)),Roll=0})
    h:show(true)
end
local function ember(t,at,size,heat,dt)
    local h=t.blasts[2] and t.blasts[2].core
    if not h then return end
    local k=LOOK.hand.core
    h:set("Spread",k.spread)
    h:set("Size",size)
    h:vec("Heat",heat[1],heat[2],heat[3])
    h:move(at)
    h:show(true)
    h:run(dt,k.rate)
end

local function tickHand(m,p,pos,dt,t)
    local s,k,an=t.hand,LOOK.hand,m.anchor
    local ph=an and m.hunt.phase~="won" and an.phase or nil
    t.leak,s.mark=nil,nil
    if ph~="rear" and ph~="throw" and ph~="stuck" then
        s.phase=nil
        if not t.turn then hideHand(t) end
        return
    end
    local w=handWarn(m)
    if w then w.told=true end
    local lip=grabAt(m)
    local root=lip                          -- where the red line starts: at the grab, or where it will come round the bow
    local lamp=t.spare[3]
    if s.phase~=ph then
        s.age,s.click=0,0
        if ph=="rear" then
            play(p,SOUND.hand,lip,"tell_hand",1,.3)
            Tells.teach(m,"hand")
        elseif ph=="stuck" then
            play(p,SOUND.stuck,lip,"tell_hand_stuck",1,.3)
            s.sparkAt=0
        end
        s.phase=ph
    end
    s.age=s.age+dt
    s.on=true
    if ph=="stuck" then
        show(s.beam,false) show(s.ring,false) show(t.swat[1],false) show(t.swat[2],false)
        local u=clamp(s.age/k.stuck.time,0,1)
        ember(t,lip,k.core.size1,k.core.white,dt)
        hue(lamp,k.stuck.light)
        if lamp then
            shift(lamp,lip,k.stuck.radius)
            shine(lamp,k.stuck.watts*(math.sin((m.time or 0)*61)>-.3 and 1 or .4))
        end
        if s.age>=s.sparkAt then
            s.sparkAt=s.age+k.stuck.sparks
            W.vfx(p,"sparks",lip,4)
        end
        -- Which door it is in.
        local best,gap
        for i,r in ipairs(m.ribs or {}) do
            local at=where(r.at)
            if r==an.rib then best,gap=i,0 break end
            local d=at and len(add(at,lip,-1))
            if d and d<k.reach and (not gap or d<gap) then best,gap=i,d end
        end
        t.leak,t.leakU=best,u
        return
    end
    if ph=="rear" and s.age<k.lead then return end
    local at=w and Threat.at(w)
    local to=where(an.to) or at
    if not to then return end
    at=at or to
    if ph=="rear" then root=where(an.from) or lip end
    local u=ph=="throw" and 1 or w and clamp(1-Threat.left(w)/w.lands,0,1) or clamp(s.age/k.rear,0,1)
    local seen=k.seen+(1-k.seen)*u
    for _,h in ipairs(t.swat) do h:set("Size",k.lane.size) end
    -- Past you and on to the plate it will bite. One stretch is enough once it is past, or bites where you are.
    local past=add(at,root,-1)
    local rest=add(to,at,-1)
    if len(rest)<600 or past.X*rest.X+past.Y*rest.Y+past.Z*rest.Z<=0 then
        stream(t.swat[1],root,to,k.lane.wide,seen,dt,LOOK.swat.lane.life)
        show(t.swat[2],false)
    else
        stream(t.swat[1],root,at,k.lane.wide,seen,dt,LOOK.swat.lane.life)
        stream(t.swat[2],at,to,k.lane.wide,seen,dt,LOOK.swat.lane.life)
    end
    ray(s.beam,ph=="throw" and where(an.from) or lip,to,k.beam.low+(1-k.beam.low)*u)
    if s.ring then
        local d=add(to,lip,-1)
        s.ring:set("Radius",k.ring.radius*(1+k.ring.open*(1-u)))
        s.ring:move(to,facing(d))
        s.ring:show(true)
        s.ring:run(dt,1/k.ring.life)
    end
    ember(t,lip,k.core.size0+(k.core.size1-k.core.size0)*u,k.core.heat,dt)
    -- Red on your hands and your gun, from the side it comes from. That is how you know it is behind you.
    if lamp and pos then
        local d=W.unit(add(lip,pos,-1))
        hue(lamp,LOOK.red)
        shift(lamp,add(add(pos,d,k.near.gap),v(0,0,k.near.up)),k.near.radius)
        shine(lamp,k.near.watts*(.25+.75*u*u))
    end
    s.click=s.click-dt
    if s.click<=0 then
        local a=k.rush
        s.click=a.every[1]+(a.every[2]-a.every[1])*u
        -- The winch while it rears, the air it pushes once it flies. Always from where it is.
        local c=ph=="rear" and SOUND.winch[1] or SOUND.rush[1]
        W.fxAt(p,c,lip,a.pitch[1]+(a.pitch[2]-a.pitch[1])*u,a.volume[1]+(a.volume[2]-a.volume[1])*u,"tell_hand_run",0,"tell")
    end
    s.mark,s.u=at,u
end
-- The one warning lamp stands where it will pass you, unless a foot needs it.
local function strikeLamp(t,lit)
    local s,k=t.hand,LOOK.hand.strike
    if not s.mark or lit then return false end
    t.flash=nil
    shift(t.warn,s.mark,k.radius)
    shine(t.warn,k.watts*(.2+.8*s.u*s.u))
    return true
end

---------------------------------------------------------------- act 2: hot skin
-- Dull red to white with no orange on the way: green and blue come up together.
local HOT={}
for i=0,LOOK.heat.steps do
    local u=i/LOOK.heat.steps
    local w=u^2.2
    HOT[i]={shade={1.6+8.4*u,.05+8.4*w,.02+7.6*w},light={1,.04+.86*w,.02+.80*w}}
end
Tells.HOT=HOT
local function tickHeat(m,p,pos,dt,t)
    local s,k,h=t.heat,LOOK.heat,m.heat
    local u=h and clamp(h.u or 0,0,1) or 0
    local at=h and where(h.at)
    if not at or u<k.from or m.hunt.phase=="won" then return hideHeat(t) end
    if not s.on then s.on,s.hiss=true,0 end
    local step=math.floor(u*k.steps+.5)
    if s.step~=step then
        s.step=step
        local c=HOT[step].shade
        for _,f in pairs({s.patch,s.fuse}) do f:vec("Shade",c[1],c[2],c[3]) f:vec("SunCol",c[1],c[2],c[3]) end
        hue(t.spare[4],HOT[step].light)
    end
    local n=h.n
    if s.patch then
        s.patch:set("Radius",(k.patch.r0+(k.patch.r1-k.patch.r0)*step/k.steps)*(h.feet and k.stand or 1))
        s.patch:move(n and add(at,n,12) or at,facing(n or v(0,0,1)))
        s.patch:show(true)
        s.patch:run(dt,1/k.patch.life)
    end
    -- It climbs the line. When it is at your hand, that is the burn.
    local tip=at
    if m.hookedAt and pos and not h.feet then
        tip=add(at,add(pos,at,-1),u)
        stream(s.fuse,at,tip,k.fuse.wide,1,dt,k.fuse.life)
    else show(s.fuse,false) end
    local lamp=t.spare[4]
    if lamp then
        shift(lamp,n and add(tip,n,140) or tip,k.lamp.radius)
        shine(lamp,k.lamp.watts[1]+(k.lamp.watts[2]-k.lamp.watts[1])*u*u)
    end
    s.hiss=s.hiss-dt
    if s.hiss<=0 and h.burning then
        local a=k.hiss
        s.hiss=a.every
        W.fxAt(p,SOUND.heat[1],tip,a.pitch[1]+(a.pitch[2]-a.pitch[1])*u,a.volume[1]+(a.volume[2]-a.volume[1])*u*u,"tell_heat",0,"tell")
    end
    if u>.35 then Tells.teach(m,"heat") end
end

---------------------------------------------------------------- act 2 begins
-- Out go the lamps. They come back from the stern to the bow, so your eye ends where the grab hangs.
-- Then it cries, the grab shakes itself, and a thin red line finds you: the same line it will throw along.
local function tickTurn(m,p,pos,dt,t,signal,runState)
    local k=LOOK.turn
    if m.hunt.phase=="turn" and t.turned~=2 and not m.wake then t.turned,t.turn=2,0 end
    if not t.turn then return end
    local was=t.turn
    t.turn=was+dt
    local now=t.turn
    local ph=m.anchor and m.anchor.phase
    if now>=k.time or m.hunt.phase=="won" or ph=="rear" or ph=="throw" then t.turn=nil return end
    signal.turn=now
    local function cue(x) return was<x and now>=x end
    if was==0 then play(p,SOUND.sag,m:toWorld(m.loco.hullPos),"act_sag") end
    for i=0,3 do
        if cue(k.dark+i*k.step) then
            local s=SOUND.relay
            W.fxAt(p,s[1],m:getDeckPoint(v(-5400+3600*i,0,0)),s[2]+.08*i,s[3],"act_relay",.05,"tell")
        end
    end
    local grab=grabAt(m)
    if cue(k.cry) then
        play(p,SOUND.cry[1],grab,"act_cry")
        play(p,SOUND.cry[2],grab,"act_cry2")
        if runState then runState.dip=math.max(runState.dip or 0,1.8) end
    end
    if now<k.stir then return end
    local s=t.hand
    s.on=true
    local u=clamp((now-k.stir)/1.2,0,1)
    if math.floor((now-k.stir)/k.every)~=math.floor((was-k.stir)/k.every) then
        W.vfx(p,"sparks",grab,3)
        play(p,SOUND.stir,grab,"act_stir",.6+.4*u)
    end
    ember(t,grab,LOOK.hand.core.size0*(1+u),LOOK.hand.core.heat,dt)
    if t.spare[3] then
        hue(t.spare[3],LOOK.red)
        shift(t.spare[3],grab,LOOK.hand.strike.radius)
        shine(t.spare[3],k.watts*u)
    end
    if pos then ray(s.beam,grab,pos,k.eye*u) end
end

---------------------------------------------------------------- act 3
-- White to red with no orange on the way: green and blue go down together.
local STARE={}
for i=0,LOOK.eye.steps do
    local w=(1-i/LOOK.eye.steps)^1.4
    STARE[i]={1,.05+.90*w,.03+.93*w}
end
Tells.STARE=STARE
local function strike(x) return require("colossus_power").strike(x) end
-- Seconds of blindness left, nil while the lamp can see.
local function blindLeft(m)
    local La=require("colossus_lantern")
    if La.blind then return La.blind(m) end
    local la=m.lantern
    return la and la.phase=="dark" and math.max(0,La.DARK-(la.age or 0)) or nil
end
local function lensAt(m)
    local la=m.lantern
    return la and where(la.from) or m:getDeckPoint(require("colossus_lantern").OFF)
end
-- Light on your hands from the lamp's side.
local function onHands(t,pos,from,color,watts)
    local l,k=t.spare[3],LOOK.hand.near
    if not l then return end
    if not pos or watts<=0 then shine(l,0) return end
    hue(l,color)
    shift(l,add(add(pos,W.unit(add(from,pos,-1)),k.gap),v(0,0,k.up)),k.radius)
    shine(l,watts)
end

-- The last heart of Act 2 is dead. Every lamp goes, the engines stop, and there is nothing to hear.
-- Then one lamp strikes, high on the Crown, and it is looking at you. The others only follow later.
local function tickTurn3(m,p,pos,dt,t,signal,runState)
    local k=LOOK.turn3
    if m.hunt.phase=="turn" and t.turned~=3 and not m.wake then t.turned,t.turn=3,0 end
    if not t.turn then return end
    local was=t.turn
    t.turn=was+dt
    local now=t.turn
    if now>=k.time or m.hunt.phase=="won" then t.turn=nil shine(t.spare[4],0) shine(t.spare[3],0) return end
    local function cue(x) return was<=x and now>x end
    local lens=lensAt(m)
    signal.lamps=now<k.out and 1 or now<k.back and 0 or strike(now-k.back)
    signal.still=clamp((now-k.out)/.3,0,1)*clamp(1-(now-k.look)/1.5,0,1)
    signal.eye=strike(now-k.eye)            -- how far the Lantern has come back: colossus_lantern.lua may follow it
    signal.dark=k.sky*clamp(now/.4,0,1)*clamp((k.time-now)/1.0,0,1)
    if cue(0) then play(p,SOUND.sag,m:toWorld(m.loco.hullPos),"act_sag") end
    if cue(k.eye) then
        play(p,SOUND.relay,lens,"act_relay")
        W.vfx(p,"sparks",lens,4)
    end
    if cue(k.look) then
        play(p,SOUND.look[1],lens,"act_look")
        play(p,SOUND.look[2],lens,"act_look2")
        if runState then runState.dip=math.max(runState.dip or 0,2.2) end
    end
    if cue(k.back) then play(p,SOUND.relay,m:toWorld(m.loco.hullPos),"act_relay",.7) end
    if now<k.eye then return end
    local fade=clamp((k.time-now)/.8,0,1)
    local l=t.spare[4]
    if l then
        hue(l,STARE[0])
        shift(l,pos and add(lens,W.unit(add(pos,lens,-1)),700) or lens,k.radius)
        shine(l,k.watts*signal.eye*fade)
    end
    onHands(t,pos,lens,STARE[0],k.hands*clamp((now-k.look)/.5,0,1)*fade)
end

local function hideIris(t)
    local s=t.eye
    if not s.open then return end
    s.open,s.can=nil,nil
    show(s.ring,false) show(s.rim,false) show(s.embers,false)
    shine(t.spare[2],0)
end
local function hideLance(t)
    local s=t.eye
    if not s.burn then return end
    s.burn=nil
    show(t.heat.patch,false)
    if t.blasts[2] then show(t.blasts[2].core,false) end
    shine(t.spare[4],0)
end
local WAY={}         -- the five lanes that show the way up, bottom first
local function wayLanes(t)
    local a,b=t.blasts[1],t.blasts[2]
    WAY[1],WAY[2],WAY[3],WAY[4],WAY[5]=a and a.lanes[1],a and a.lanes[2],a and a.lanes[3],b and b.lanes[1],t.heat.fuse
    return WAY
end
local function dressLane(h,o)
    if not h then return end
    h:set("Size",o.size) h:set("Up",o.speed) h:set("Life",o.life) h:set("Density",o.density)
    if o.shade then h:vec("Shade",o.shade[1],o.shade[2],o.shade[3]) h:vec("SunCol",o.shade[1],o.shade[2],o.shade[3]) end
end
local function hideWay(t)
    if not t.eye.way then return end
    t.eye.way=nil
    local list=wayLanes(t)
    for i=1,5 do show(list[i],false) dressLane(list[i],i<5 and LOOK.blast.lane or LOOK.heat.fuse) end
end
hideAct3=function(t)
    hideIris(t) hideLance(t) hideWay(t)
    local s=t.eye
    s.phase,s.dark,s.back,s.whip=nil,nil,nil,nil
    if t.turn==nil or t.acted~=3 then shine(t.spare[3],0) shine(t.spare[2],0) end
end

-- The iris, open. Orange, like every other thing in this fight that wants shooting: a ring of short rays round the
-- lens, square to your eye and never smaller than you can see, embers over it, and the lamp house lit.
-- The ring hangs on your line to the lens, out where the eaves of the Crown cannot hide it.
local function tickIris(m,p,pos,dt,t,la,lens)
    local s,k=t.eye,LOOK.eye
    local iris=clamp(la.iris or 0,0,1)
    if iris<.03 or not pos then return hideIris(t) end
    local La=require("colossus_lantern")
    local can=iris>.5
    if La.open then can=La.open(m) and true or false end
    if not s.open then s.open=true show(s.ring,true) show(s.rim,true) show(s.embers,true) end
    if can and not s.can then Tells.teach(m,"iris") end     -- the iris is heard by itself
    s.can=can
    -- Lit means a shot counts, as on a knee.
    local level=can and math.max(.7,iris) or LOOK.lock.ajar*iris
    level=math.floor(level*16+.5)/16
    local d=add(pos,lens,-1)
    local n=math.max(1,len(d))
    d=v(d.X/n,d.Y/n,d.Z/n)
    local out=math.min(k.out,n*.25)
    local near=(n-out)/n
    local r=math.max(k.radius,k.angle*n)*near*(k.shut+(1-k.shut)*iris)
    local at=add(lens,d,out)
    local face=facing(d)
    local size=math.max(k.ring.size,k.ring.grain*n)*near
    if s.ring then s.ring:set("Radius",r) s.ring:set("Size",size) s.ring:set("Opacity",level) s.ring:move(at,face) s.ring:run(dt,1/k.ring.life) end
    if s.rim then s.rim:set("Radius",r*k.rim) s.rim:set("Size",size*.7) s.rim:set("Opacity",level) s.rim:move(at,face) s.rim:run(dt,1/k.ring.life) end
    if s.embers then
        s.embers:set("Size",math.max(k.embers.size,k.embers.grain*n))
        s.embers:move(add(at,v(0,0,r))) s.embers:run(dt,k.embers.rate)
    end
    local l=t.spare[2]
    if l then hue(l,LOOK.lock.light) shift(l,add(lens,d,900),k.lampRadius) shine(l,k.watts*level) end
end

-- Where the lance ends (la.aim): it glows, it is lit red, and it hisses. The beam, its sparks and its report are
-- drawn by colossus_lantern.lua. All of this stays off your own eye, so a burn beside you never fills the screen.
local function tickLance(m,p,pos,dt,t,la,lens)
    local s,k=t.eye,LOOK.lance
    local at=where(la.aim)
    -- Past you and into the open sky it burns nothing, and la.aim is only where the lamp stopped looking.
    if not at or math.abs(len(add(at,lens,-1))-k.sky)<5 and at.Z>=seaZ(m)+150 then return hideLance(t) end
    if not s.burn then
        s.burn,s.rush=0,0
        for _,f in ipairs({"Shade","SunCol"}) do if t.heat.patch then t.heat.patch:vec(f,k.shade[1],k.shade[2],k.shade[3]) end end
        t.heat.step=nil
    end
    s.burn=s.burn+dt
    local wet=at.Z<seaZ(m)+150
    local n=wet and v(0,0,1) or W.unit(add(lens,at,-1))
    local gap=pos and len(add(at,pos,-1)) or 1e6
    local patch=t.heat.patch
    if patch then
        patch:set("Radius",k.radius) patch:move(add(at,n,wet and 40 or 15),facing(n)) patch:show(gap>k.keep) patch:run(dt,2)
    end
    if gap>k.keep then ember(t,at,k.ember,LOOK.hand.core.heat,dt) elseif t.blasts[2] then show(t.blasts[2].core,false) end
    local l=t.spare[4]
    if l then
        hue(l,LOOK.red)
        shift(l,add(at,n,260),k.lamp.radius)
        shine(l,k.lamp.watts*(math.sin((m.time or 0)*70)>-.4 and 1 or .6)*clamp(gap/900,.2,1))
    end
    s.rush=s.rush-dt
    if s.rush<=0 then
        s.rush=k.hiss
        W.fxAt(p,SOUND.heat[1],at,wet and .55 or .85,1,"tell_lance_burn",0,"tell")
    end
end

-- It has you and it is staring. The light on your hands goes from white to red, and the hiss climbs with it.
local function tickStare(m,p,pos,dt,t,la,lens)
    local s=t.eye
    local ph=la.phase
    if ph~="stare" and ph~="lance" then
        if s.phase then shine(t.spare[3],0) end
        s.phase=nil
        return
    end
    if s.phase~=ph then s.phase=ph s.hiss=0 end
    local k=LOOK.eye
    local u=ph=="lance" and 1 or clamp(la.charge or 0,0,1)
    -- Behind steel it is not on you, and your hands say so.
    local seen=ph=="lance" or la.clear~=false
    onHands(t,pos,lens,STARE[math.floor(u*k.steps+.5)],seen and k.hands*(.30+.70*u*u) or 0)
    if ph=="lance" then return end
    s.hiss=s.hiss-dt
    if s.hiss<=0 and seen then
        local a=k.hiss
        s.hiss=a.every[1]+(a.every[2]-a.every[1])*u
        W.fxAt(p,SOUND.heat[1],lens,a.pitch[1]+(a.pitch[2]-a.pitch[1])*u,a.volume[1]+(a.volume[2]-a.volume[1])*u,"tell_stare",0,"tell")
    end
end

-- The way up. Gold runs along the hull from the flank to the heart, and lamps come on beside it, lowest first.
local function tickWay(m,dt,t,signal,share)
    local s,k=t.eye,LOOK.way
    local si=m.sight
    local path=si and si.path
    local o=si and si.heart
    if not path or #path==0 or s.dark<k.after or not o or o.dead then return hideWay(t) end
    local list=wayLanes(t)
    if not s.way then
        s.way={points={},level={}}
        for i=1,5 do dressLane(list[i],k.lane) end
    end
    local w=s.way
    local n=math.min(5,#path)
    local hp,hr=m:getHullFrame()
    local since=s.dark-k.after
    local last
    for i=1,n do
        local up=strike(since-(i-1)*k.step)
        -- A pulse runs up it, again and again: that way.
        local wave=.5+.5*math.cos(2*math.pi*(since*k.pace-(i-1)/n))
        w.points[i]=path[i]
        w.level[i]=math.floor(up*(k.low+(1-k.low)*wave*wave)*share*12+.5)/12
        local a=L.localToWorld(path[i],hp,hr)
        if last then stream(list[i-1],last,a,k.wide,(up*(.55+.45*wave))*share,dt,k.lane.life) end
        last=a
    end
    for i=n+1,#w.points do w.points[i],w.level[i]=nil,nil end
    local at=o.at
    if at and len(add(at,last,-1))>300 then stream(list[n],last,at,k.wide,strike(since-n*k.step)*share,dt,k.lane.life) else show(list[n],false) end
    for i=n+1,5 do show(list[i],false) end
    signal.way=w
end

-- The lens bursts: a white-hot flash, glass over the whole bay, a cry. Then nothing on the ship is lit but the gold.
local function tickDark(m,p,pos,dt,t,signal,runState,lens)
    local s,k=t.eye,LOOK.dark
    local left=blindLeft(m)
    if not left then
        if s.dark then s.dark,s.back=nil,0 hideWay(t) shine(t.spare[2],0) end
        if s.back then
            s.back=s.back+dt
            signal.lamps=strike(s.back)
            signal.dark=k.sky*clamp(1-s.back/1.2,0,1)
            if s.back>=1.2 then s.back=nil end
        end
        return
    end
    local first=s.dark==nil
    if first then
        hideIris(t) hideLance(t)
        s.dark,s.back=0,nil
        local g=t.shards
        if g then
            local b=k.burst
            g:set("Radius",b.radius) g:set("Out",b.out) g:set("Up",b.up) g:set("Size",b.size)
            g:vec("Shade",b.shade[1],b.shade[2],b.shade[3]) g:vec("SunCol",b.shade[1],b.shade[2],b.shade[3])
            g:burst(lens,b.life)
        end
        play(p,SOUND.burst[1],lens,"iris_burst")
        play(p,SOUND.burst[2],lens,"iris_glass")
        if runState then runState.dip=math.max(runState.dip or 0,3.6) end
    end
    local was=s.dark
    s.dark=was+dt
    local now=s.dark
    local function cue(x) return was<x and now>=x end
    -- The shot itself has three bursts of its own in its frame, so these come after it.
    if cue(.10) then W.vfx(p,"megaBoom",lens,3) end
    if cue(.24) then W.vfx(p,"sparks",add(lens,v(0,0,-500)),6) end
    if cue(.40) then W.vfx(p,"sparks",add(lens,v(0,0,-1100)),5) end
    if cue(k.cry) then play(p,SOUND.cry[1],lens,"act_cry") play(p,SOUND.cry[2],lens,"act_cry2") end
    local l=t.spare[2]
    if l then
        hue(l,now<.3 and STARE[0] or LOOK.lock.light)
        shift(l,pos and add(lens,W.unit(add(pos,lens,-1)),900) or lens,k.radius)
        shine(l,k.watts*math.max(0,1-now/k.fade)^2)
    end
    signal.lamps=now<k.flash and k.surge or 0
    signal.dark=k.sky*clamp((now-k.flash)/.5,0,1)
    if left<k.stir then
        -- The arc tries to strike, and the lamps with it.
        local x=1-left/k.stir
        signal.lamps=math.sin((m.time or 0)*31)*math.sin((m.time or 0)*17)>.55-x and .45 or 0
        if not s.stir then s.stir=true play(p,SOUND.stir,lens,"tell_restrike") end
    else s.stir=nil end
end

-- The heart on its back: the gold of a rib, straight up over the ship so either side sees it, a second shaft out
-- of the wall it hangs on, and sparks climbing out of the sea along both flanks.
local function placeSight(m,g,at)
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(at,hp,hr)
    local k=LOOK.sight
    -- The way it looks out of the hull. The second shaft goes that way.
    local face=type(m.sight.face)=="table" and m.sight.face or v(0,type(m.sight.side)=="number" and m.sight.side or q.Y<0 and -1 or 1,0)
    local yaw=math.atan(face.Y,face.X)
    local fx,fy=math.cos(yaw),math.sin(yaw)
    if not g.q or len(add(q,g.q,-1))>40 then
        g.q=q
        local function off(y,z) return L.localToWorld(add(q,v(fx*y,fy*y,z)),hp,hr) end
        if g.light then g.light.at=nil shift(g.light,off(k.out,350),g.light.radius) end
        if g.shaft then g.shaft:move(at,L.composeRot(hr,{Pitch=90,Yaw=0,Roll=0})) g.narrow=nil end
        if g.over then
            local b=k.over
            g.over:set("Length",b.length) g.over:set("R0",b.r0) g.over:set("Tan",b.tan) g.over:set("Ref",b.ref)
            g.over:move(at,L.composeRot(hr,{Pitch=-b.dip,Yaw=math.deg(yaw),Roll=0}))
            g.over:show(true)
        end
        if g.sparks then g.sparks:move(off(0,120)) end
        if g.halo then g.halo:move(at) end
    end
    -- The hull throws itself about, and the shafts with it.
    local a=math.rad(k.over.dip)
    local zero=v(0,0,0)
    local d=L.localToWorld(v(0,0,1),zero,hr)
    if g.shaft then g.shaft:vec("Axis",d.X,d.Y,d.Z) end
    d=L.localToWorld(v(fx*math.cos(a),fy*math.cos(a),-math.sin(a)),zero,hr)
    if g.over then g.over:vec("Axis",d.X,d.Y,d.Z) end
    local sea=seaZ(m)
    for i,h in pairs(g.flanks) do
        local w=L.localToWorld(v(q.X,(i==1 and -1 or 1)*LOOK.heart.flank.out,q.Z),hp,hr)
        w.Z=sea+200
        if not h.at or len(add(w,h.at,-1))>60 then h.at=w h:move(w) end
    end
end
local function tickSight(m,p,pos,dt,t,signal)
    local g=t.sight
    local o=m.sight and m.sight.heart
    if g.o~=o then g.o,g.hp,g.glass=o,o and o.hp or 0,o and glass(m,o) or {} end
    if not o then return end
    if o.dead then
        if not g.dead then g.beat=0 end
        show(g.over,false)
        heartDies(m,dt,g,signal)
        return 0
    end
    if not o.open or not o.at or m.hunt.phase=="won" then
        if g.mode then dress(g,nil) show(g.over,false) for _,h in pairs(g.flanks) do h:show(false) end g.q=nil end
        return 0
    end
    if g.mode~="gold" then for _,h in pairs(g.flanks) do h:show(true) end end
    local share=bare(m,p,pos,dt,t,g,o,m.sight.left,placeSight,signal,"sight")
    if g.over then
        g.over:vec("Col",g.col or 0,.70*(g.col or 0),.20*(g.col or 0))
        local b=LOOK.sight.over
        local wide=(b.r0+b.length*b.tan)*1.12/100*(g.narrow or 1)
        if g.overWide~=wide then g.overWide=wide g.over.actor:SetActorScale3D(v(b.length/100,wide,wide)) end
    end
    for _,h in pairs(g.flanks) do h:run(dt,LOOK.heart.flank.rate) end
    return share
end

-- Blind, it throws itself about: over to sh.side first, then the other side comes. Steel groans and rust pours on the
-- side that is coming, and in the dark that side is lit red. The swing itself is drawn by colossus_shake.lua.
local function tickThrash(m,p,pos,dt,t,lit)
    local s,k,sh=t.eye,LOOK.thrash,m.shake
    if not sh or sh.phase~="lean" and sh.phase~="whip" then s.whip=nil return false end
    for _,w in ipairs(m.tells or {}) do if w.kind=="shake" and not w.told then w.told=true Tells.teach(m,"shake") end end
    local q=pos and L.worldToLocal(pos,m:getHullFrame()) or v(0,0,0)
    local side=-(sh.side or 1)
    local at=m:getDeckPoint(v(clamp(q.X,-5000,5000),side*k.out,clamp(q.Z,-2400,900)))
    if s.whip~=sh.phase then
        if sh.phase=="lean" then play(p,SOUND.lean,at,"tell_thrash",1,.3) end
        s.whip,s.groan,s.n=sh.phase,.12,0
    end
    local lands=type(sh.lands)=="number" and sh.lands>0 and sh.lands or 1.2
    local u=sh.phase=="whip" and 1 or clamp((sh.age or 0)/lands,0,1)
    s.groan=s.groan-dt
    if s.groan<=0 then
        local a=k.groan
        s.groan=a.every[1]+(a.every[2]-a.every[1])*u
        s.n=s.n+1
        W.fxAt(p,SOUND.groan[1],at,a.pitch[1]+(a.pitch[2]-a.pitch[1])*u,a.volume[1]+(a.volume[2]-a.volume[1])*u,"tell_thrash_groan",0,"tell")
        W.vfx(p,s.n%2==0 and "fallingDirt" or "dustWide",add(at,v(0,0,-300)),4+3*u)
    end
    if lit then return true end
    t.flash=nil
    shift(t.warn,at,k.radius)
    shine(t.warn,k.watts*(.25+.75*u*u))
    return true
end

local function tickAct3(m,p,pos,dt,t,signal,runState)
    if t.acted~=3 then
        t.acted=3
        hideHand(t) hideHeat(t)
        t.leak,t.hand.phase=nil,nil
        for _,h in ipairs(t.swat) do h:set("Size",LOOK.swat.lane.size) end
    end
    for i=1,2 do
        local r=m.ribs and m.ribs[i]
        if r and r.heart and r.heart.dead then tickRib(m,p,pos,dt,t,t.ribs[i],signal) end
    end
    tickTurn3(m,p,pos,dt,t,signal,runState)
    local ph=m.hunt.phase
    local la=m.lantern
    if ph=="won" then
        -- For good. The lamps go one by one (colossus_power.lua), and the engines run down with them.
        if not t.won then t.won=0 hideAct3(t) end
        t.won=t.won+dt
        signal.still=clamp((t.won-1)/4,0,1)
        signal.dark=LOOK.dark.sky*clamp(t.won/2,0,1)*clamp((9-t.won)/3,.5,1)
    elseif ph=="hunt3" and la then
        local lens=lensAt(m)
        tickDark(m,p,pos,dt,t,signal,runState,lens)
        if not t.eye.dark then
            tickIris(m,p,pos,dt,t,la,lens)
            if la.phase=="lance" then tickLance(m,p,pos,dt,t,la,lens) else hideLance(t) end
        end
        tickStare(m,p,pos,dt,t,la,lens)
    else hideAct3(t) end
    local share=tickSight(m,p,pos,dt,t,signal)
    if ph=="hunt3" and t.eye.dark then tickWay(m,dt,t,signal,share==0 and 1 or math.min(1,share or 1)) end
end

-- Shots do nothing to gold, and this is how you see it. Whoever refuses the shot calls it.
-- at is where the bullet struck. It leaves the way a ball would leave a round stone.
function Tells.bounce(p,m,heart,at)
    local t,k=m.telling,LOOK.bounce
    local now=m.time or 0
    if not t or not at or t.bounceAt and now>=t.bounceAt and now-t.bounceAt<k.every then return end
    t.bounceAt=now
    local n=W.unit(add(at,heart and heart.at or at,-1))
    if len(n)<.5 then n=v(0,0,1) end
    local pos=p and p.K2_GetActorLocation and p:K2_GetActorLocation()
    local d=pos and W.unit(add(at,pos,-1)) or v(-n.X,-n.Y,-n.Z)
    local off=add(d,n,-2*math.min(0,d.X*n.X+d.Y*n.Y+d.Z*n.Z))
    t.bounceN=(t.bounceN or 0)%2+1
    local h=t.bounces[t.bounceN]
    if h then h:burst(add(at,n,12),k.life,facing(add(off,n,.35))) else W.vfx(p,"sparks",at,.6) end
    play(p,SOUND.bounce,at,"gold_bounce",1,.05)
end

-- One, two, THREE. The ticks run up to the third beat only, so the ear knows it without counting.
local function tollBeat(m,p,pos,t,runState,w,n)
    local k,snd=LOOK.toll,SOUND.toll[n]
    -- The attack's own bell comes first on this channel. This fills in when it is silent.
    W.fxAt(p,snd[1],Threat.at(w) or m:toWorld(m.loco.hullPos),snd[2],snd[3],"boss_bell_toll",.3,"tell")
    t.pulse={n=n,age=0}
    if runState then runState.dip=math.max(runState.dip or 0,k.dip[n]) end
    if pos then
        -- Whatever steel you are holding flashes, and rust comes down over your head.
        t.flash={age=0,watts=k.lamp.watts[n]}
        shift(t.warn,add(pos,v(0,0,260)),k.lamp.radius)
        W.vfx(p,"fallingDirt",add(pos,v(300*(n-2),500,900)),1.5+n)
    end
end
local function tickTolls(m,p,pos,t,runState)
    local k=LOOK.toll
    for i=#t.tolls,1,-1 do
        local s=t.tolls[i]
        local w=s.w
        if w.over then table.remove(t.tolls,i)
        else
            local left=Threat.left(w)
            if w.landed then left=math.min(left,0) end
            for n,mark in ipairs(k.pick) do
                if s.left>mark and left<=mark and left>0 then W.fx(p,SOUND.pick[1],SOUND.pick[2][n],SOUND.pick[3],"tell_toll_pick",.05) end
            end
            for n=1,3 do
                local mark=(3-n)*(w.beat or k.gap)
                if s.left>mark and left<=mark then tollBeat(m,p,pos,t,runState,w,n) end
            end
            s.left=left
            if left<=0 then table.remove(t.tolls,i) end
        end
    end
end

-- A warning seen for the first time: its sound now, its picture a moment later.
local function meet(m,p,pos,t)
    for _,w in ipairs(m.tells or {}) do
        local at=not w.told and not w.over and not w.landed and Threat.at(w)
        if w.kind=="toll" and not w.told and not w.over then
            w.told=true
            t.tolls[#t.tolls+1]={w=w,left=w.lands+.001}
            Tells.teach(m,"toll")
        elseif w.kind=="flak" and at then
            w.told=true
            for _,s in ipairs(t.flaks) do
                if not s.w then s.w,s.at,s.face,s.risk=w,nil,nil,1 break end
            end
            -- One, two, three clicks going up, however close together they are fired.
            local now=m.time or 0
            t.salvo=t.salvoAt and now>=t.salvoAt and now-t.salvoAt<.6 and math.min(2,t.salvo+1) or 0
            t.salvoAt=now
            W.fxAt(p,SOUND.flak[1],at,SOUND.flak[2]*LOOK.flak.step^t.salvo,SOUND.flak[3],"tell_flak"..(t.salvo>0 and t.salvo+1 or ""),.1,"tell")
            Tells.teach(m,"flak")
        elseif w.kind=="kneeblast" and at then
            w.told=true
            for _,s in ipairs(t.blasts) do
                if not s.w then s.w,s.from=w,kneeOf(m,w) break end
            end
            -- Its hiss comes from the lock itself (colossus_knee.lua).
            Tells.teach(m,"kneeblast")
        elseif w.kind=="lance" and not w.told and not w.over then
            w.told=true
            Tells.teach(m,"lance")
        elseif w.kind=="swat" and at then
            w.told=true
            t.swat.w,t.swat.rush=w,LOOK.swat.lead
            play(p,SOUND.swat,at,"tell_swat",1,.3)
            Tells.teach(m,"swat")
        elseif w.kind=="stomp" and at then
            local gap=pos and len(v(at.X-pos.X,at.Y-pos.Y,0)) or 0
            if gap<LOOK.stomp.reach then
                w.told=true
                t.stomp.w,t.stomp.at=w,nil
                play(p,SOUND.stomp,add(at,v(0,0,2600)),"tell_stomp",clamp(1.2-gap/LOOK.stomp.reach,.35,1),.4)
                if gap<2.5*(w.radius or 2000) then Tells.teach(m,"stomp") end
            end
        end
    end
end

function Tells.tick(m,p,pos,dt,runState)
    local t=m.telling
    if not t or dt<=0 then return end
    if m.impervious or m.stage~="hunt" then
        if not t.quiet then clean(m) end
        return
    end
    t.quiet=nil
    local signal=m.signal
    signal.openAge,signal.swell,signal.heart,signal.diedAge=nil,nil,nil,nil
    signal.turn,signal.lamps,signal.still,signal.eye,signal.dark,signal.way=nil,nil,nil,nil,nil,nil
    local h=m.hunt
    local act=h and h.act or 1
    local act2=act>=2
    if act2 then lend(m,t) elseif t.lent then clean(m) t.quiet=nil signal=m.signal end
    if t.first then
        -- Dead before we looked: a checkpoint. Its gold is long gone.
        t.first=nil
        for _,list in ipairs({t.hearts,t.ribs,{t.sight}}) do
            for _,g in ipairs(list) do
                local home=g==t.sight and m.sight or list==t.ribs and m.ribs and m.ribs[g.i]
                if home then g.o=home.heart end
                if g.o and g.o.dead then g.dead=99 end
            end
        end
    end
    for _,g in ipairs(t.hearts) do tickHeart(m,p,pos,dt,g,signal) end
    if act==3 then
        t.gap=nil
        tickAct3(m,p,pos,dt,t,signal,runState)
    elseif act2 then
        tickTurn(m,p,pos,dt,t,signal,runState)
        tickHand(m,p,pos,dt,t)
        t.gap=nil
        for i=1,2 do tickRib(m,p,pos,dt,t,t.ribs[i],signal) end
        tickHeat(m,p,pos,dt,t)
    end
    if t.shards then t.shards:age(dt) end
    for _,h in ipairs(t.bounces) do h:age(dt) end
    if not act2 then tickLocks(m,p,pos,dt,t) end
    meet(m,p,pos,t)
    tickFlaks(m,p,pos,dt,t)
    tickBlasts(m,p,dt,t)
    local lit=tickStomp(m,p,dt,t)
    if act==2 then lit=strikeLamp(t,lit) or lit else lit=tickSwat(m,p,pos,dt,t,lit) or lit end
    if act==3 and h.phase=="hunt3" then lit=tickThrash(m,p,pos,dt,t,lit) or lit end
    if #t.tolls>0 then tickTolls(m,p,pos,t,runState) end
    if t.flash then
        t.flash.age=t.flash.age+dt
        local u=1-t.flash.age/LOOK.toll.lamp.fade
        shine(t.warn,u>0 and t.flash.watts*u*u or 0)
        if u<=0 then t.flash=nil end
    elseif not lit then shine(t.warn,0) end
    -- openAge  seconds since a heart opened, nil when none is      swell  0..1, its beat
    -- turn     seconds into the start of Act 2, nil otherwise
    -- Act 3, all nil otherwise. lamps: 0..2.2, times every lamp of the ship     still: 0..1, how silent its engines are
    -- eye      0..1, how far the Lantern has come back in the turn              dark: 0..1, taken off the daylight
    -- way      {points={hull points},level={0..1}}: the lamps that show the way up
    -- heart    which one      diedAge  seconds since one died      sky    0..1, the toll on the daylight
    signal.sky=1
    local u=t.pulse
    if u then
        u.age=u.age+dt
        signal.sky=1-LOOK.toll.sky[u.n]*math.exp(-LOOK.toll.back*u.age)
        if signal.sky>.99 then t.pulse=nil signal.sky=1 end
    end
    if signal.dark then signal.sky=signal.sky*(1-signal.dark) end
    if signal.turn then
        local k=LOOK.turn
        signal.sky=signal.sky*(1-k.sky*clamp(signal.turn/.25,0,1)*clamp((k.time-signal.turn)/2,0,1))
    end
end

return Tells
