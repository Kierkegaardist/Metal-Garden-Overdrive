-- Boiler transepts on the outboard faces. Only the two flywheels need
-- independent transforms. The remaining steel rides UE attachments.
local W=require("world")
local L=require("colossus_loco")
local v=W.v
local Z={}

function Z.build(m,p,keep,fixed,linked)
    m.boilers={}
    local hp,hr=m:getHullFrame()
    for _,s in ipairs({1,-1}) do
        local tag=s==1 and "_fore" or "_aft"
        local function at(x,y,z) return v(s*x,s*y,z) end
        local b={side=s,vent=at(-1100,5100,-3260),hub=at(-1820,3910,-1630)}
        table.insert(m.boilers,b)
        -- Leave the drop open below the overhead purchase.
        fixed(at(-3290,4400,-3400),v(1020,1790,95),"grate","nave"..tag)
        fixed(at(-2200,4930,-870),v(820,2200,190),"yellow","truss"..tag)
        fixed(at(-2200,4930,-975),v(95,1450,26),"amber")
        fixed(b.vent,v(1050,1240,100),"grate","vent"..tag)
        fixed(at(-1100,5100,-3330),v(1100,1290,80),"stripes")
        fixed(at(0,5100,300),v(1080,1330,100),"deck","rim"..tag)
        fixed(at(-550,5100,300),v(25,1180,55),"amber")
        for _,k in ipairs({-1,1}) do
            fixed(at(-1100+k*460,5100,-3205),v(60,1060,15),"amber")
            local x=-1900+k*1530
            fixed(at(x,5850,-1670),v(340,510,4180),"hullLight","buttress"..tag..k)
            fixed(at(x,5580,-1700),v(180,60,3450),"oxide")
            fixed(at(x,5540,-1150),v(50,22,1660),"amber")
            fixed(at(x-k*350,5850,30),v(1150,480,250),"iron",nil,{Pitch=-s*k*38})
            fixed(at(-1100,5100+k*680,-1480),v(105,105,3690),"pipe")
            fixed(at(-1100,5100+k*680,-40),v(142,142,95),"yellow")
        end
        fixed(at(-1900,5850,385),v(3400,500,270),"iron","lintel"..tag)
        local pos=L.localToWorld(b.hub,hp,hr)
        b.gear=keep(W.box(p,pos,v(640,680,640),"rust3",false,false,hr))
        -- Chord segments form a toothed annulus around four through-spokes.
        for i=0,11 do
            local pitch=i*30
            local a=math.rad(pitch)
            local function spoke(radius,size,mat)
                linked(b.gear,pos,hr,v(radius*math.cos(a),0,radius*math.sin(a)),
                    size,mat,nil,{Pitch=pitch})
            end
            spoke(1090,v(240,320,605),"iron")
            spoke(1310,v(265,290,245),i%3==0 and "yellow" or "rust1")
            if i%3==0 then spoke(620,v(900,230,180),"oxide") end
        end
        local lamp=keep(W.lamp(p,L.localToWorld(at(-1910,4530,-1810),hp,hr),true,3160,16500))
        lamp:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
    end
end

function Z.move(m,hp,hr,teleport,place)
    for _,b in ipairs(m.boilers) do
        place(b.gear,L.localToWorld(b.hub,hp,hr),L.composeRot(hr,{Pitch=b.side*m.time*28%360}),teleport)
        b.previous=not teleport and b.world or nil
        b.world=L.localToWorld(b.vent,hp,hr)
        if teleport then b.nextSteam=nil end
    end
    return #m.boilers
end

function Z.tick(m,p,pos,dt)
    if not pos or dt<=0 then return end
    local q=L.worldToLocal(pos,m:getHullFrame())
    for _,b in ipairs(m.boilers) do
        local d=W.add(q,b.vent,-1)
        if not b.nextSteam or m.time>=b.nextSteam then
            b.nextSteam=m.time+0.48
            W.vfx(p,"steam",W.add(b.world,v(0,0,85)),1.65)
            if W.len(d)<5000 then W.fxAt(p,"hiss",b.world,0.82,0.36,"boiler"..b.side) end
        end
        if d.Z>40 and d.Z<3530 and math.abs(d.X)<440 and math.abs(d.Y)<520 then
            local cm=p.CharacterMovement
            local vel=W.copy(cm.Velocity)
            -- Entrain the rider in the moving column while preserving steering.
            local flow=W.add(b.world,b.previous or b.world,-1)
            local gain=math.min(1,dt*4)
            vel.X=vel.X+gain*(flow.X/dt-vel.X)
            vel.Y=vel.Y+gain*(flow.Y/dt-vel.Y)
            -- The last three metres bend toward the outfeed apron. Scale
            -- the impulse by time in the nozzle, leaving the arc steerable.
            if d.Z>3200 then
                local forward=L.rotBasis(select(2,m:getHullFrame()))
                vel=W.add(vel,forward,b.side*3800*dt)
            end
            vel.Z=math.max(vel.Z,1650+flow.Z/dt)
            cm:SetMovementMode(3,0)
            cm.Velocity=vel
        end
    end
end
return Z
