-- Run in Lua 5.4 from the kit root. Fixtures model UE4SS maps, structs and soft references.
local shared = "Binaries/Win64/ue4ss/Mods/shared/"
package.path = shared .. "?.lua;" .. shared .. "?/?.lua;" .. package.path
package.loaded.UEHelpers = {}
local values = {}
ModRef = {GetSharedVariable=function(_, k) return values[k] end,
    SetSharedVariable=function(_, k, v) assert(type(v) == "string"); values[k] = v end}
local Name = {}; Name.__index = Name
function Name:ToString() return self.text end
function FName(text) return setmetatable({text=text}, Name) end
function IsInGameThread() return true end
local printed, realPrint = {}, print
function print(s) printed[#printed+1] = s end
local function logged(text) return table.concat(printed):find(text, 1, true) ~= nil end

local next_, slots, paths = 100, {}, {}
local function object(path, fields)
    local value = fields or {}
    next_ = next_ + 1
    local address = next_
    slots[address] = value
    if path then paths[path] = value end
    function value:GetAddress() return address end
    function value:IsValid() return slots[address] == value end
    function value:GetFullName() return "Class " .. tostring(path) end
    function value:GetClass() return "class" end
    function value:GetOuter() return "/Game/Outer" end
    return value
end
local function kill(value) slots[value:GetAddress()] = nil end
function StaticFindObject(path) return paths[path] end

-- Maps copy structs on Add, as Unreal does.
local function param(value) return {get=function() return value end} end
local function keyText(key) return key.TagName and key.TagName.text or key.text end
local Map = {}
Map.__index = Map
Map.__len = function(map) return #map.order end
local function newMap() return setmetatable({order={}, keys={}, items={}}, Map) end
function Map:Add(key, value)
    local id = keyText(key)
    if not self.keys[id] then self.order[#self.order+1] = id end
    if value.EntryId then
        local copy = {}
        for k, v in pairs(value) do copy[k] = v end
        value = copy
    end
    self.keys[id], self.items[id] = key, value
end
function Map:Find(key) return param(assert(self.items[keyText(key)], "Map key not found.")) end
function Map:ForEach(fn)
    for _, id in ipairs(self.order) do if fn(param(self.keys[id]), param(self.items[id])) then return end end
end

local kismet = object("/Script/Engine.Default__KismetSystemLibrary")
function kismet:LoadAsset_Blocking(soft) return soft.object end
function kismet:Conv_ObjectToSoftObjectReference(value)
    return {object=value, GetWeakPtr=function() return {Get=function()
        if value:IsValid() then return value end
    end} end}
end
local function colorAsset(path, shown, names)
    local map = newMap()
    for _, name in ipairs(names) do map:Add(FName(name), {R=0.5, G=0.5, B=0.5, A=1}) end
    return object(path, {VectorParameters=map, bShowInCustomizationScreen=shown})
end
local collectionPath = "/Game/Data/Customization/Gnome/GnomeCustomizationCollection.GnomeCustomizationCollection"
local layoutBroken = false
local function newCollection()
    local result = object(collectionPath, {CustomizationParameterAssets=newMap()})
    for _, slot in ipairs({"Hat", "Hair", "FacialHair"}) do
        local map = newMap()
        for i = 1, 3 do
            local id = slot .. i
            local asset = colorAsset("/Game/" .. id, i > 1, slot == "Hat" and {"ClothColor"} or {"HairColor", "HairColor2"})
            map:Add(FName(id), {EntryId=FName(id), EntryGenderTag={TagName=FName("Any")}, EntryAsset={object=asset}})
        end
        result.CustomizationParameterAssets:Add({TagName=FName("Customization.Slot." .. slot)}, {Map=map})
    end
    function result:GetAllNamesForParameterSlot(tag, gender)
        assert(gender.TagName.text == "Any")
        local list = {}
        if layoutBroken then return list end
        for i, id in ipairs(self.CustomizationParameterAssets.items[tag.TagName.text].Map.order) do list[i] = FName(id) end
        return list
    end
    return result
end
local function entries(collection, slot)
    return collection.CustomizationParameterAssets.items["Customization.Slot." .. slot].Map
end
local kept, created = 0, 0
local manager = object("/AssetManager", {AddLoadedAsset=function() kept = kept + 1 end})
function FindFirstOf(class) return class == "VallhundAssetManager" and manager or nil end
function StaticConstructObject(_, _, name, _, _, _, _, template)
    created = created + 1
    local copy = colorAsset("/Game/Outer." .. name.text, template.bShowInCustomizationScreen, template.VectorParameters.order)
    return copy
end

-- Declarations
local cosmetics = require("TrollheimAPI.cosmetics")
local function fails(color, why)
    local ok, reason = pcall(cosmetics.addColor, color)
    assert(not ok and tostring(reason):find(why, 1, true), tostring(reason))
end
fails({mod="../x", id="A", slot="hat", color="#112233"}, "folder name")
fails({mod="Dyes", id="A_B", slot="hat", color="#112233"}, "letters and digits")
fails({mod="Dyes", id="1A", slot="hat", color="#112233"}, "letters and digits")
fails({mod="Dyes", id="A", slot="boots", color="#112233"}, "expected slot")
fails({mod="Dyes", id="A", slot="hat", color="112233"}, "expected a color like")
fails({mod="Dyes", id="A", slot="hat", color="#112233", name="x"}, "unknown color field")
assert(#cosmetics.colors() == 0)
local stale = cosmetics.addColor({mod="Dyes", id="Pink", slot="hat", color="#000000"})
local removeHat = cosmetics.addColor({mod="Dyes", id="Pink", slot="hat", color="#ff0099"})
stale()
assert(#cosmetics.colors() == 1 and cosmetics.colors()[1].color == "#FF0099", "a stale removal took its replacement")
cosmetics.addColor({mod="Dyes", id="Pink", slot="hair", color="#FF0099"})

-- Runtime
local loops, notice = {}, nil
package.loaded["TrollheimAPI.diagnostics"] = {count=function() end, timers=function()
    return function(ms, fn) local id = {}; loops[id] = {ms=ms, fn=fn}; return id end, function(id) loops[id] = nil end
end}
local function tick(ms)
    local due = {}
    for _, loop in pairs(loops) do if loop.ms == ms then due[#due+1] = loop.fn end end
    for _, fn in ipairs(due) do fn() end
    return #due
end
function ExecuteInGameThread(fn) fn() end
function NotifyOnNewObject(path, fn)
    assert(path == "/Script/Angelscript.CharacterCustomizationScreenWidget_AS")
    notice = fn
end
local api = {cosmetics=cosmetics}
local session = require("TrollheimAPI.cosmetics_session")
local stop = session(api)
tick(1000)
assert(created == 0 and not notice, "worked before the game loaded its collection")

local collection = newCollection()
tick(1000)
local hats, hairs = entries(collection, "Hat"), entries(collection, "Hair")
local hatName = "ModColor_Hat_Dyes_Pink"
assert(created == 2 and kept == 2 and #hats == 4 and #hairs == 4 and #entries(collection, "FacialHair") == 3)
local added = hats.items[hatName]
assert(added.EntryId.text == hatName and added.EntryAsset.object:GetFullName() == "Class /Game/Outer." .. hatName)
local cloth = added.EntryAsset.object.VectorParameters.items.ClothColor
assert(cloth.R == 1 and cloth.G == 0 and math.abs(cloth.B - 0.3185) < 0.001, "sRGB was not converted")
local hair = hairs.items["ModColor_Hair_Dyes_Pink"].EntryAsset.object.VectorParameters.items
assert(hair.HairColor.R == 1 and hair.HairColor2.R == 1)
assert(hats.items.Hat2.EntryAsset.object:GetFullName() == "Class /Game/Hat2"
    and hats.items.Hat2.EntryAsset.object.VectorParameters.items.ClothColor.R == 0.5, "changed a game color")
tick(1000); tick(1000)
assert(created == 2, "installed again without a change")

-- Creation screen
local factory = object("/Script/UMG.Default__WidgetBlueprintLibrary")
local function widget() return object(nil, {Slot={Padding=9},
    ColorVisualizer={SetColorAndOpacity=function(self, value) self.value = value end},
    SetNamedAssetToPresent=function(self, name, asset) assert(asset:IsValid()); self.name = name.text end}) end
function factory:Create(player, class, owner) assert(player == owner and class == "Picker"); return widget() end
local function newGroup(count)
    local panel, joined = object(nil, {list={}}), {}
    function panel:GetChildrenCount() return #self.list end
    function panel:GetChildAt(i) return self.list[i+1] end
    function panel:HasChild(child) for _, w in ipairs(self.list) do if w == child then return true end end return false end
    function panel:AddChild(child)
        self.list[#self.list+1] = child
        child.Slot = {SetPadding=function(slot, padding) slot.Padding = padding end}
        return child.Slot
    end
    for i = 1, count do panel.list[i] = widget() end
    return object(nil, {ColorPickerGroupContent=panel, ColorPickerClass="Picker",
        ButtonGroup=object(nil, {AddWidget=function(_, w) joined[#joined+1] = w end})}), panel, joined
end
local function newScreen()
    local hatGroup, hatPanel, hatJoined = newGroup(6)
    local hairGroup, hairPanel = newGroup(0)
    return object(nil, {GetOwningPlayer=function() return kismet end, PageHat=object(nil, {ColorPickerGroup=hatGroup}),
        PageHair=object(nil, {HairColorPickerGroup=hairGroup})}), hatPanel, hairPanel, hatJoined
end
local screen, hatPanel, hairPanel, joined = newScreen()
notice(screen)
tick(250)
assert(#hatPanel.list == 7 and hatPanel.list[7].name == hatName and joined[1] == hatPanel.list[7])
assert(hatPanel.list[7].Slot.Padding == 9 and hatPanel.list[7].ColorVisualizer.value.R == 1)
assert(#hairPanel.list == 0, "added a button before the game filled the page")
hairPanel.list = {widget(), widget()}
tick(250); tick(250)
assert(#hatPanel.list == 7 and #hairPanel.list == 3, "a button was added twice or missed")
hatPanel.list = {widget(), widget()}
tick(250)
assert(#hatPanel.list == 3, "a refilled page lost its button")
kill(screen); tick(250)
assert(tick(250) == 0, "kept watching a closed screen")

-- A changed color repaints the same asset. A removed color keeps its asset for gnomes wearing it.
local removeBlue = cosmetics.addColor({mod="Dyes", id="Pink", slot="hat", color="#0000FF"})
tick(1000)
assert(created == 2 and #hats == 4 and cloth ~= added.EntryAsset.object.VectorParameters.items.ClothColor)
assert(added.EntryAsset.object.VectorParameters.items.ClothColor.B == 1)
removeHat(); assert(#cosmetics.colors() == 2, "a replaced color's removal still worked")
removeBlue(); tick(1000)
assert(#cosmetics.colors() == 1 and #hats == 4)
screen, hatPanel, hairPanel = newScreen()
hairPanel.list = {widget(), widget()}
notice(screen); tick(250)
assert(#hatPanel.list == 6 and #hairPanel.list == 3, "a removed color still has a button")

-- A fresh collection gets the colors again.
kill(collection); collection = newCollection(); tick(1000)
assert(#entries(collection, "Hair") == 4)

-- An unexpected layout must not be written to.
layoutBroken = true
cosmetics.addColor({mod="Dyes", id="Gold", slot="beard", color="#FFD700"})
tick(1000)
assert(#entries(collection, "FacialHair") == 3 and logged("unexpected layout"))
layoutBroken = false
stop(); stop()
assert(next(loops) == nil and notice(screen) == true and tick(250) == 0, "work continued after unload")
print = realPrint
