-- The Scrape: refuse shafts. Striped kerb, ochre frame and a hinged flap mean the
-- same thing everywhere on the ship: this is a way through.
--   ash lift    cross deck under the keel -> crane yard      (steam carries you up)
--   hopper      upper leg landing -> over the parapet        (steam carries you up)
--   refuse drop bare roof -> ore chute                       (you fall, the draught slows you)
-- A flap is solid whenever it is still, shut or open. It lets go only while it swings.
-- Nothing here is a moving root: every leaf hangs on the hull.
local W=require("world")
local L=require("colossus_loco")
local v,add=W.v,W.add
local S={}

S.LIFT=1750          -- lift speed, cm/s relative to the ship
S.FALL=1500          -- the drop never gets faster than this
S.RATE=13            -- how quickly a leaf follows its target
S.HALF=90            -- capsule centre above the boots

-- Hull coordinates for the fore side; the aft side is the same turned half round.
-- floor/top are boot heights, hx/hy the clear half width, throw the speed you leave with.
local PLAN={
    {id="lift",kind="up",x=3300,y=1060,hx=200,hy=220,floor=-3998,top=520,throw=v(200,-330,450),
        flaps={{x=3101,y=1060,z=358,yaw=0,shut=0,open=106,lid=true}}},
    {id="drop",kind="down",x=5300,y=1700,hx=220,hy=220,floor=-5600,top=60,
        flaps={{x=5300,y=1918,z=20,yaw=-90,shut=0,open=97,scale=1.09,lid=true}}},
}
-- One hopper on each upper leg landing, always facing outboard.
local function hopper(x,y)
    local o=y<0 and -1 or 1
    return {id="hopper",kind="up",x=x,y=y-o*230,hx=200,hy=210,floor=-786,top=760,throw=v(0,-o*900,880),
        flaps={
            {x=x,y=y-o*24,z=-840+650,yaw=-90*o,shut=0,open=106,scale=1.05,lid=true},
            {x=x,y=y-o*12,z=-840+362,yaw=90*o,shut=-90,open=6,scale=0.79},
        }}
end

local function pose(f)
    local c=W.valid(f.actor) and f.actor.StaticMeshComponent
    if c and c.K2_SetRelativeRotation then
        c:K2_SetRelativeRotation({Pitch=f.angle,Yaw=f.yaw,Roll=0},false,{},true)
    end
end

local function solid(f,on)
    if f.solid==on then return end
    f.solid=on
    if W.valid(f.actor) and f.actor.SetActorEnableCollision then f.actor:SetActorEnableCollision(on) end
end

function S.build(m)
    m.shafts={}
    local hp,hr=m:getHullFrame()
    local function make(plan,side,name)
        local s={id=plan.id..name,kind=plan.kind,x=side*plan.x,y=side*plan.y,hx=plan.hx,hy=plan.hy,floor=plan.floor,top=plan.top,
            throw=plan.throw and v(side*plan.throw.X,side*plan.throw.Y,plan.throw.Z),flaps={},steamAt=0}
        for i,f in ipairs(plan.flaps) do
            local flap={off=v(side*f.x,side*f.y,f.z),yaw=f.yaw+(side<0 and 180 or 0),shut=f.shut,open=f.open,lid=f.lid,angle=f.shut,solid=true}
            local rot={Pitch=f.shut,Yaw=flap.yaw,Roll=0}
            flap.actor=m.spawnPart("flap",L.localToWorld(flap.off,hp,hr),L.composeRot(hr,rot),v(400,432,14),"metalAged",true)
            m:attachToHull(flap.actor,flap.off,rot,f.scale and v(f.scale,1,1) or nil)
            m:registerActor(flap.actor,"flap_"..s.id.."_"..i,true,flap.off,rot)
            s.flaps[i]=flap
        end
        m.shafts[#m.shafts+1]=s
        return s
    end
    for _,side in ipairs({1,-1}) do
        for _,plan in ipairs(PLAN) do make(plan,side,side==1 and "_fore" or "_aft") end
    end
    for _,x in ipairs({3900,-3900}) do
        for _,y in ipairs({4820,-4820}) do make(hopper(x,y),1,(x>0 and "_f" or "_a")..(y>0 and "r" or "l")) end
    end
end

function S.reset(m)
    for _,s in ipairs(m.shafts or {}) do
        s.riding,s.steamAt=nil,0
        for _,f in ipairs(s.flaps) do f.angle,f.want=f.shut,nil pose(f) solid(f,true) end
    end
end

-- Where the boots are, relative to a shaft.
function S.inside(s,q)
    local z=q.Z-S.HALF
    return math.abs(q.X-s.x)<s.hx and math.abs(q.Y-s.y)<s.hy and z>s.floor-30 and z<s.top
end

local function wanted(s,f,q)
    if s.riding then return f.open end
    if not q then return f.shut end
    local z=q.Z-S.HALF
    local gap=math.max(math.abs(q.X-s.x)-s.hx,math.abs(q.Y-s.y)-s.hy)
    if s.kind=="down" then return gap<330 and z>-400 and z<700 and f.open or f.shut end
    if f.lid then return f.shut end
    return gap<420 and math.abs(z-s.floor)<260 and f.open or f.shut
end

local function swing(m,p,s,f,q,dt)
    local want=wanted(s,f,q)
    if want~=f.want then
        if f.want then
            local wp=m:getDeckPoint(f.off)
            W.fxAt(p,"heavyDoor",wp,want==f.open and 1.2 or 1.05,0.55,"flap_"..s.id)
            if want==f.open then W.vfx(p,"vapor",wp,0.6) end
        end
        f.want=want
    end
    if f.angle==want then solid(f,true) return end
    solid(f,false)
    f.angle=f.angle+(want-f.angle)*(1-math.exp(-dt*S.RATE))
    if math.abs(f.angle-want)<0.4 then
        f.angle=want
        W.fxAt(p,"ring",m:getDeckPoint(f.off),0.62,0.4,"flap_stop_"..s.id)
    end
    pose(f)
end

function S.tick(m,p,pos,dt,runState)
    if not m.shafts or not pos or dt<=0 then return end
    local hp,hr=m:getHullFrame()
    local q=L.worldToLocal(pos,hp,hr)
    local fwd,right,up=L.rotBasis(hr)
    local function world(a) return add(add(add(v(0,0,0),fwd,a.X),right,a.Y),up,a.Z) end
    for _,s in ipairs(m.shafts) do
        local inside=S.inside(s,q)
        local cm=p.CharacterMovement
        if inside or s.riding then
            -- The ship's own motion where the rider is, so walls stay where you see them.
            local flow=v(0,0,0)
            if m.lastDeckOrigin then
                flow=add(L.localToWorld(q,hp,hr),L.localToWorld(q,m.lastDeckOrigin,m.lastDeckRot),-1)
                flow=W.len(flow)<4000*dt and v(flow.X/dt,flow.Y/dt,flow.Z/dt) or v(0,0,0)
            end
            if inside then
                if not s.riding then
                    s.riding=true
                    W.fxAt(p,"hiss",pos,s.kind=="up" and 0.7 or 0.5,0.8,"shaft_"..s.id)
                    W.fxAt(p,"steamValve",pos,0.7,0.6,"shaft_go_"..s.id)
                end
                local rel=world(v(4*(s.x-q.X),4*(s.y-q.Y),0))
                local vel=add(flow,rel)
                if s.kind=="up" then
                    local now=cm.Velocity.Z-flow.Z
                    vel.Z=flow.Z+math.min(S.LIFT,math.max(now,300)+5200*dt)
                    cm:SetMovementMode(3,0)
                else
                    -- The last few metres are a cushion.
                    local most=math.min(S.FALL,700+1.6*math.max(0,q.Z-S.HALF-s.floor-60))
                    vel.Z=flow.Z+math.max(cm.Velocity.Z-flow.Z,-most)
                end
                if s.kind=="up" or cm.MovementMode~=1 then cm.Velocity=vel end
                if runState then runState.slamWindowUntil=math.max(runState.slamWindowUntil or 0,(runState.time or 0)+1.2) end
            else
                -- Out of the top: one throw onto the deck, then you are on your own.
                if s.throw and q.Z-S.HALF>=s.top and q.Z-S.HALF<s.top+400 then
                    cm:SetMovementMode(3,0)
                    cm.Velocity=add(flow,world(s.throw))
                    W.vfx(p,"steam",pos,1.6)
                end
                s.riding=nil
            end
        end
        for _,f in ipairs(s.flaps) do swing(m,p,s,f,q,dt) end
        -- A way up always breathes; that is how you find it.
        if m.time>=s.steamAt then
            s.steamAt=m.time+(s.riding and 0.2 or 1.1)
            local foot=m:getDeckPoint(v(s.x,s.y,s.floor+40))
            if s.kind=="up" and W.len(add(pos,foot,-1))<7000 then
                W.vfx(p,"steam",foot,s.riding and 1.5 or 0.9)
                if s.riding then W.vfx(p,"steam",add(pos,v(0,0,-160)),1.1) end
            elseif s.riding then W.vfx(p,"vapor",add(pos,v(0,0,-200)),0.7) end
        end
    end
end

return S
