local _, ns = ...
local S={};ns.LoreSettings=S
local defaults={autoArchiveLore=true,loreOnlyOpenedPages=true,autoRecordMail=false}
function S.Initialize(db)
    if type(db)~="table" then return end
    S.db=db
    for key,default in pairs(defaults) do if db[key]==nil then db[key]=default end end
end
function S.Get(key)
    if defaults[key]==nil then return end
    local value=S.db and S.db[key]
    if type(value)=='boolean' then return value end
    return defaults[key]
end
function S.Set(key,value)
    if defaults[key]==nil or not S.db then return end
    S.db[key]=value==true
    if key=='autoRecordMail' then
        if S.refreshMail then S.refreshMail() end
    elseif S.tracking then S.tracking:OptionsChanged() end
end
