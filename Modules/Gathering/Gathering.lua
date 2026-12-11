local _,ns=...
local Tr=ns.Tr

-- Gathering manifest: herbs, minerals and other gathered finds.
local module=ns.RegisterModule("gathering",{
    order=20,
    initOrder=10,
    section="gathering",
    savedVariables={"ForeverFieldbookGatheringDB"},
})

function module.initialize(ctx)
    if not ctx.shell then return end
    local controller=ns.InitializeGathering(ctx.shell,ctx.getBrightness)
    if not controller or not controller.journal then return controller end
    controller.journal.onDiscovery=function(entry,title,location)
        local bestiary=ctx.services.bestiary
        if not bestiary or not bestiary:GetCreatureAnnouncement() then return end
        local details=Tr(ns.GatheringKinds[entry.kind].title)
        if location then details=details.." • "..location end
        local section=ctx.shell.sections.gathering
        ctx.say("|cffffd100["..title.."]|r |cff80d0ff"..section.definition.title..":|r |cffffffff"..entry.name.."|r"
            .." |cff999999("..details..")|r")
    end
    return controller
end
