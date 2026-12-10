local _,ns=...

-- Adventurer's Annals manifest: character-local adventure history.
local module=ns.RegisterModule("annals",{
    order=40,
    initOrder=70,
    section="annals",
    savedVariables={"AzerothFieldbookAnnalsDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeAnnals then return end
    return ns.InitializeAnnals(ctx.shell,{
        bestiary=ctx.services.bestiary,
        gathering=ctx.services.gathering,
        atlas=ctx.services.atlas,
        angling=ctx.services.angling,
        merchants=ctx.services.ledger,
        treasure=ctx.services.treasure,
        lore=ctx.services.lore,
    })
end
