local _,ns=...

-- Character identity shared by reports, sharing and the player-name cache.
-- These helpers never touch a saved store or a journal namespace.
local U=ns.Util
local I={}
ns.Identity=I
I.Public=U.Public
I.Text=U.ReportText
I.Integer=U.Integer

function I.Character(value)
    if not I.Text(value,100) then return end
    -- Forever names are realm-free. Keep every surname component; hyphens
    -- and apostrophes belong to the name, never to an inferred realm suffix.
    local name=value:gsub("^ +",""):gsub(" +$",""):gsub(" +"," ")
    if name:find("[^%a\128-\255 '%-]") or not name:match("^[%a\128-\255]")
        or not name:match("[%a\128-\255]$") or name:find("[ '%-][ '%-]") then return end
    return name
end
function I.SameCharacter(a,b)
    a,b=I.Character(a),I.Character(b)
    return a~=nil and b~=nil and a:lower()==b:lower()
end
function I.UnitCharacter(unit)
    -- Forever returns a first name and surname. Keep both for whisper routing
    -- and for matching the player behind a portrait or report.
    local getName=UnitNameUnmodified or UnitName
    if type(getName)~="function" then return end
    local ok,first,surname=pcall(getName,unit)
    if not ok or not I.Character(first) or not U.Public(surname) then return end
    if surname~=nil and surname~="" and not I.Character(surname) then return end
    if NameUtil and type(NameUtil.GetFullNameWithoutRealm)=="function" then
        local joined,name=pcall(NameUtil.GetFullNameWithoutRealm,first,surname)
        if joined then return I.Character(name) end
    elseif surname==nil or surname=="" then
        return I.Character(first)
    end
end
