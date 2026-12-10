local _,ns=...

-- Guards for values the client may hide during restricted combat. Secret values
-- must never be formatted, compared, indexed or stored as readable text.
local S={}
ns.Secrets=S

function S.Public(value) return not (issecretvalue and issecretvalue(value)) end
function S.String(value) return S.Public(value) and type(value)=="string" and value~="" end
function S.PositiveID(value)
    return S.Public(value) and type(value)=="number" and value>0
        and value<math.huge and value==math.floor(value)
end
function S.ReadTrue(fn,...)
    if not fn then return false end
    local ok,value=pcall(fn,...)
    return ok and S.Public(value) and value==true
end
-- Never stringify secret values or error payloads, which may contain spell data.
function S.ValueState(value,kind)
    if not S.Public(value) then return "SECRET" end
    if value==nil then return "MISSING" end
    if kind=="id" then return S.PositiveID(value) and "READABLE" or "INVALID" end
    return S.String(value) and "READABLE" or "INVALID"
end
function S.Table(value)
    return S.Public(value) and type(value)=="table" and not (issecrettable and issecrettable(value))
end
