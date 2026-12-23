-- Zone 3. Terraced dorsal fortress on the hull roof (roof Z=0). Centimetres
-- relative to the hull root. Brutalist steel plinths (aesthetic B) with a
-- rusted crane yard, ruined ramparts, one sniper tower and linked grapple
-- perches per side. Nothing here moves: every piece rides the hull through a
-- native attachment, so the Lua/UE boundary sees zero new movers.
--
-- Side s=1 runs from the Zone 2 fore rim (0,+5100,300) to terrace_fore at
-- (+3300,0,1452.5). Side s=-1 is the point mirror (x,y -> -x,-y) and ends at
-- terrace_aft (-3300,0,1452.5). Both switchbacks start at the
-- negative-Y edge of the landing.
--
-- Clearances against kit collision (UCX, see authoring/colossus_kit.py):
--   crown base slab  x -2710..1910, |y|<=2100, z 0..1098  -> stay |x|>=2760 there
--   rib arch legs    x +-660 around +-2200/+-5600, |y|>=3230, z<=1400
--   rib arch beams   |y|<=1100, z 2420..2680
-- Walk tops: rim/gangway/quay/yard 350, ruin terrace 800, landing 1500.
local W=require("world")
local L=require("colossus_loco")
local v=W.v
local Z={}

Z.budget=136
Z.landings={fore=v(3300,0,1452.5),aft=v(-3300,0,1452.5)}

local T1,T2=350,800
local LAND_Z,LAND_T=1452.5,95
local LAND_TOP=LAND_Z+LAND_T/2

function Z.build(m,p,keep,fixed)
    local hp,hr=m:getHullFrame()
    local count=0
    local zone={landings={},routes={}}
    m.zone3=zone
    for _,s in ipairs({1,-1}) do
        local suffix=s==1 and "_fore" or "_aft"
        local route={}
        zone.routes[s]=route
        local function at(x,y,z) return v(s*x,s*y,z) end
        local function put(x,y,z,size,mat,role,tilt)
            count=count+1
            local t=tilt and {Pitch=s*(tilt.Pitch or 0),Yaw=tilt.Yaw or 0,Roll=tilt.Roll or 0} or nil
            return fixed(at(x,y,z),size,mat,role and role..suffix or nil,t)
        end
        -- Solid plinth from the roof up to a walk top.
        local function plinth(x0,x1,y0,y1,top,mat,role)
            return put((x0+x1)/2,(y0+y1)/2,top/2,v(x1-x0,y1-y0,top),mat,role)
        end
        -- Slab whose top surface runs from (x0,z0) to (x1,z1) along local x.
        local function ramp(x0,z0,x1,z1,y,w,t,mat,role)
            local dx,dz=x1-x0,z1-z0
            local pitch=math.atan(dz/dx)
            local len=math.sqrt(dx*dx+dz*dz)
            local cx=(x0+x1)/2+math.sin(pitch)*t/2
            local cz=(z0+z1)/2-math.cos(pitch)*t/2
            return put(cx,y,cz,v(len,w,t),mat,role,{Pitch=math.deg(pitch)})
        end
        -- Zip cable between two local (pre-mirror) points.
        local function cable(a,b,width)
            local dx,dy,dz=b.X-a.X,b.Y-a.Y,b.Z-a.Z
            local len=math.sqrt(dx*dx+dy*dy+dz*dz)
            -- Mirror the direction too so the yaw follows the flipped points.
            local yaw=math.deg(math.atan(s*dy,s*dx))
            local pitch=math.deg(math.atan(dz,math.sqrt(dx*dx+dy*dy)))
            count=count+1
            return fixed(at((a.X+b.X)/2,(a.Y+b.Y)/2,(a.Z+b.Z)/2),v(len,width or 22,width or 22),
                "cable",nil,{Pitch=pitch,Yaw=yaw,Roll=0})
        end
        local function lamp(x,y,z,warm,radius,intensity)
            count=count+1
            local light=keep(W.lamp(p,L.localToWorld(at(x,y,z),hp,hr),warm,radius,intensity))
            light:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
            return light
        end
        local function prop(key,x,y,z,scale,tilt)
            if not W.mesh then return nil end
            count=count+1
            local wp=L.localToWorld(at(x,y,z),hp,hr)
            local wr=tilt and L.composeRot(hr,{Pitch=s*(tilt.Pitch or 0),Yaw=(tilt.Yaw or 0)+(s==-1 and 180 or 0),Roll=tilt.Roll or 0}) or hr
            local soft=key:find("^ivy") or key:find("^moss") or key:find("^shrub") or key:find("^cypress")
            local a=keep(W.mesh(p,key,wp,scale,wr,not soft))
            if W.valid(a) and a.K2_AttachToActor then
                a:K2_AttachToActor(m.hullRoot,FName("None"),1,1,1,false)
            end
            if not soft then m:registerActor(a,"prop_"..key,true,at(x,y,z)) end
            return a
        end

        -- 1. Gangway off the Zone 2 rim (y 4435..5765, top 350) onto the quay.
        route.gangway=put(250,3792.5,300,v(620,1284,100),"grate","z3gangway")
        for _,k in ipairs({-1,1}) do
            put(250+k*292,3792,410,v(36,1285,120),"metalBlack")
        end
        put(250,3792,352,v(42,1200,8),"stripes")

        -- 2. Lower tier: outboard quay and the crane yard, crisp Breakwater concrete monoliths.
        route.quay=plinth(-380,4900,2200,3150,T1,"cementLight","z3quay")
        -- Poured round the mouth of the ash lift (colossus_shafts), x 3100..3500, y 840..1280.
        route.yard=plinth(3514,4900,-800,2200,T1,"cementLight","z3yard")
        plinth(2760,3514,-800,826,T1,"cementLight","z3yard_in")
        plinth(2760,3514,1294,2200,T1,"cementLight","z3yard_out")
        plinth(2760,3086,826,1294,T1,"cementLight")
        -- Low road: from the bare roof beside the refuse drop back up to the yard.
        ramp(5640,0,4900,T1,1010,700,60,"grate","z3step")
        put(3830,2200,T1+4,v(2140,90,10),"stripes")

        -- 3. Ruin terrace, reached by a broad outboard cement ramp off the yard.
        -- Level ground first, wide enough to walk round the tower leg.
        plinth(2760,3300,-3100,-800,T1,"cementLight","z3apron")
        route.rampart=ramp(3300,T1,4300,T2,-1950,2304,800,"cementLight","z3ramp")
        route.ruins=plinth(4300,6300,-3100,-800,T2,"cementMoss","z3ruins")
        put(5300,-862,T2+5,v(1996,110,12),"stripes")
        -- Ruins: clean weathered Breakwater concrete parapet, leaning stub, fallen column, heaved slab.
        put(5300,-2980,T2+350,v(1600,180,700),"cement","z3ruinwall")
        put(6080,-1900,T2+240,v(170,700,480),"cement","z3ruinstub",{Pitch=10})
        put(4720,-1900,T2+118,v(690,240,240),"metalBlack","z3column",{Pitch=6})
        put(5800,-2350,T2+70,v(600,600,140),"cementDark","z3rubble",{Pitch=-12})

        -- 4. Crown approach: elevated grate ramp from the ruin terrace to the
        -- interface landing. Rises 700 over 2100 (18.4 deg).
        route.approach=ramp(5800,T2,3700,LAND_TOP,-25,1550,120,"grate","z3approach")
        -- Turn onto it from a deck of its own at the ruin's edge.
        put(6060,-25,T2-60,v(520,1550,120),"grate","z3turn")
        put(5750,0,(T2-60)/2,v(300,300,T2-60),"cementDark","z3pier")
        put(6160,0,(T2-120)/2,v(240,300,T2-120),"cementDark","z3pier2")
        local mid=(T2+LAND_TOP)/2
        put(4750,-25,mid+4,v(2230,48,10),"stripes",nil,{Pitch=-math.deg(math.atan((LAND_TOP-T2)/2100))})

        -- 5. Landing for the Crown switchback + sculpted Breakwater concrete portal pier & under-deck Warren trusses.
        local landing,lpos=put(3300,0,LAND_Z,v(800,1500,LAND_T),"grate","terrace")
        route.landing=landing
        zone.landings[s]={actor=landing,pos=lpos,role="terrace"..suffix,offset=at(3300,0,LAND_Z)}
        if m.spawnPart then
            local fOff=at(3300,0,T1)
            local fRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
            local fWp=L.localToWorld(fOff,hp,hr)
            local fWr=fRot and L.composeRot(hr,fRot) or hr
            local tf=m.spawnPart("terraceFrame",fWp,fWr,v(800,1500,1100),"cement")
            m:attachToHull(tf,fOff,fRot)
            m:registerActor(tf,"z3frame"..suffix,true,fOff,fRot)
            count=count+1
        else
            for _,k in ipairs({-1,1}) do
                put(3000,k*650,(T1+LAND_Z-LAND_T/2)/2,v(120,120,LAND_Z-LAND_T/2-T1),"metalBlack","z3landpier"..(k>0 and "a" or "b"))
            end
        end
        put(2920,0,LAND_TOP+5,v(34,260,12),"amber")

        -- 6. Crane yard: sculpted overhead shipyard crane gantry (replaces 8 raw stretched Cube primitives!).
        if m.spawnPart then
            local cgOff=at(3850,1700,T1)
            local cgRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
            local cgWp=L.localToWorld(cgOff,hp,hr)
            local cgWr=cgRot and L.composeRot(hr,cgRot) or hr
            route.crane=m.spawnPart("craneGantry",cgWp,cgWr,v(2040,280,160),"metalPatina",true)
            m:attachToHull(route.crane,cgOff,cgRot)
            m:registerActor(route.crane,"z3cranebeam"..suffix,true,cgOff,cgRot)
            count=count+1
        else
            for _,x in ipairs({3000,4700}) do
                put(x,1700,(T1+2270)/2,v(220,220,2270-T1),"metalAged","z3cranelegs"..x)
                put(x,1700,T1+140,v(380,380,280),"cementRust")
            end
            route.crane=put(3850,1700,2330,v(2040,280,160),"metalPatina","z3cranebeam")
            put(3800,1550,2420,v(340,560,140),"metalAged")
            put(3800,1400,1970,v(26,26,800),"cable")
            put(3800,1400,1800,v(220,220,120),"metalBlack","z3hook")
        end
        -- Grounded authentic Metal Garden industrial pods keeping open Iron Warden courtyard spacious & clear!
        prop("cargoPod",3220,1520,T1,v(0.88,0.88,0.88),{Yaw=12})
        prop("ventBase",4460,220,T1,v(0.95,0.95,0.95),{Yaw=-90})
        prop("pump",3120,-620,T1,v(0.85,0.85,0.85),{Yaw=90})

        -- 7. Sculpted octagonal Breakwater concrete sniper watchtower (replaces 5 raw Cube primitives!).
        if m.spawnPart then
            local twOff=at(4500,2700,T1)
            local twRot=s==-1 and {Pitch=0,Yaw=180,Roll=0} or nil
            local twWp=L.localToWorld(twOff,hp,hr)
            local twWr=twRot and L.composeRot(hr,twRot) or hr
            route.nest=m.spawnPart("sniperTower",twWp,twWr,v(860,860,100),"grate",true)
            m:attachToHull(route.nest,twOff,twRot)
            m:registerActor(route.nest,"z3nest"..suffix,true,twOff,twRot)
            count=count+1
        else
            put(4500,2700,(T1+2650)/2,v(520,520,2650-T1),"cementLight","z3tower")
            put(4500,2700,T1+180,v(760,760,360),"cementRust")
            route.nest=put(4500,2700,2700,v(860,860,100),"grate","z3nest")
            put(4500,3100,2830,v(860,60,160),"cementMoss","z3parapet")
            put(4500,2700,2560,v(680,680,180),"cementDark")
        end

        -- 8. Grapple perch on the quay, linked by cables to nest, crane and landing.
        -- Outboard of the citadel tower, where the platform stands in clear air.
        put(3730,3070,1000,v(160,160,1300),"metalAged","z3pylon")
        route.perch=put(3730,3090,1690,v(400,400,80),"deck","z3perch")
        put(3730,3090,1734,v(140,24,8),"oxide")
        cable(v(3730,3090,1720),v(4500,3080,2740))
        cable(v(4500,2250,2700),v(4700,1700,2390))
        cable(v(3000,1700,2270),v(3000,750,LAND_TOP+20))

        -- 9. Authentic Metal Garden industrial & overgrown coastal fortress dressing (leaves are soft, the rest is solid).
        prop("pipeComplex",4250,2700,1150,v(0.36,0.36,1.05))
        prop("beaconMesh",4820,2980,2780,v(2.4,2.4,2.2))
        prop("chimney",6020,-2680,T2,v(2.4,2.4,2.4))
        prop("chimney2",2950,2850,T1,v(1.8,1.8,1.9),{Yaw=90})
        prop("engine",4450,820,T1,v(0.46,0.42,0.62),{Yaw=90})
        -- Signal mast. The stock antenna has no body, so this one is built from steel you can touch.
        put(4500,3050,3130,v(26,26,620),"metalAged","z3mast")
        put(4500,3050,3300,v(230,14,14),"metalAged","z3mast")
        put(4500,3050,3390,v(140,14,14),"metalAged","z3mast")
        prop("ventBase",3330,3020,T1,v(0.85,0.85,0.85))
        prop("bunkerVent",4860,2650,T1+60,v(0.75,0.75,0.75),{Yaw=180})
        prop("cargoPod",4690,1540,T1,v(0.75,0.75,0.75),{Yaw=18})
        -- Authentic Metal Garden industrial framing (overhead crane work-light hood, yard safety fence & ruin arch!).
        prop("lightHood",3850,1650,2220,v(1.8,1.8,1.8),{Yaw=0})
        prop("bunkerFence",4760, 950,T1,v(1.15,1.15,1.15),{Yaw=90})
        prop("oldArch",5300,-2920,T2,v(0.85,0.85,0.85),{Yaw=0})
        -- Overgrown coastal cypress trees, shrubs & grounded ivy on the ruined dorsal ramparts!
        prop("cypress5",5850,-2720,T2-40,v(2.6,2.6,2.8),{Yaw=35})
        prop("shrub1",  4720,-2820,T2-20,v(2.4,2.4,2.0),{Yaw=110})
        prop("ivy1",5300,-2880,T2+180,v(1.6,1.6,1.8),{Yaw=0})
        prop("ivy3",6020,-1900,T2+120,v(1.5,1.5,1.7),{Yaw=90})
        prop("ivy5",4500,3130,2280,v(1.5,1.5,1.7),{Yaw=0})
        prop("ivy1",2200,3360, -140,v(1.8,1.8,2.0),{Yaw=180})
        prop("moss1",5100,-2600,T2+20,v(2.0,2.0,1.5),{Yaw=45})
        prop("moss1",4600,2950,T1+20,v(1.8,1.8,1.3),{Yaw=120})

        -- 10. Light: one sodium work lamp over the landing, a tower beacon.
        lamp(3300,0,2200,true,3800,15500)
        if s==1 then
            lamp(3650,1790,1030,{R=1,G=.56,B=.25,A=1},1850,21000)
            zone.hitLamp=lamp(3950,1040,850,true,960,0)
            zone.rackLamp=lamp(3950,1040,850,true,1220,0)
        end
        lamp(4500,2700,2900,{R=1,G=0.25,B=0.08,A=1},1800,2800)
    end
    zone.count=count
    if count>Z.budget then print(("[OD] WARN zone3 %d actors over budget %d\n"):format(count,Z.budget)) end
    return zone
end

return Z
