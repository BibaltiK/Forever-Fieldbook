local _,ns=...

-- Lorekeeper's Chronicle manifest: writings, landmarks, people and mysteries.
local module=ns.RegisterModule("lore",{
    order=80,
    initOrder=60,
    section="lore",
    savedVariables={"AzerothFieldbookLoreDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeLore then return end
    return ns.InitializeLore(ctx.shell,ctx.db,{
        bestiary=ctx.services.bestiary,
        gathering=ctx.services.gathering,
        atlas=ctx.services.atlas,
        angling=ctx.services.angling,
        merchants=ctx.services.ledger,
        treasure=ctx.services.treasure,
    })
end
