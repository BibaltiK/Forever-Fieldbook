from pathlib import Path
from lua_files import lua_path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / '.codex-test-deps'))
from lupa.lua51 import LuaRuntime

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
ns, frames, UISpecialFrames, UIParent = {}, {}, {}, {}
local methods = {}
function methods:SetScript(k,f) self.scripts[k]=f end
function methods:HookScript(k,f)
    local previous=self.scripts[k]
    self.scripts[k]=function(...) if previous then previous(...) end; f(...) end
end
function methods:GetVerticalScrollRange() return math.max(0,(self.child and self.child:GetHeight() or 0)-self:GetHeight()) end
function methods:UpdateScrollChildRect() end
function methods:EnableMouseWheel(v) self.wheel=v end
function methods:SetSize(w,h) self.width=w; self.height=h end
function methods:SetWidth(w) self.width=w end
function methods:SetHeight(h) self.height=h end
function methods:GetHeight() return self.height or 415 end
function methods:SetPoint() end
function methods:SetFrameStrata(value) self.strata=value end
function methods:SetToplevel(value) self.toplevel=value end
function methods:Raise() self.raises=(self.raises or 0)+1 end
function methods:SetClampedToScreen() end
function methods:SetMovable() end
function methods:EnableMouse() end
function methods:RegisterForDrag() end
function methods:StartMoving() end
function methods:StopMovingOrSizing() end
function methods:SetBackdrop() end
function methods:SetBackdropColor() end
function methods:SetMultiLine(v) self.multiline=v end
function methods:SetAutoFocus() end
function methods:SetFontObject() end
function methods:SetMaxLetters(v) self.maxLetters=v end
function methods:SetText(v) self.text=v end
function methods:SetCursorPosition(v) self.cursor=v end
function methods:SetFocus() self.focus=true end
function methods:ClearFocus() self.focus=false end
function methods:HighlightText() self.selected=true end
function methods:SetVerticalScroll(v) self.offset=v end
function methods:GetVerticalScroll() return self.offset or 0 end
function methods:SetScrollChild(v) self.child=v end
function methods:Show() self.shown=true end
function methods:Hide() self.shown=false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
function CreateFrame(kind,name,parent)
    local f=setmetatable({scripts={},kind=kind,parent=parent},{__index=methods})
    frames[#frames+1]=f
    return f
end
function methods:CreateFontString() return CreateFrame('FontString',nil,self) end
''')
lua.execute(lua_path('Locale.lua').read_text(), 'ForeverFieldbook', lua.globals().ns)
lua.execute(lua_path('Scrollbars.lua').read_text(), 'ForeverFieldbook', lua.globals().ns)
lua.execute(lua_path('DebugReport.lua').read_text(), 'ForeverFieldbook', lua.globals().ns)
lua.execute(r'''
local report=string.rep('A long diagnostic line\n',500)
ns.ShowDebugReport(report)
local panel, scroll, edit=frames[1],frames[4],frames[5]
assert(panel.shown and edit.text==report and edit.selected and edit.focus)
assert(panel.strata=="MEDIUM" and panel.toplevel and panel.raises==1)
assert(edit.multiline and edit.maxLetters==0 and scroll.child==edit)
assert(#UISpecialFrames==1)
edit.scripts.OnCursorChanged(edit,0,-800,0,14)
assert(scroll.offset==399)
edit.scripts.OnEscapePressed(edit)
assert(not panel.shown and not edit.focus)
local count=#frames
ns.ShowDebugReport('Replacement report')
assert(#frames==count and edit.text=='Replacement report' and scroll.offset==0)
assert(panel.raises==2, 'an already-open report is raised again')
edit.selected=false
frames[6].scripts.OnClick()
assert(edit.selected)
frames[7].scripts.OnClick()
assert(not panel.shown)
''')
print('PASS: debug report selection, scrolling, close, reuse and untruncated text')

# Exercise the real slash dispatcher as well as the report widget.
from kill_test_harness import new_client
client = new_client(diagnostics=True)
client.execute(r'''
    function DEFAULT_CHAT_FRAME:AddMessage() error('chat must not block report creation') end
    ns.CastIDs={Report=function(_,say)
        say('Cast evidence before failure')
        error('PRIVATE_ERROR_PAYLOAD')
    end}
    ns.SpellIDWindow={Report=function(_,say) say('Spell window evidence survived') end}
    SlashCmdList.FOREVERFIELDBOOK('debug')
    assert(copiedReport:find('Cast evidence before failure',1,true))
    assert(copiedReport:find('Cast ID display: diagnostic collection failed',1,true))
    assert(copiedReport:find('Spell window evidence survived',1,true))
    assert(copiedReport:find('Last cast check:',1,true))
    assert(not copiedReport:find('PRIVATE_ERROR_PAYLOAD',1,true))
    C_AddOns={GetAddOnMetadata=function() error('PRIVATE_METADATA_ERROR') end}
    SlashCmdList.FOREVERFIELDBOOK('debug')
    assert(copiedReport:find('Report interrupted by a diagnostic error',1,true))
    assert(copiedReport:find('Spell window evidence survived',1,true))
    assert(not copiedReport:find('PRIVATE_METADATA_ERROR',1,true))
''')
print('PASS: slash report window delivery survives chat and diagnostic failures')
