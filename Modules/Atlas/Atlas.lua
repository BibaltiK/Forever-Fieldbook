local _,ns=...

-- Traveller's Atlas manifest: deliberate geographical records and routes.
local module=ns.RegisterModule("atlas",{
    order=30,
    initOrder=20,
    section="atlas",
    savedVariables={"AzerothFieldbookAtlasDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeAtlas then return end
    return ns.InitializeAtlas(ctx.shell,ctx.services.bestiary)
end
