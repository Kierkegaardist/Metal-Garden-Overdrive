-- Overdrive: The Colossus (M9) — Dynamic Coastal Storm, Skybox Lightning,
-- Atmospheric Lighting/Fog Escalation & Stock Boss Music Controller.
-- Zero new actors and zero moving roots: drives Breakwater's existing
-- DirectionalLight, SkyLight, ExponentialHeightFog, BP_DistantStorm,
-- BP_LightingStrikeArea, and preloaded/pinned boss music & storm cues.
local W=require("world")
local v,add=W.v,W.add

local Atm={}

-- The light tells the fight. A gold break low on the horizon while the ship is
-- whole, dusk when it first bleeds, a green squall as it limps, near-black when
-- the Crown is open so its own lamps and fires carry the picture, embers as it
-- falls and a clean gold morning over the wreck.
--   d,h     fog density and falloff      col   fog body
--   dc,de   glow around the sun, focus   sun,sc / sky,kc  intensity and tint
Atm.PHASES={
    hunt={
        d=0.029,h=0.175,col={0.060,0.084,0.108},dc={0.50,0.32,0.15},de=4,
        sun=4.2,sc={1,0.80,0.58},sky=1.0,kc={0.66,0.85,1},
        furnaceScale=1.00,stormVol=0.08,musicPart=1,lightningInterval=0,
    },
    dusk={
        d=0.033,h=0.165,col={0.050,0.056,0.076},dc={0.56,0.21,0.06},de=5,
        sun=3.2,sc={1,0.58,0.34},sky=0.88,kc={0.70,0.78,1},
        furnaceScale=1.15,stormVol=0.16,musicPart=1,lightningInterval=26.0,
    },
    squall={
        d=0.044,h=0.140,col={0.046,0.068,0.076},dc={0.05,0.09,0.10},de=3,
        sun=1.5,sc={0.72,0.92,1},sky=1.05,kc={0.60,0.86,1},
        furnaceScale=1.35,stormVol=0.34,musicPart=1,lightningInterval=12.0,
    },
    tempest={
        d=0.040,h=0.130,col={0.020,0.030,0.046},dc={0.03,0.05,0.08},de=3,
        sun=0.75,sc={0.62,0.80,1},sky=0.74,kc={0.55,0.76,1},
        furnaceScale=1.65,stormVol=0.46,musicPart=2,lightningInterval=6.5,
    },
    collapse={
        d=0.030,h=0.145,col={0.020,0.025,0.036},dc={0.74,0.19,0.04},de=4,
        sun=2.4,sc={1,0.46,0.20},sky=0.72,kc={0.62,0.78,1},
        furnaceScale=1.80,stormVol=0.42,musicPart=2,lightningInterval=5.5,
    },
    wreckage={
        d=0.021,h=0.180,col={0.095,0.118,0.140},dc={0.72,0.50,0.29},de=3,
        sun=5.0,sc={1,0.88,0.70},sky=1.08,kc={0.80,0.92,1},
        furnaceScale=0.35,stormVol=0.10,musicPart=0,lightningInterval=0,
    },
}
-- A strike lights the whole bay, not only the cloud it came from.
local FLASH={0.17,0.21,0.27}

local function lerp(a,b,t) return a+(b-a)*t end
local function rgb(c) return {R=c[1],G=c[2],B=c[3],A=1} end
local function blend(a,b,t) for i=1,3 do a[i]=lerp(a[i],b[i],t) end end
local function read(c,d) return c and {c.R or d[1],c.G or d[2],c.B or d[3]} or {d[1],d[2],d[3]} end
-- Light colours come back as bytes.
local function readByte(c) local x=read(c,{255,255,255}) return {x[1]/255,x[2]/255,x[3]/255} end
local function stopComp(comp)
    if W.valid(comp) then
        if comp.FadeOut then pcall(comp.FadeOut,comp,0.35,0,0) end
        if comp.Stop then pcall(comp.Stop,comp) end
    end
end

-- Pure phase resolver (offline-testable without UE4SS).
function Atm.targetPhase(m)
    if not m then return "hunt" end
    local co=m.collapse
    if m.stage=="escaped" or (co and co.wreckage) then return "wreckage" end
    if m.stage=="collapse" or (co and co.active) then return "collapse" end
    local dm=m.dismantle
    local broken=(dm and dm.broken) or 0
    local crown=dm and dm.crownExposed==true
    local mut=m.mutator or "none"
    if crown then return "tempest" end
    if mut=="tempest" or mut=="titan" then
        return broken>=2 and "tempest" or "squall"
    end
    if broken>=2 then return "squall" end
    if broken==1 then return "dusk" end
    return "hunt"
end

local function captureWorld(a)
    if a.captured or not FindFirstOf then return end
    a.captured=true
    pcall(function()
        local c=FindFirstOf("DirectionalLight").LightComponent
        if W.valid(c) then
            a.sun=c
            a.sunWas={int=c.Intensity or 1.5,col=readByte(c.LightColor)}
        end
    end)
    pcall(function()
        local c=FindFirstOf("SkyLight").LightComponent
        if W.valid(c) then
            a.skyLight=c
            a.skyWas={int=c.Intensity or 1.4,col=readByte(c.LightColor)}
        end
    end)
    -- The map stacks two height fogs. One sits two kilometres under the bay.
    pcall(function()
        local best
        for _,c in ipairs(FindAllOf and FindAllOf("ExponentialHeightFogComponent") or {}) do
            local z=W.valid(c) and c:K2_GetComponentLocation().Z
            if z and (not best or z>best) then best=z a.fog=c end
        end
        local c=a.fog
        if W.valid(c) then
            a.fogWas={d=c.FogDensity or 0.038,h=c.FogHeightFalloff or 0.175,
                col=read(c.FogInscatteringLuminance,{0.157,0.163,0.175}),
                dc=read(c.DirectionalInscatteringLuminance,{0,0,0}),
                de=c.DirectionalInscatteringExponent or 4,ds=c.DirectionalInscatteringStartDistance or 10000}
            c:SetDirectionalInscatteringStartDistance(3000)
        end
    end)
    -- The Eye and the searchlights are lamps, so let the bay air carry their light.
    pcall(function()
        a.haze={}
        for _,c in ipairs(FindAllOf and FindAllOf("ExponentialHeightFogComponent") or {}) do
            if W.valid(c) and c.SetVolumetricFog then
                a.haze[#a.haze+1]={fog=c,on=c.bEnableVolumetricFog==true,distance=c.VolumetricFogDistance}
                c:SetVolumetricFogDistance(24000)
                c:SetVolumetricFog(true)
            end
        end
    end)
    pcall(function()
        local ds=FindFirstOf("BP_DistantStorm_C")
        if W.valid(ds) then a.distantStorm=ds end
    end)
    pcall(function()
        local strikes=FindAllOf and FindAllOf("BP_LightingStrikeArea_C")
        if strikes then
            a.strikes={}
            for _,st in ipairs(strikes) do
                if W.valid(st) then a.strikes[#a.strikes+1]=st end
            end
        end
    end)
    pcall(function()
        local ap=FindFirstOf("AudioPlayer_MainLevel_C")
        if W.valid(ap) then a.levelAudio=ap end
    end)
end

local function restoreWorld(a)
    if not a then return end
    if W.valid(a.sun) and a.sunWas then
        pcall(a.sun.SetIntensity,a.sun,a.sunWas.int)
        pcall(a.sun.SetLightColor,a.sun,rgb(a.sunWas.col),true)
    end
    if W.valid(a.skyLight) and a.skyWas then
        pcall(a.skyLight.SetIntensity,a.skyLight,a.skyWas.int)
        pcall(a.skyLight.SetLightColor,a.skyLight,rgb(a.skyWas.col))
    end
    local f,o=a.fog,a.fogWas
    if W.valid(f) and o then
        pcall(function()
            f:SetFogDensity(o.d)
            f:SetFogHeightFalloff(o.h)
            f:SetFogInscatteringColor(rgb(o.col))
            f:SetDirectionalInscatteringColor(rgb(o.dc))
            f:SetDirectionalInscatteringExponent(o.de)
            f:SetDirectionalInscatteringStartDistance(o.ds)
        end)
    end
    if W.valid(a.distantStorm) and a.distantStorm["Disable Actor"] then
        pcall(a.distantStorm["Disable Actor"],a.distantStorm)
    end
    a.stormEnabled=false
end

function Atm.build(m)
    local a={
        phase="hunt",
        captured=false,
        look=nil,
        flash=0,
        nextLightning=18.0,
        pendingThunderAt=nil,
        pendingThunderPos=nil,
        lightningCount=0,
        stormEnabled=false,
        stormComp=nil,
        musicComp=nil,
        musicPart=0,
        musicMuted=false,
        strikeIdx=0,
    }
    m.atmosphere=a
    return a
end

function Atm.triggerLightning(p,m,pos)
    local a=m and m.atmosphere
    if not a then return false end
    a.flash=1.0
    a.lightningCount=(a.lightningCount or 0)+1
    if a.strikes and #a.strikes>0 then
        a.strikeIdx=(a.strikeIdx%#a.strikes)+1
        local st=a.strikes[a.strikeIdx]
        if W.valid(st) and st["Do Lighting Strike"] then
            pcall(st["Do Lighting Strike"],st)
        end
    end
    local hullPos=m.getHullFrame and m:getHullFrame() or (pos or v(0,0,0))
    local angle=(a.lightningCount*2.17)%(math.pi*2)
    a.pendingThunderPos=add(hullPos,v(math.cos(angle)*14000,math.sin(angle)*14000,9500))
    a.pendingThunderAt=(m.time or 0)+0.55
    return true
end

function Atm.toggleMusic(m)
    local a=m and m.atmosphere
    if not a then return false end
    a.musicMuted=not a.musicMuted
    if a.musicMuted then
        stopComp(a.musicComp)
        a.musicComp=nil
        a.musicPart=0
    end
    print("[Colossus] boss music -> ",a.musicMuted and "MUTED" or "ON","\n")
    return not a.musicMuted
end

function Atm.reset(m)
    local a=m and m.atmosphere
    if not a then return end
    stopComp(a.musicComp)
    stopComp(a.stormComp)
    a.musicComp=nil
    a.stormComp=nil
    a.musicPart=0
    a.phase="hunt"
    a.look=nil
    a.flash=0
    a.pendingThunderAt=nil
    a.pendingThunderPos=nil
    a.lightningCount=0
    a.nextLightning=(m.mutator=="tempest") and 5.0 or 16.0
    restoreWorld(a)
end

function Atm.clear(m)
    local a=m and m.atmosphere
    if not a then return end
    stopComp(a.musicComp)
    stopComp(a.stormComp)
    a.musicComp=nil
    a.stormComp=nil
    restoreWorld(a)
    for _,h in ipairs(a.haze or {}) do
        if W.valid(h.fog) then
            h.fog:SetVolumetricFog(h.on)
            if h.distance then h.fog:SetVolumetricFogDistance(h.distance) end
        end
    end
    m.atmosphere=nil
end

function Atm.tick(p,m,pos,dt)
    local a=m and m.atmosphere
    if not a or dt<=0 then return end
    captureWorld(a)

    local targetName=Atm.targetPhase(m)
    local spec=Atm.PHASES[targetName] or Atm.PHASES.hunt
    if targetName~=a.phase then
        local prev=a.phase
        a.phase=targetName
        print(string.format("[Colossus] atmosphere phase: %s -> %s\n",prev,targetName))
        if targetName=="squall" or targetName=="tempest" or targetName=="collapse" then
            Atm.triggerLightning(p,m,pos)
        end
    end

    -- Weather rolls in over several seconds. A run opens on its own weather.
    local k=1-math.exp(-dt*0.42)
    local L=a.look
    if not L then
        L={col={},dc={},sc={},kc={}}
        for _,n in ipairs({"col","dc","sc","kc"}) do for i=1,3 do L[n][i]=spec[n][i] end end
        for _,n in ipairs({"d","h","de","sun","sky"}) do L[n]=spec[n] end
        a.look=L
    end
    for _,n in ipairs({"col","dc","sc","kc"}) do blend(L[n],spec[n],k) end
    for _,n in ipairs({"d","h","de","sun","sky"}) do L[n]=lerp(L[n],spec[n],k) end
    if a.flash>0 then a.flash=math.max(0,a.flash-dt*3.4) end
    -- Two quick strokes and a tail, the way a real strike stutters.
    local f=a.flash
    local flash=f*f*(0.55+0.45*math.cos((1-f)*24))
    a.flashNow=flash
    local dim=a.dim or 1
    -- The game runs a fixed exposure, so eyes adjust here: under the ship's own
    -- roofs the sky fills more, and the bay outside keeps its weather.
    local life=m.life
    local eye=life and life.aboard and (life.covered and 2.3 or 1.4) or life and life.covered and 1.3 or 1
    a.eye=(a.eye or 1)+(eye-(a.eye or 1))*(1-math.exp(-dt*1.1))
    if W.valid(a.sun) then
        pcall(function()
            a.sun:SetIntensity(L.sun*dim+flash*2.4)
            a.sun:SetLightColor(rgb(flash>0.2 and {0.8,0.9,1} or L.sc),true)
        end)
    end
    if W.valid(a.skyLight) then
        pcall(function()
            a.skyLight:SetIntensity(L.sky*a.eye*dim+flash*2.0)
            a.skyLight:SetLightColor(rgb(L.kc))
        end)
    end
    if W.valid(a.fog) then
        pcall(function()
            a.fog:SetFogDensity(L.d)
            a.fog:SetFogHeightFalloff(L.h)
            a.fog:SetFogInscatteringColor(rgb({L.col[1]+FLASH[1]*flash,L.col[2]+FLASH[2]*flash,L.col[3]+FLASH[3]*flash}))
            a.fog:SetDirectionalInscatteringColor(rgb(L.dc))
            a.fog:SetDirectionalInscatteringExponent(L.de)
        end)
    end

    -- Toggle stock BP_DistantStorm_C during heavy storm phases.
    local wantStorm=(targetName=="squall" or targetName=="tempest" or targetName=="collapse")
    if W.valid(a.distantStorm) and wantStorm~=a.stormEnabled then
        a.stormEnabled=wantStorm
        local fn=wantStorm and a.distantStorm["Enable Actor"] or a.distantStorm["Disable Actor"]
        if fn then pcall(fn,a.distantStorm) end
    end

    -- Periodic skybox lightning + delayed 3D thunder roll.
    if spec.lightningInterval and spec.lightningInterval>0 and (m.time or 0)>=(a.nextLightning or 0) then
        Atm.triggerLightning(p,m,pos)
        a.nextLightning=(m.time or 0)+spec.lightningInterval*(0.78+0.44*((a.lightningCount*37)%100)/100)
    end
    if a.pendingThunderAt and (m.time or 0)>=a.pendingThunderAt then
        a.pendingThunderAt=nil
        W.fxAt(p,"thunder",a.pendingThunderPos or pos,0.72+0.12*((a.lightningCount)%3),0.88,"col_storm_thunder",1.2)
    end

    -- Ambient storm wind/rain audio loop.
    if spec.stormVol>0.12 then
        if not W.valid(a.stormComp) and W.spawnLoop then
            a.stormComp=W.spawnLoop(p,"storm",spec.stormVol,1.0)
        elseif W.valid(a.stormComp) and a.stormComp.SetVolumeMultiplier then
            pcall(a.stormComp.SetVolumeMultiplier,a.stormComp,spec.stormVol)
        end
    elseif W.valid(a.stormComp) then
        stopComp(a.stormComp)
        a.stormComp=nil
    end

    -- Dynamic stock boss music (Lesser_Titanomachy_Part_1 -> Part_2).
    local wantPart=a.musicMuted and 0 or (spec.musicPart or 0)
    if wantPart~=a.musicPart then
        stopComp(a.musicComp)
        a.musicComp=nil
        a.musicPart=wantPart
        if wantPart==1 and W.spawnLoop then
            a.musicComp=W.spawnLoop(p,"musicPart1",0.26,1.0)
        elseif wantPart==2 and W.spawnLoop then
            a.musicComp=W.spawnLoop(p,"musicPart2",0.32,1.0)
        end
    end
end

return Atm
