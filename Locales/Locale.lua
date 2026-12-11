local _, ns = ...

-- Text lookup. The English source string is the key, so English is always the
-- fallback: a missing translation simply shows the text as written in the code.
-- Catalogs register only translations; the language is resolved once per login
-- from the account choice, or from the client locale when set to automatic.
local Locale = {}
ns.Locale = Locale
ns.Tr = function(key, ...)
    if type(key) ~= "string" then return tostring(key) end
    local catalog = Locale.catalogs[Locale:Loaded()]
    local text = catalog and catalog[key] or key
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then return formatted end
    end
    return text
end

Locale.catalogs = {}
Locale.supported = { enUS = true, deDE = true }
local loaded

local function clientLocale()
    local ok, locale = pcall(GetLocale)
    return ok and type(locale) == "string" and locale or "enUS"
end

local function mapClient(locale)
    if locale == "enGB" then return "enUS" end
    return Locale.supported[locale] and locale or "enUS"
end

function Locale:Register(code, entries)
    assert(self.supported[code], "Unsupported Fieldbook locale")
    local catalog = self.catalogs[code] or {}
    self.catalogs[code] = catalog
    for key, text in pairs(entries) do catalog[key] = text end
end

-- Account choice: nil or "auto" follows the client; otherwise a supported code.
function Locale:Choice()
    local choice = type(ForeverFieldbookAccountDB) == "table" and ForeverFieldbookAccountDB.language
    return self.supported[choice] and choice or "auto"
end

function Locale:Selected()
    local choice = self:Choice()
    if choice ~= "auto" then return choice end
    return mapClient(clientLocale())
end

function Locale:Loaded()
    if not loaded then loaded = self:Selected() end
    return loaded
end

-- Event text is saved in the language active when it is written. The formatted
-- sentence is returned for storage; the template and values are kept beside it
-- only for reference. A value {tr="key", text="English"} is translated here, with
-- an optional n for plural forms.
function ns.EventText(template, ...)
    local count = select("#", ...)
    local args, values = { n = count }, {}
    for index = 1, count do
        local value = select(index, ...)
        args[index] = value
        if type(value) == "table" then
            if type(value.tr) == "string" then
                value = value.n ~= nil and ns.Tr(value.tr, value.n) or ns.Tr(value.tr)
            else
                value = value.text
            end
        end
        values[index] = value
    end
    return ns.Tr(template, unpack(values, 1, count)), { template = template, args = args }
end

function ns.TrEvent(entry)
    if type(entry) ~= "table" then return tostring(entry) end
    return entry.message
end

function Locale:NeedsReload()
    return self:Selected() ~= self:Loaded()
end

function Locale:Set(choice)
    if ns.InitializationBlocked then return end
    if choice ~= "auto" and not self.supported[choice] then return end
    if type(ForeverFieldbookAccountDB) ~= "table" then ForeverFieldbookAccountDB = {} end
    ForeverFieldbookAccountDB.language = choice ~= "auto" and choice or nil
end
