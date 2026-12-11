local _,ns=...
local Tr=ns.Tr

local function createCanvas(model,name)
    local panel=CreateFrame("Frame",nil,UIParent)
    panel:Hide()
    panel:SetScript("OnShow",function(self)
        if ns.InitializationBlocked then return end
        if not self.scroll then
            local title=self:CreateFontString(nil,"ARTWORK","GameFontNormalLarge")
            title:SetPoint("TOPLEFT",25,-16)
            title:SetText(Tr(name))

            local scroll=CreateFrame("ScrollFrame",nil,self,"UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT",0,-52)
            scroll:SetPoint("BOTTOMRIGHT",-32,12)
            local body=CreateFrame("Frame",nil,scroll)
            body:SetSize(570,1)
            scroll:SetScrollChild(body)
            ns.AutoHideScrollBar(scroll)
            self.scroll=scroll
            model:BuildView(self,body,name)
        end
        self:RefreshValues()
        self:LayoutOptions()
    end)
    return panel
end

local root
function ns.RegisterFieldbookSettings(model)
    if root or not Settings or not Settings.RegisterCanvasLayoutCategory
        or not Settings.RegisterCanvasLayoutSubcategory or not Settings.RegisterAddOnCategory then return end
    root=Settings.RegisterCanvasLayoutCategory(createCanvas(model,model.title),Tr(model.title))
    for _,name in ipairs(model.tabs) do
        Settings.RegisterCanvasLayoutSubcategory(root,createCanvas(model,name),Tr(name))
    end
    if root.SetExpanded then root:SetExpanded(true) end
    Settings.RegisterAddOnCategory(root)
end
