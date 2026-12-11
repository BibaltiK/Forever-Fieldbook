local _, ns = ...
local Tr = ns.Tr
local L = ns.Lore

local function openLetter()
    local index = InboxFrame and InboxFrame.openMailID
    if not L.Integer(index, 1, L.Read(GetInboxNumItems) or 0) then return end
    local ok, _, _, sender, subject = pcall(GetInboxHeaderInfo, index)
    if not ok or not L.Public(sender) or not L.Public(subject) then return end
    local body = L.Read(GetInboxText, index)
    if type(body) == "string" and body:find("%S") then return index, subject, sender, body end
end

local function showTooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(Tr("Copy"))
    GameTooltip:AddLine(Tr("Copy this letter to Lorekeeper's Chronicle with its subject, sender, and full text."), 1, 1, 1, true)
    if button.hint then GameTooltip:AddLine(button.hint, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
end

function ns.InitializeLoreMail(journal, settings)
    local button, reply, letter

    local function enabled()
        return not ns.InitializationBlocked and (not ns.IsFieldbookSectionEnabled or ns.IsFieldbookSectionEnabled("lore"))
    end

    local function updateButton()
        local writable = letter ~= nil and not journal.readOnly
        if letter and letter.revision ~= journal.revision then
            letter.copied = journal:HasWritingText(letter.body)
            letter.revision = journal.revision
        end
        local copied = letter and letter.copied
        button:SetEnabled(writable)
        button.icon:SetDesaturated(not writable or copied == true)
        button.icon:SetAlpha(writable and not copied and 1 or 0.55)
        button:SetNormalFontObject(copied and "GameFontDisable" or "GameFontNormal")
        if journal.readOnly then button.hint = Tr("The Chronicle is read-only.")
        elseif not letter then button.hint = Tr("This mail has no readable text to copy.")
        elseif copied then button.hint = L.MAIL_DUPLICATE
        else button.hint = nil end
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(button) then showTooltip(button) end
    end

    local function copyLetter()
        if not letter or journal.readOnly or not enabled() or not OpenMailFrame:IsVisible() then return end
        local index = InboxFrame and InboxFrame.openMailID
        if not L.Public(index) or index ~= letter.index then return end
        -- Copy the body the reader displayed. A mailbox update can reuse the
        -- same inbox slot before the next native redraw.
        local entry, err = journal:CopyMail(letter.subject, letter.sender, letter.body)
        if not entry then
            local errors = UIErrorsFrame or DEFAULT_CHAT_FRAME
            if errors then errors:AddMessage(err, 1, 0.2, 0.2) end
        end
    end

    local function refresh()
        if not button then return end
        local active = enabled()
        button:SetShown(active and reply:IsShown())
        if not active or not OpenMailFrame:IsVisible() then
            letter = nil
            return
        end

        local index, subject, sender, body = openLetter()
        if not body then
            letter = nil
        elseif not letter or letter.index ~= index or letter.body ~= body or letter.subject ~= subject or letter.sender ~= sender then
            letter = {index=index, subject=subject, sender=sender, body=body}
        end
        updateButton()
        if not letter or journal.readOnly then return end
        if settings.autoRecordMail ~= true then
            letter.autoHandled = nil
        elseif not letter.autoHandled then
            letter.autoHandled = true
            if not letter.copied then copyLetter() end
        end
    end

    local function install()
        local frame = OpenMailFrame
        reply = frame and (OpenMailReplyButton or frame.ReplyButton)
        if not reply or button then return end
        button = CreateFrame("Button", "ForeverFieldbookCopyMailButton", frame, "UIPanelButtonTemplate")
        button:SetPoint("RIGHT", reply, "LEFT", 0, 0)
        button:SetSize(reply:GetWidth(), reply:GetHeight())
        button:SetText(Tr("Copy"))
        local label = button:GetFontString()
        label:ClearAllPoints()
        label:SetPoint("CENTER", button, "CENTER", 9, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(16, 16)
        button.icon:SetTexture(L.MAIL_ICON)
        button.icon:SetPoint("RIGHT", button, "CENTER", -10, 0)
        button:SetMotionScriptsWhileDisabled(true)
        button:SetScript("OnEnter", showTooltip)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        button:SetScript("OnClick", copyLetter)

        -- The stock reader updates before its first OnShow and again when a
        -- different message is selected or its delayed body arrives.
        hooksecurefunc(frame, "Update", refresh)
        frame:HookScript("OnShow", refresh)
        frame:HookScript("OnHide", function() letter = nil end)
        reply:HookScript("OnHide", function() button:Hide() end)
        reply:HookScript("OnShow", function() button:SetShown(enabled()) end)
        local previous = journal.onChange
        journal.onChange = function(...)
            if previous then previous(...) end
            if letter then updateButton() end
        end
        refresh()
    end
    if OpenMailFrame then install()
    elseif EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_MailFrame", install)
    end
    if ns.RegisterSectionVisibilityListener then ns.RegisterSectionVisibilityListener("lore", refresh) end
    return refresh
end
