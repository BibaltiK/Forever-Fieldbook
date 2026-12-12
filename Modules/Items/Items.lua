local _,ns=...

-- Item Compendium manifest: observed item drops, containers and vendor offers.
local module=ns.RegisterModule("items",{
    order=15,
    initOrder=80,
    section="items",
    savedVariables={"ForeverFieldbookItemsDB"},
})

function module.initialize(ctx)
    if not ctx.shell or not ns.InitializeItems then return end
    -- Initialised inside the Bestiary startup chain: a failure here must not
    -- stop the minimap button or the other journals' registration.
    local ok,book=pcall(ns.InitializeItems,ctx.shell)
    if ok then return book end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage(ns.Tr("|cff80d0ffFFB:|r Item Compendium could not start: ")..tostring(book))
    end
end
