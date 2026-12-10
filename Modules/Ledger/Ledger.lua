local _,ns=...

-- Merchant's Ledger manifest: contacts and their offerings. The section keeps
-- its established "merchants" id so saved tab visibility stays compatible.
local module=ns.RegisterModule("ledger",{
    order=50,
    initOrder=40,
    section="merchants",
    savedVariables={"ForeverFieldbookLedgerDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeLedger then return end
    return ns.InitializeLedger(ctx.shell,ctx.services.bestiary)
end
