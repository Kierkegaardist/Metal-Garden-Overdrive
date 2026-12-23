-- Campaign-isolated Overdrive personal bests, rank medals (S/A/B/C), and split records.
-- Persists to <SavedDir>/MGOverdrive_records.lua (completely outside SaveGames/save.sav).
-- Zero UE4SS dependency so it runs identically in offline Lua 5.4 tests and in-game.
local Records={}

local MEDAL_RANK={C=1,B=2,A=3,S=4}
local THRESHOLDS={
    Stack={S=38,A=55,B=80},
    Pit={S=65,A=95,B=135},
    Breakwater={S=110,A=155,B=210},
    -- The Hunt, act 1 alone: one leg, one window and two good passes is about a minute.
    ["Colossus Act 1"]={S=75,A=130,B=210,sDmg=80},
    -- Act 2, deaths included: two doors, two hearts.
    ["Colossus Act 2"]={S=100,A=170,B=280,sDmg=80},
    -- Act 3: two blind spells and the climb to the heart between them.
    ["Colossus Act 3"]={S=90,A=150,B=240,sDmg=80},
    ["The Penitent"]={S=130,A=200,B=300},
    ["Colossus:standard"]={S=165,A=240,B=330,sDmg=60},
    ["Colossus:fortified"]={S=200,A=285,B=380,sDmg=80},
    ["Colossus:overclocked"]={S=155,A=225,B=310,sDmg=70},
}

local dirPath=nil
local store={}

local function quote(s)
    return string.format("%q",tostring(s or ""))
end

local function serialize(tbl,indent)
    indent=indent or ""
    local keys={}
    for k in pairs(tbl) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    local out={"{\n"}
    for _,k in ipairs(keys) do
        local v=tbl[k]
        local ks=type(k)=="number" and ("["..k.."]") or ("["..quote(k).."]")
        local vs
        if type(v)=="table" then vs=serialize(v,indent.."  ")
        elseif type(v)=="number" then vs=string.format("%.3f",v)
        elseif type(v)=="boolean" then vs=v and "true" or "false"
        else vs=quote(v) end
        out[#out+1]=indent.."  "..ks.."="..vs..",\n"
    end
    out[#out+1]=indent.."}"
    return table.concat(out)
end

local function filePath()
    if not dirPath then return nil end
    return dirPath.."MGOverdrive_records.lua"
end

function Records.load()
    local path=filePath()
    if not path then return store end
    local f=io.open(path,"rb")
    if not f then return store end
    local src=f:read("a")
    f:close()
    if not src or src=="" then return store end
    local fn=load(src,"MGOverdrive_records","t",{})
    if fn then
        local ok,res=pcall(fn)
        if ok and type(res)=="table" then store=res end
    end
    return store
end

function Records.save()
    local path=filePath()
    if not path then return false end
    local f=io.open(path,"wb")
    if not f then return false end
    f:write("return "..serialize(store).."\n")
    f:close()
    return true
end

function Records.init(savedDir)
    dirPath=savedDir and savedDir:gsub("\\","/") or nil
    if dirPath and dirPath:sub(-1)~="/" then dirPath=dirPath.."/" end
    store={}
    return Records.load()
end

function Records.resetMemory()
    store={}
end

function Records.key(mode,variant)
    if variant and variant~="" then return mode..":"..variant end
    return mode
end

function Records.grade(mode,elapsed,stats,variant)
    local k=Records.key(mode,variant)
    local th=THRESHOLDS[k] or THRESHOLDS[mode] or {S=120,A=180,B=260}
    local t=elapsed or 9999
    local dmg=stats and (stats.damageTaken or 0) or 0
    if t<=th.S and (not th.sDmg or dmg<=th.sDmg) then return "S" end
    if t<=th.A then return "A" end
    if t<=th.B then return "B" end
    return "C"
end

function Records.get(mode,variant)
    return store[Records.key(mode,variant)]
end

function Records.all()
    return store
end

function Records.record(mode,elapsed,opts)
    opts=opts or {}
    local variant=opts.variant
    local k=Records.key(mode,variant)
    local medal=Records.grade(mode,elapsed,opts.stats,variant)
    local dmg=opts.stats and math.floor(opts.stats.damageTaken or 0) or 0
    local cur=store[k]
    local isNewBest=false
    local delta=nil
    if not cur then
        cur={
            mode=mode,
            variant=variant or "",
            bestTime=elapsed,
            bestMedal=medal,
            bestDamage=dmg,
            clears=1,
            lastTime=elapsed,
            lastMedal=medal,
            lastOrder=opts.order or "",
            bestSplits=opts.splits or {},
        }
        store[k]=cur
        isNewBest=true
    else
        delta=elapsed-(cur.bestTime or elapsed)
        cur.clears=(cur.clears or 0)+1
        cur.lastTime=elapsed
        cur.lastMedal=medal
        cur.lastOrder=opts.order or cur.lastOrder or ""
        if elapsed<(cur.bestTime or 1e18) then
            cur.bestTime=elapsed
            cur.bestSplits=opts.splits or cur.bestSplits or {}
            isNewBest=true
        end
        if (MEDAL_RANK[medal] or 0)>(MEDAL_RANK[cur.bestMedal] or 0) then
            cur.bestMedal=medal
        end
        if dmg<(cur.bestDamage or 1e18) then
            cur.bestDamage=dmg
        end
    end
    Records.save()
    return {
        key=k,
        medal=medal,
        bestTime=cur.bestTime,
        bestMedal=cur.bestMedal,
        clears=cur.clears,
        isNewBest=isNewBest,
        delta=delta,
    }
end

function Records.formatSplits(splits)
    if not splits then return "none" end
    local keys={}
    for k in pairs(splits) do keys[#keys+1]=k end
    table.sort(keys,function(a,b) return (splits[a] or 0)<(splits[b] or 0) end)
    if #keys==0 then return "none" end
    local parts={}
    for _,k in ipairs(keys) do
        parts[#parts+1]=string.format("%s@%.1fs",k,splits[k] or 0)
    end
    return table.concat(parts,",")
end

return Records
