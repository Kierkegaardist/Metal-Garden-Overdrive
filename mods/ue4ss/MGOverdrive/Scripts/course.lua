-- MGOverdrive course: "The Stack" - a flowing movement run, one move taught per stretch.
-- Pure data. Units cm. Block = {x,y,z,sx,sy,sz}: centre + FULL size, axis-aligned.
-- Optional block fields: id (route/test name), tag (how foundry trims it, see below).
-- Origin = spawn feet on the start deck, facing +X. Checkpoints = feet on deck tops, [4] = reset yaw.
--
-- Built around the live movement numbers (flow.lua, motion.lua, runs/stride5base):
--   standing capsule 220 tall, crouched/sliding 152  -> slide gates leave 175 clearance
--   low lip assist lifts 26-74 above the feet        -> vault rails 60 tall
--   high plant reaches 158 above the feet mid-jump   -> plant faces 290 (live-verified at 292)
--   wall kick 900 up / 1180 out, 210 ms repeat      -> kick shafts 540-600 wide, exits 700-820 up
--   air slide lands on the north deck, under a 175-clearance crossbeam
--   dash 1660, dash leap ~1250 forward               -> dash gaps 1600-1800, slight drop
--   grapple 4800 range                               -> every anchor < 3000 from its takeoff
--
-- Visual language (foundry.lua): amber = where you stand/run (rims, floor dashes, vault caps,
-- kick rails, landing stripes); white = clearance and takeoff cues (lip bands, duck lines,
-- takeoff bars). Cool lamps mark grapple/kick moments, warm lamps mark ground moves.
--
-- Route (stretch -> move):
--   1 Dock runway      slide gate, slide duct, two vault rails            -> cp2 deck B
--   2 Plant steps      two 290 faces                                      (into cp2)
--   3 Kick canyon      wall-kick shaft, 820 exit                           -> cp3 canyon exit
--   4 Dash islands     1700 + 1800 gaps
--   5 Swing gap        2800 gap under a gantry beam (hold MMB and steer across the line)  -> cp4 deck C
--   6 Stack west       three 290 terraces
--   7 Stack south      jump, then 1600 dash gap                           -> cp5 SE balcony
--   8 Stack east       grapple the anchor arm up 1300
--   9 Stack north      drop 400, slide under the north crossbeam         -> cp6 NW ledge
--  10 Stack west high  second kick shaft (700), grapple a crown spire, plant onto the beacon -> cp7
local blocks={}
local byId={}
local function B(x,y,z,sx,sy,sz,tag,id)
    local b={x,y,z,sx,sy,sz,tag=tag,id=id}
    blocks[#blocks+1]=b
    if id then byId[id]=b end
    return b
end

-- 1  Dock runway (spawn deck kept as before: dock checks rely on it)
B(200,0,-100,1200,1000,200,nil,"start")          -- start deck, spawn 0,0,0
B(-200,0,-850,800,800,1300)                      -- start deck pier
B(700,-650,0,200,200,2000)                       -- gate post S
B(700,650,0,200,200,2000)                        -- gate post N
B(700,0,1100,200,1500,200,"beam","lintel")     -- gate lintel (rope test anchor, keep)
B(2500,0,-50,3800,600,100,nil,"runway")          -- runway x 600..4400, top 0
B(1600,0,235,160,760,120,"slide","gate")         -- slide gate, underside 175
B(1600,-380,98,120,120,396)                      -- gate post
B(1600,380,98,120,120,396)                       -- gate post
B(1950,0,255,300,760,160,"slide","duct")         -- slide duct x 1800..2100, underside 175
B(1950,-380,118,300,120,436)                     -- duct wall
B(1950,380,118,300,120,436)                      -- duct wall
B(3300,0,30,120,600,60,"vault","vault1")         -- vault rail, top 60
B(3800,0,30,120,600,60,"vault","vault2")         -- vault rail, top 60
-- 2  Plant steps
B(4800,0,-60,800,800,700,"lip","step1")          -- face x 4400, top 290
B(5700,0,230,1000,1200,700,"lip","deckB")        -- face x 5200, top 580 / checkpoint 2
-- 3  Kick canyon
B(6850,0,530,1300,540,100,nil,"canyon")          -- canyon floor x 6200..7500, top 580
B(6900,-330,1280,1200,120,1400,"kick","kickS")   -- kick wall, inner face y -270
B(6900,330,1280,1200,120,1400,"kick","kickN")    -- kick wall, inner face y 270
B(8100,0,900,1200,1200,1000,"lip","exit")        -- canyon exit x 7500..8700, top 1400 / checkpoint 3
-- 4  Dash islands
B(10650,0,1280,500,600,100,"dash","islandA")     -- gap 1700, top 1330
B(12950,0,1210,500,600,100,"dash","islandB")     -- gap 1800, top 1260
-- 5  Swing gap
B(14600,0,3000,300,2000,200,"beam","gantry")   -- swing beam, underside 2900
B(14600,-900,1000,200,200,4200)                  -- gantry leg
B(14600,900,1000,200,200,4200)                   -- gantry leg
B(16600,300,1450,1200,1400,100,nil,"deckC")      -- deck C x 16000..17200, top 1500 / checkpoint 4
B(16300,-100,700,200,200,1400)                   -- deck C strut
B(16900,700,700,200,200,1400)                    -- deck C strut
-- 6..10  The Stack: chimney core x 18000..19800, y -900..900, roof 5400
B(18900,0,1900,1800,1800,7000,nil,"core")
B(18200,-1100,-600,400,400,3000)                 -- core buttress
B(19600,-1100,-600,400,400,3000)                 -- core buttress
B(18200,1100,-600,400,400,3000)                  -- core buttress
B(19600,1100,-600,400,400,3000)                  -- core buttress
B(17750,600,1290,500,600,1000,"lip","t1")        -- west terrace, top 1790
B(17750,0,1580,500,600,1000,"lip","t2")          -- west terrace, top 2080
B(17750,-900,1870,500,1200,1000,"lip","t3")      -- west/south corner terrace, top 2370
B(18700,-1200,2320,400,600,100,nil,"s1")         -- south ledge, gap 500, top 2370
B(21000,-1100,2250,1000,1000,100,"dash","se")    -- SE balcony, gap 1600, top 2300 / checkpoint 5
B(20800,600,4500,2000,300,200,"beam","arm")    -- anchor arm off the east face, underside 4400
B(21000,1300,3550,1000,1000,100,nil,"ne")        -- NE balcony, top 3600
B(21000,1300,2700,200,200,1600)                  -- NE balcony strut
B(19300,1500,3150,1600,1000,100,nil,"pad")       -- landing deck, top 3200
B(19300,1500,2100,200,200,2000)                  -- deck strut
B(18900,1500,3435,180,1120,120,"slide","crossbeam")
B(18900,960,3350,180,120,300)
B(18900,2040,3350,180,120,300)
B(17700,850,3150,600,2300,100,nil,"nw")          -- NW ledge x 17400..18000, y -300..2000, top 3200 / cp 6
B(18000,2400,3600,300,300,2400,"beam","mast")  -- recovery mast beside the pad
B(17350,500,4000,100,1600,1600,"kick","screen")  -- kick screen, inner face x 17400 (core face 18000)
B(17700,-700,3400,600,800,1000,"lip","gallery")  -- gallery x 17400..18000, y -1100..-300, top 3900
-- Crown
B(18300,0,5550,300,600,300,"lip","stepW")        -- roof step west, top 5700
B(19500,0,5550,300,600,300,"lip","stepE")        -- roof step east, top 5700
B(18900,0,5650,400,400,500)                      -- beacon pedestal
B(18900,0,5950,800,800,100,nil,"finish")         -- FINISH beacon plate, top 6000
B(18150,-750,6400,300,300,2000,"beam","spireSW")    -- crown spire (grapple anchor)
B(18150,750,6400,300,300,2000,"beam","spireNW")
B(19650,-750,6400,300,300,2000,"beam","spireSE")
B(19650,750,6400,300,300,2000,"beam","spireNE")
B(18900,-750,7300,1800,200,200)                  -- crown lintel
B(18900,750,7300,1800,200,200)
B(18150,0,7300,200,1200,200)
B(19650,0,7300,200,1200,200)
-- Skyline landmarks (out of route, orientation only)
B(3000,5500,1000,2000,2000,6000,"landmark")      -- silo W
B(18900,6500,3500,2600,2600,11000,"landmark")    -- cooling tower behind the stack
B(23500,-4500,2500,2400,2400,9000,"landmark")    -- silo SE
B(11000,3800,500,3000,1800,5000,"landmark")      -- furnace hall
B(23000,-3000,2650,450,650,9500,"landmark")      -- far gantry leg
B(23000,3000,2650,450,650,9500,"landmark")       -- far gantry leg
B(23000,0,7400,600,6800,440,"landmark")          -- far gantry brace

-- Feet on deck tops. [4] = yaw a reset faces (toward the next move).
local checkpoints={
    {0,0,0,0},          -- 1 start
    {5700,0,580,0},     -- 2 deck B, facing the kick canyon
    {8100,0,1400,0},    -- 3 canyon exit, facing the dash islands
    {16600,300,1500,0}, -- 4 deck C, facing the west terraces
    {21000,-1100,2300,90}, -- 5 SE balcony, facing the anchor arm
    {17700,1500,3200,-90}, -- 6 NW ledge, facing the kick screen
    {18900,0,6000,0},   -- 7 finish
}

-- Non-solid guidance: {x,y,z,sx,sy,sz,material}.
local guides={}
local function G(x,y,z,sx,sy,sz,mat) guides[#guides+1]={x,y,z,sx,sy,sz,mat} end
for x=1000,4200,400 do                    -- runway centre dashes (skip the obstacles)
    if math.abs(x-1600)>200 and (x<1700 or x>2200) and math.abs(x-3300)>150 and math.abs(x-3800)>150 then
        G(x,0,2,180,24,4,"amber")
    end
end
G(1140,0,2,40,600,4,"white")              -- duck lines: start the slide here

G(8680,0,1402,40,600,4,"white")           -- takeoff bars before each dash gap
G(10880,0,1332,40,600,4,"white")
G(13180,0,1262,40,600,4,"white")          -- swing takeoff
G(18880,-1200,2372,40,600,4,"white")      -- south dash takeoff
for x=6400,7400,250 do G(x,0,582,120,24,4,"amber") end      -- canyon floor dashes
G(20530,1300,3602,36,920,4,"white")      -- step off the balcony heading west
G(19550,1500,3202,40,1000,4,"white")     -- duck on landing
G(18540,1500,3202,40,1000,4,"white")     -- jump to the NW ledge
for y=1150,1850,350 do G(19780,y,3202,320,24,4,"amber") end
for _,sign in ipairs({-1,1}) do           -- far gantry rails
    for _,dy in ipairs({-185,185}) do G(22770,sign*3000+dy,3100,16,18,7800,"amber") end
end

-- Point lights: {x,y,z,warm}.
local lamps={
    {1850,350,850,true},      -- dock runway
    {3550,0,650,true},        -- vault rails
    {6900,0,2300,false},      -- kick canyon
    {11800,0,2200,false},     -- dash islands
    {14600,0,2600,false},     -- swing beam
    {17750,0,2700,true},      -- west terraces
    {20900,600,4100,false},   -- anchor arm
    {19300,1500,3900,true},   -- landing deck
    {17700,500,4700,false},   -- kick screen
}

-- The intended line, for tests and future bots: each step is a move from one deck to the next.
-- via = the feature block(s) the move uses.
local route={
    {move="slide",from="runway",via={"gate","duct"}},
    {move="vault",from="runway",via={"vault1","vault2"}},
    {move="lip",from="runway",to="step1"},
    {move="lip",from="step1",to="deckB"},
    {move="kick",from="canyon",via={"kickS","kickN"},to="exit"},
    {move="dash",from="exit",to="islandA",axis="X"},
    {move="dash",from="islandA",to="islandB",axis="X"},
    {move="swing",from="islandB",via={"gantry"},to="deckC",axis="X"},
    {move="lip",from="deckC",to="t1"},
    {move="lip",from="t1",to="t2"},
    {move="lip",from="t2",to="t3"},
    {move="jump",from="t3",to="s1",axis="X"},
    {move="dash",from="s1",to="se",axis="X"},
    {move="grapple",from="se",via={"arm"},to="ne"},
    {move="slide",from="pad",via={"crossbeam"}},
    {move="jump",from="pad",to="nw",axis="X"},
    {move="kick",from="nw",via={"screen","core"},to="gallery"},
    {move="grapple",from="gallery",via={"spireSW"},to="core"},
    {move="lip",from="core",to="stepW"},
    {move="lip",from="stepW",to="finish"},
}

return {blocks=blocks,checkpoints=checkpoints,guides=guides,lamps=lamps,route=route,byId=byId}
