-- Campaign isolation for The Stack, which runs inside the normal game process.
-- While armed:
--  * SaveGameToSlot / DeleteGameInSlot on the campaign slot are redirected to a
--    scratch slot that is deleted on return (BP_GameInstance is the only caller).
--  * Steam achievement writes get a dead name and zero progress.
--  * save.sav is snapshotted on entry and put back if it changed anyway.
--  * The game instance's run flags and its in-memory Save Game Ref are restored
--    on return, so Stack kills or deaths never reach a later campaign save.
--  * Options changed during the run (fields in SETTINGS) are carried into the
--    reloaded save and written to the real slot. Graphics and keybinds go to
--    ini files (GameUserSettings, InputSettings) and were never redirected.
local K={}
local Records=require("records")
local SLOT,SCRATCH="save","MGOverdrive_Stack"
K.SLOT,K.SCRATCH=SLOT,SCRATCH
-- Scalar run state on BP_GameInstance_C. Settings fields are left alone.
local FLAGS={"Game Start Options","Is Starting Game from Menu?","Clear Save on Game Start?",
    "Latest Selected Chapter Index","Is Infinite Health On?","Is Infinite Ammo On?",
    "Is Resource Scarcity On?","Is Fragile Body On?","Is Item Randomizer On?",
    "Is Enemy Randomizer On?","Is Exploration Mode On?","Should load weapons for current chapter?",
    "Notarget State","Current Difficulty Level","Was New Game Started from Chapter 1?",
    "Need to Load Autosave Data?","Need to make game finished Steam Achievement Call",
    "Override HUD Value","Should Skip Opening Text","Is Developer Commentary On?"}
K.FLAGS=FLAGS
-- Options menu values stored on BP_SaveGame_C.
local SETTINGS={"Current Mouse Sensitivity","Current Brightness","Current Gamma","Current FOV",
    "Current Master Volume","Current SFX Volume","Current Music Volume","Current Player Volume",
    "Is Using Aim Assist?","Is Using Auto Aim?","HUD Value","Current Gamepad Icons Type",
    "Current AA Type","Should Show Tutorial Tips?","Invert Mouse X Axis?","Invert Mouse Y Axis?",
    "Crouch Type","Sprint Type","Aim Type","Use Improved Weapon Anims?","Use Improved Weapon Audio?",
    "Has chosen language for the first time?","Gamepad Support","Show Crosshair?",
    "Is Rumble Enabled?","Should Show Ach Popup?","Is Gyroscope Enabled?"}
K.SETTINGS=SETTINGS
local armed,snap,dir,hooked,passthrough
K.redirects,K.blocked=0,0

local function read(path)
    local f=io.open(path,"rb")
    if not f then return nil end
    local b=f:read("a")
    f:close()
    return b
end
local function write(path,bytes)
    local f=assert(io.open(path,"wb"))
    f:write(bytes)
    f:close()
end
local function paths()
    return dir.."SaveGames/"..SLOT..".sav",dir.."SaveGames/"..SCRATCH..".sav",dir.."MGOverdrive-guard.sav"
end
local function stats() return StaticFindObject("/Script/Engine.Default__GameplayStatics") end
local function settings(ref)
    local t={}
    if not ref or not ref:IsValid() then return t end
    for _,k in ipairs(SETTINGS) do
        local ok,value=pcall(function() return ref[k] end)
        if ok and value~=nil then t[k]=value end
    end
    return t
end
local function instance()
    local gi=FindFirstOf("BP_GameInstance_C")
    if gi and gi:IsValid() then return gi end
end

function K.armed() return armed end

-- Param mutation in a pre-hook is what the native call then uses.
local function redirect(slot)
    if not armed or passthrough then return end
    local ok,name=pcall(function() return slot:get():ToString() end)
    if ok and name==SLOT then
        slot:set(SCRATCH)
        K.redirects=K.redirects+1
        print("[OD] guard: campaign slot write redirected\n")
    end
end
function K.install()
    if hooked then return end
    hooked=true
    RegisterHook("/Script/Engine.GameplayStatics:SaveGameToSlot",function(_,_,slot) redirect(slot) end)
    RegisterHook("/Script/Engine.GameplayStatics:DeleteGameInSlot",function(_,slot) redirect(slot) end)
    local ok,err=pcall(RegisterHook,
        "/Script/OnlineSubsystemUtils.AchievementWriteCallbackProxy:WriteAchievementProgress",
        function(_,_,_,name,progress)
            if not armed then return end
            progress:set(0)
            pcall(function() name:set(FName("MGOverdrive_Blocked")) end)
            K.blocked=K.blocked+1
            print("[OD] guard: achievement write blocked\n")
        end)
    if not ok then print("[OD] guard: achievement hook unavailable ",err,"\n") end
end

-- saved = KismetSystemLibrary:GetProjectSavedDirectory(), with a trailing slash.
function K.startup(saved)
    dir=saved:gsub("\\","/")
    pcall(Records.init,dir)
    local live,_,backup=paths()
    local old=read(backup)
    if not old then return end
    -- A run ended without returning (crash or kill). Writes were redirected, so
    -- the copy is only a fallback. Never overwrite a save that may be newer.
    if read(live)==old then os.remove(backup)
    else
        local kept=dir.."MGOverdrive-guard-"..os.time()..".sav"
        os.rename(backup,kept)
        print("[OD] guard: unfinished run left a save copy at ",kept,"\n")
    end
end

function K.arm()
    assert(dir,"guard has no saved directory")
    local live,_,backup=paths()
    local gi=instance()
    snap={bytes=read(live),flags={},settings={}}
    if gi then
        for _,k in ipairs(FLAGS) do snap.flags[k]=gi[k] end
        snap.settings=settings(gi["Save Game Ref"])
    end
    if snap.bytes then write(backup,snap.bytes) end
    K.redirects,K.blocked=0,0
    armed=true
    print("[OD] guard armed",snap.bytes and #snap.bytes or "no save","\n")
end

-- Called before leaving TestMap and again once the menu is back.
function K.restore()
    if not snap then return end
    local live,scratch,_=paths()
    if snap.bytes then
        if read(live)~=snap.bytes then
            write(live,snap.bytes)
            print("[OD] guard: campaign save changed during the run, restored\n")
        end
    end
    os.remove(scratch)
    local gi=instance()
    if not gi then return end
    for k,value in pairs(snap.flags) do
        if gi[k]~=value then gi[k]=value end
    end
    -- Stack kills and achievement unlocks only touched the in-memory object.
    if not snap.bytes then return end
    local now=settings(gi["Save Game Ref"])
    local fresh=stats():LoadGameFromSlot(SLOT,0)
    if not fresh or not fresh:IsValid() then return end
    local moved=0
    for k,value in pairs(now) do
        if snap.settings[k]~=value and fresh[k]~=value then
            fresh[k]=value
            moved=moved+1
        end
    end
    gi["Save Game Ref"]=fresh
    if moved==0 then return end
    -- Only options differ from the campaign save on disk, so this write is safe.
    passthrough=true
    local ok,saved=pcall(function() return stats():SaveGameToSlot(fresh,SLOT,0) end)
    passthrough=false
    snap.bytes=read(live) or snap.bytes
    print("[OD] guard: kept",moved,"option changes from the run, saved",ok and saved,"\n")
end

function K.disarm()
    if not armed then return end
    K.restore()
    armed=false
    snap=nil
    local _,_,backup=paths()
    os.remove(backup)
    print("[OD] guard disarmed, redirects",K.redirects,"achievements",K.blocked,"\n")
end
return K
