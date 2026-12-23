-- The Scrape: the Hunt. Acts, hearts, and which of the ship's weapons are still alive.
-- Owner: Spine. The calls below are the contract (hq/plans/hunt-contract.md).
--   stand   it walks. Shoot off a knee lock while it is open, cut the tendon behind it (colossus_knee.lua)
--   crash   it drops on that knee
--   down    the bell heart hangs bare for WINDOW seconds. Cut it
--   rise    it stands up, the heart goes back in
-- Four legs, four chances. On the fourth it cannot get up again, so nobody gets stuck.
-- The bell heart dead, the bell tears loose into the sea and Act 2 begins, a checkpoint (hq/plans/act2.md):
--   turn    it finds its feet. Nothing attacks, you are whole again
--   hunt2   it reaches for you. Two hearts behind doors in its sides (colossus_ribs.lua)
-- Both out, it cries and sags, and Act 3 begins, a checkpoint too (hq/plans/act3.md):
--   turn    the lamps die, it walks on, only the Lantern is left
--   hunt3   it stares until you burn. Blind it, and the last heart is bare (colossus_sight.lua)
--   won     that one is out. It cries, sags and stands still in the dark
local W=require("world")
local L=require("colossus_loco")
local Threat=require("colossus_threat")
local Records=require("records")
local Knee=require("colossus_knee")
local v,add,len=W.v,W.add,W.len

local Hunt={}
Hunt.WINDOW=15            -- seconds a heart stays bare
Hunt.REACH=450            -- a cut lands this far from the skin of a heart
Hunt.HP=100
Hunt.KNEE_HP=370          -- 8 pistol shots, about what fits in one opening if none miss
Hunt.RECUT=0.45           -- seconds before the same heart can be cut again
Hunt.HEAL=30
Hunt.BEAT=1.1             -- beats a second, unhurt
-- The bell heart, in cm down the axis of the bell from its hinge. The mouth is at 2260 and the
-- old iron clapper ends at 2640. Bare, the skin of the heart is 5 m clear of the mouth.
Hunt.SHUT=1560
Hunt.BARE=3040            -- its root, 424 above the middle, comes to the end of the clapper
Hunt.RADIUS=300
Hunt.SCALE=1
Hunt.UNDER=408            -- how far the casting reaches below its centre
Hunt.AIR=850              -- clear air kept between the heart and the sea
Hunt.DROP=0.6             -- seconds to swing out
Hunt.PULL=0.9             -- and to be drawn back in
-- The bell after it is cut loose.
Hunt.HANG=0.8             -- it hangs by one pin this long
Hunt.REEL=3.2             -- then the ship finds its feet
Hunt.CALM=5               -- seconds of peace once it stands, before the next act comes for you
Hunt.SAG=2                -- how long it hangs there when the ribs are out, before it walks on
local COM=1500            -- balance point of the bell, down its axis
local REST=400            -- height of that point above the sea once it lies there, half sunk
local LYING=103           -- on its side, on the rim and the crown

-- What the ship may use in each act. A dead part takes its attack with it (h.dead).
Hunt.ACTS={
    {"lantern","flak","stomp","toll","crane","steam","swat","kneeblast"},
    {"lantern","flak","hand","heat","stomp","crane","steam"},
    {"lantern","flak","lance","shake","stomp","swat","crane","steam"},
    {"stomp","eye","shake","crane","steam"},
}

local function hide(a,flag)
    if W.valid(a) and a.SetActorHiddenInGame then a:SetActorHiddenInGame(flag) end
end
local function solid(a,flag)
    if W.valid(a) and a.SetActorEnableCollision then a:SetActorEnableCollision(flag) end
end
local function smooth(u) u=math.max(0,math.min(1,u)) return u*u*(3-2*u) end
local function seaZ(m) return m:toWorld(v(0,0,L.SEABED_Z)).Z end

-- Knee locks still whole.
local function knees(m)
    local n=0
    for _,parts in ipairs(m.legActors or {}) do
        if parts.knee and (parts.knee.hp or 0)>0 then n=n+1 end
    end
    return n
end
Hunt.knees=knees

-- Any hook on this part lets go.
local function shake(m,actor)
    local info=W.valid(actor) and m.tracked and m.tracked[actor:GetAddress()]
    if info then info.revision=(info.revision or 0)+1 end
end
-- The bell and the two stirrups that swing with it.
local function bronze(m,bell)
    local t={bell}
    for _,s in ipairs({1,-1}) do
        local route=m.zone and m.zone.routes and m.zone.routes[s]
        if route and route.stirrup then t[#t+1]=route.stirrup end
    end
    return t
end

-- Where the heart hangs. It rides m.bellActor, so only its own swing is sent.
local function pose(m,o,dt)
    if o.dead then return end
    local depth=Hunt.SHUT
    local swing=0
    if o.open then
        o.t=o.t+dt
        o.out=1
        local s=o.t/Hunt.DROP
        if s<1 then s=s*s else s=1+0.05*math.sin(9*(o.t-Hunt.DROP))*math.exp(-4*(o.t-Hunt.DROP)) end
        depth=depth+(Hunt.BARE-Hunt.SHUT)*s
        swing=5*math.sin(2.3*o.t)*math.exp(-0.5*o.t)+1.2*math.sin(1.7*o.t)*(1-math.exp(-o.t))
    elseif o.out>0 then
        o.out=math.max(0,o.out-dt/Hunt.PULL)
        depth=depth+(Hunt.BARE-Hunt.SHUT)*smooth(o.out)
        if o.out==0 then hide(o.actor,true) end
    end
    local hinge,rot=m:toWorld(m.loco.bellHinge),m.loco.bellRot
    local at=L.composeRot(rot,{Pitch=swing,Yaw=0,Roll=0})
    local _,_,up=L.rotBasis(at)
    -- However low the ship lies, there is always room to fly under it.
    local room=(hinge.Z-seaZ(m)-Hunt.AIR-Hunt.UNDER)/math.max(0.5,up.Z)
    depth=math.max(Hunt.SHUT,math.min(depth,room))
    o.at=add(hinge,up,-depth)
    if o.out>0 or o.sent~=depth then
        o.sent=depth
        local a=math.rad(swing)
        W.pose(o.actor,v(depth*math.sin(a),0,-depth*math.cos(a)),L.composeRot({Pitch=swing,Yaw=0,Roll=0},{Pitch=0,Yaw=0,Roll=180}))
    end
end

local function open(p,m,o)
    if o.dead or o.open then return end
    o.open,o.t=true,0
    hide(o.actor,false)
    solid(o.actor,true)
    local at=m:toWorld(m.loco.bellHinge)
    W.vfx(p,"steam",o.at or at,4)
    W.fxAt(p,"heavyDoor",at,0.52,1,"heart_open")
    W.fxAt(p,"bell",at,0.86,0.9,"heart_open_bell")
end
local function close(p,m,o)
    if not o or not o.open then return end
    o.open=false
    solid(o.actor,false)
    shake(m,o.actor)      -- nobody is winched into the bell with it
    if p then W.fxAt(p,"heavyDoor",o.at,0.66,0.85,"heart_shut") end
end

function Hunt.build(m,p,fixed,linked,keep)
    local h={act=1,phase="stand",hearts={},byId={},dead={},window=0,splits={},order={}}
    m.hunt=h
    if not W.valid(m.bellActor) then return h end
    local hinge,rot=m:toWorld(m.loco.bellHinge),m.loco.bellRot
    -- Hung by its root like a clapper.
    local proxies=m.proxyCount or 0
    local a=m.spawnPart("heart",L.localToWorld(v(0,0,-Hunt.SHUT),hinge,rot),L.composeRot(rot,{Pitch=0,Yaw=0,Roll=180}),
        v(Hunt.RADIUS*2,Hunt.RADIUS*2,Hunt.UNDER*2),"amber",true)
    if (m.proxyCount or 0)==proxies and a.SetActorScale3D then a:SetActorScale3D(v(Hunt.SCALE,Hunt.SCALE,Hunt.SCALE)) end
    a:K2_AttachToActor(m.bellActor,FName("None"),1,1,1,false)
    -- A shot and a hook stop at it. A flier who aims dead true goes through it.
    local c=a.StaticMeshComponent
    if W.valid(c) and c.SetCollisionResponseToChannel then c:SetCollisionResponseToChannel(2,0) end
    m:registerActor(a,"heart_bell",false)
    local info=m.tracked[a:GetAddress()]
    local o={id="bell",name="Bell heart",actor=a,info=info,radius=Hunt.RADIUS,
        hp=Hunt.HP,max=Hunt.HP,open=false,dead=false,beat=0,t=0,out=0,cutAt=-1}
    info.kind,info.obj,info.hp,info.maxHp="heart",o,o.hp,o.max
    h.hearts[1],h.byId.bell=o,o
    hide(a,true)
    solid(a,false)
    pose(m,o,0)
    return h
end

-- The bell of an act 2 that starts here already lies in the bay, under the ship.
local function sunk(m)
    local bell=m.bellActor
    if not W.valid(bell) then return end
    local f={bell=bell,parts=bronze(m,bell),age=0,laid=true}
    m.hunt.fall=f
    for _,a in ipairs(f.parts) do shake(m,a) solid(a,false) end
    m.bellActor=nil
end

-- Set up an act from a clean ship. on=true is the real change in the middle of a run: the bell is
-- falling and the ship still on its knee, or it sags with its ribs open, and all goes on from there.
function Hunt.begin(m,act,on)
    local h=m.hunt
    if not h then return end
    act=(act==2 or act==3) and act or 1
    m.checkpoint=act>1 and act or nil
    h.act,h.phase,h.window,h.dead=act,act>1 and "turn" or "stand",0,{}
    -- No drive heart, no Hand. No cooling heart, no hot skin.
    if act==3 then h.dead.hand,h.dead.heat=true,true end
    h.leg,h.last,h.wonAt,h.walks,h.angry=nil,false,nil,nil,nil
    h.splits,h.order={},{}
    h.turnT,h.calm=0,0
    h.spent,h.actAt,h.hurtAt=0,m.time or 0,m.stats and m.stats.damageTaken or 0
    if on then return end
    h.record,h.mult=nil,nil
    if m.loco.mode=="spent" then m.loco.mode="stride" L.setList(m.loco,0,0) end
    -- The bell goes back on its hinge. colossus.lua places it from there.
    local f=h.fall
    if f then
        m.bellActor=f.bell
        for _,a in ipairs(f.parts) do shake(m,a) solid(a,true) end
        h.fall=nil
    end
    local o=h.byId.bell
    if o then
        o.max=math.floor(Hunt.HP*((m.config and m.config.hpScale) or 1)+0.5)
        o.hp,o.open,o.dead,o.beat,o.t,o.out,o.cutAt=o.max,false,false,0,0,0,-1
        o.sent=nil
        o.info.hp,o.info.maxHp=o.hp,o.max
        shake(m,o.actor)
        hide(o.actor,true)
        solid(o.actor,false)
        pose(m,o,0)
        if act>1 and not h.all then
            o.dead,o.hp,o.info.hp=true,0,0
            sunk(m)
        end
    end
    Knee.reset(m)
    require("colossus_ribs").reset(m)
    require("colossus_sight").reset(m)
end
-- Death, F8, and the course being built: back to the act you had reached.
function Hunt.reset(m)
    local h=m.hunt
    if not h then return end
    -- The clock of an act runs on through your deaths. Once it is won, or from the start, it is a new one.
    local spent=h.act>1 and m.checkpoint==h.act and h.phase~="won" and Hunt.clock(m) or 0
    Hunt.begin(m,m.checkpoint or 1)
    h.spent,h.actAt,h.hurtAt=spent,0,0
end
-- Seconds spent on this act, tries that ended badly included.
function Hunt.clock(m)
    local h=m.hunt
    if not h then return m.time or 0 end
    return (h.spent or 0)+math.max(0,(h.wonAt or m.time or 0)-(h.actAt or 0))
end
function Hunt.clear(m)
    if m.hunt and m.hunt.fall then m.bellActor=m.hunt.fall.bell end
    m.hunt=nil
end

-- May this attack start? Every attacker asks this and nothing else.
function Hunt.has(m,kind)
    local h=m.hunt
    if not h or h.all then return true end   -- all: offline checks of a single attack
    if h.phase=="won" or h.phase=="turn" or h.dead[kind] then return false end
    for _,k in ipairs(Hunt.ACTS[h.act] or {}) do if k==kind then return true end end
    return false
end

-- Can a shot do anything to this part? Everything else rings and sparks.
function Hunt.target(m,part)
    local h=m.hunt
    if not h or h.all then return true end
    local k=part.kind
    if h.phase=="won" or h.phase=="turn" then return k=="ordnance" end
    if k=="ordnance" then return true end
    -- In Act 3 its eye is only soft while the iris is open.
    if k=="lantern" then return h.act~=3 or require("colossus_lantern").open(m) end
    if k=="anchor" then return false end
    if k=="heart" then return part.obj.open and not part.obj.dead end
    if k=="rib_latch" then return require("colossus_ribs").lit(m,part.obj) end
    if k=="bow_eye" then return Hunt.has(m,"eye") end
    if k or not part.role:find("^knee_") then return false end
    -- A knee broken while the ship is already falling, down or getting up would be a chance
    -- thrown away, so those locks hold.
    return h.phase=="stand" and Knee.open(m,part.index)
end

-- colossus.lua has already told the legs (Loco.breakKnee).
function Hunt.kneeBroken(p,m,index,point,weapon)
    local h=m.hunt
    if not h or h.all or h.act~=1 then return end
    local id=L.LEGS[index] and L.LEGS[index].id or tostring(index)
    h.order[#h.order+1]=id
    h.splits[id]=m.time or 0
    h.last=knees(m)==0
    -- Already going down or lying there: this one changes nothing.
    if h.phase=="crash" or h.phase=="down" then return end
    h.phase,h.leg="crash",index
    m.boardTime=nil
    close(p,m,h.byId.bell)
end

-- The open heart nearest to the stretch flown this frame, and the gap to its skin in cm.
function Hunt.near(m,from,to)
    local best,gap
    for _,o in ipairs(m.hunt and m.hunt.hearts or {}) do
        if o.open and not o.dead and o.at then
            local d=add(to,from,-1)
            local n=len(d)
            local k=n>1 and math.max(0,math.min(1,((o.at.X-from.X)*d.X+(o.at.Y-from.Y)*d.Y+(o.at.Z-from.Z)*d.Z)/(n*n))) or 0
            local g=len(add(o.at,add(from,d,k),-1))-(o.radius or 0)
            if not gap or g<gap then best,gap=o,g end
        end
    end
    return best,gap
end
-- Damage of a cut at this speed (cm/s): 15 below 12 m/s, 35 at 20, 50 from 25.
function Hunt.cutDamage(speed)
    local s=speed/100
    if s<12 then return 15 end
    if s<20 then return 15+20*(s-12)/8 end
    return math.min(50,35+15*(s-20)/5)
end

-- Nothing already in the air may spoil a moment like this. Undone when the hunt goes on, or by a reset.
local function peace(m)
    local h=m.hunt
    h.mult=h.mult or m.damageTakenMult
    m.graceUntil=math.huge
    m.damageTakenMult=0
    for _,w in ipairs(m.tells or {}) do w.over=true end
    require("colossus_hazards").cancelAttacks(m)
end
local function record(m,name)
    local h=m.hunt
    local t=Hunt.clock(m)
    local hurt=math.max(0,(m.stats and m.stats.damageTaken or 0)-(h.hurtAt or 0))
    local rec=Records.record(name,t,{variant=(m.config and m.config.name) or "standard",
        stats={damageTaken=hurt},order=table.concat(h.order,">"),splits=h.splits})
    rec.time,rec.act=t,h.act
    print(string.format("[Colossus] ACT %d CLEAR time=%.1fs medal=%s pb=%.1fs%s order=%s dmg=%d\n",
        h.act,t,rec.medal,rec.bestTime or 0,rec.isNewBest and "(NEW)" or "",table.concat(h.order,">"),math.floor(hurt)))
    return rec
end

-- Whole again. An act starts with a checkpoint, this is not a reward for the cut.
local function mend(p)
    local tools=p and p.BP_PlayerTools
    if tools and (tools["Current Player Health"] or 0)>0 then tools["Current Player Health"]=math.max(100,tools["Current Player Health"]) end
end

-- The bell heart is dead. The bell goes into the bay, and the ship turns on you.
local function bellDown(p,m,o)
    local h=m.hunt
    h.wonAt=m.time or 0
    h.splits.bell=h.wonAt
    peace(m)
    m.bellTollAt=math.huge                  -- no bell, no tolling as it walks
    local at=o.at
    W.vfx(p,"megaBoom",at,2.6)
    W.vfx(p,"mechBoom",at,3)
    W.vfx(p,"sparks",at,4)
    W.fxAt(p,"explosion",at,0.5,1,"heart_dead")
    W.fxAt(p,"bell",at,0.42,1,"heart_dead_bell")
    W.fxAt(p,"foghorn",m:toWorld(m.loco.hullPos),0.5,1,"heart_dead_horn")
    L.stagger(m.loco,3,-3.4,4.2)
    if m.lastRunState then m.lastRunState.dip=math.max(m.lastRunState.dip or 0,4) end
    -- From here the bell is ours, not colossus.lua's: with m.bellActor gone it stops placing it.
    local bell=m.bellActor
    if W.valid(bell) then
        h.fall={bell=bell,parts=bronze(m,bell),age=0}
        for _,a in ipairs(h.fall.parts) do shake(m,a) solid(a,false) end
        m.bellActor=nil
    end
    local rec=record(m,"Colossus Act 1")
    if m.announce then m:announce("THE BELL IS DOWN",4.5) end
    Hunt.begin(m,2,true)
    h.record=rec
    mend(p)
end

-- A heart in its side is dead, and what it drove dies with it.
local function ribDown(p,m,o)
    local h=m.hunt
    local r=require("colossus_ribs").fell(p,m,o)
    h.dead[r.ends]=true
    h.order[#h.order+1]=o.id
    h.splits[o.id]=Hunt.clock(m)
    local hull=m:toWorld(m.loco.hullPos)
    if m.lastRunState then m.lastRunState.dip=math.max(m.lastRunState.dip or 0,4) end
    if #h.order<2 then
        h.angry=true
        L.stagger(m.loco,2.6,-2.4,r.side*4)
        W.fxAt(p,"foghorn2",hull,0.62,1,"rib_dead_horn")
        if m.announce then m:announce(o.id=="drive" and "THE HAND IS DEAD" or "THE HULL IS COLD",3.5) end
        return
    end
    -- The last one. It cries out and sags, and all it has left is its eye.
    h.wonAt=m.time or 0
    peace(m)
    L.stagger(m.loco,4,-4.5,r.side*5)
    L.setList(m.loco,-3,r.side*3)
    m.loco.mode="spent"           -- anything but "stride" is standing. Hunt.tick puts it back
    W.vfx(p,"megaBoom",o.at,3)
    W.fxAt(p,"foghorn",hull,0.42,1,"heart_dead_horn")
    W.fxAt(p,"metalScreech",hull,0.45,1,"ribs_cry")
    W.fxAt(p,"machineFar",hull,0.4,1,"ribs_wind_down")
    local rec=record(m,"Colossus Act 2")
    if m.announce then m:announce("ITS RIBS ARE BARE",4.5) end
    Hunt.begin(m,3,true)
    h.record=rec
    mend(p)
end

-- The Tracking heart is dead: it is blind for good, and stands still in the dark.
local function sightDown(p,m,o)
    local h=m.hunt
    require("colossus_sight").fell(p,m,o)
    h.order[#h.order+1]=o.id
    h.splits[o.id]=Hunt.clock(m)
    h.phase,h.wonAt="won",m.time or 0
    peace(m)
    if m.lastRunState then m.lastRunState.dip=math.max(m.lastRunState.dip or 0,4) end
    local hull=m:toWorld(m.loco.hullPos)
    L.stagger(m.loco,5,5,-4)
    L.setList(m.loco,4,-2.5)      -- it settles on its stern, where it was hit
    m.loco.mode="spent"           -- Loco.reset puts it back
    W.vfx(p,"megaBoom",o.at,3.2)
    W.fxAt(p,"foghorn",hull,0.36,1,"heart_dead_horn")
    W.fxAt(p,"metalScreech",hull,0.4,1,"sight_cry")
    W.fxAt(p,"machineFar",hull,0.32,1,"sight_wind_down")
    h.record=record(m,"Colossus Act 3")
    if m.announce then m:announce("IT SEES NOTHING NOW",4.5) end
end

-- Returns damage dealt, true if it died. 0 when the heart is shut or was cut a moment ago.
function Hunt.cut(p,m,heart,speed,point)
    local h=m.hunt
    if not h or not heart or heart.dead or not heart.open or m.impervious or m.stage~="hunt" then return 0,false end
    local now=m.time or 0
    if now-heart.cutAt<Hunt.RECUT then return 0,false end
    heart.cutAt=now
    if heart.kind=="tendon" then
        Threat.heal(p,m,Hunt.HEAL)
        if m.feedbackHit then m:feedbackHit(p,point or heart.at,"TENDON",0,1,true) end
        Knee.sever(p,m,heart,point)
        return 1,true
    end
    local dealt=math.min(heart.hp,Hunt.cutDamage(speed)*(m.damageDealtMult or 1))
    heart.hp=heart.hp-dealt
    if heart.hp<0.01 then heart.hp=0 end
    heart.info.hp=heart.hp
    if heart.kind=="sight" then m.sight.cut=true end
    Threat.heal(p,m,Hunt.HEAL)
    local at=point or heart.at
    -- cut.lua draws the blow. This is the heart answering it.
    W.fxAt(p,"bell",at,heart.kind=="rib" and 1.35 or heart.kind=="sight" and 1.25 or 1.15,0.25+0.6*Hunt.cutDamage(speed)/50,"heart_cut_bell",0)
    if m.feedbackHit then m:feedbackHit(p,at,"HEART",heart.hp,heart.max,true) end
    if heart.hp>0 then
        -- The bell takes the blow. Not the hull: it must not sag onto you.
        if heart.id=="bell" then m.loco.bellVel=(m.loco.bellVel or 0)+4 end
        return dealt,false
    end
    heart.dead,heart.open,heart.beat,heart.out=true,false,0,0
    heart.info.revision=(heart.info.revision or 0)+1
    hide(heart.actor,true)
    solid(heart.actor,false)
    if heart.kind=="rib" then ribDown(p,m,heart)
    elseif heart.kind=="sight" then sightDown(p,m,heart)
    else bellDown(p,m,heart) end
    return dealt,true
end

-- Gold is for the blade, always. A shot at a heart only bounces off, and shows it.
-- Returns whether the shot goes on through it. It never does.
function Hunt.shoot(p,m,heart,damage,weapon,point)
    if not heart or not heart.open or heart.dead or m.impervious then return false end
    require("colossus_tells").bounce(p,m,heart,point or heart.at)
    if m.hunt then m.hunt.bounced=(m.hunt.bounced or 0)+1 end
    return false
end

-- The one line of HUD: what to do now.
function Hunt.line(m)
    local h=m.hunt
    if not h or h.all or m.impervious or m.stage~="hunt" then return nil end
    if h.phase=="stand" then
        if m.knees and m.knees.out then return "CUT THE GOLD HEART" end
        return #h.order==0 and "SHOOT A KNEE LOCK" or "SHOOT ANOTHER KNEE LOCK"
    elseif h.phase=="crash" then return "GET UNDER THE BELLY"
    elseif h.phase=="down" then
        if h.last then return "CUT THE HEART" end
        return string.format("CUT THE HEART  %d",math.ceil(math.max(0,h.window)))
    elseif h.phase=="rise" then return "LET GO, IT IS STANDING UP"
    elseif h.phase=="turn" then
        local r=h.record
        if r and r.act==1 then return string.format("BELL DOWN %d:%02d  RANK %s  IT TURNS",math.floor(r.time/60),math.floor(r.time%60),r.medal) end
        if r and r.act==2 then return string.format("RIBS BARE %d:%02d  RANK %s  IT STARES",math.floor(r.time/60),math.floor(r.time%60),r.medal) end
        if h.act==3 then return "ONE HEART LEFT, HIGH ON ITS BACK" end
        return "TWO HEARTS LEFT, IN ITS SIDES"
    elseif h.phase=="hunt2" then
        local breath
        for _,r in ipairs(m.ribs or {}) do
            if r.heart.open then return string.format("CUT THE GOLD HEART  %d",math.ceil(math.max(0,r.left or 0))) end
            breath=breath or r.door=="breath"
        end
        if breath then return "SHOOT THE ORANGE LATCH" end
        if h.dead.hand then return "WAIT FOR THE LATCH TO GLOW" end
        return "MAKE THE HAND BITE A DOOR"
    elseif h.phase=="hunt3" then
        local si=m.sight
        if si and si.heart and si.heart.open then return string.format("CLIMB. CUT THE GOLD HEART  %d",math.ceil(math.max(0,si.left or 0))) end
        if require("colossus_lantern").open(m) then return "SHOOT THE OPEN EYE" end
        if m.lantern and m.lantern.phase=="lance" then return "TURN HARD OR HIDE" end
        return "LET IT STARE, THEN SHOOT THE EYE"
    elseif h.phase=="won" then
        local t=h.record and h.record.time or 0
        return string.format("IT IS BLIND %d:%02d  RANK %s  F8 AGAIN",math.floor(t/60),math.floor(t%60),h.record and h.record.medal or "-")
    end
end

-- One pin gives, it hangs by the other, then twenty six metres of bronze go into the bay and
-- stay there on their side. Runs after colossus.lua has moved everything else.
local function fall(m,p,pos,dt,runState)
    local f=m.hunt.fall
    if not f or f.done then return end
    f.age=f.age+dt
    if f.laid then
        f.laid=nil
        local at=m:toWorld(m.loco.bellHinge)
        f.pos,f.rot,f.wet=v(at.X,at.Y,seaZ(m)+REST),{Pitch=0,Yaw=m.loco.bellRot.Yaw or 0,Roll=LYING},5
        W.place(f.bell,L.localToWorld(v(0,0,COM),f.pos,f.rot),f.rot,true)
    end
    if not f.pos then
        local hinge=m:toWorld(m.loco.bellHinge)
        local lean=16*math.min(1,f.age/Hunt.HANG)^2
        local rot=L.composeRot(m.loco.bellRot,{Pitch=0,Yaw=0,Roll=lean})
        if not f.creaked then
            f.creaked=true
            W.vfx(p,"wallBreak",hinge,3)
            W.vfx(p,"sparks",hinge,4)
            W.fxAt(p,"metalScreech",hinge,0.5,1,"bell_tear")
        end
        if f.age<Hunt.HANG then W.place(f.bell,hinge,rot,false) return end
        f.pos=L.localToWorld(v(0,0,-COM),hinge,rot)
        f.rot=rot
        f.vz,f.spin=0,34
        W.vfx(p,"wallBreak",hinge,3)
        W.fxAt(p,"impactLarge",hinge,0.42,1,"bell_snap")
        -- Tons lighter all at once: the bow springs up.
        local b=m.loco.suspension
        if b then b.hv=b.hv+260 end
    end
    local sea=seaZ(m)
    if not f.wet then
        f.vz=f.vz-980*dt
        f.pos.Z=f.pos.Z+f.vz*dt
        f.rot.Roll=f.rot.Roll+f.spin*dt
        if f.pos.Z<=sea+1250 then
            f.wet=0
            local wp=v(f.pos.X,f.pos.Y,sea)
            require("colossus_life").splash(m,wp,1)
            W.vfx(p,"dustWide",add(wp,v(0,0,80)),7)
            W.vfx(p,"excavate",add(wp,v(0,0,60)),5)
            W.fxAt(p,"waterSplash",wp,0.42,1,"bell_sea")
            W.fxAt(p,"bell",wp,0.34,1,"bell_sea_toll")
            W.fxAt(p,"impactLarge",wp,0.4,1,"bell_sea_hit")
            if runState and pos then
                runState.dip=math.max(runState.dip or 0,4*math.max(0,1-len(add(pos,wp,-1))/20000))
            end
        end
    else
        f.wet=f.wet+dt
        local k=1-math.exp(-2.6*dt)
        f.pos.Z=f.pos.Z+(sea+REST-f.pos.Z)*k
        f.rot.Roll=f.rot.Roll+(LYING-f.rot.Roll)*k
        f.rot.Pitch=f.rot.Pitch*(1-k)
        -- It is a rock in the bay now. Solid again once nobody can be caught inside it.
        if f.wet>4 and (not pos or len(add(pos,f.pos,-1))>3500) then
            for _,a in ipairs(f.parts) do solid(a,true) end
            f.done=true
        end
    end
    W.place(f.bell,L.localToWorld(v(0,0,COM),f.pos,f.rot),f.rot,false)
end

function Hunt.tick(m,p,pos,ground,dt,runState)
    local h=m.hunt
    if not h or dt<=0 then return end
    local k=m.loco
    if h.fall then m.bellTollAt=math.huge end        -- nothing left to toll, wherever the act began
    if not h.all and m.stage=="hunt" then
        local o=h.byId.bell
        -- Anything else that stands the ship up (the K key, the bow grab) ends the window too.
        if (h.phase=="crash" or h.phase=="down") and k.kneelTarget==0 then
            h.phase="rise"
            close(p,m,o)
        end
        if h.phase=="crash" then
            if k.kneel>=1 then
                h.phase,h.window="down",Hunt.WINDOW
                open(p,m,o)
                if not h.taught then
                    h.taught=true
                    if m.announce then m:announce("THE HEART IS BARE. CUT IT AS YOU FLY PAST",4) end
                end
            end
        elseif h.phase=="down" then
            -- No knees left to break: it lies there until the heart is dead.
            if not h.last then
                local was=h.window
                h.window=math.max(0,was-dt)
                if was>3 and h.window<=3 then
                    W.fxAt(p,"creak2",m:toWorld(k.hullPos),0.6,1,"hunt_stirs")
                    W.fxAt(p,"machineFar",m:toWorld(k.hullPos),0.9,0.9,"hunt_stirs_drive")
                end
                if h.window<=0 then
                    h.phase="rise"
                    L.stand(k)
                    close(p,m,o)
                end
            end
        elseif h.phase=="rise" then
            if k.kneelTarget~=0 then L.stand(k) end
            if k.kneel<=0 then h.phase="stand" end
        elseif h.phase=="stand" then
            -- Four broken legs do not hold it, however it got up.
            if h.last then
                h.phase="crash"
                L.breakKnee(k,h.leg)
            end
        elseif h.phase=="turn" then
            h.turnT=h.turnT+dt
            m.graceUntil=math.huge
            if h.turnT>=Hunt.REEL and k.kneelTarget~=0 then L.stand(k) end
            if h.act==3 and k.mode=="spent" and h.turnT>=Hunt.SAG then
                k.mode="stride"
                L.setList(k,0,0)
            end
            if k.kneel<=0 and k.kneelTarget==0 and k.mode~="spent" and not m.wake then h.calm=h.calm+dt end
            if h.calm>=Hunt.CALM and h.act==3 then
                h.phase="hunt3"
                m.graceUntil=0
                if h.mult then m.damageTakenMult,h.mult=h.mult,nil end
                W.fxAt(p,"foghorn2",m:toWorld(k.hullPos),0.58,1,"act3_horn")
                if m.announce then m:announce("NOW IT ONLY STARES",3.5) end
            elseif h.calm>=Hunt.CALM then
                h.phase="hunt2"
                m.graceUntil=0
                if h.mult then m.damageTakenMult,h.mult=h.mult,nil end
                W.fxAt(p,"foghorn2",m:toWorld(k.hullPos),0.7,1,"act2_horn")
                if m.announce then m:announce("NOW IT REACHES FOR YOU",3.5) end
            end
        elseif (h.phase=="hunt2" or h.phase=="hunt3") and k.kneelTarget~=0 then L.stand(k)     -- the K key does not end the fight
        end
    end
    for _,o in ipairs(h.hearts) do
        if o.id=="bell" then pose(m,o,dt) end
        if not o.dead then o.beat=(o.beat+dt*Hunt.BEAT*(1+1.1*(1-o.hp/o.max)))%1 end
    end
    fall(m,p,pos,dt,runState)
end

return Hunt
