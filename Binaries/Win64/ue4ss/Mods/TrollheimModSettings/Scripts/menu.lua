local Menu = {}
Menu.__index = Menu
local reports = require("TrollheimAPI.diagnostics_report")
local exportFolder = debug.getinfo(1,"S").source:sub(2):gsub("\\","/"):match("^(.*)/Scripts/[^/]+$")
local core = require("TrollheimAPI.core")
local multiplayer = require("TrollheimAPI.multiplayer")
local entries = "/Game/Blueprints/Widgets/Settings/Entries/"
local function valid(obj) return obj and obj:IsValid() end
local function class(name) return StaticFindObject("/Script/UMG." .. name) end
local function is(object, name) return object:IsA(class(name)) end
local function entryClass(name)
    local asset = entries .. name .. "." .. name
    local path = asset .. "_C"
    local result = StaticFindObject(path)
    if not valid(result) then result = LoadAsset(path) end
    if not valid(result) then
        LoadAsset(asset)
        result = StaticFindObject(path)
    end
    assert(valid(result), "missing native settings widget " .. name)
    return result
end

local function sliderIndex(unsigned)
    if unsigned >= 0 then return unsigned end
    -- A range crossing zero can have more than INT64_MAX stops.
    return 0x1p63 + (unsigned - math.mininteger)
end

local function capacity(rule)
    if rule.kind == "choice" then return #rule.options - 1 end
    if rule.kind == "boolean" then return 1 end
    if rule.kind == "integer" then
        local step = rule.step
        local stops = rule.max // step - rule.min // step
        if rule.max % step > rule.min % step then stops = stops + 1 end
        return sliderIndex(stops)
    end
    local steps = (rule.max * 1.0 - rule.min) / rule.step
    local nearest = math.floor(steps + 0.5)
    if math.abs(steps - nearest) <= math.abs(steps) * 1e-15 then return nearest end
    return math.ceil(steps)
end

local function toIndex(rule, value)
    if rule.kind == "boolean" then return value and 1 or 0 end
    if rule.kind == "choice" then
        for i, option in ipairs(rule.options) do if option == value then return i - 1 end end
    end
    if value == rule.max then return capacity(rule) end
    if rule.kind == "integer" then
        local step = rule.step
        local whole = value // step - rule.min // step
        local remainder = value % step - rule.min % step
        if remainder < 0 then whole, remainder = whole - 1, remainder + step end
        return sliderIndex(whole) + remainder / step
    end
    return (value * 1.0 - rule.min) / rule.step
end

local function fromIndex(rule, index)
    if rule.kind == "boolean" then return index == 1 end
    if rule.kind == "choice" then return rule.options[index + 1] end
    if rule.kind == "integer" then
        if index >= capacity(rule) then return rule.max end
        -- Lua integer multiplication and addition wrap modulo 2^64. The
        -- selected grid value is between the signed endpoints.
        index = math.tointeger(index) or math.tointeger(index - 0x1p64)
    elseif index == capacity(rule) then return rule.max end
    return rule.min + rule.step * index
end

local function render(entry, value, failed)
    local rule, row = entry.rule, entry.row
    local index = toIndex(rule, value)
    if rule.kind == "boolean" then
        entry.focus:SetStyle(value and row.CheckedStyle or row.UncheckedStyle)
    elseif rule.kind == "choice" then
        row.Rotator_SettingValue:SetSelectedItem(index)
    else
        local fraction = index / math.max(1, capacity(rule))
        entry.programmatic = true
        entry.focus:SetValue(fraction)
        entry.programmatic = false
        local number = rule.kind == "float" and string.format("%.15g", value) or tostring(value)
        row.Text_SettingValue:SetText(FText(number .. rule.suffix))
        if valid(row.ValueProgressBar) then row.ValueProgressBar:SetPercent(fraction) end
    end
    row.Text_SettingName:SetText(FText(rule.label .. (failed and " (save failed)" or "")))
    entry.value = value
end

function Menu:slide(entry, fraction)
    local rule = entry.rule
    if rule.kind == "integer" and fraction >= 1 then entry.pending = rule.max
    else
        local count = capacity(rule)
        entry.pending = fromIndex(rule, math.floor(math.max(0, math.min(1, fraction)) * count + 0.5))
    end
    self.dirty = true
end

function Menu:adjust(entry, direction)
    if entry.rule.kind == "info" then return end
    if entry.command then
        entry.command(direction)
        return
    end
    local value = entry.pending
    if value == nil then value = self.settings.read(entry.mod, entry.rule.key) end
    local rule = entry.rule
    if rule.kind == "integer" then
        local step = rule.step
        local remainder = (value % step - rule.min % step) % step
        if direction < 0 then
            local delta = remainder == 0 and step or remainder
            entry.pending = math.ult(value - rule.min, delta) and rule.min or value - delta
        else
            local delta = step - remainder
            entry.pending = math.ult(rule.max - value, delta) and rule.max or value + delta
        end
        self.dirty = true
        return
    end
    local index = toIndex(entry.rule, value)
    local nearest = math.floor(index + 0.5)
    if math.abs(index - nearest) <= math.max(1, math.abs(index)) * 1e-15 then index = nearest end
    if direction == 0 then index = value and 0 or 1
    elseif direction < 0 then index = math.ceil(index) - 1
    else index = math.floor(index) + 1 end
    entry.pending = fromIndex(entry.rule, math.max(0, math.min(capacity(entry.rule), index)))
    self.dirty = true
end

function Menu.new(screen, tabs, tabId, settings, owners)
    return setmetatable({screen = screen, tabs = tabs, id = tabId, settings = settings, owners = owners,
        pc = screen:GetOwningPlayer(), rows = {}, original = {}}, Menu)
end

-- Some settings screens filter one shared panel instead of switching content widgets.
-- Insert the list inside that panel so tab navigation and the footer stay in place.
local function mountPanel(panel, page)
    assert(valid(panel), "missing native settings panel")
    local host = panel.WidgetTree.RootWidget
    while valid(host) do
        if is(host, "Overlay") or is(host, "CanvasPanel") or is(host, "VerticalBox") or is(host, "HorizontalBox") then
            local slot = host:AddChild(page)
            assert(valid(slot), "settings panel rejected Mods list")
            if is(host, "CanvasPanel") then
                slot:SetAnchors({Minimum = {X=0,Y=0}, Maximum = {X=1,Y=1}})
                slot:SetOffsets({Left=0, Top=0, Right=0, Bottom=0})
            elseif is(host, "Overlay") then
                slot:SetHorizontalAlignment(0)
                slot:SetVerticalAlignment(0)
            else
                slot:SetSize({SizeRule=1, Value=1})
            end
            return host
        end
        if not is(host, "PanelWidget") or host:GetChildrenCount() ~= 1 then break end
        host = host:GetChildAt(0)
    end
    error("unrecognized native settings panel layout")
end

function Menu:attach()
    local factory = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    self.factory = factory
    self.types = {}
    self.headerType = entryClass("WBP_GameSetting_Header")
    local buttonType = self.screen.TabButtonType
    if not valid(buttonType) then
        buttonType = self.tabs:GetTabButtonBaseByID(self.tabs:GetTabIdAtIndex(0)):GetClass()
    end
    assert(valid(buttonType), "native tab button class unavailable")
    assert(not valid(self.tabs:GetTabButtonBaseByID(self.id)), "Mods tab ID already in use")
    self.page = factory:Create(self.pc, class("UserWidget"), self.pc)
    assert(valid(self.page) and valid(self.page.WidgetTree), "could not create Mods page")
    self.pageRef = assert(core.weakObject(self.page), "could not track Mods page")
    self.list = StaticConstructObject(class("ScrollBox"), self.page.WidgetTree)
    self.page.WidgetTree.RootWidget = self.list
    self.list:SetScrollWhenFocusChanges(1)
    self:build()
    local switcher = self.tabs:GetLinkedSwitcher()
    if valid(switcher) then
        assert(valid(switcher:AddChild(self.page)), "native tab switcher rejected Mods page")
    else
        self.page:SetVisibility(1)
        self.hostRef = assert(core.weakObject(mountPanel(self.screen.Settings_Panel, self.page)),
            "could not track settings panel")
    end
    self.registered = self.tabs:RegisterDynamicTab({TabId=self.id, TabText=FText("Mods"),
        TabButtonType=buttonType, CreatedTabContentWidget=self.page, bHidden=false})
    assert(self.registered, "native settings menu rejected Mods tab")
    self.buttonRef = core.weakObject(self.tabs:GetTabButtonBaseByID(self.id))
end

function Menu:build()
    local selected = self.rows[self.selected]
    self:forgetControls()
    self.rows = {}
    self.highlighted = nil
    self.list:ClearChildren()
    self:buildMultiplayer()
    self:buildDiagnostics()
    for _, mod in ipairs(self.diagnostics and {} or self.settings.list()) do
        local header = self.factory:Create(self.pc, self.headerType, self.pc)
        assert(valid(header) and valid(header.Text_SettingName), "native settings header bindings have changed")
        self.list:AddChild(header)
        header.Text_SettingName:SetTextTransformPolicy(0)
        header.Text_SettingName:SetText(FText(mod.label .. " (" .. mod.id .. ")"))
        header:SetVisibility(3)
        for _, rule in ipairs(self.settings.describe(mod.id)) do
            local kind = rule.kind
            local asset = ({boolean="Bool", choice="Discrete"})[kind] or "Scalar"
            self.types[asset] = self.types[asset] or entryClass("WBP_GameListSettingEntry_" .. asset)
            local row = self.factory:Create(self.pc, self.types[asset], self.pc)
            assert(valid(row) and valid(row.Text_SettingName), "missing native settings row")
            local entry = {menu=self, index=#self.rows+1, row=row, rule=rule, mod=mod.id,
                           generation=mod.generation, addresses={}}
            self.rows[entry.index] = entry
            if selected and mod.id == selected.mod and rule.key == selected.rule.key then
                self.selected = entry.index
            end
            local function own(widget, action)
                local address = widget:GetAddress()
                entry.addresses[#entry.addresses+1] = address
                self.owners[address] = {entry=entry, action=action,
                    widget=assert(core.weakObject(widget), "could not track settings control")}
            end
            local function button(widget, direction)
                -- Keep the stock pressed and hover styles. The original click calls a UGameSetting.
                local root = widget.WidgetTree.RootWidget
                root.OnClicked:Remove(widget, "HandleButtonClicked")
                root.OnClicked:Add(widget, "StopDoubleClickPropagation")
                own(widget, direction)
            end
            if kind == "boolean" then
                entry.focus = row.CheckBox_Button
                button(entry.focus, 0)
            elseif kind == "choice" then
                local labels = {}
                for i, option in ipairs(rule.options) do
                    labels[i] = FText(rule.labels and rule.labels[option] or option)
                end
                local rotator = row.Rotator_SettingValue
                rotator:PopulateTextLabels(labels)
                rotator:SetVisibility(3)
                rotator:SetIsFocusable(false)
                button(row.Button_Decrease, -1)
                button(row.Button_Increase, 1)
                entry.focus = row.Button_Increase
            else
                local slider = row.Slider_SettingValue
                slider.OnValueChanged:Remove(row, "HandleSliderValueChanged")
                slider.OnValueChanged:Add(slider, "SetValue")
                -- D-pad edits are handled by navigate after the row receives focus.
                slider.RequiresControllerLock = true
                slider.MouseUsesStep = true
                slider.IsFocusable = true
                slider:SetMinValue(0)
                slider:SetMaxValue(1)
                slider:SetStepSize(1 / math.max(1, capacity(rule)))
                slider:SetLocked(capacity(rule) == 0)
                entry.focus = slider
                own(slider)
            end
            self.list:AddChild(row)
            render(entry, self.settings.read(mod.id, rule.key))
        end
    end
    for i, entry in ipairs(self.rows) do
        if entry.focus and i > 1 and self.rows[i-1].focus then entry.focus:SetNavigationRuleExplicit(2, self.rows[i-1].focus) end
        if entry.focus and i < #self.rows and self.rows[i+1].focus then entry.focus:SetNavigationRuleExplicit(3, self.rows[i+1].focus) end
    end
    self.catalogRevision = self.settings.catalogRevision()
    if self.active and #self.rows > 0 then
        self.selected = math.min(self.selected or 1, #self.rows)
        local focus=self.rows[self.selected].focus
        if focus then focus:SetUserFocus(self.pc) end
    end
end

local function nextItem(options,current,step)
    for i,item in ipairs(options) do
        if item==current then return options[(i-1+step)%#options+1] end
    end
    return options[1]
end

function Menu:diagnosticAction(key,label,command)
    self.types.Discrete=self.types.Discrete or entryClass("WBP_GameListSettingEntry_Discrete")
    local row=self.factory:Create(self.pc,self.types.Discrete,self.pc)
    row.Text_SettingName:SetText(FText(label))
    local rotator=row.Rotator_SettingValue
    rotator:PopulateTextLabels({FText(key)})
    rotator:SetSelectedItem(0)
    rotator:SetVisibility(3)
    rotator:SetIsFocusable(false)
    local entry={menu=self,index=#self.rows+1,row=row,focus=row.Button_Increase,
        rule={key=key,kind="command"},command=command,addresses={}}
    for i,button in ipairs({row.Button_Decrease,row.Button_Increase}) do
        local root=button.WidgetTree.RootWidget
        root.OnClicked:Remove(button,"HandleButtonClicked")
        root.OnClicked:Add(button,"StopDoubleClickPropagation")
        local address=button:GetAddress()
        entry.addresses[i]=address
        self.owners[address]={entry=entry,action=i==1 and -1 or 1,widget=core.weakObject(button)}
    end
    self.rows[entry.index]=entry
    self.list:AddChild(row)
    return entry
end

local function mismatch()
    local issues, accepted = multiplayer.issues()
    if issues and not accepted then return issues end
end

local function mismatchKey(issues)
    local lines = {}
    for i, issue in ipairs(issues or {}) do lines[i] = multiplayer.describe(issue) end
    return table.concat(lines, "\n")
end

-- A guest's choice comes first in the tab until they stay or leave.
function Menu:buildMultiplayer()
    local issues = mismatch()
    self.mismatch = mismatchKey(issues)
    if not issues or self.diagnostics then return end
    local function line(text)
        local header = self.factory:Create(self.pc, self.headerType, self.pc)
        header.Text_SettingName:SetTextTransformPolicy(0)
        header.Text_SettingName:SetText(FText(text))
        header:SetVisibility(3)
        self.list:AddChild(header)
    end
    line("Your mods don't match this host's")
    for _, issue in ipairs(issues) do line(multiplayer.describe(issue)) end
    self:diagnosticAction("Stay", "Keep playing with these differences", function()
        multiplayer.stay()
        self:build()
    end)
    local confirmed, leave = false, nil
    leave = self:diagnosticAction("Leave", "Return to the main menu", function()
        local text = "Choose Leave again to confirm"
        if confirmed then
            local ok, reason = multiplayer.leave()
            text = ok and "Leaving..." or tostring(reason)
        end
        confirmed = not confirmed
        leave.row.Text_SettingName:SetText(FText(text))
    end)
end

function Menu:buildDiagnostics()
    self.detailLabels={}
    if not self.diagnostics then
        self:diagnosticAction("Open","Performance diagnostics",function()
            self:flush(); self.diagnostics=true; self.selected=1; self:build()
        end)
        return
    end
    self:diagnosticAction("Back","Mod settings",function()
        self.diagnostics=false; self.selected=1; self:build()
    end)
    self.recordRow=self:diagnosticAction("Capture","",function()
        reports.toggle(); self.pinnedMod=nil; self.exportMessage=nil; self.nextDiagnostics=nil; self:refresh()
    end)
    self.modRow=self:diagnosticAction("Mod","",function(step)
        self.pinnedMod=nextItem(self.modIds,self.modId,step); self.service=nil
        self.nextDiagnostics=nil; self:refresh()
    end)
    self.serviceRow=self:diagnosticAction("Service","",function(step)
        self.service=nextItem(self.services,self.service,step); self.nextDiagnostics=nil; self:refresh()
    end)
    self.exportRow=self:diagnosticAction("Export","Save report",function()
        local name,err=reports.export(exportFolder)
        self.exportMessage=name and ("Saved in TrollheimModSettings: "..name) or err
        self.nextDiagnostics=nil; self:refresh()
    end)
    self.nextDiagnostics=nil
    self:updateDiagnostics()
end

function Menu:updateDiagnostics()
    local now=os.clock()
    if self.nextDiagnostics and now<self.nextDiagnostics then return end
    self.nextDiagnostics=now+1
    local mods,seconds,incomplete=reports.snapshot()
    local ids,scores=reports.ranked(mods)
    self.modIds=ids
    local selected=mods[self.pinnedMod] and self.pinnedMod or ids[1]
    if self.modId~=selected then self.modId=selected; self.service=nil end
    local services=mods[self.modId] or {}
    self.services=reports.sorted(services)
    table.insert(self.services,1,"All services")
    if not services[self.service] then self.service="All services" end
    local function label(entry,text) entry.row.Text_SettingName:SetText(FText(text)) end
    label(self.recordRow,reports.recording() and "Stop capture" or "Start new capture")
    local modLabel="No mod samples"
    for rank,id in ipairs(ids) do
        if id==selected then
            modLabel=string.format("%d/%d  %s  (%.2f ms/s)",rank,#ids,id,scores[id].cost/seconds)
            break
        end
    end
    label(self.modRow,modLabel)
    label(self.serviceRow,self.service)
    label(self.exportRow,self.exportMessage or "Export report to TrollheimModSettings")
    local lines=self.modId and reports.lines(services[self.service] and {[self.service]=services[self.service]} or services,seconds)
        or {"Start a capture, play until the stutter occurs, then return here."}
    table.insert(lines,1,"Only activity measured through TrollheimAPI is shown.")
    table.insert(lines,2,"Other mods and the game itself may also affect performance.")
    if incomplete then table.insert(lines,1,reports.incompleteWarning) end
    -- Headers cannot take focus. D-pad navigation scrolls them into view.
    for i,text in ipairs(lines) do
        local entry=self.detailLabels[i]
        if not entry then
            local header=self.factory:Create(self.pc,self.headerType,self.pc)
            header.Text_SettingName:SetTextTransformPolicy(0)
            entry={menu=self,index=#self.rows+1,row=header,
                rule={kind="info",key=i},addresses={}}
            self.rows[entry.index]=entry
            self.list:AddChild(header)
            self.detailLabels[i]=entry
        end
        label(entry,text)
        entry.row:SetVisibility(0)
    end
    for i=#lines+1,#self.detailLabels do self.detailLabels[i].row:SetVisibility(1) end
    self.visibleCount=#self.rows-#self.detailLabels+#lines
    self.selected=math.min(self.selected or 1,self.visibleCount)
end

function Menu:attached(tabs)
    local button = tabs:GetTabButtonBaseByID(self.id)
    if not self.buttonRef and valid(button) then self.buttonRef = core.weakObject(button) end
    return (not self.hostRef or core.live(self.hostRef:Get())) and
        core.weakMatches(self.buttonRef, button)
end

function Menu:restoreChildren()
    for _, item in ipairs(self.original) do
        local child = core.live(item.ref:Get())
        if child then child:SetVisibility(item.visibility) end
    end
    self.original = {}
end

function Menu:setActive(active)
    if self.active == active then return end
    self.active = active
    local host = self.hostRef and core.live(self.hostRef:Get())
    if host then
        if active then
            for i = 0, host:GetChildrenCount() - 1 do
                local child = host:GetChildAt(i)
                if child:GetAddress() ~= self.page:GetAddress() then
                    local ref = core.weakObject(child)
                    if ref then
                        self.original[#self.original + 1] = {ref=ref, visibility=child:GetVisibility()}
                        child:SetVisibility(1)
                    end
                end
            end
        else
            self:restoreChildren()
        end
        self.page:SetVisibility(active and 0 or 1)
    end
    self.selected = 1
    self:highlight(nil)
    if active and self.rows[1] then self.rows[1].focus:SetUserFocus(self.pc) end
end

function Menu:highlight(index)
    local function border(i, visibility)
        local entry = self.rows[i]
        if entry and entry.focus and valid(entry.row) then
            local background = entry.row.WidgetTree.RootWidget
            if valid(background) and valid(background.HoverOverlay) then
                background.HoverOverlay:SetVisibility(visibility)
            end
        end
    end
    if self.highlighted ~= index then border(self.highlighted, 1) end
    border(index, 3)
    self.highlighted = index
end

function Menu:navigate(input, now)
    local key
    if input.Open(true) then key = "Open"
    elseif self.active then
        for _, name in ipairs({"Back", "Up", "Down", "Left", "Right", "Confirm"}) do
            if input[name](true) then key = name; break end
        end
    end
    if not key then self.held = nil; return end
    local repeatable = key ~= "Open" and key ~= "Back" and key ~= "Confirm"
    if self.held == key and (not repeatable or now < self.repeatAt) then return end
    self.repeatAt = now + (self.held == key and 0.16 or 0.42)
    self.held = key
    if key == "Back" and self.active and self.diagnostics then
        self.diagnostics=false; self.selected=1; self:build(); return
    end
    if key == "Open" or key == "Back" then
        if self.active then
            self.tabs:SelectTabByID(self.previousTab or self.tabs:GetTabIdAtIndex(0), false)
        else
            self.tabs:SelectTabByID(self.id, false)
        end
        return
    end
    if #self.rows == 0 then return end
    local index = math.min(self.selected or 1, #self.rows)
    if key == "Up" then index = math.max(1, index - 1)
    elseif key == "Down" then index = math.min(self.diagnostics and self.visibleCount or #self.rows, index + 1) end
    self.selected = index
    local entry = self.rows[index]
    self:highlight(index)
    if entry.focus then entry.focus:SetUserFocus(self.pc) end
    self.list:ScrollWidgetIntoView(entry.row, false, 0, 0)
    if key == "Left" or key == "Right" then
        self:adjust(entry, key == "Right" and 1 or -1)
    elseif key == "Confirm" and entry.command then
        entry.command(1)
    elseif key == "Confirm" and entry.rule.kind == "boolean" then
        self:adjust(entry, 0)
    end
end

function Menu:flush(redraw)
    self.dirty = false
    local batches = {}
    local generations
    if self.settings.catalogRevision() ~= self.catalogRevision then
        generations = {}
        for _, mod in ipairs(self.settings.list()) do generations[mod.id] = mod.generation end
    end
    for _, entry in ipairs(self.rows) do
        if entry.pending ~= nil then
            local value = entry.pending
            entry.pending = nil
            if not generations or generations[entry.mod] == entry.generation then
                batches[entry.mod] = batches[entry.mod] or {}
                batches[entry.mod][entry.rule.key] = value
            end
        end
    end
    for mod, changes in pairs(batches) do
        local ok, reason = self.settings.write(mod, changes)
        if not ok then print("[TrollheimModSettings] " .. tostring(reason) .. "\n") end
        if redraw ~= false then
            for _, entry in ipairs(self.rows) do
                if entry.mod == mod and changes[entry.rule.key] ~= nil and valid(entry.row) then
                    render(entry, self.settings.read(mod, entry.rule.key), not ok)
                end
            end
        end
    end
end

function Menu:refresh()
    if self.settings.catalogRevision() ~= self.catalogRevision then self:build()
    elseif not self.diagnostics and self.mismatch ~= mismatchKey(mismatch()) then
        -- Start on Stay so a held confirm cannot land on Leave.
        self.selected = 1
        self:build()
    end
    if self.diagnostics then self:updateDiagnostics(); return end
    for _, entry in ipairs(self.rows) do
        if not entry.command then
            local value = self.settings.read(entry.mod, entry.rule.key)
            if value ~= entry.value then render(entry, value) end
        end
    end
end

function Menu:forgetControls()
    for _, row in ipairs(self.rows) do
        for _, address in ipairs(row.addresses) do
            local binding = self.owners[address]
            if binding and binding.entry == row then self.owners[address] = nil end
        end
    end
end

function Menu:remove()
    self:restoreChildren()
    self:forgetControls()
    local tabs = self.tabsRef and core.live(self.tabsRef:Get())
    if self.registered and tabs and
        (not self.buttonRef or core.weakMatches(self.buttonRef, tabs:GetTabButtonBaseByID(self.id))) then
        if tabs:GetSelectedTabId():GetComparisonIndex() == self.id:GetComparisonIndex() and tabs:GetTabCount() > 1 then
            tabs:SelectTabByID(tabs:GetTabIdAtIndex(0), false)
        end
        tabs:RemoveTab(self.id)
    end
    local page = self.pageRef and core.live(self.pageRef:Get())
    if page then page:RemoveFromParent() end
end

return Menu
