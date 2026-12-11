local _,ns=...

-- Generic validators and small helpers shared by every journal. Journal
-- namespaces re-export these helpers so existing A.Text/A.Safe call sites keep
-- working while the implementations live in one place.
local U={}
ns.Util=U

function U.Public(value) return not (issecretvalue and issecretvalue(value)) end
function U.Number(value,low,high)
    return U.Public(value) and type(value)=="number" and value>=low and value<=high
end
function U.Integer(value,low,high) return U.Number(value,low,high) and value==math.floor(value) end
-- Journal-side text: multi-line notes are allowed, but pipes (markup) and
-- non-newline control bytes are not. `empty` permits whitespace-only values.
function U.Text(value,max,empty)
    return U.Public(value) and type(value)=="string" and #value<=max and (empty or value:find("%S")~=nil)
        and not value:find("[|%z\1-\8\11\12\14-\31\127]")
end
-- Wire-side text: reports and character names are single-line plain text.
function U.ReportText(value,limit)
    return U.Public(value) and type(value)=="string" and #value>0 and #value<=limit
        and not value:find("[%c|]") and value:match("%S")~=nil
end
function U.Safe(value)
    if not U.Public(value) or type(value)~="string" then return ns.Tr("Unavailable") end
    -- gsub also returns a replacement count. Never forward that as an extra
    -- argument to UI methods when Safe is the final argument in a call.
    local cleaned=value:gsub("|","¦"):gsub("[%z\1-\8\11\12\14-\31\127]","")
    return cleaned
end
function U.AutomaticLabel(name,automatic)
    return U.Safe(name)..(automatic and " |cff80d0ff[A]|r" or "")
end
function U.Read(fn,...)
    if type(fn)~="function" then return end
    local ok,value=pcall(fn,...);if ok and U.Public(value) then return value end
end
function U.Copy(value)
    if type(value)~="table" then return value end
    local copy={};for key,item in pairs(value) do copy[key]=U.Copy(item) end;return copy
end
function U.Count(value) local count=0;for _ in pairs(value) do count=count+1 end;return count end
function U.Array(value,max,checkpoint)
    if not U.Public(value) or type(value)~="table" or getmetatable(value) then return false end
    local count=0
    for key in pairs(value) do
        if checkpoint then checkpoint() end
        if not U.Integer(key,1,max) then return false end
        count=count+1
    end
    -- Lua 5.1's length operator is undefined for lists with holes. Check every
    -- index so normalization cannot silently truncate a route or report.
    for index=1,count do
        if checkpoint then checkpoint() end
        if value[index]==nil then return false end
    end
    return true
end
function U.Now() local value=U.Read(time);return U.Integer(value,0,9999999999) and value or 0 end
function U.Position(p)
    return type(p)=="table" and U.Integer(p.mapID,1,2147483647)
        and U.Integer(p.x,0,10000) and U.Integer(p.y,0,10000)
end
