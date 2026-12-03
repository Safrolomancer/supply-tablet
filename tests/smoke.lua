local modPath = assert(arg[1], "Pass the path to a fresh copy of the mod package.")
local entryPoint = modPath .. "/Lua/Autorun/supply_tablet.lua"
local savePath = modPath .. "/supply_tablet_data.lua"
local existingSave = io.open(savePath, "r")
if existingSave then
    existingSave:close()
    error("Run this test against a copy without an existing manifest.")
end

local controls = {}
local patched
local frame = {
    RectTransform = {},
    ClearChildren = function()
        controls = {}
    end
}

local function control(kind, text)
    local widget = { kind = kind, Text = text, RectTransform = {}, TextBlock = {} }
    controls[#controls + 1] = widget
    return widget
end

Color = function()
    return {}
end

Vector2 = function(x, y)
    return { x, y }
end

GUI = {
    Alignment = { Center = "center", Left = "left" },
    Anchor = { Center = "center", CenterLeft = "centerleft" },
    RectTransform = function()
        return {}
    end,
    LayoutGroup = function()
        return { RectTransform = {} }
    end,
    ListBox = function()
        return { Content = { RectTransform = {} } }
    end,
    TextBlock = function(_, text)
        return control("label", text)
    end,
    TextBox = function(_, text)
        return control("input", text)
    end,
    Button = function(_, text)
        return control("button", text)
    end,
    DropDown = function(_, text)
        local menu = control("filter", text)
        menu.AddItem = function() end
        menu.SelectItem = function() end
        return menu
    end
}

Hook = {
    HookMethodType = { After = "after" },
    Patch = function(_, target, method, callback, phase)
        assert(target == "Barotrauma.Items.Components.CustomInterface")
        assert(method == "CreateGUI" and phase == "after")
        patched = callback
    end
}

local function find(kind, text, prefix)
    for _, widget in ipairs(controls) do
        if widget.kind == kind and (widget.Text == text or (prefix and widget.Text:sub(1, #text) == text)) then
            return widget
        end
    end
    error("Missing " .. kind .. ": " .. text)
end

local function click(text, prefix)
    assert(find("button", text, prefix).OnClicked())
end

local function enter(widget, value)
    widget.Text = value
    widget.OnTextChangedDelegate(widget)
end

local function openTablet()
    patched({
        GuiFrame = frame,
        Item = { Prefab = { Identifier = { Value = "supplytablet" } } }
    })
end

local function startup()
    SupplyTablet = nil
    patched = nil
    assert(loadfile(entryPoint))(modPath)
    assert(patched, "The client hook did not register.")
    openTablet()
end

SERVER = true
assert(loadfile(entryPoint))(modPath)
assert(patched == nil, "The server registered a client UI hook.")
SERVER = false

startup()
assert(#SupplyTablet.purchases == 0)
find("label", "BAROTRAUMA SUPPLY TABLET")
find("label", "SUPPLY LINK: ONLINE | CATALOG: 345 ITEMS", true)

click("SCAN CATALOG")
enter(find("input", ""), " bandage ")
click("SCAN")
find("filter", "Category filter").OnSelected(nil, "medical")
find("filter", "Merchant filter").OnSelected(nil, "medical")
click("Bandage | ", true)
click("ADD SELECTED ITEM TO PURCHASE LIST")
assert(#SupplyTablet.purchases == 1)
assert(SupplyTablet.purchases[1].gameIdentifier == "antibleeding1")
assert(SupplyTablet.purchases[1].cost == 30)

local itemName = 'Bandage "reserve"'
enter(find("input", "Bandage"), itemName)
for _, widget in ipairs(controls) do
    if widget.ToolTip == "Amount" then enter(widget, " 3 ") end
    if widget.ToolTip == "Cost" then enter(widget, "25") end
end
click("APPLY")
click("BOUGHT")
click("+1")
assert(SupplyTablet.purchases[1].name == itemName)
assert(SupplyTablet.purchases[1].amount == 4 and SupplyTablet.purchases[1].cost == 25)
assert(SupplyTablet.purchases[1].bought)

click("ADD CREW")
enter(find("input", ""), "Test recruit")
click("ADD CREW TO PURCHASE LIST")
assert(#SupplyTablet.purchases == 2 and SupplyTablet.purchases[2].type == "crew")
click("SORT BY COST")
assert(SupplyTablet.purchases[1].type == "item")
enter(find("input", ""), "recruit")
click("FILTER")
click("[OPEN] CREW", true)

click("REPORTS")
find("label", "Total cost: 1100 mk")
find("label", "Not bought: 1 | 1000 mk")
find("label", "Bought: 1 | 100 mk")
find("label", "Medical: 1 purchases, 100 mk")

startup()
local item = SupplyTablet.purchases[1]
assert(item.name == itemName and item.amount == 4 and item.bought)
assert(SupplyTablet.purchases[2].name == "Test recruit")
click("PURCHASES")
click("CLEAR BOUGHT")
assert(#SupplyTablet.purchases == 1 and SupplyTablet.purchases[1].type == "crew")
click("[OPEN] CREW", true)
click("REMOVE")
assert(#SupplyTablet.purchases == 0)

click("ADD ITEM")
click("MED STARTER")
assert(#SupplyTablet.purchases == 5)
click("CLEAR ALL")
startup()
assert(#SupplyTablet.purchases == 0)
assert(os.remove(savePath))
print("Supply Tablet smoke test passed.")
