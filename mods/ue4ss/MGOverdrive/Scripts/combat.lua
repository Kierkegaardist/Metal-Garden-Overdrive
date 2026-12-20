-- Combat hooks for MGOverdrive: shotgun fire detection, airborne kill detection.
-- Facts from sdk/CXXHeaderDump + extracted enums (game 2.9.3):
--   BP_PlayerCharacter_C.BP_PlayerTools -> BP_PlayerTools_C
--   Tools: "Current Equipped Weapon" (Enum_PlayerWeapons: 0 Pistol, 1 Shotgun, 2 Sniper, 3 none),
--          "Is Shotgun in Recoil Delay?", "Shotgun Current Amount of Bullets in Magazine",
--          "Shotgun Damage Amount", "Shotgun Number of Pellets in Shot"
--   Enemies BP_Merc_C / BP_Leo_C (ACharacter): "Is Dead?", "Total Health",
--          "Last Damage Originator Location", "Did Last Damage Come From Another Enemy?",
--          "Take Damage"(amount, hitLoc, dealerLoc, Enum_DamageTypes, hitComp, story, grenade, fromEnemy)
--   Enum_DamageTypes: 0 Gunshot, 1 Melee, 2 Explosion, 3 Shotgun Pellet, ...
-- The mech boss is deliberately left out: its damage routes through armour parts.
local C={}
local owned=function() return true end
function C.setOwnerCheck(fn) owned=fn end

local SHOTGUN=1
local ENEMY_CLASSES={"BP_Merc_C","BP_Leo_C"}
local RESCAN=0.5          -- s between enemy list refreshes
local COYOTE=0.2          -- s after leaving the air that a kill still counts as aerial
local ATTRIB_RANGE=400    -- cm: damage origin this close to the player counts as ours
local s

function C.reset()
    s={time=0,scan=-1,enemies={},dead={},airT=-1,recoil=false,mag=nil,weapon=nil,
        tools=nil}
end
C.reset()

local function valid(o) return o~=nil and o:IsValid() end
local function get(o,k)
    local ok,val=pcall(function() return o[k] end)
    if ok then return val end
end
local function vec(p) return {X=p.X,Y=p.Y,Z=p.Z} end
local function dist(a,b)
    local x,y,z=a.X-b.X,a.Y-b.Y,a.Z-b.Z
    return math.sqrt(x*x+y*y+z*z)
end

local function tools(player)
    if not valid(s.tools) then s.tools=get(player,"BP_PlayerTools") end
    if valid(s.tools) then return s.tools end
end

local function rescan()
    local list={}
    for _,cls in ipairs(ENEMY_CLASSES) do
        local ok,found=pcall(FindAllOf,cls)
        if ok and found then
            for _,e in ipairs(found) do
                if valid(e) and owned(e) then list[#list+1]=e end
            end
        end
    end
    -- Keep dead flags for actors we already knew so a rescan can't re-trigger a kill.
    local dead={}
    for _,e in ipairs(list) do
        local key=e:GetAddress()
        if s.dead[key]==nil then dead[key]=get(e,"Is Dead?")==true
        else dead[key]=s.dead[key] end
    end
    s.enemies,s.dead=list,dead
    s.scan=s.time
end

-- Rising edge of the recoil-delay flag is the fire event; a magazine drop is the
-- fallback (covers a missed one-frame flag). Infinite ammo still sets recoil.
local function shotgunFired(player)
    local t=tools(player)
    if not t then return false end
    local weapon=get(t,"Current Equipped Weapon")
    local recoil=get(t,"Is Shotgun in Recoil Delay?")==true
    local mag=get(t,"Shotgun Current Amount of Bullets in Magazine")
    local fired=false
    if weapon==SHOTGUN and s.weapon==SHOTGUN then
        if recoil and not s.recoil then fired=true
        elseif mag and s.mag and mag<s.mag and not s.recoil then fired=true end
    end
    s.weapon,s.recoil,s.mag=weapon,recoil,mag
    return fired
end

local function ours(e,ppos)
    if get(e,"Did Last Damage Come From Another Enemy?")==true then return false end
    local o=get(e,"Last Damage Originator Location")
    return o==nil or dist(o,ppos)<=ATTRIB_RANGE
end

-- Returns true when any tracked enemy died this tick from the player's damage.
local function newKills(ppos)
    local killed=false
    for _,e in ipairs(s.enemies) do
        if valid(e) then
            local key=e:GetAddress()
            local dead=get(e,"Is Dead?")==true
            if dead and owned(e) and s.dead[key]==false and ours(e,ppos) then killed=true end
            s.dead[key]=dead
        end
    end
    return killed
end

function C.tick(player,dt,airborne)
    if not valid(player) then return false,false end
    s.time=s.time+(dt or 0)
    if airborne then s.airT=s.time end
    local fired=shotgunFired(player)
    if s.time-s.scan>=RESCAN then rescan() end
    local ppos=vec(player:K2_GetActorLocation())
    local kill=newKills(ppos)
    local air=kill and s.airT>=0 and s.time-s.airT<=COYOTE
    return fired,air and true or false
end

return C
