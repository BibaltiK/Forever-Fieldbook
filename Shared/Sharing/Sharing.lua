local addonName, ns = ...
local Tr = ns.Tr
local schema = ns.SharingReport
local PREFIX, DAY, OFFER_SECONDS = "AFBShare", 86400, 180
local PREFLIGHT_SECONDS = 20
-- Protocol 4 adds the recipient's basic-information cost to acceptance replies.
-- Schema 1 keeps paid retries intact; schema 2 carries free, locked Beast Lore.
local PROTOCOL = "4"
local MAX_INCOMING, MAX_RECEIPTS, CHUNK = 3, 512, 180
local COMPARE_RATE, MIN_INTERVAL = 800, 0.1
local MAX_CONTACTS, MAX_RECENT, MAX_HISTORY = 50, 20, 100
-- Optional bounded decline reasons. Empty replies from older builds still work;
-- never display arbitrary peer-supplied text as an error message.
local rejectionReasons = {
    declined=Tr("The recipient declined the offer."),
    blocked=Tr("The recipient is not accepting incoming offers."),
    busy=Tr("The recipient's incoming queue is full (three reports). Decline pending reports or wait for them to expire."),
    chunks=Tr("The recipient received incomplete or inconsistent report chunks."),
    malformed=Tr("The recipient could not decode or validate the report data."),
    transaction=Tr("The report's transaction ID did not match the offer."),
    recipient=Tr("The report's recipient name did not match the recipient's name reported by the game."),
    future=Tr("The report timestamp is over five minutes ahead of the recipient's clock. Check both computers' date and time."),
    expired=Tr("The report timestamp is over 24 hours old according to the recipient's clock. Check both computers' date and time."),
    identity=Tr("The recipient has an inconsistent creature ID in their journal."),
    basic_full=Tr("The recipient already holds sixteen basic reports for this creature."),
    rumours_full=Tr("The recipient's rumour storage for this creature is full."),
    creatures_full=Tr("The recipient's shared creature storage is full."),
    preview=Tr("The recipient could not validate this report for preview."),
}
local previewReasons = {
    [Tr("Creature identity mismatch.")]="identity",
    [Tr("This creature already holds sixteen basic reports.")]="basic_full",
    [Tr("This creature's rumour storage is full.")]="rumours_full",
    [Tr("Shared creature storage is full.")]="creatures_full",
}
local function size(t) local n=0; for _ in pairs(t) do n=n+1 end; return n end
local function key(sender,id) return sender:lower() .. "/" .. id end
local function committed(tx) return tx and tx.spent==true end
local function active(tx) return tx and (tx.stage=="preflight" or tx.stage=="offering" or tx.stage=="committed" or tx.stage=="unknown") end
local function validVersion(value)
    if not schema.Text(value,32) then return false end
    if type(value)~="string" or #value>32 then return false end
    local tail=value:match("^%d+%.%d+%.%d+(.*)$")
    if tail==nil then return false end
    if tail=="" then return true end
    local pre,build=tail:match("^%-([^+]+)%+(.+)$")
    if not pre then pre=tail:match("^%-(.+)$") end
    if not pre then build=tail:match("^%+(.+)$") end
    local function identifiers(s)
        return s and s:match("^[%w%-%.]+$") and not s:find("..",1,true)
            and s:sub(1,1)~="." and s:sub(-1)~="."
    end
    return (pre~=nil or build~=nil) and (not pre or identifiers(pre)) and (not build or identifiers(build))
end

-- Environment injection keeps protocol/accounting tests independent of WoW.
function ns.CreateSharing(journal, env)
    local engine={ PREFIX=PREFIX }
    local function incomingBlocked()
        return journal:GetBlockIncomingOffers() or ns.IsFieldbookSectionEnabled and not ns.IsFieldbookSectionEnabled("bestiary")
    end
    journal.sharing=engine
    local store=journal:GetSharingStorage()
    local queue, changed, imported, costAdjusted = {}, nil, nil, nil
    local clock=env.clock or env.now
    local preflightDeadline
    local nextSend, nextHello, helloWindow, helloCount = 0, {}, 0, 0
    local receiveWindow, receiveCount = 0, 0
    local lastPrune
    local function notify(reason) if changed then changed(reason) end end
    local function directory()
        store.contacts=store.contacts or {}
        store.recentRecipients=store.recentRecipients or {}
        store.sentHistory=store.sentHistory or {}
        return store.contacts,store.recentRecipients,store.sentHistory
    end
    local function rememberRecipient(name)
        name=schema.Character(name)
        if not name then return end
        local _,recent=directory()
        for i=#recent,1,-1 do
            if schema.SameCharacter(recent[i],name) then table.remove(recent,i) end
        end
        table.insert(recent,1,name)
        while #recent>MAX_RECENT do table.remove(recent) end
    end
    local function rememberReport(tx,stage)
        local value=schema.Decode(tx.payload)
        if not value then return end
        local _,_,history=directory()
        local row
        for _,item in ipairs(history) do if item.id==tx.id then row=item;break end end
        if not row then
            row={id=tx.id,recipient=tx.recipient,creatureID=value.creatureID,name=value.name,
                created=tx.created,rumours=#value.rumours,beastLore=value.beastLore~=nil}
            table.insert(history,1,row)
            while #history>MAX_HISTORY do table.remove(history) end
        end
        row.stage,row.updated,row.spent,row.knowledge=stage,env.now(),tx.spent==true,tx.spent and tx.cost or 0
    end
    local function purge(id,target)
        for i=#queue,1,-1 do
            if queue[i].id==id and schema.SameCharacter(queue[i].target,target) then table.remove(queue,i) end
        end
    end
    local function packetSession(kind,id,peer,body)
        local s=engine.comparison and engine.comparison:FastSession(peer)
        if not s or not id then return end
        if kind=="B" then
            if id==s.id then return s end
        elseif s.stage=="exchanging" then
            if kind=="J" then
                if body:match("^([%d%-]+)~")==s.id then return s end
            elseif kind~="H" then
                local tx=store.outgoing
                if id==s.inID or (tx and id==tx.id and tx.comparison==s.id) then return s end
            end
        end
    end
    local function send(kind,id,target,body,version)
        local text=(version or PROTOCOL) .. "~" .. kind .. "~" .. id .. (body and ("~" .. body) or "")
        if #queue>=64 or #text>240 then return false end
        -- A full Lore report can occupy 46 send slots. Let replies for the
        -- opposite direction meet their deadlines while those chunks drain.
        local at=#queue+1
        if kind~="O" then
            for i,packet in ipairs(queue) do
                if packet.kind=="O" then at=i;break end
            end
        end
        table.insert(queue,at,{kind=kind,text=text,id=id,target=target,attempts=0,session=packetSession(kind,id,target,body)})
        return true
    end
    local function newID(suffix)
        store.sequence=store.sequence+1
        return env.now().."-"..store.sequence.."-"..(env.nonce and env.nonce() or math.random(100000,999999))..(suffix or "")
    end
    local function reject(id,sender,reason,detail)
        send("D",id,sender,reason)
        local message, template = ns.EventText("Incoming report from %s: %s",sender,{tr=rejectionReasons[reason],text=rejectionReasons[reason]})
        if detail then
            message, template = ns.EventText("Incoming report from %s: %s %s",sender,{tr=rejectionReasons[reason],text=rejectionReasons[reason]},detail)
        end
        journal:RecordEvent(message,{kind="sharing_rejection",reason=reason,transaction=id},template)
    end
    local function recordTransfer(direction,stage,peer,value,message,cost)
        if not value then return end
        local rumours=#value.rumours
        local labels={offered=direction=="sent" and "Offer sent" or "Offer received",expired="Offer expired",accepted="Offer accepted",complete="Delivery confirmed",received="Report received",
            cancelled="Offer cancelled",declined="Offer declined",failed="Transfer failed",unresolved="Delivery unresolved",
            ["delivery unknown"]="Delivery uncertain",unknown="Delivery uncertain",retrying="Retry started"}
        local label=labels[stage] or stage
        local rumourKey=rumours==1 and "%d rumour" or "%d rumours"
        local template=direction=="sent" and "Sharing: %s • To %s: %s (%s). %s" or "Sharing: %s • From %s: %s (%s). %s"
        local message,recorded=ns.EventText(template,{tr=label,text=label},peer,value.name,
            {tr=rumourKey,n=rumours,text=string.format(rumourKey,rumours)},message)
        journal:RecordEvent(message,
            {kind="sharing_transfer",direction=direction,stage=stage,transaction=value.transaction,
                creatureID=value.creatureID,creatureName=value.name,peer=peer,rumours=rumours,knowledge=cost},recorded)
    end
    local function recordOutgoing(tx,stage,message)
        rememberReport(tx,stage)
        if stage=="offered" then rememberRecipient(tx.recipient) end
        recordTransfer("sent",stage,tx.recipient,schema.Decode(tx.payload),message,tx.spent and tx.cost or 0)
    end
    local function finish(tx,stage,message)
        purge(tx.id,tx.recipient)
        if not tx.spent then journal:ReleaseShare(tx.id) end
        preflightDeadline=nil
        tx.stage,tx.message=stage,message
        recordOutgoing(tx,stage,message)
        notify()
    end
    local function expirePreflight()
        local tx=store.outgoing
        if tx and tx.stage=="preflight" and preflightDeadline and clock()>=preflightDeadline then
            finish(tx,"failed",string.format(Tr("No response from %s after %d seconds. Forever Fieldbook may be missing or disabled, or the player may be offline, restricted or lagging. No knowledge spent. Check their name and try again."),tx.recipient,PREFLIGHT_SECONDS))
        end
    end
    local function unknown(tx,message)
        purge(tx.id,tx.recipient)
        local wasUnknown=tx.stage=="unknown"
        tx.stage,tx.message="unknown",string.format(Tr("%s Knowledge remains spent; retry this transaction."),message)
        if not wasUnknown then recordOutgoing(tx,"delivery unknown",tx.message) end
        notify()
    end
    local function incompatible(tx,version)
        local message=validVersion(version)
            and string.format(Tr("Version mismatch: you have %s; %s has %s. Both players need the same addon version."),env.addonVersion,tx.recipient,version)
            or Tr("Receiver cannot confirm a compatible addon version. Both players need the same updated build.")
        if tx.spent then unknown(tx,message) else finish(tx,"failed",string.format(Tr("%s No knowledge spent."),message)) end
        send("X",tx.id,tx.recipient)
    end
    local function prune()
        local now=env.now()
        if now==lastPrune then return end
        lastPrune=now
        for k,receipt in pairs(store.receipts) do
            if now-receipt.received>2*DAY then store.receipts[k]=nil end
        end
        for k,item in pairs(store.incoming) do
            if now>item.expires then
                recordTransfer("received","expired",item.sender,item.report,Tr("Offer expired before import; no knowledge earned or spent."),0)
                store.incoming[k]=nil
                purge(item.id,item.sender)
                notify()
            end
        end
    end
    local function fresh(value)
        return value.created<=env.now()+300 and env.now()-value.created<=DAY
    end
    local function offer(tx)
        purge(tx.id,tx.recipient)
        if not tx.spent then tx.stage="offering"; preflightDeadline=nil end
        tx.deadline=env.now()+OFFER_SECONDS
        tx.message=string.format(Tr("Waiting for %s to accept or decline."),tx.recipient)
        -- Keep the original report in SavedVariables for history and paid retries.
        local payload=tx.payload
        local encoding=tx.comparison and not tx.spent and engine.comparison and engine.comparison:ReportEncoding(tx.comparison,tx.recipient)
        if encoding then payload=ns.ComparisonCodec.Pack(encoding,payload,CHUNK) end
        local count=math.ceil(#payload/CHUNK)
        for i=1,count do
            if not send("O",tx.id,tx.recipient,i .. "~" .. count .. "~" .. payload:sub((i-1)*CHUNK+1,i*CHUNK)) then
                if tx.spent then unknown(tx,Tr("Send queue full.")) else finish(tx,"failed",Tr("Send queue full; no knowledge spent.")) end
                return
            end
        end
        rememberReport(tx,tx.spent and "retrying" or "offering")
        notify()
    end
    local function commit(tx,basicCost)
        local firstCommit=not tx.spent
        local adjusted=false
        if not tx.spent then
            local ok,cost=journal:CommitShare(tx.id,basicCost==0,tx.basicDiscount)
            if not ok then finish(tx,"failed",Tr("Reservation missing; nothing sent for import.")); return end
            tx.cost,tx.basicCost=cost,basicCost
            tx.basicInfoWaived=basicCost==0 and not (schema.Decode(tx.payload) or {}).beastLore
            adjusted=tx.basicInfoWaived
            tx.spent=true
        end
        purge(tx.id,tx.recipient)
        tx.stage,tx.deadline="committed",env.now()+60
        tx.message=string.format(Tr("Accepted. %s knowledge spent; awaiting import acknowledgement."),tx.cost)
        if firstCommit then
            recordOutgoing(tx,"accepted",tx.basicInfoWaived and string.format(Tr("%s Known basic information was free."),tx.message) or tx.message)
        end
        send("C",tx.id,tx.recipient)
        notify()
        if adjusted and costAdjusted then costAdjusted(tx) end
    end
    -- An uncommitted offer cannot import. Reload safely cancels its reservation.
    -- A committed decision remains paid and uncertain until receipt is reconciled.
    if active(store.outgoing) then
        if committed(store.outgoing) then
            store.outgoing.stage="unknown"
            store.outgoing.message=Tr("Reload interrupted delivery. Knowledge remains spent; retry this transaction.")
        else
            journal:ReleaseShare(store.outgoing.id)
            store.outgoing.stage="cancelled"
            store.outgoing.message=Tr("Reload cancelled the uncommitted offer; no knowledge spent.")
        end
        recordOutgoing(store.outgoing,store.outgoing.stage,store.outgoing.message)
    end
    for k,item in pairs(store.incoming) do
        if item.state~="accepted" then store.incoming[k]=nil end
    end
    prune()
    -- Retain the last pre-update transaction too, without replaying Event log
    -- entries (the Event log survives a deliberate Bestiary reset).
    if store.outgoing then
        rememberReport(store.outgoing,store.outgoing.stage)
        rememberRecipient(store.outgoing.recipient)
    end
    function engine:SetChangedCallback(callback) changed=callback end
    function engine:SetImportedCallback(callback) imported=callback end
    function engine:SetCostAdjustedCallback(callback) costAdjusted=callback end
    function engine:GetOutgoing() return store.outgoing end
    function engine:GetPreflightSecondsRemaining()
        if store.outgoing and store.outgoing.stage=="preflight" and preflightDeadline then
            return math.max(0,math.ceil(preflightDeadline-clock()))
        end
    end
    function engine:HasActiveOutgoing() return active(store.outgoing)==true end
    function engine:Available()
        if env.ready~=true then return false,env.error end
        if not validVersion(env.addonVersion) then return false,Tr("The installed addon version is unavailable; sharing cannot check compatibility.") end
        return true
    end
    function engine:Blocked() return env.blocked() end
    function engine:ValidateRecipient(recipient)
        recipient=schema.Character(recipient)
        if not recipient then return nil,Tr("Enter another character's full name, including their surname if they have one.") end
        if schema.SameCharacter(recipient,env.character) then return nil,Tr("You cannot send an offer to yourself.") end
        return recipient
    end
    function engine:GetSavedRecipients()
        local contacts=directory()
        local result={}
        for _,name in pairs(contacts) do result[#result+1]=name end
        table.sort(result,function(a,b) return a:lower()<b:lower() end)
        return result
    end
    function engine:IsSavedRecipient(name)
        name=schema.Character(name)
        local contacts=directory()
        return name~=nil and contacts[name:lower()]~=nil
    end
    function engine:SaveRecipient(name)
        local err
        name,err=self:ValidateRecipient(name)
        if not name then return nil,err end
        local contacts=directory()
        if not contacts[name:lower()] and size(contacts)>=MAX_CONTACTS then
            return nil,Tr("Your address book is full (50 names). Remove a name before saving another.")
        end
        contacts[name:lower()]=name
        notify()
        return true
    end
    function engine:RemoveRecipient(name)
        name=schema.Character(name)
        if not name then return false end
        local contacts=directory()
        contacts[name:lower()]=nil
        notify()
        return true
    end
    function engine:GetRecentRecipients()
        local _,recent=directory()
        local result={}
        for i,name in ipairs(recent) do result[i]=name end
        return result
    end
    function engine:GetSentHistory()
        local _,_,history=directory()
        local result={}
        for i,item in ipairs(history) do
            local copy={};for k,v in pairs(item) do copy[k]=v end
            result[i]=copy
        end
        return result
    end
    function engine:GetIncoming()
        local list={}
        for _,item in pairs(store.incoming) do
            if item.state=="pending" or item.state=="accepted" then list[#list+1]=item end
        end
        table.sort(list,function(a,b) return a.id<b.id end)
        return list
    end
    function engine:Start(captured, recipient, claims, batch)
        local ready,err=self:Available()
        if not ready then return nil,err or Tr("Addon messaging is unavailable.") end
        local blocked,reason=env.blocked()
        if blocked then return nil,reason or Tr("Share outside combat and messaging restrictions.") end
        if active(store.outgoing) then return nil,Tr("An outgoing report is already active. Use its status, Cancel or Retry.") end
        local session=self.comparison and self.comparison.session
        if not batch and session and session.stage=="exchanging" then return nil,Tr("A Bestiary exchange is in progress.") end
        recipient,err=self:ValidateRecipient(recipient)
        if not recipient then return nil,err end
        if type(captured)~="table" then return nil,Tr("Select a creature first.") end
        local value={}
        for k,v in pairs(captured) do value[k]=v end
        local id=newID(batch and (batch.host and "1" or "2"))
        value.transaction,value.created,value.recipient=id,env.now(),recipient
        value.rumours=claims or {}
        local payload,err=schema.Encode(value)
        if not payload then return nil,err end
        local multiplier=journal:GetKnowledgeMultiplier(value.creatureID)
        local cost=value.beastLore and 0 or schema.Cost(value.rumours,multiplier)
        if not journal:ReserveShare(id,cost) then return nil,Tr("Insufficient available knowledge.") end
        local tx={id=id,recipient=recipient,payload=payload,cost=cost,basicCost=value.beastLore and 0 or 1,
            comparison=batch and batch.id,costLimit=batch and batch.limit,
            basicDiscount=value.beastLore and 0 or cost-schema.Cost(value.rumours,multiplier,0),created=env.now(),
            stage="preflight",deadline=env.now()+PREFLIGHT_SECONDS,retries=0,
            message=string.format(Tr("Checking recipient compatibility (up to %d seconds); knowledge reserved."),PREFLIGHT_SECONDS)}
        store.outgoing=tx
        recordOutgoing(tx,"offered",string.format(Tr("%s knowledge reserved pending acceptance."),cost))
        preflightDeadline=clock()+PREFLIGHT_SECONDS
        local hello=batch and (batch.id.."~"..env.addonVersion) or env.addonVersion
        if not send(batch and "J" or "H",id,recipient,hello) then finish(tx,"failed",Tr("Send queue full; no knowledge spent.")); return nil,tx.message end
        notify()
        return tx
    end
    function engine:Cancel()
        local tx=store.outgoing
        if not active(tx) or tx.spent then return false end
        finish(tx,"cancelled",Tr("Cancelled; no knowledge spent."))
        send("X",tx.id,tx.recipient)
        return true
    end
    function engine:CanRetry()
        local tx=store.outgoing
        return tx and tx.stage=="unknown" and tx.spent and tx.retries<3 and env.now()-tx.created<=DAY
    end
    function engine:Retry()
        local ready,err=self:Available()
        if not ready then return nil,err or Tr("Addon messaging is unavailable.") end
        if env.blocked() then return nil,Tr("Retry outside combat and messaging restrictions.") end
        if not self:CanRetry() then return nil,Tr("Retry limit reached (three attempts within 24 hours). Delivery remains unknown.") end
        local tx=store.outgoing
        tx.retries=tx.retries+1
        tx.stage,tx.deadline="committed",env.now()+60
        tx.message=string.format(Tr("Reconciling the same paid report (attempt %s/3)."),tx.retries)
        recordOutgoing(tx,"retrying",string.format(Tr("%s No additional knowledge spent."),tx.message))
        purge(tx.id,tx.recipient)
        -- Re-check installed versions before reconciling a saved receipt or
        -- consent; either player may have updated since the original offer.
        send("H",tx.id,tx.recipient,env.addonVersion)
        notify()
        return true
    end
    function engine:CloseUnknown()
        local tx=store.outgoing
        if not tx or tx.stage~="unknown" or self:CanRetry() then return false end
        finish(tx,"unresolved",Tr("Delivery unresolved; knowledge remains spent. No further retries for this report."))
        return true
    end
    function engine:Accept(item)
        local ready,err=self:Available()
        if not ready then return nil,err or Tr("Addon messaging is unavailable.") end
        if incomingBlocked() then return nil,Tr("Incoming offers are unavailable while blocked in Options or the Bestiary is hidden.") end
        if env.blocked() then return nil,Tr("Accept outside combat and messaging restrictions.") end
        if not item or store.incoming[key(item.sender,item.id)]~=item or item.state~="pending" then return false end
        if item.addonVersion~=env.addonVersion then return nil,Tr("The sender's addon version must match yours before accepting.") end
        if env.now()>item.expires or not fresh(item.report) then return nil,Tr("This offer expired.") end
        prune()
        if size(store.receipts)>=MAX_RECEIPTS then return nil,Tr("Receipt storage full; try after older receipts expire.") end
        local preview,err=journal:PreviewReport(item.report,item.sender)
        if not preview then return nil,err end
        -- Freeze the quote with consent so retries/reloads cannot change it.
        item.basicCost=not item.report.beastLore and preview.newBasic and 1 or 0
        item.state,item.expires="accepted",item.report.created+DAY
        recordTransfer("received","accepted",item.sender,item.report,Tr("Waiting for the sender's transfer. Receiving is free."),0)
        send("A",item.id,item.sender,tostring(item.basicCost))
        notify()
        return true
    end
    function engine:Decline(item)
        if not item or store.incoming[key(item.sender,item.id)]~=item or item.state~="pending" then return false end
        store.incoming[key(item.sender,item.id)]=nil
        purge(item.id,item.sender)
        reject(item.id,item.sender,"declined")
        notify()
        return true
    end
    function engine:ClearComparisonOffers(sessionID,peer)
        for k,item in pairs(store.incoming) do
            if item.comparison==sessionID and schema.SameCharacter(item.sender,peer) and item.state~="accepted" then
                store.incoming[k]=nil
                purge(item.id,item.sender)
                reject(item.id,item.sender,"declined")
            end
        end
    end
    function engine:ApplyIncomingOfferSetting()
        if not incomingBlocked() then return end
        if self.comparison then self.comparison:Close("blocked") end
        for k,item in pairs(store.incoming) do
            -- Accepted reports may already have cost the sender points. Allow
            -- their commit/receipt exchange to finish, including paid retries.
            if item.state~="accepted" then
                store.incoming[k]=nil
                purge(item.id,item.sender)
                reject(item.id,item.sender,"blocked")
            end
        end
        notify()
    end
    if ns.RegisterSectionVisibilityListener then
        ns.RegisterSectionVisibilityListener("bestiary",function() engine:ApplyIncomingOfferSetting() end)
    end
    function engine:Receive(prefix,message,channel,sender)
        if not schema.Public(prefix) or not schema.Public(channel) or not schema.Public(sender)
            or not schema.Public(message) then return end
        if not self:Available() or prefix~=PREFIX or channel~="WHISPER" or env.blocked() or not schema.Text(message,240) then return end
        sender=schema.Character(sender)
        if not sender or schema.SameCharacter(sender,env.character) then return end
        local now=env.now()
        local version,kind,id,body=message:match("^(%d+)~([A-Z])~([%d%-]+)~?(.*)$")
        local fast=version==PROTOCOL and packetSession(kind,id,sender,body)
        local elapsed=clock()
        if fast then
            -- A consenting peer can send ten small replies/sec. Keep that traffic
            -- in its own bounded minute window, clear of unrelated whispers.
            if not fast.receiveWindow or elapsed-fast.receiveWindow>=60 then fast.receiveWindow,fast.receiveCount=elapsed,0 end
            fast.receiveCount=fast.receiveCount+1
            if fast.receiveCount>640 then return end
        else
            if elapsed-receiveWindow>=60 then receiveWindow,receiveCount=elapsed,0 end
            receiveCount=receiveCount+1
            if receiveCount>180 then return end
        end
        if not version or #version>2 or not schema.Transaction(id) then return end
        if kind=="B" then
            if self.comparison and version==PROTOCOL then self.comparison:Receive(id,sender,body) end
            return
        end
        if kind=="D" then
            if body~="" and not rejectionReasons[body] then return end
        elseif kind=="A" then
            if body~="0" and body~="1" then return end
        elseif kind~="O" and kind~="H" and kind~="J" and kind~="R" and kind~="I" and body~="" then return end
        -- A reply arriving after the deadline cannot revive an expired offer,
        -- even if it arrives before the next periodic update.
        expirePreflight()
        prune()
        local k=key(sender,id)
        local item,receipt,tx=store.incoming[k],store.receipts[k],store.outgoing
        local expected=active(tx) and tx.id==id and schema.SameCharacter(sender,tx.recipient)
        if kind=="H" or kind=="J" then
            local sessionID
            if kind=="J" then
                sessionID,body=body:match("^([%d%-]+)~(.+)$")
                if version~=PROTOCOL or body~=env.addonVersion or not self.comparison or incomingBlocked()
                    or not self.comparison:BindOffer(sessionID,sender,id) then return end
            elseif not item then
                if now-helloWindow>=60 then helloWindow,helloCount=now,0; nextHello={} end
                if helloCount>=8 or now<(nextHello[sender:lower()] or 0) then return end
                helloCount=helloCount+1; nextHello[sender:lower()]=now+15
            end
            if version~=PROTOCOL then send("I",id,sender,nil,version); return end
            if not validVersion(body) or body~=env.addonVersion then send("I",id,sender,env.addonVersion); return end
            if receipt then send("K",id,sender); return end
            if incomingBlocked() and not (item and item.state=="accepted") then
                if item then self:ApplyIncomingOfferSetting() else reject(id,sender,"blocked") end
                return
            end
            if item then
                item.addonVersion=body
                send(item.state=="accepted" and "A" or "R",id,sender,
                    item.state=="accepted" and tostring(item.basicCost or 1) or env.addonVersion)
                return
            end
            if size(store.incoming)>=MAX_INCOMING then reject(id,sender,"busy"); return end
            store.incoming[k]={id=id,sender=sender,addonVersion=body,comparison=sessionID,state="receiving",expires=now+OFFER_SECONDS,chunks={}}
            send("R",id,sender,env.addonVersion)
            return
        end
        -- Older peers return their own protocol in the incompatibility reply.
        -- Recognize that reply only from the expected recipient/transaction.
        if kind=="I" and expected then
            incompatible(tx,body)
            return
        end
        if version~=PROTOCOL then return end
        if kind=="R" and expected and (tx.stage=="preflight" or (tx.spent and tx.stage=="committed")) then
            if not validVersion(body) or body~=env.addonVersion then incompatible(tx,body); return end
            offer(tx)
        elseif kind=="O" and item and (item.state=="receiving") then
            if incomingBlocked() then self:ApplyIncomingOfferSetting(); return end
            local index,total,data=body:match("^(%d+)~(%d+)~(.*)$")
            index,total=tonumber(index),tonumber(total)
            if not schema.Integer(total,1,46) or not schema.Integer(index,1,total)
                or #data<1 or #data>CHUNK or (index<total and #data~=CHUNK)
                or (item.total and item.total~=total) or (item.chunks[index] and item.chunks[index]~=data) then
                store.incoming[k]=nil; reject(id,sender,"chunks"); return
            end
            item.total=total; item.chunks[index]=data
            if size(item.chunks)~=total then return end
            local payload=table.concat(item.chunks)
            if payload:sub(1,1)=="Z" then
                local encoding=self.comparison and self.comparison:ReportEncoding(item.comparison,sender)
                payload=encoding and ns.ComparisonCodec.Unpack(encoding,payload,schema.MAX_LORE_BYTES) or nil
            end
            local value,decodeError=schema.Decode(payload)
            local reason,detail
            if not value then reason,detail="malformed",decodeError
            elseif value.transaction~=id then reason="transaction"
            elseif not schema.SameCharacter(value.recipient,env.character) then
                reason="recipient"
                detail=string.format(Tr("Report addressed to %s; game reports your name as %s."),value.recipient,env.character)
            elseif value.created>now+300 then reason="future"
            elseif now-value.created>DAY then reason="expired" end
            if reason then
                store.incoming[k]=nil; reject(id,sender,reason,detail); return
            end
            local preview,previewError=journal:PreviewReport(value,sender)
            if not preview then
                store.incoming[k]=nil; reject(id,sender,previewReasons[previewError] or "preview",previewError); return
            end
            item.state,item.report,item.payload,item.chunks="pending",value,payload,nil
            recordTransfer("received","offered",sender,value,Tr("Waiting for your decision. No knowledge earned or spent."),0)
            if item.comparison then
                if not self.comparison or not self.comparison:AcceptReport(item) then self:Decline(item) end
            else notify() end
        elseif kind=="A" and expected and (tx.stage=="offering" or tx.stage=="committed" or tx.stage=="unknown") then
            if not tx.spent and tx.costLimit and tx.cost-(body=="0" and tx.basicDiscount or 0)>tx.costLimit then
                finish(tx,"failed",Tr("The recipient's price exceeds the approved exchange. No knowledge spent."))
                send("X",tx.id,tx.recipient)
                return
            end
            commit(tx,tonumber(body))
        elseif kind=="D" and expected then
            local reason=rejectionReasons[body] or Tr("Offer declined, invalid, or receiver busy.")
            if tx.spent then unknown(tx,reason)
            else finish(tx,"declined",string.format(Tr("%s No knowledge spent."),reason)) end
        elseif kind=="X" and item then
            recordTransfer("received","cancelled",sender,item.report,Tr("The sender cancelled the offer before import."),0)
            store.incoming[k]=nil; purge(id,sender); notify()
        elseif kind=="C" then
            if receipt then send("K",id,sender); return end
            if not item or item.state~="accepted" or item.addonVersion~=env.addonVersion or not fresh(item.report) then return end
            if size(store.receipts)>=MAX_RECEIPTS then send("E",id,sender); return end
            local ok=journal:ImportReport(item.report,sender,now)
            if not ok then send("E",id,sender); return end
            if ns.PlayerNames then ns.PlayerNames:Remember(sender) end
            store.receipts[k]={received=now,creatureID=item.report.creatureID}
            recordTransfer("received","received",sender,item.report,Tr("Imported into your Bestiary. Receiving is free; no knowledge earned or spent."),0)
            store.incoming[k]=nil
            send("K",id,sender)
            if self.comparison and item.comparison then self.comparison:Imported(item) end
            if imported then imported(item.report.creatureID) end
            notify()
        elseif kind=="K" and expected and tx.spent then
            finish(tx,"complete",string.format(Tr("Receipt acknowledged by %s. Spent %s knowledge."),sender,tx.cost))
        elseif kind=="E" and expected and tx.spent then
            unknown(tx,Tr("Recipient could not import the report (storage or validation changed)."))
        end
    end
    function engine:Tick()
        expirePreflight()
        prune()
        local now,tx=env.now(),store.outgoing
        if active(tx) and tx.stage~="unknown" and tx.stage~="preflight" and now>tx.deadline then
            if tx.spent then unknown(tx,Tr("Delivery acknowledgement timed out."))
            else finish(tx,"failed",Tr("Offer expired without acceptance; no knowledge spent.")) end
        end
        if self.comparison then self.comparison:Tick() end
        local sentAt=clock()
        if sentAt<nextSend or env.blocked() then return end
        if #queue==0 and self.comparison then self.comparison:Pump() end
        if #queue==0 then return end
        local packet=queue[1]
        local fast=packet.session
        -- Count the prefix, envelope and estimated chat overhead. Each successful
        -- whisper pays for its own bytes; idle or stalled frames never bank a burst.
        local rate=fast and (fast.rate or COMPARE_RATE)
        nextSend=sentAt+(rate and math.max(MIN_INTERVAL,(#packet.text+#PREFIX+40)/rate) or 1)
        tx=store.outgoing
        local ok,reason=env.send(PREFIX,packet.text,"WHISPER",packet.target)
        packet.attempts=packet.attempts+1
        if not ok and reason=="throttle" and packet.attempts<3 then
            if fast then fast.rate=math.max(200,rate/2) end
            nextSend=sentAt+packet.attempts*2
            return
        end
        if ok and fast and fast.rate then fast.rate=math.min(COMPARE_RATE,fast.rate+8) end
        table.remove(queue,1)
        if not ok and self.comparison then self.comparison:SendFailed(packet.id,packet.target) end
        if not ok and active(tx) and packet.id==tx.id and schema.SameCharacter(packet.target,tx.recipient) then
            if tx.spent then unknown(tx,string.format(Tr("Transport failed: %s."),Tr(reason or "unavailable")))
            else finish(tx,"failed",string.format(Tr("Transport failed: %s; no knowledge spent."),Tr(reason or "unavailable"))) end
        end
    end
    function engine:NeedsFastTick()
        if queue[1] and queue[1].session then return true end
        local s=self.comparison and self.comparison:FastSession()
        return s and (#s.streams>0 or s.stage=="exchanging")
    end
    function engine:Reset()
        store=journal:GetSharingStorage()
        queue={}; nextHello={}; nextSend=0; preflightDeadline=nil
        if self.comparison then self.comparison:Reset() end
        notify("reset")
    end
    if ns.CreateComparisonSession then
        engine.comparison=ns.CreateComparisonSession(journal,engine,env,send,purge,newID,incomingBlocked)
    end
    return engine
end

function ns.InitializeSharing(journal)
    local function read(fn,...)
        if type(fn)~="function" then return end
        local ok,value=pcall(fn,...)
        if ok and schema.Public(value) then return value end
    end
    local registration=Enum and Enum.RegisterAddonMessagePrefixResult
    local results=Enum and Enum.SendAddonMessageResult
    -- Runtime elapsed time bounds the initial check independently of wall-clock
    -- adjustments. Persisted report timestamps still use the calendar clock.
    local runtime=0
    local env={now=function() return time() end,clock=function() return runtime end,encoding=C_EncodingUtil}
    function env.blocked()
        if read(InCombatLockdown)~=false then return true,Tr("Leave combat to send this report.") end
        local restrictions=Enum and Enum.AddOnRestrictionType
        if C_RestrictedActions and restrictions and restrictions.Chat~=nil then
            local states=Enum.AddOnRestrictionState
            local restricted
            if states and type(C_RestrictedActions.GetAddOnRestrictionState)=="function" then
                restricted=read(C_RestrictedActions.GetAddOnRestrictionState,restrictions.Chat)~=states.Inactive
            else
                restricted=read(C_RestrictedActions.IsAddOnRestrictionActive,restrictions.Chat)~=false
            end
            if restricted then return true,Tr("Sharing is blocked by the client's chat restrictions.") end
        end
        return false
    end
    local registered=false
    local function initialize()
        env.character=schema.UnitCharacter("player")
        env.addonVersion=read(C_AddOns and C_AddOns.GetAddOnMetadata,addonName,"Version")
        env.ready=false
        if not env.character then
            env.error=Tr("Your character's full name is unavailable; waiting for login.")
        elseif not validVersion(env.addonVersion) then
            env.error=Tr("The installed addon version is unavailable; sharing cannot check compatibility.")
        elseif not registration or not results or not C_ChatInfo or type(C_ChatInfo.SendAddonMessage)~="function"
            or type(C_ChatInfo.RegisterAddonMessagePrefix)~="function" then
            env.error=Tr("The required Forever addon-messaging API is unavailable.")
        else
            if not registered then
                local result=read(C_ChatInfo.RegisterAddonMessagePrefix,PREFIX)
                registered=result~=nil and (result==registration.Success or result==registration.DuplicatePrefix)
                env.error=result~=nil and result==registration.MaxPrefixes and Tr("Too many addon-message prefixes are registered; sharing cannot register.")
                    or Tr("Sharing could not register addon messaging; reload to retry.")
            end
            env.ready=registered
            if registered then env.error=nil end
        end
    end
    initialize()
    function env.send(prefix,text,channel,target)
        if env.blocked() then return false,"restricted" end
        local result=read(C_ChatInfo.SendAddonMessage,prefix,text,channel,target)
        if result~=nil and result==results.Success then return true end
        if result~=nil and (result==results.AddonMessageThrottle or result==results.ChannelThrottle) then return false,"throttle" end
        if result~=nil and result==results.TargetOffline then return false,"recipient offline" end
        if result~=nil and result==results.AddOnMessageLockdown then return false,"messaging lockdown" end
        return false,"API rejected send or returned an unreadable result"
    end
    local engine=ns.CreateSharing(journal,env)
    local frame=CreateFrame("Frame")
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:RegisterEvent("PLAYER_LOGIN")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    frame:RegisterEvent("UNIT_NAME_UPDATE")
    frame:SetScript("OnEvent",function(_,event,...)
        if ns.InitializationBlocked then return end
        if event=="CHAT_MSG_ADDON" then engine:Receive(...)
        elseif event~="UNIT_NAME_UPDATE" or (...)=="player" then initialize() end
    end)
    local elapsed,interval=0,0.25
    frame:SetScript("OnUpdate",function(_,delta)
        if ns.InitializationBlocked then return end
        runtime=runtime+delta
        elapsed=elapsed+delta
        if elapsed>=interval then
            elapsed=0
            engine:Tick()
            interval=engine:NeedsFastTick() and 0.05 or 0.25
        end
    end)
    return engine
end
