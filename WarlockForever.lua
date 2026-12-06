

-- Warlock Forever (working name): small helpers for warlocks.
--
-- 1. Shard Trim: when you cast Drain Soul (any rank) from an action bar and your soul
--    bag is full, deletes the Soul Shard in the soul bag's last slot in that same press,
--    so the new shard has room. Never touches your other bags.
-- 2. Soulstone: one button that uses your soulstone, or creates one if you have none.
-- 3. Pet 1-4: drag-to-bar macros whose ability you choose per demon.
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
local defaults = { shardTrim = true, announce = true, trimShadowburn = false }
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
local function Hidden(v) return issecretvalue and issecretvalue(v) end

local function IsSoulBag(bag)
  local free, family = C.GetContainerNumFreeSlots(bag)
  if Hidden(free) or Hidden(family) or type(family) ~= "number" then return false, 0 end
  return bit.band(family, SOUL_BAG_FAMILY) ~= 0, free
end

-- The only place anything is deleted. Every guard must pass, or nothing happens:
--  1. the bag is one of your equipped bags (never the backpack or the bank),
--  2. the game says it is a soul bag,
--  3. the item in that slot is a Soul Shard,
--  4. after picking it up, the item on the cursor is still a Soul Shard.
-- If any check fails after the pickup, the item is put straight back.
local function DeleteShardAt(bag, slot)
  if type(bag) ~= "number" or bag < FIRST_BAG or bag > LAST_BAG then return false end
  if not IsSoulBag(bag) then return false end
  local id = C.GetContainerItemID(bag, slot)
  if Hidden(id) or id ~= SHARD_ID then return false end
  if GetCursorInfo() then return false end -- never delete something you are holding
  C.PickupContainerItem(bag, slot)
  local kind, cursorID = GetCursorInfo()
  if kind == "item" and not Hidden(cursorID) and cursorID == SHARD_ID then
    DeleteCursorItem()
    return true
  end
  ClearCursor() -- not a shard after all: put it back
  return false
end

-- Only ever touches the soul bag: when every soul bag is full, deletes the one
-- Soul Shard in the last slot so the next shard has room. Other bags are never touched.
local function TrimShards()
  if not (db and db.shardTrim) or GetCursorInfo() then return end
  local soulBags = {}
  for bag = FIRST_BAG, LAST_BAG do
    if C.GetContainerNumSlots(bag) > 0 then
      local soul, free = IsSoulBag(bag)
      if soul then
        if free > 0 then return end -- there is room: nothing to do
        soulBags[#soulBags + 1] = bag
      end
    end
  end
  for _, bag in ipairs(soulBags) do
    local slot = C.GetContainerNumSlots(bag)
    if DeleteShardAt(bag, slot) then
      if db.announce then Say("soul bag full, deleted 1 Soul Shard from its last slot.") end
      return
    end
  end
end

-- Registered for down and up: a second click finds room in the bag and does nothing.
local trim = CreateFrame("Button", "WarlockForeverShardTrim", UIParent)
trim:RegisterForClicks("AnyDown", "AnyUp")
trim:SetScript("OnClick", function() Safe(TrimShards) end)

-- Drain Soul from any action bar button (the spell itself or your own macro) also
-- trims, in the same key press. The hook runs after the game's own UseAction.
local DRAIN_SOUL = { [1120] = true, [8288] = true, [8289] = true, [11675] = true }
local SHADOWBURN = { [17877] = true, [18867] = true, [18868] = true, [18869] = true, [18870] = true, [18871] = true }
local function IsDrainSoulAction(slot)
  local kind, id = GetActionInfo(slot)
  if kind == "macro" and GetMacroSpell then id = GetMacroSpell(id) kind = "spell" end
  return kind == "spell" and (DRAIN_SOUL[id] or (db and db.trimShadowburn and SHADOWBURN[id]))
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
-- 3. Pet 1-4: you pick what each one does for each demon
-- (Settings > Warlock Forever > Pet Bar); it switches with the demon you have out.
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
local PET_BUTTONS = 4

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

-- Hidden buttons: nothing new appears on screen and no key bindings are touched.
-- You drag "Pet 1-4" from the settings onto your own action bars; each is a macro
-- that clicks one of these, and its icon follows the demon you have out.
local petButtons = {}
for i = 1, PET_BUTTONS do
  local b = CreateFrame("Button", "WarlockForeverPet" .. i, UIParent, "SecureActionButtonTemplate")
  b:RegisterForClicks("AnyDown", "AnyUp")
  b:Hide()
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
  for i, b in ipairs(petButtons) do
    local slot, texture
    if layout and layout[i] then slot, texture = FindPetSlot(layout[i]) end
    b:SetAttribute("type", slot and "pet" or nil)
    b:SetAttribute("action", slot)
    b.texture = texture
  end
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

-- Icons come from the game itself (the real spell and item icons).
local function SpellIcon(id) return function() return GetSpellTexture(id) end end
local REMINDERS = {
  { key = "rArmor", label = "Demon Armor",
    icon = function() return GetSpellTexture(Known(706) and 706 or 687) end,
    check = function(b) return b and (Known(687) or Known(706)) and not HasAny(b, 687, 706) end },
  { key = "rPet", label = "No demon out", icon = SpellIcon(688),
    check = function(b)
      return b and Known(688) and not UnitExists("pet") and not IsMounted()
        and not HasAny(b, 18789, 18790, 18791, 18792) -- Demonic Sacrifice buffs: no pet on purpose
    end },
  { key = "rSoulLink", label = "Soul Link", icon = SpellIcon(19028),
    check = function(b) return b and Known(19028) and UnitExists("pet") and not UnitIsDead("pet") and not HasAny(b, 19028) end },
  { key = "rWeapon", label = "Weapon oil or stone",
    icon = function() return GetItemIcon(20749) or GetInventoryItemTexture("player", 16) end,
    check = function()
      return GetInventoryItemID("player", 16) and not GetWeaponEnchantInfo()
    end },
  { key = "rSoulstone", label = "Soulstone", icon = function() return GetItemIcon(16896) end,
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
defaults.remindLocked = false -- unlocked at first so you can drag them where you want

local ICON, SPACE = 36, 6
local remind = CreateFrame("Frame", "WarlockForeverReminders", UIParent)
remind:SetSize(ICON, ICON)
remind:SetPoint("CENTER", 0, 120)
remind:SetMovable(true)
remind:SetClampedToScreen(true)
remind.icons = {}
-- Shown only while the settings window is open and the reminders are unlocked.
remind.hint = remind:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
remind.hint:SetPoint("BOTTOM", remind, "TOP", 0, 4)
remind.hint:SetText("Drag to move")

local function SaveRemindPos()
  remind:StopMovingOrSizing()
  local point, _, rel, x, y = remind:GetPoint()
  db.remindPos = { point, rel, x, y }
end

local function RemindIcon(i)
  local f = remind.icons[i]
  if f then return f end
  f = CreateFrame("Frame", nil, remind)
  f:SetSize(ICON, ICON)
  f.border = f:CreateTexture(nil, "BACKGROUND")
  f.border:SetPoint("TOPLEFT", -1, 1)
  f.border:SetPoint("BOTTOMRIGHT", 1, -1)
  f.border:SetColorTexture(0, 0, 0, 1)
  f.tex = f:CreateTexture(nil, "ARTWORK")
  f.tex:SetAllPoints()
  f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() if not db.remindLocked then remind:StartMoving() end end)
  f:SetScript("OnDragStop", SaveRemindPos)
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.label or "")
    GameTooltip:AddLine("Missing. Drag to move; lock them in /wlf settings.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", GameTooltip_Hide)
  remind.icons[i] = f
  return f
end

-- preview: show every turned-on reminder (while the settings window is open,
-- so you can place them even when nothing is missing)
local function UpdateReminders()
  local preview = remind.preview
  if not db then return end
  local shown = {}
  if db.reminders and (preview or (not UnitIsDeadOrGhost("player") and not UnitOnTaxi("player"))) then
    local buffs = PlayerBuffs()
    for _, r in ipairs(REMINDERS) do
      if db[r.key] then
        local ok, missing = pcall(r.check, buffs)
        if preview or (ok and missing) then shown[#shown + 1] = r end
      end
    end
  end
  local unlocked = not db.remindLocked
  for i, r in ipairs(shown) do
    local f = RemindIcon(i)
    f:ClearAllPoints()
    f:SetPoint("LEFT", (i - 1) * (ICON + SPACE), 0)
    local ok, icon = pcall(r.icon)
    f.tex:SetTexture(ok and icon or 134400) -- 134400: the question-mark icon
    f.label = r.label
    f:EnableMouse(unlocked)
    f:Show()
  end
  for i = #shown + 1, #remind.icons do remind.icons[i]:Hide() end
  remind.hint:SetShown(preview and unlocked)
  remind:SetWidth(math.max(ICON, #shown * (ICON + SPACE) - SPACE))
  remind:SetFrameStrata(preview and "FULLSCREEN_DIALOG" or "MEDIUM")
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
    icon = function() return petButtons[i].texture or "INV_Misc_QuestionMark" end }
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
    db[key] = self:GetChecked() and true or false
    if onChange then Safe(onChange) end
  end)
  checks[key] = cb
end

local function BuildPanel()
  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("Warlock Forever")

  AddCheck(-48, "shardTrim", "Shard Trim: on Drain Soul, if the soul bag is full, delete its last shard")
  AddCheck(-76, "trimShadowburn", "Also on Shadowburn (it uses a shard itself, so a full bag drops by 2)", nil, 40)
  AddCheck(-104, "announce", "Chat line when a shard is deleted")

  local rhead = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  rhead:SetPoint("TOPLEFT", 16, -254)
  rhead:SetText("Reminders (icons when something is missing)")
  -- While this page is open and the reminders are unlocked, every turned-on reminder
  -- shows so you can drag them into place.
  local function RemindRefresh()
    remind.preview = panel:IsVisible() and not db.remindLocked
    UpdateReminders()
  end
  AddCheck(-276, "reminders", "Show reminders", RemindRefresh)
  for i, r in ipairs(REMINDERS) do
    AddCheck(-276 - i * 28, r.key, r.label, RemindRefresh, 40)
  end
  AddCheck(-276 - (#REMINDERS + 1) * 28, "remindLocked",
    "Lock reminders in place (unlocked: drag them to move)", RemindRefresh)
  panel:SetScript("OnHide", function() remind.preview = false Safe(UpdateReminders) end)

  local head = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  head:SetPoint("TOPLEFT", 16, -140)
  head:SetText("Drag to your action bar")
  local note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  note:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
  note:SetText("Each one becomes a character macro, so it stays on your bar. Pet 1-4 follow your demon.")

  for i, a in ipairs(ACTIONS) do
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(40, 40)
    b:SetPoint("TOPLEFT", 16 + (i - 1) * 56, -178)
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
    Safe(RemindRefresh)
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
    .. "Drag Pet 1-4 from the main page onto your action bars; each one uses the row for the demon you have out.")

  local cells = {}
  local CELL_W, ROW_H, LEFT = 128, 30, 96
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
    if db.remindPos then
      remind:ClearAllPoints()
      remind:SetPoint(db.remindPos[1], UIParent, db.remindPos[2], db.remindPos[3], db.remindPos[4])
    end
    self:UnregisterEvent("ADDON_LOADED")
    Safe(BuildPanel)
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET",
      "UNIT_AURA", "UNIT_INVENTORY_CHANGED", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
      self:RegisterEvent(e)
    end
    RefreshAll()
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
  elseif msg == "" then
    OpenSettings()
  else
    Say("Shard Trim " .. OnOff(db.shardTrim))
    Say("/wlf: settings window. /wlf trim | quiet | help")
    Say("Drain Soul macro: /click WarlockForeverShardTrim above /cast Drain Soul(Rank 1).")
    Say("Soulstone macro: /click WarlockForeverSoulstone (uses your soulstone, or creates one).")
  end
end
