local _,ns=...

-- Module registry. Every journal contributes one manifest that declares its
-- saved variables, lifecycle hooks and section metadata. The bootstrap walks
-- this registry instead of naming journals directly, so a module can be
-- removed by dropping its TOC block and manifest.
local registry={ordered={},byId={}}
ns.Modules=registry

function ns.RegisterModule(id,definition)
    assert(type(id)=="string" and id~="" and not registry.byId[id],"Duplicate or invalid Fieldbook module")
    assert(type(definition)=="table","A Fieldbook module needs a definition")
    definition.id=id
    registry.byId[id]=definition
    registry.ordered[#registry.ordered+1]=definition
    return definition
end

function ns.GetModule(id) return registry.byId[id] end

local function sorted(field)
    local list={}
    for index,module in ipairs(registry.ordered) do list[index]=module end
    table.sort(list,function(a,b)
        local ao,bo=a[field] or a.order or math.huge,b[field] or b.order or math.huge
        if ao~=bo then return ao<bo end
        return a.id<b.id
    end)
    return list
end

-- Navigation order, also the tab order used by the shell.
function ns.GetModules() return sorted("order") end

-- Dependency order: a later module may read earlier handles from the context.
function ns.GetInitializationOrder() return sorted("initOrder") end

function ns.GetModuleForSection(sectionID)
    for _,module in ipairs(registry.ordered) do
        if module.section==sectionID then return module end
    end
end

function ns.CreateModuleContext(settings)
    local ctx={settings=settings or {},services={}}
    function ctx.Service(id) return ctx.services[id] end
    return ctx
end

-- First pass: journals, tracking and settings. Each module stores the handle
-- its initializer returns; later modules read it through ctx.services[id].
function ns.InitializeModules(ctx)
    for _,module in ipairs(ns.GetInitializationOrder()) do
        if module.initialize then module.handle=module.initialize(ctx) end
        ctx.services[module.id]=module.handle
    end
    return ctx
end

-- Second pass, after the shell exists: tabs, pages and observers.
function ns.InstallModules(ctx)
    for _,module in ipairs(ns.GetModules()) do
        if module.install then module.install(ctx,module.handle) end
    end
end
