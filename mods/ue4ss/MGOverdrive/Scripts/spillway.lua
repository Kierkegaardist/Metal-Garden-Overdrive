-- The Breakwater. Use the actual chapter two coastline, in world centimetres.
local W=require("world")
local S={name="Breakwater",map="/Game/CustomContent/Maps/MetalGardenMap",
    origin=W.v(1000,35000,-4288),checkpoints={{0,0,0,-70}},
    reach=8200,flank=true,shotRange=7200,pack=true,maxAlive=12}

function S.prepare(p,s)
    if s.time<0.7 then return false end
    local gs=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local ready=true
    for _,name in ipairs({"Sublevel_01-02","Sublevel_02","Sublevel_02-03","Sublevel_03","Vista_01","ScriptingAndFoliage"}) do
        local level=gs:GetStreamingLevel(p,FName(name))
        assert(level:IsValid(),name.." missing")
        if not level:IsLevelVisible() then
            level:SetShouldBeLoaded(true)
            level:SetShouldBeVisible(true)
            ready=false
        end
    end
    if not ready then return false end
    -- Suppress story overlaps only in this guarded copy of the world.
    for _,cls in ipairs({"InvisibleWall_C","InvisibleWall_Enemy_C","Trigger_C","EncounterActor_C","EnemySpawner_C"}) do
        for _,a in ipairs(FindAllOf(cls) or {}) do
            if W.valid(a) then a:SetActorEnableCollision(false) end
        end
    end
    return true
end

local v,add=W.v,W.add

-- Follow the land, including the low bunker passages. Only rescue a real
-- fall into empty space. A long dive toward a lower road isn't a fall out.
function S.recover(p,f,q,ground,dt,attached)
    f.clock=(f.clock or 0)+dt
    if q.Z< -15500 then return true end
    if ground or attached or p.CharacterMovement.MovementMode~=3 then f.unsupported=nil end
    if f.clock<(f.scan or 0) then return false end
    f.scan=f.clock+0.2
    if ground and not p["Is Player Overlapping Water Surface"] then
        local floor,n,actor=W.hit(p,q,add(q,v(0,0,-240)))
        if floor and n.Z>0.82 and (not f.machine or f.machine:stableFloor(actor)) then
            local h=p.CapsuleComponent:GetScaledCapsuleHalfHeight()
            if h>=100 and not W.hit(p,q,add(q,v(0,0,h+10))) then
                f.safe=add(floor,v(0,0,h+6))
            end
        end
    elseif not attached and p.CharacterMovement.MovementMode==3 and p.CharacterMovement.Velocity.Z< -700 then
        if W.hit(p,q,v(q.X,q.Y,-15500)) then f.unsupported=nil
        else
            f.unsupported=f.unsupported or f.clock
            if f.clock-f.unsupported>1.3 then return true end
        end
    else f.unsupported=nil end
    return false
end

-- Look for actual walkable surfaces on the player's current tier. Sample
-- around the capsule too, so a railing or a narrow pipe isn't a spawn.
local function landing(p,x,y,z)
    local q,n=W.hit(p,v(x,y,z+700),v(x,y,z-1050))
    if not q or n.Z<0.82 then return end
    for _,offset in ipairs({{65,0},{-65,0},{0,65},{0,-65}}) do
        local a,b=x+offset[1],y+offset[2]
        local edge=W.hit(p,v(a,b,q.Z+245),v(a,b,q.Z-52))
        if not edge or math.abs(edge.Z-q.Z)>48 then return end
    end
    return q
end

function S.nearby(p,pos,n,count,occupied)
    local out={}
    for i=1,56 do
        local angle=n*1.17+i*2.39996
        local r=2050+((i*7+n)%13)*235
        local x,y=pos.X+r*math.cos(angle),pos.Y+r*math.sin(angle)
        local clear=true
        for _,pt in ipairs(occupied) do
            if (pt.X-x)^2+(pt.Y-y)^2<590^2 then clear=false break end
        end
        if clear then
            local q=landing(p,x,y,pos.Z)
            if q then
                local d=add(q,S.origin,-1)
                local visible=not W.hit(p,pos,add(q,v(0,0,125)))
                out[#out+1]={d.X,d.Y,d.Z,math.deg(math.atan(pos.Y-y,pos.X-x)),0,
                    hound=visible and math.abs(q.Z-pos.Z)<500}
                occupied[#occupied+1]=q
                if #out==count then break end
            end
        end
    end
    return out
end

-- Beach, bunker approach, arch and far headland. Keep hounds on the strand.
local beach={
    {1500,33000,-4478},{4500,28000,-4251},{500,27000,-4487},
    {1000,37000,-4371},{6000,30000,-3937},{0,39000,-4470},
    {500,32000,-4411},{2500,26000,-4384},{4000,31000,-4036},
    {500,35000,-4444},{5000,30000,-4014},{1500,29000,-4457},
    {500,38000,-4506},{2500,32000,-4256},{3500,28000,-4332},
    {1000,34000,-4502},{500,30000,-4406},{1000,31000,-4358}}
local guns={
    {3000,35000,-2496},{5500,32000,-3437},{1500,41000,-3109},
    {6000,28000,-4164},{2500,39000,-2478},{1000,26000,-4461},
    {3500,36000,-2490},{2000,31000,-4245},{500,40000,-4492},
    {4000,26000,-4326},{2500,37000,-2459},{4500,32000,-4061},
    {2000,33000,-4440},{6000,31000,-3907},{500,29000,-4491},
    {1000,36000,-4321},{3500,30000,-4100},{500,33000,-4535}}

function S.wave(n,pos,p)
    local player=W.add(S.origin,pos)
    local out={}
    local function fill(pool,count,hound)
        local candidates={}
        for i=1,#pool do
            local a=pool[(i-1+3*(n-1))%#pool+1]
            local dx,dy=player.X-a[1],player.Y-a[2]
            local d=dx*dx+dy*dy
            if d>=1700^2 and (not p or (d<6200^2 and math.abs(player.Z-a[3])<(hound and 740 or 2350))) then
                candidates[#candidates+1]={a=a,yaw=math.deg(math.atan(dy,dx)),rank=i+math.floor(d/5500^2)*100}
            end
        end
        table.sort(candidates,function(a,b) return a.rank<b.rank end)
        -- Pair surveyed approaches on similar ground, leaving the other lanes
        -- free for cutters. No offsets into unsurveyed rock or water.
        if hound then
            for i=1,math.min(count,#candidates)-1,2 do
                local anchor=candidates[i].a
                local best,cost=i+1,math.huge
                for j=i+1,#candidates do
                    local b=candidates[j].a
                    local score=(b[1]-anchor[1])^2+(b[2]-anchor[2])^2+9*(b[3]-anchor[3])^2
                    if score<cost then best,cost=j,score end
                end
                candidates[i+1],candidates[best]=candidates[best],candidates[i+1]
            end
        end
        for _,c in ipairs(candidates) do
            local a,o=c.a,S.origin
            out[#out+1]={a[1]-o.X,a[2]-o.Y,a[3]-o.Z,c.yaw,0,hound=hound}
            count=count-1
            if count==0 then break end
        end
    end
    local size=math.min(S.maxAlive,4+2*n)
    local ranged=n<3 and 1 or 2
    fill(beach,size-ranged,true)
    fill(guns,ranged,false)
    if p and #out<size then
        local occupied={}
        for _,d in ipairs(out) do occupied[#occupied+1]=add(S.origin,v(d[1],d[2],d[3])) end
        local remaining=ranged
        for _,d in ipairs(out) do if not d.hound then remaining=remaining-1 end end
        local localGroup=S.nearby(p,player,n,size-#out,occupied)
        -- Prefer open, level approaches for runners, even far from the beach.
        table.sort(localGroup,function(a,b) return b.hound and not a.hound end)
        for i,d in ipairs(localGroup) do
            d.hound=i>remaining
            out[#out+1]=d
        end
    end
    -- Spawn one gunner early instead of saving both for the tail of the queue.
    if #out>1 then
        for i,d in ipairs(out) do
            if not d.hound then out[2],out[i]=d,out[2] break end
        end
    end
    -- Alternate opening threats and stagger reinforcements without adding attackers.
    local runners,shooters=0,0
    for i,d in ipairs(out) do
        if d.hound then
            runners=runners+1
            local slot=(runners-1)%5
            d.role=slot==2 and "cutter" or slot==3 and "leaper" or "runner"
            d.side=runners%2==0 and 1 or -1
        else
            shooters=shooters+1
            d.role=(n+shooters)%2==0 and "rifle" or "sweep"
        end
        if i==4 or i==8 then d.pause=0.56 end
    end
    return out
end
return S