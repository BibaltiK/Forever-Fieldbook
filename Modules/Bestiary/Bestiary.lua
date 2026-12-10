local _,ns=...

-- Bestiary manifest. The journal itself is created by the bootstrap in
-- AzerothFieldbook.lua, which passes it to the registry through ctx.services.
-- This module publishes that handle so later journals can depend on it.
local module=ns.RegisterModule("bestiary",{
    order=10,
    initOrder=0,
    section="bestiary",
    savedVariables={"ForeverFieldbookDB"},
})

function module.initialize(ctx)
    return ctx.services.bestiary
end
