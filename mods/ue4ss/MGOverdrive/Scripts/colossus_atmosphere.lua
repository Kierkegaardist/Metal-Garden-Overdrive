-- Overdrive: The Colossus (M9) — Dynamic Coastal Storm, Skybox Lightning,
-- Atmospheric Lighting/Fog Escalation & Stock Boss Music Controller.
-- Zero new actors and zero moving roots: drives Breakwater's existing
-- DirectionalLight, SkyLight, ExponentialHeightFog, BP_DistantStorm,
-- BP_LightingStrikeArea, and preloaded/pinned boss music & storm cues.
local W=require("world")
local v,add=W.v,W.add

local Atm={}

Atm.PHASES={
    hunt={
        dirScale=0.92,skyScale=0.90,fogMult=1.08,
        fogColor=nil, -- keep Breakwater baseline tint
        furnaceScale=1.00,stormVol=0.08,musicPart=1,lightningInterval=28.0,
    },
    squall={
        dirScale=0.52,skyScale=0.58,fogMult=1.55,
        fogColor={R=0.14,G=0.19,B=0.25,A=1},
        furnaceScale=1.35,stormVol=0.34,musicPart=1,lightningInterval=13.0,
    },
    tempest={
        dirScale=0.30,skyScale=0.38,fogMult=1.95,
        fogColor={R=0.10,G=0.13,B=0.19,A=1},
        furnaceScale=1.65,stormVol=0.46,musicPart=2,lightningInterval=7.5,
    },
    collapse={
        dirScale=0.26,skyScale=0.34,fogMult=2.10,
        fogColor={R=0.22,G=0.10,B=0.08,A=1},
        furnaceScale=1.80,stormVol=0.42,musicPart=2,lightningInterval=5.5,
    },
    wreckage={
        dirScale=0.74,skyScale=0.78,fogMult=1.18,
        fogColor={R=0.26,G=0.31,B=0.38,A=1},
        furnaceScale=0.35,stormVol=0.10,musicPart=0,lightningInterval=0,
    },
}

local function lerp(a,b,t) return a+(b-a)*t end
local function lerpCol(a,b,t)
    return {
        R=lerp(a.R or 0.5,b.R or 0.5,t),
        G=lerp(a.G or 0.5,b.G or 0.5,t),
        B=lerp(a.B or 0.5,b.B or 0.5,t),
        A=1,
    }
end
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
    return "hunt"
end

local function captureWorld(a)
    if a.captured or not FindFirstOf then return end
    a.captured=true
    pcall(function()
        local dl=FindFirstOf("DirectionalLight")
        if W.valid(dl) and W.valid(dl.LightComponent) then
            local c=dl.LightComponent
            a.dirLight=c
            a.origDirInt=c.Intensity or 3.0
        end
    end)
    pcall(function()
        local sl=FindFirstOf("SkyLight")
        if W.valid(sl) and W.valid(sl.LightComponent) then
            local c=sl.LightComponent
            a.skyLight=c
            a.origSkyInt=c.Intensity or 1.0
        end
    end)
    pcall(function()
        local fog=FindFirstOf("ExponentialHeightFog")
        if W.valid(fog) and W.valid(fog.Component) then
            local c=fog.Component
            a.fog=c
            a.origFogDensity=c.FogDensity or 0.02
            local fc=c.FogInscatteringColor
            if fc then
                a.origFogCol={R=fc.R or 0.35,G=fc.G or 0.42,B=fc.B or 0.50,A=1}
            else
                a.origFogCol={R=0.35,G=0.42,B=0.50,A=1}
            end
        end
    end)
    -- The Eye and the searchlights are lamps, so let the bay air carry their
    -- light. The map stacks two height fogs and only one reaches the bay.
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
    if W.valid(a.dirLight) and a.origDirInt then
        pcall(a.dirLight.SetIntensity,a.dirLight,a.origDirInt)
    end
    if W.valid(a.skyLight) and a.origSkyInt then
        pcall(a.skyLight.SetIntensity,a.skyLight,a.origSkyInt)
    end
    if W.valid(a.fog) then
        if a.origFogDensity then pcall(a.fog.SetFogDensity,a.fog,a.origFogDensity) end
        if a.origFogCol then pcall(a.fog.SetFogInscatteringColor,a.fog,a.origFogCol) end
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
        dirScale=1.0,
        skyScale=1.0,
        fogMult=1.0,
        fogCol={R=0.35,G=0.42,B=0.50,A=1},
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

    -- Smooth atmospheric transitions (lighting, fog, lightning flash decay).
    local k=1-math.exp(-dt*1.35)
    a.dirScale=lerp(a.dirScale,spec.dirScale,k)
    a.skyScale=lerp(a.skyScale,spec.skyScale,k)
    a.fogMult=lerp(a.fogMult,spec.fogMult,k)
    local targetCol=spec.fogColor or a.origFogCol or {R=0.35,G=0.42,B=0.50,A=1}
    a.fogCol=lerpCol(a.fogCol,targetCol,k)
    if a.flash>0 then
        a.flash=math.max(0,a.flash-dt*4.8)
    end

    -- Apply to Breakwater's DirectionalLight, SkyLight, and ExponentialHeightFog.
    local flashBoost=a.flash*a.flash
    if W.valid(a.dirLight) and a.origDirInt then
        pcall(a.dirLight.SetIntensity,a.dirLight,a.origDirInt*(a.dirScale+flashBoost*1.45))
    end
    if W.valid(a.skyLight) and a.origSkyInt then
        pcall(a.skyLight.SetIntensity,a.skyLight,a.origSkyInt*(a.skyScale+flashBoost*1.85))
    end
    if W.valid(a.fog) then
        if a.origFogDensity then
            pcall(a.fog.SetFogDensity,a.fog,a.origFogDensity*a.fogMult)
        end
        pcall(a.fog.SetFogInscatteringColor,a.fog,a.fogCol)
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
