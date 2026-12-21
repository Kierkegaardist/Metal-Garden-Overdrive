-- The Scrape (Impervious): the same walking giant on the same bay, with every
-- fight switched off. No defenders spawn, nothing on it takes damage and none
-- of its attacks fire. You watch it, grapple onto it, climb it and ride it.
local C=require("colossus")

local T=setmetatable({
    impervious=true,
    -- false (not nil) so lookups don't fall through to the fighting layout.
    crew=false,
    crewStart=false,
    crewStop=false,
    crewKill=false,
    crewTick=false,
    crewDrive=false,
},{__index=C})

function T.build(p,f)
    C.build(p,f)
    if f.machine then f.machine:setImpervious(true) end
end

return T
