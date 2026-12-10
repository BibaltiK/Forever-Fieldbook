local _,ns=...

-- Angler's Almanac manifest: personal fishing observations.
local module=ns.RegisterModule("angling",{
    order=70,
    initOrder=30,
    section="angling",
    savedVariables={"ForeverFieldbookAnglingDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeAngling then return end
    return ns.InitializeAngling(ctx.shell)
end
