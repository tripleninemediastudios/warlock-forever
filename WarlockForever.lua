-- Warlock Forever (working name): small helpers for warlocks.
--
-- 1. Shard Trim: keeps Soul Shards out of your other bags. Moves stray shards into the
--    soul bag, deletes ones that can't fit, and frees the soul bag's last slot when it
--    is full so the next Drain Soul shard lands there. The game blocks item deletes from
--    macro /run scripts, so this runs from a button: /click WarlockForeverShardTrim.
-- 2. Soulstone: one button that uses your soulstone, or creates one if you have none.
--    Drain Soul from your action bars trims too, in the same press.
-- 3. Pet bar: up to 6 buttons; you choose each one's ability per demon.
-- 4. Reminders for missing buffs and stones (each one optional).

local ADDON = ...
local SHARD_ID = 6265
local SOUL_BAG_FAMILY = 0x4
local FIRST_BAG, LAST_BAG = 1, 5 -- bag 5 covers the extra bag slot on this client

local C = C_Container

-- This client uses the newer C_Item / C_Spell / C_SpellBook names; older ones are fallbacks.
local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local GetItemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
local GetSpellTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
local function Known(id)
  if C_SpellBook and C_SpellBook.IsSpellInSpellBook and Enum.SpellBookSpellBank then
    return C_SpellBook.IsSpellInSpellBook(id, Enum.SpellBookSpellBank.Player, false)
  end
  if IsPlayerSpell then return IsPlayerSpell(id) end
  return IsSpellKnown(id)
end
local defaults = { shardTrim = true, announce = true, petBar = true, petBarLocked = false }
local db

local function Say(msg)
  print("|cff9482c9Warlock Forever:|r " .. msg)
end

-- Errors stay quiet: one short chat line, nothing pops up.
local function Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then Say("skipped an error (" .. tostring(err):sub(1, 120) .. ")") end
end

---------------------------------------------------------------------------
-- 1. Shard Trim
---------------------------------------------------------------------------
local function IsSoulBag(bag)
  local free, family = C.GetContainerNumFreeSlots(bag)
  return family and bit.band(family, SOUL_BAG_FAMILY) ~= 0, free
end

local function DeleteAt(bag, slot)
  C.PickupContainerItem(bag, slot)
  if GetCursorInfo() == "item" then
    DeleteCursorItem()
    return true
  end
  ClearCursor()
end

local function TrimShards()
  if not (db and db.shardTrim) or GetCursorInfo() then return end
  local soulBags, normalBags = {}, { 0 }
  for bag = FIRST_BAG, LAST_BAG do
    if C.GetContainerNumSlots(bag) > 0 then
      if IsSoulBag(bag) then soulBags[#soulBags + 1] = bag else normalBags[#normalBags + 1] = bag end
    end
  end
  if #soulBags == 0 then return end

  local emptySlots = {}
  for _, bag in ipairs(soulBags) do
    for slot = 1, C.GetContainerNumSlots(bag) do
      if not C.GetContainerItemID(bag, slot) then emptySlots[#emptySlots + 1] = { bag, slot } end
    end
  end

  -- Stray shards in normal bags: into the soul bag if there is room, else deleted.
  local moved, deleted = 0, 0
  for _, bag in ipairs(normalBags) do
    for slot = 1, C.GetContainerNumSlots(bag) do
      if C.GetContainerItemID(bag, slot) == SHARD_ID then
        local dest = table.remove(emptySlots, 1)
        if dest then
          C.PickupContainerItem(bag, slot)
          C.PickupContainerItem(dest[1], dest[2])
          ClearCursor()
          moved = moved + 1
        elseif DeleteAt(bag, slot) then
          deleted = deleted + 1
        end
      end
    end
  end

  -- Soul bag full: free its last slot for the next shard.
  if #emptySlots == 0 then
    for _, bag in ipairs(soulBags) do
      local slot = C.GetContainerNumSlots(bag)
      if C.GetContainerItemID(bag, slot) == SHARD_ID and DeleteAt(bag, slot) then
        deleted = deleted + 1
        break -- one free slot is enough
      end
    end
  end

  if db.announce and (moved > 0 or deleted > 0) then
    local parts = {}
    if moved > 0 then parts[#parts + 1] = "moved " .. moved .. " into the soul bag" end
    if deleted > 0 then parts[#parts + 1] = "deleted " .. deleted end
    Say("Soul Shards: " .. table.concat(parts, ", ") .. ".")
  end
end

-- Registered for down and up: a second click finds room in the bag and does nothing.
local trim = CreateFrame("Button", "WarlockForeverShardTrim", UIParent)
trim:RegisterForClicks("AnyDown", "AnyUp")
trim:SetScript("OnClick", function() Safe(TrimShards) end)

-- Drain Soul from any action bar button (the spell itself or your own macro) also
-- trims, in the same key press. The hook runs after the game's own UseAction.
local DRAIN_SOUL = { [1120] = true, [8288] = true, [8289] = true, [11675] = true }
local function IsDrainSoulAction(slot)
  local kind, id = GetActionInfo(slot)
  if kind == "macro" and GetMacroSpell then id = GetMacroSpell(id) kind = "spell" end
  return kind == "spell" and DRAIN_SOUL[id]
end
if UseAction then
  hooksecurefunc("UseAction", function(slot)
    Safe(function() if IsDrainSoulAction(slot) then TrimShards() end end)
  end)
end

---------------------------------------------------------------------------
-- 2. Soulstone: use it if you have one, otherwise create one.
-- Secure button, so the switch between use and create happens out of combat.
---------------------------------------------------------------------------
local SOULSTONES = { -- best first: { item ID, Create Soulstone spell ID }
  { 16896, 20757 }, -- Major
  { 16895, 20756 }, -- Greater
  { 16893, 20755 }, -- Soulstone
  { 16892, 20752 }, -- Lesser
  { 5232, 693 },    -- Minor
}
local stone = CreateFrame("Button", "WarlockForeverSoulstone", UIParent, "SecureActionButtonTemplate")
stone:RegisterForClicks("AnyDown")

local function UpdateSoulstone()
  if InCombatLockdown() then return end
  for _, s in ipairs(SOULSTONES) do
    if GetItemCount(s[1]) > 0 then
      stone:SetAttribute("spell", nil)
      stone:SetAttribute("type", "item")
      stone:SetAttribute("item", "item:" .. s[1])
      return
    end
  end
  for _, s in ipairs(SOULSTONES) do
    if Known(s[2]) then
      stone:SetAttribute("item", nil)
      stone:SetAttribute("type", "spell")
      stone:SetAttribute("spell", s[2])
      return
    end
  end
end

---------------------------------------------------------------------------
-- 3. Pet bar: up to 6 buttons. You pick what each button does for each demon
-- (Settings > Warlock Forever > Pet Bar); the bar switches with the demon you have out.
---------------------------------------------------------------------------
local PET_FAMILIES = { "Imp", "Voidwalker", "Succubus", "Felhunter" }
local PET_ABILITIES = {
  Imp        = { "Firebolt", "Fire Shield", "Phase Shift", "Blood Pact" },
  Voidwalker = { "Torment", "Suffering", "Sacrifice", "Consume Shadows" },
  Succubus   = { "Seduction", "Lash of Pain", "Soothing Kiss", "Lesser Invisibility" },
  Felhunter  = { "Spell Lock", "Devour Magic", "Tainted Blood", "Paranoia" },
}
-- Pet commands, as the pet bar names them (tokens with in-game text in _G).
local PET_COMMANDS = { "PET_ACTION_ATTACK", "PET_ACTION_FOLLOW", "PET_ACTION_WAIT",
  "PET_MODE_PASSIVE", "PET_MODE_DEFENSIVE", "PET_MODE_AGGRESSIVE" }
local PET_BUTTONS = 6
local SIZE, GAP = 36, 4

local function ChoiceLabel(choice)
  if not choice then return "(empty)" end
  return _G[choice] or choice
end

-- Everything a button can be set to for one demon: (empty), its abilities, then commands.
local function PetChoices(family)
  local list = { false }
  for _, s in ipairs(PET_ABILITIES[family]) do list[#list + 1] = s end
  for _, c in ipairs(PET_COMMANDS) do list[#list + 1] = c end
  return list
end

local function PetLayout(family)
  db.petLayout = db.petLayout or {}
  local layout = db.petLayout[family]
  if not layout then
    layout = {}
    for i = 1, PET_BUTTONS do layout[i] = PET_ABILITIES[family][i] or false end
    db.petLayout[family] = layout
  end
  return layout
end

local bar = CreateFrame("Frame", "WarlockForeverPetBar", UIParent)
bar:SetSize(SIZE, SIZE)
bar:SetPoint("CENTER", 0, -180)
bar:SetMovable(true)
bar:SetClampedToScreen(true)

local petButtons = {}
for i = 1, PET_BUTTONS do
  local b = CreateFrame("Button", "WarlockForeverPet" .. i, bar, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyDown")
  b:RegisterForDrag("LeftButton")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b:SetHighlightTexture("Interface\Buttons\ButtonHilight-Square", "ADD")
  b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
  b.key:SetPoint("TOPRIGHT", -2, -2)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  b:SetScript("OnDragStart", function()
    if db and not db.petBarLocked and IsShiftKeyDown() and not InCombatLockdown() then bar:StartMoving() end
  end)
  b:SetScript("OnDragStop", function()
    bar:StopMovingOrSizing()
    local point, _, rel, x, y = bar:GetPoint()
    db.petBarPos = { point, rel, x, y }
  end)
  b:SetScript("OnEnter", function(self)
    if not self.petSlot then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetPetAction(self.petSlot)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", GameTooltip_Hide)
  petButtons[i] = b
end

-- Finds an ability or command on the pet's own action bar (slots 1-10).
local function FindPetSlot(choice)
  for slot = 1, NUM_PET_ACTION_SLOTS or 10 do
    local name, texture, isToken = GetPetActionInfo(slot)
    if name == choice then
      if isToken then texture = _G[texture] or texture end
      return slot, texture
    end
  end
end

local function UpdatePetBar()
  if InCombatLockdown() or not db then return end
  local family = UnitExists("pet") and UnitCreatureFamily("pet")
  local layout = family and PET_ABILITIES[family] and PetLayout(family)
  local shown = 0
  for i, b in ipairs(petButtons) do
    local slot, texture
    if layout and layout[i] then slot, texture = FindPetSlot(layout[i]) end
    b.petSlot = slot
    b:SetAttribute("type", slot and "pet" or nil)
    b:SetAttribute("action", slot)
    b.icon:SetTexture(texture)
    if layout and layout[i] then
      b:ClearAllPoints()
      b:SetPoint("LEFT", shown * (SIZE + GAP), 0)
      shown = shown + 1
      b:Show()
    else
      b:Hide()
    end
    local key = GetBindingKey("CLICK WarlockForeverPet" .. i .. ":LeftButton")
    b.key:SetText(key and GetBindingText(key, true) or "")
  end
  bar:SetWidth(math.max(SIZE, shown * (SIZE + GAP) - GAP))
  bar:SetShown(db.petBar and shown > 0)
end

local function UpdatePetCooldowns()
  for _, b in ipairs(petButtons) do
    if b.petSlot then
      local start, duration, enable = GetPetActionCooldown(b.petSlot)
      CooldownFrame_Set(b.cd, start, duration, enable)
    else
      b.cd:Clear()
    end
  end
end

---------------------------------------------------------------------------
-- Key bindings (Options > Key Bindings > AddOns > Warlock Forever)
---------------------------------------------------------------------------
BINDING_HEADER_WARLOCKFOREVER = "Warlock Forever"
_G["BINDING_NAME_CLICK WarlockForeverShardTrim:LeftButton"] = "Shard Trim"
_G["BINDING_NAME_CLICK WarlockForeverSoulstone:LeftButton"] = "Soulstone (use or create)"
for i = 1, PET_BUTTONS do
  _G["BINDING_NAME_CLICK WarlockForeverPet" .. i .. ":LeftButton"] = "Pet ability " .. i
end

---------------------------------------------------------------------------
-- 4. Reminders: icons that show when something you'd want up is missing.
-- Each one can be turned on or off in the settings. Shift-drag to move.
---------------------------------------------------------------------------
local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return (GetSpellInfo(id)) end

-- Player buff names. Returns nil when the game hides one (it does in some places):
-- then buff reminders stay quiet rather than guess.
local function PlayerBuffs()
  local names = {}
  for i = 1, 40 do
    local name
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
      if not ok then return nil end
      name = a and a.name
    else
      name = UnitBuff("player", i)
    end
    if name == nil then break end
    if issecretvalue and issecretvalue(name) then return nil end
    names[name] = true
  end
  return names
end

local function HasAny(buffs, ...)
  for i = 1, select("#", ...) do
    local n = SpellName((select(i, ...)))
    if n and buffs[n] then return true end
  end
end

local function ItemReady(id)
  local start = (C_Container and C_Container.GetItemCooldown or GetItemCooldown)(id)
  return start == 0
end

local REMINDERS = {
  { key = "rArmor", label = "Demon Armor", icon = "Spell_Shadow_RagingScream",
    check = function(b) return b and (Known(687) or Known(706)) and not HasAny(b, 687, 706) end },
  { key = "rPet", label = "Demon", icon = "Spell_Shadow_SummonImp",
    check = function(b)
      return b and Known(688) and not UnitExists("pet") and not IsMounted()
        and not HasAny(b, 18789, 18790, 18791, 18792) -- Demonic Sacrifice buffs: no pet on purpose
    end },
  { key = "rSoulLink", label = "Soul Link", icon = "Spell_Shadow_GatherShadows",
    check = function(b) return b and Known(19028) and UnitExists("pet") and not UnitIsDead("pet") and not HasAny(b, 19028) end },
  { key = "rWeapon", label = "Weapon", icon = "INV_Stone_02",
    check = function()
      return GetInventoryItemID("player", 16) and not GetWeaponEnchantInfo()
    end },
  { key = "rSoulstone", label = "Soulstone", icon = "Spell_Shadow_SoulGem",
    check = function()
      for _, s in ipairs(SOULSTONES) do
        if GetItemCount(s[1]) > 0 then return ItemReady(s[1]) end
      end
      for _, s in ipairs(SOULSTONES) do
        if Known(s[2]) then return GetItemCount(SHARD_ID) > 0 and ItemReady(s[1]) end
      end
    end },
}
for _, r in ipairs(REMINDERS) do defaults[r.key] = true end
defaults.reminders = true

local remind = CreateFrame("Frame", "WarlockForeverReminders", UIParent)
remind:SetSize(1, 34)
remind:SetPoint("CENTER", 0, 120)
remind:SetMovable(true)
remind:SetClampedToScreen(true)
remind:EnableMouse(true)
remind:RegisterForDrag("LeftButton")
remind:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
remind:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, rel, x, y = self:GetPoint()
  db.remindPos = { point, rel, x, y }
end)
remind.icons = {}

local function UpdateReminders()
  if not db then return end
  local shown = {}
  if db.reminders and not UnitIsDeadOrGhost("player") and not UnitOnTaxi("player") then
    local buffs = PlayerBuffs()
    for _, r in ipairs(REMINDERS) do
      if db[r.key] then
        local ok, missing = pcall(r.check, buffs)
        if ok and missing then shown[#shown + 1] = r end
      end
    end
  end
  for i, r in ipairs(shown) do
    local f = remind.icons[i]
    if not f then
      f = CreateFrame("Frame", nil, remind)
      f:SetSize(34, 34)
      f.tex = f:CreateTexture(nil, "ARTWORK")
      f.tex:SetAllPoints()
      f.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      f.text:SetPoint("TOP", f, "BOTTOM", 0, -2)
      remind.icons[i] = f
    end
    f:ClearAllPoints()
    f:SetPoint("LEFT", (i - 1) * 46, 0)
    f.tex:SetTexture("Interface\\Icons\\" .. r.icon)
    f.text:SetText(r.label)
    f:Show()
  end
  for i = #shown + 1, #remind.icons do remind.icons[i]:Hide() end
  remind:SetWidth(math.max(1, #shown * 46 - 12))
  remind:SetShown(#shown > 0)
end

---------------------------------------------------------------------------
-- Draggable actions: the settings window makes a character macro that clicks our
-- button and puts it on your cursor, so you drop it on any action bar like a spell.
-- Soulstone and pet macros keep their icons in step with what the button will do.
---------------------------------------------------------------------------
local SHARD_ICON = "INV_Misc_Gem_Amethyst_02"
local ACTIONS = {
  { key = "drain", label = "Drain Soul", macro = "WLF Drain Soul",
    body = "#showtooltip\n/click WarlockForeverShardTrim\n/cast Drain Soul(Rank 1)",
    icon = function() return "INV_Misc_QuestionMark" end },
  { key = "trim", label = "Shard Trim", macro = "WLF Shard Trim",
    body = "/click WarlockForeverShardTrim", icon = function() return SHARD_ICON end },
  { key = "stone", label = "Soulstone", macro = "WLF Soulstone",
    body = "/click WarlockForeverSoulstone",
    icon = function()
      local t = stone:GetAttribute("type")
      if t == "item" then return GetItemIcon(tonumber((stone:GetAttribute("item") or ""):match("%d+"))) end
      if t == "spell" then return GetSpellTexture(stone:GetAttribute("spell")) end
      return GetItemIcon(5232)
    end },
}
for i = 1, PET_BUTTONS do
  ACTIONS[#ACTIONS + 1] = { key = "pet" .. i, label = "Pet " .. i, macro = "WLF Pet " .. i,
    body = "/click WarlockForeverPet" .. i,
    icon = function() return petButtons[i].icon:GetTexture() or "INV_Misc_QuestionMark" end }
end

local function MacroIcon(a) return a.icon() or "INV_Misc_QuestionMark" end

-- Makes (or refreshes) the macro and picks it up. Called from a click or drag.
local function PickupAction(a)
  if InCombatLockdown() then return Say("can't make macros in combat.") end
  local index = GetMacroIndexByName(a.macro)
  if index == 0 then
    local _, perChar = GetNumMacros()
    if perChar >= (MAX_CHARACTER_MACROS or 18) then
      return Say("your character macro list is full. Delete one and try again.")
    end
    index = CreateMacro(a.macro, MacroIcon(a), a.body, true)
  else
    EditMacro(index, a.macro, MacroIcon(a), a.body)
  end
  if index and index > 0 then PickupMacro(index) end
end

-- Keeps existing macro icons current (out of combat only).
local macroIcons = {}
local function UpdateMacroIcons()
  if InCombatLockdown() then return end
  for _, a in ipairs(ACTIONS) do
    if a.key ~= "drain" then
      local index = GetMacroIndexByName(a.macro)
      local icon = MacroIcon(a)
      if index > 0 and macroIcons[a.key] ~= icon then
        macroIcons[a.key] = icon
        EditMacro(index, a.macro, icon, a.body)
      end
    end
  end
end

---------------------------------------------------------------------------
-- Settings window (Options > AddOns > Warlock Forever, or /wlf)
---------------------------------------------------------------------------
local panel = CreateFrame("Frame")
panel.name = "Warlock Forever"
local settingsCategory
local checks = {}

local function AddCheck(y, key, label, onChange, x)
  local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x or 16, y)
  local text = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  text:SetText(label)
  cb:SetScript("OnClick", function(self)
    if InCombatLockdown() and onChange and onChange ~= UpdateReminders then
      self:SetChecked(db[key])
      return Say("can't change that in combat.")
    end
    db[key] = self:GetChecked() and true or false
    if onChange then Safe(onChange) end
  end)
  checks[key] = cb
end

local function BuildPanel()
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Warlock Forever")

  AddCheck(-48, "shardTrim", "Shard Trim: keep Soul Shards in your soul bag")
  AddCheck(-76, "announce", "Chat line when shards are moved or deleted")
  AddCheck(-104, "petBar", "Show the pet bar", UpdatePetBar)
  AddCheck(-132, "petBarLocked", "Lock the pet bar (unlocked: Shift-drag to move)")

  local rhead = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  rhead:SetPoint("TOPLEFT", 16, -290)
  rhead:SetText("Reminders (icons when something is missing; Shift-drag them to move)")
  AddCheck(-312, "reminders", "Show reminders", UpdateReminders)
  for i, r in ipairs(REMINDERS) do
    AddCheck(-312 - i * 28, r.key, r.label, UpdateReminders, 40)
  end

  local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  head:SetPoint("TOPLEFT", 16, -176)
  head:SetText("Drag to your action bar")
  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  note:SetText("Each one becomes a character macro, so it stays on your bar. Pet 1-6 follow your demon.")

  for i, a in ipairs(ACTIONS) do
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(40, 40)
    b:SetPoint("TOPLEFT", 16 + (i - 1) * 56, -214)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("TOP", b, "BOTTOM", 0, -4)
    label:SetWidth(54)
    label:SetText(a.label)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() Safe(PickupAction, a) end)
    b:SetScript("OnClick", function() Safe(PickupAction, a) end)
    b:SetScript("OnShow", function(self) Safe(function()
      local icon = MacroIcon(a)
      self.icon:SetTexture(type(icon) == "string" and not icon:find("\\") and ("Interface\\Icons\\" .. icon) or icon)
    end) end)
    b:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(a.label)
      GameTooltip:AddLine("Drag to an action bar (or click, then click a bar slot).", 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
  end

  panel:SetScript("OnShow", function()
    for key, cb in pairs(checks) do cb:SetChecked(db[key]) end
  end)

  -- Pet Bar page: one row per demon, one cell per button.
  -- Left-click a cell for the next choice, right-click for the previous one.
  local petPanel = CreateFrame("Frame")
  petPanel.name = "Pet Bar"
  petPanel.parent = panel.name
  local ptitle = petPanel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  ptitle:SetPoint("TOPLEFT", 16, -16)
  ptitle:SetText("Pet Bar")
  local pnote = petPanel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  pnote:SetPoint("TOPLEFT", ptitle, "BOTTOMLEFT", 0, -6)
  pnote:SetWidth(600)
  pnote:SetJustifyH("LEFT")
  pnote:SetText("Pick what each button does for each demon. Left-click a box for the next choice, right-click for the previous. "
    .. "The bar shows the row for the demon you have out; empty buttons are hidden. Bind keys under Key Bindings > AddOns.")

  local cells = {}
  local CELL_W, ROW_H, LEFT = 88, 30, 96
  for c = 1, PET_BUTTONS do
    local h = petPanel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", LEFT + (c - 1) * CELL_W, -80)
    h:SetWidth(CELL_W - 4)
    h:SetText("Button " .. c)
  end
  for r, family in ipairs(PET_FAMILIES) do
    local name = petPanel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetPoint("TOPLEFT", 16, -100 - (r - 1) * ROW_H - 6)
    name:SetText(family)
    for c = 1, PET_BUTTONS do
      local cell = CreateFrame("Button", nil, petPanel, "UIPanelButtonTemplate")
      cell:SetSize(CELL_W - 4, 24)
      cell:SetPoint("TOPLEFT", LEFT + (c - 1) * CELL_W, -100 - (r - 1) * ROW_H)
      cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      cell:SetNormalFontObject("GameFontHighlightSmall")
      cell.Refresh = function(self) self:SetText(ChoiceLabel(PetLayout(family)[c])) end
      cell:SetScript("OnClick", function(self, button)
        if InCombatLockdown() then return Say("can't change the pet bar in combat.") end
        local layout, choices = PetLayout(family), PetChoices(family)
        local at = 1
        for i, v in ipairs(choices) do if v == layout[c] then at = i end end
        at = at + (button == "RightButton" and -1 or 1)
        if at < 1 then at = #choices elseif at > #choices then at = 1 end
        layout[c] = choices[at]
        self:Refresh()
        Safe(UpdatePetBar)
        Safe(UpdateMacroIcons)
      end)
      cells[#cells + 1] = cell
    end
  end
  local reset = CreateFrame("Button", nil, petPanel, "UIPanelButtonTemplate")
  reset:SetSize(140, 24)
  reset:SetPoint("TOPLEFT", 16, -100 - #PET_FAMILIES * ROW_H - 12)
  reset:SetText("Reset to defaults")
  reset:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    db.petLayout = nil
    for _, cell in ipairs(cells) do cell:Refresh() end
    Safe(UpdatePetBar)
    Safe(UpdateMacroIcons)
  end)
  petPanel:SetScript("OnShow", function() Safe(function()
    for _, cell in ipairs(cells) do cell:Refresh() end
  end) end)

  if Settings and Settings.RegisterCanvasLayoutCategory then
    settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterCanvasLayoutSubcategory(settingsCategory, petPanel, petPanel.name)
    Settings.RegisterAddOnCategory(settingsCategory)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
    InterfaceOptions_AddCategory(petPanel)
  end
end

local function OpenSettings()
  if settingsCategory then
    Settings.OpenToCategory(settingsCategory:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function RefreshAll()
  Safe(UpdateSoulstone)
  Safe(UpdatePetBar)
  Safe(UpdatePetCooldowns)
  Safe(UpdateMacroIcons)
  Safe(UpdateReminders)
end

-- Weapon oils and soulstone cooldowns run out without an event: check every few seconds.
C_Timer.NewTicker(5, function() Safe(UpdateReminders) end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    WarlockForeverDB = WarlockForeverDB or {}
    db = WarlockForeverDB
    for k, v in pairs(defaults) do
      if db[k] == nil then db[k] = v end
    end
    if db.petBarPos then
      bar:ClearAllPoints()
      bar:SetPoint(db.petBarPos[1], UIParent, db.petBarPos[2], db.petBarPos[3], db.petBarPos[4])
    end
    if db.remindPos then
      remind:ClearAllPoints()
      remind:SetPoint(db.remindPos[1], UIParent, db.remindPos[2], db.remindPos[3], db.remindPos[4])
    end
    self:UnregisterEvent("ADDON_LOADED")
    Safe(BuildPanel)
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET", "UPDATE_BINDINGS", "PET_BAR_UPDATE_COOLDOWN",
      "UNIT_AURA", "UNIT_INVENTORY_CHANGED", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
      self:RegisterEvent(e)
    end
    RefreshAll()
  elseif event == "PET_BAR_UPDATE_COOLDOWN" then
    Safe(UpdatePetCooldowns)
  elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED" then
    if arg1 == "player" or arg1 == "pet" then Safe(UpdateReminders) end
  elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    Safe(UpdateReminders)
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(UpdateSoulstone)
    Safe(UpdateMacroIcons)
    Safe(UpdateReminders)
  elseif event == "UNIT_PET" and arg1 ~= "player" then
    return
  else
    RefreshAll()
  end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end

SLASH_WARLOCKFOREVER1 = "/wlf"
SLASH_WARLOCKFOREVER2 = "/warlockforever"
SlashCmdList.WARLOCKFOREVER = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "trim" then
    db.shardTrim = not db.shardTrim
    Say("Shard Trim " .. OnOff(db.shardTrim))
  elseif msg == "quiet" then
    db.announce = not db.announce
    Say("Shard Trim chat message " .. OnOff(db.announce))
  elseif msg == "pet" then
    if InCombatLockdown() then return Say("can't change the pet bar in combat.") end
    db.petBar = not db.petBar
    Say("pet bar " .. OnOff(db.petBar))
    Safe(UpdatePetBar)
  elseif msg == "lock" then
    db.petBarLocked = not db.petBarLocked
    Say("pet bar " .. (db.petBarLocked and "locked" or "unlocked (Shift-drag to move)"))
  elseif msg == "" then
    OpenSettings()
  else
    Say("Shard Trim " .. OnOff(db.shardTrim) .. ", pet bar " .. OnOff(db.petBar))
    Say("/wlf: settings window. /wlf trim | quiet | pet | lock | help")
    Say("Drain Soul macro: /click WarlockForeverShardTrim above /cast Drain Soul(Rank 1).")
    Say("Soulstone macro: /click WarlockForeverSoulstone (uses your soulstone, or creates one).")
    Say("Key bindings: Options > Key Bindings > AddOns > Warlock Forever.")
  end
end
