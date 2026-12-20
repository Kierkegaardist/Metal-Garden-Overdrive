-- Feet at the entry stripe, +X down the long axis. Continuous floor for pursuit.
local P={name="Pit",blocks={},guides={},checkpoints={{0,0,0,0}},lamps={{1750,0,950,true}}}
local function block(x,y,z,w,d,h,tag)
    table.insert(P.blocks,{x,y,z,w,d,h,tag=tag})
end
block(1600,0,-100,4400,3600,200)
block(1600,0,1450,300,1050,160,"beam")
for _,side in ipairs({-1,1}) do
    block(1600,side*1850,440,4600,100,1280)
    block(1600+side*2250,0,440,100,3600,1280)
    local x=1600+side*730
    block(x,side*1430,200,1620,740,400,"dash")
    block(x-side*1040,side*1430,100,460,740,200,"lip")
    block(x,side*1080,1120,700,220,150,"beam")
    block(x,side*620,155,300,240,310,"vault")
    block(1600+side*1920,0,120,400,1020,240,"lip")
    table.insert(P.lamps,{x,side*1200,900,false})
    for i=-2,2 do
        block(1600+820*i,side*1800,700,100,160,1560)
        table.insert(P.guides,{1600+820*i,side*1715,960,20,10,780,"amber"})
    end
    table.insert(P.guides,{1600,side*420,2,3950,10,4,"amber"})
end
function P.wave(n)
    local flank=n%2==0 and 800 or 0
    return {{2850,flank,0,180,0,hound=true},{2450,1370,400,-130,0},{850,-1370,400,115,0}}
end
return P
