local _,ns=...

-- Treasure Journal manifest: historical container records.
local module=ns.RegisterModule("treasure",{
    order=60,
    initOrder=50,
    section="treasure",
    savedVariables={"ForeverFieldbookTreasureDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeTreasure then return end
    return ns.InitializeTreasure(ctx.shell,ctx.services.bestiary)
end
