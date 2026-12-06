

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
local defaults = { shardTrim = true, announce = true }
local db

local function Say(msg)
  print("|cff9482c9Warlock Forever:|r " .. msg)
end

-- Safety net (same as Simple Session Tracker): an error never interrupts play.
-- No error popups, no repeats: the failing step is skipped, the addon keeps going,
-- the details are saved (WarlockForeverDB.errors, written on /reload or logout), and
-- at most 3 short chat lines a session say so, never the same one twice.
local oopsSeen, oopsShown = {}, 0
local function Oops(where, err)
  local msg = tostring(err)
  if oopsSeen[msg] then return end
  oopsSeen[msg] = true
  if db then
    db.errors = db.errors or {}
    local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    table.insert(db.errors, 1, { when = date("%Y-%m-%d %H:%M:%S"), where = where, msg = msg,
      version = GetMeta and GetMeta("WarlockForever", "Version") or "?",
      stack = debugstack and debugstack(3, 8, 0) or nil })
    for i = #db.errors, 11, -1 do db.errors[i] = nil end
  end
  oopsShown = oopsShown + 1
  if oopsShown <= 3 then
    local brief = msg:gsub("^.-%.lua:(%d+):%s*", "line %1: ")
    if #brief > 90 then brief = brief:sub(1, 87) .. "..." end
    print("|cff9482c9Warlock Forever:|r |cffff9966error (" .. where .. "): " .. brief
      .. "|r  |cff999999kept going, saved for a bug report|r")
  end
end

-- Runs fn; an error goes to Oops instead of a popup.
local function Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then Oops("addon", err) end
end

-- Same, as a script handler.
local function Guard(where, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then Oops(where, err) end
  end
end

-- Wraps the scripts already set on a frame (and, with deep, on all its children).
-- Only for the addon's own plain frames: never secure buttons, which must stay untouched.
local GUARDED = { "OnClick", "OnEnter", "OnLeave", "OnDragStart", "OnDragStop", "OnShow", "OnHide", "OnEvent" }
local function GuardScripts(frame, where, deep)
  for _, s in ipairs(GUARDED) do
    if frame:HasScript(s) then
      local h = frame:GetScript(s)
      if h then frame:SetScript(s, Guard(where, h)) end
    end
  end
  if deep then
    for _, child in ipairs({ frame:GetChildren() }) do GuardScripts(child, where, true) end
  end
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
  GuardScripts(f, "reminders")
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
defaults.drainRank = 1 -- 1-4, or 0 for your highest rank

local function DrainCast()
  local rank = db and db.drainRank or 1
  if rank == 0 then return "/cast Drain Soul" end
  return "/cast Drain Soul(Rank " .. rank .. ")"
end

local ACTIONS = {
  { key = "drain", label = "Drain Soul", macro = "WLF Drain Soul",
    body = function() return "#showtooltip\n/click WarlockForeverShardTrim\n" .. DrainCast() end,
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
-- Pet macros are plain /cast lines with [pet:Imp]-style conditions, so the game itself
-- swaps the button's icon (#showtooltip) and ability the moment you change demons,
-- in combat too. Pet commands use their own slash commands with the same condition.
local PET_SLASH = {
  PET_ACTION_ATTACK = "/petattack", PET_ACTION_FOLLOW = "/petfollow", PET_ACTION_WAIT = "/petstay",
  PET_MODE_PASSIVE = "/petpassive", PET_MODE_DEFENSIVE = "/petdefensive", PET_MODE_AGGRESSIVE = "/petaggressive",
}
local function PetMacroBody(i)
  local casts, lines = {}, {}
  for _, family in ipairs(PET_FAMILIES) do
    local choice = PetLayout(family)[i]
    if choice and PET_SLASH[choice] then
      lines[#lines + 1] = PET_SLASH[choice] .. " [pet:" .. family .. "]"
    elseif choice then
      casts[#casts + 1] = "[pet:" .. family .. "] " .. choice
    end
  end
  local body = "#showtooltip"
  if #casts > 0 then body = body .. "\n/cast " .. table.concat(casts, "; ") end
  if #lines > 0 then body = body .. "\n" .. table.concat(lines, "\n") end
  return body
end

local PET_ACTIONS = {}
for i = 1, PET_BUTTONS do
  local a = { key = "pet" .. i, label = "Pet " .. i, macro = "WLF Pet " .. i,
    body = function() return PetMacroBody(i) end,
    icon = function() return "INV_Misc_QuestionMark" end,
    panelIcon = function() return petButtons[i].texture or "INV_Misc_QuestionMark" end }
  ACTIONS[#ACTIONS + 1] = a
  PET_ACTIONS[i] = a
end

local function MacroIcon(a) return a.icon() or "INV_Misc_QuestionMark" end
local function MacroBody(a) return type(a.body) == "function" and a.body() or a.body end

-- Makes (or refreshes) the macro and picks it up. Called from a click or drag.
local function PickupAction(a)
  if InCombatLockdown() then return Say("can't make macros in combat.") end
  local index = GetMacroIndexByName(a.macro)
  if index == 0 then
    local _, perChar = GetNumMacros()
    if perChar >= (MAX_CHARACTER_MACROS or 18) then
      return Say("your character macro list is full. Delete one and try again.")
    end
    index = CreateMacro(a.macro, MacroIcon(a), MacroBody(a), true)
  else
    EditMacro(index, a.macro, MacroIcon(a), MacroBody(a))
  end
  if index and index > 0 then PickupMacro(index) end
end

-- Keeps existing macros current: icons, and the Drain Soul rank (out of combat only).
local macroState = {}
local function UpdateMacroIcons()
  if InCombatLockdown() then return end
  for _, a in ipairs(ACTIONS) do
    local index = GetMacroIndexByName(a.macro)
    local icon, body = MacroIcon(a), MacroBody(a)
    local state = tostring(icon) .. "|" .. body
    if index > 0 and macroState[a.key] ~= state then
      macroState[a.key] = state
      EditMacro(index, a.macro, icon, body)
    end
  end
end

---------------------------------------------------------------------------
-- Settings window (/wlf): its own small window in the same flat style as
-- Simple Session Tracker. Built on first open only, so it costs nothing until used.
---------------------------------------------------------------------------
local panel
local panelError

local function Tip(owner, title, text)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title)
  if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
  GameTooltip:Show()
end

local function BuildPanel()
  local o = CreateFrame("Frame", "WarlockForeverOptions", UIParent)
  panel = o
  o:SetSize(700, 400) -- height set at the end
  o:SetPoint("CENTER")
  o:SetFrameStrata("HIGH")
  o:SetToplevel(true)
  o:SetClampedToScreen(true)
  o:SetMovable(true)
  o:EnableMouse(true)
  o:RegisterForDrag("LeftButton")
  o:SetScript("OnDragStart", o.StartMoving)
  o:SetScript("OnDragStop", o.StopMovingOrSizing)
  o:Hide()

  local bg = o:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.06, 0.06, 0.07, 0.95)
  local head = o:CreateTexture(nil, "ARTWORK")
  head:SetPoint("TOPLEFT")
  head:SetPoint("TOPRIGHT")
  head:SetHeight(26)
  head:SetColorTexture(0.12, 0.12, 0.14, 1)
  local title = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -7)
  title:SetText("Warlock Forever settings")
  -- flat X (not on Blizzard's Esc list: that taints the game's Esc handling)
  local close = CreateFrame("Button", nil, o)
  close:SetSize(22, 22)
  close:SetPoint("TOPRIGHT", -4, -2)
  local cx = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cx:SetPoint("CENTER")
  cx:SetText("X")
  close:SetScript("OnClick", function() o:Hide() end)
  close:SetScript("OnEnter", function(self) cx:SetTextColor(1, 0.3, 0.3) Tip(self, "Close", "Open again with /wlf.") end)
  close:SetScript("OnLeave", function() cx:SetTextColor(1, 1, 1) GameTooltip:Hide() end)

  local y, x = -36, 14
  local refreshers = {}
  local function Section(text)
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", x, y)
    h:SetText(text)
    y = y - 16
  end
  local function Box(label, key, tip, indent, after)
    local cb = CreateFrame("CheckButton", nil, o, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x + (indent or 0), y)
    local t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    t:SetText(label)
    cb:SetScript("OnClick", function(self)
      db[key] = self:GetChecked() and true or false
      if after then Safe(after) end
    end)
    if tip then
      cb:SetScript("OnEnter", function(self) Tip(self, label, tip) end)
      cb:SetScript("OnLeave", GameTooltip_Hide)
    end
    refreshers[#refreshers + 1] = function() cb:SetChecked(db[key]) end
    y = y - 24
    return cb
  end

  -- Icon you drag onto an action bar (or click, then click a bar slot).
  local function DragButton(a, bx, by, showLabel)
    local b = CreateFrame("Button", nil, o)
    b:SetSize(36, 36)
    b:SetPoint("TOPLEFT", bx, by)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    if showLabel then
      local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      label:SetPoint("TOP", b, "BOTTOM", 0, -3)
      label:SetText(a.label)
    end
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() Safe(PickupAction, a) end)
    b:SetScript("OnClick", function() Safe(PickupAction, a) end)
    b.Refresh = function(self)
      local icon = a.panelIcon and a.panelIcon() or MacroIcon(a)
      if type(icon) == "string" and not icon:find("\\") then icon = "Interface\\Icons\\" .. icon end
      self.icon:SetTexture(icon)
    end
    b:SetScript("OnEnter", function(self) Tip(self, a.label, "Drag onto an action bar (or click it, then click a bar slot).") end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    refreshers[#refreshers + 1] = function() b:Refresh() end
    return b
  end

  -- Drop-down list: options() returns { { value, text }, ... }.
  local function Dropdown(width, dx, dy, options, get, set)
    local ok, dd = pcall(CreateFrame, "DropdownButton", nil, o, "WowStyle1DropdownTemplate")
    if not ok or not dd or not dd.SetupMenu then return nil end
    dd:SetPoint("TOPLEFT", dx, dy)
    dd:SetWidth(width)
    dd:SetupMenu(function(_, root)
      for _, opt in ipairs(options()) do
        root:CreateRadio(opt[2], function() return (get() or false) == opt[1] end, Guard("settings", function()
          if InCombatLockdown() then return Say("can't change that in combat.") end
          set(opt[1])
        end))
      end
    end)
    refreshers[#refreshers + 1] = function() dd:GenerateMenu() end
    return dd
  end

  -- While the window is open and reminders are unlocked, every turned-on reminder
  -- shows so you can drag them into place.
  local function RemindRefresh()
    remind.preview = o:IsShown() and not db.remindLocked
    UpdateReminders()
  end

  -- Column 1: Soul Shards and the drag-to-bar icons
  Section("Soul Shards")
  Box("Shard Trim", "shardTrim", "When you cast Drain Soul from an action bar and your soul bag is full, "
    .. "deletes the Soul Shard in the soul bag's last slot so the new one has room. Never touches any other bag "
    .. "or any other item.")
  Box("Chat line when a shard is deleted", "announce", nil, 18)
  y = y - 8
  Section("Drag to your action bar")
  for i = 1, 3 do DragButton(ACTIONS[i], x + (i - 1) * 64, y, true) end
  y = y - 56
  local rl = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  rl:SetPoint("TOPLEFT", x + 4, y)
  rl:SetText("Drain Soul macro rank")
  Dropdown(150, x + 160, y + 4, function()
    return { { 1, "Rank 1" }, { 2, "Rank 2" }, { 3, "Rank 3" }, { 4, "Rank 4" }, { 0, "Highest you know" } }
  end, function() return db.drainRank end, function(v)
    db.drainRank = v
    Safe(UpdateMacroIcons)
  end)
  y = y - 30
  local col1Y = y

  -- Column 2: reminders
  x, y = 370, -36
  Section("Reminders  |cff888888(icons when something is missing)|r")
  Box("Show reminders", "reminders", "Small icons on screen when something you'd want up is missing.", nil, RemindRefresh)
  for _, r in ipairs(REMINDERS) do Box(r.label, r.key, nil, 18, RemindRefresh) end
  Box("Lock in place", "remindLocked", "Unlocked: drag the icons to move them. All of them show while this window is open so you can place them.",
    nil, RemindRefresh)
  local col2Y = y

  -- Full width: Pet buttons. Rows = buttons (drag icon), columns = demons.
  x, y = 14, math.min(col1Y, col2Y) - 10
  Section("Pet buttons  |cff888888(drag one to your bar, then pick what it does for each demon)|r")
  local COL_W, LEFT = 150, 70
  for c, family in ipairs(PET_FAMILIES) do
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", LEFT + (c - 1) * COL_W + 4, y)
    h:SetText(family)
  end
  y = y - 16
  local petIcons = {}
  for r = 1, PET_BUTTONS do
    petIcons[r] = DragButton(PET_ACTIONS[r], x, y, false)
    local pl = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pl:SetPoint("LEFT", petIcons[r], "RIGHT", 4, 0)
    pl:SetText(r)
    for c, family in ipairs(PET_FAMILIES) do
      Dropdown(COL_W - 8, LEFT + (c - 1) * COL_W, y - 4, function()
        local list = {}
        for _, v in ipairs(PetChoices(family)) do list[#list + 1] = { v, ChoiceLabel(v) } end
        return list
      end, function() return PetLayout(family)[r] end, function(v)
        PetLayout(family)[r] = v
        Safe(UpdatePetBar)
        Safe(UpdateMacroIcons)
        for _, icon in ipairs(petIcons) do icon:Refresh() end
      end)
    end
    y = y - 42
  end
  local reset = CreateFrame("Button", nil, o, "UIPanelButtonTemplate")
  reset:SetSize(140, 22)
  reset:SetPoint("TOPLEFT", x, y)
  reset:SetText("Reset pet buttons")
  reset:SetScript("OnClick", function()
    if InCombatLockdown() then return end
    db.petLayout = nil
    Safe(UpdatePetBar)
    Safe(UpdateMacroIcons)
    for _, f in ipairs(refreshers) do Safe(f) end
  end)
  y = y - 34

  o:SetHeight(-y)
  o:SetScript("OnShow", function()
    for _, f in ipairs(refreshers) do Safe(f) end
    Safe(RemindRefresh)
  end)
  o:SetScript("OnHide", function()
    remind.preview = false
    Safe(UpdateReminders)
  end)
  GuardScripts(o, "settings", true) -- every button and box in the window, errors stay quiet
end

local function OpenSettings()
  if not panel and not panelError then
    local ok, err = pcall(BuildPanel)
    if not ok then panelError = tostring(err) Oops("settings", err) end
  end
  if panelError then return Say("settings window failed to build: " .. panelError) end
  panel:SetShown(not panel:IsShown())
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

-- Many events can fire at once (auras especially): batch them into one check.
local reminderQueued = false
local function QueueReminders()
  if reminderQueued or not (db and db.reminders) then return end
  reminderQueued = true
  C_Timer.After(0.2, function()
    reminderQueued = false
    Safe(UpdateReminders)
  end)
end

-- Weapon oils and soulstone cooldowns run out without an event: check every few seconds.
C_Timer.NewTicker(5, QueueReminders)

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
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET",
      "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
      self:RegisterEvent(e)
    end
    self:RegisterUnitEvent("UNIT_AURA", "player", "pet") -- only your own and your pet's buffs
    self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    RefreshAll()
  elseif event == "UNIT_AURA" or event == "UNIT_INVENTORY_CHANGED"
      or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    QueueReminders()
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(UpdateSoulstone)
    Safe(UpdateMacroIcons)
    QueueReminders()
  elseif event == "UNIT_PET" and arg1 ~= "player" then
    return
  else
    RefreshAll()
  end
end)
GuardScripts(events, "events")

-- Blocked actions: the game blames an addon when it touches something protected.
-- If that's us, save the details (WarlockForeverDB.blocked) so we can fix it.
local blockedWatch = CreateFrame("Frame")
blockedWatch:RegisterEvent("ADDON_ACTION_BLOCKED")
blockedWatch:RegisterEvent("ADDON_ACTION_FORBIDDEN")
blockedWatch:SetScript("OnEvent", Guard("blocked", function(_, event, who, what)
  if who ~= ADDON or not db then return end
  db.blocked = db.blocked or {}
  table.insert(db.blocked, 1, { when = date("%Y-%m-%d %H:%M:%S"), event = event, func = tostring(what),
    combat = InCombatLockdown() and true or false, open = panel and panel:IsShown() and "settings" or "",
    stack = debugstack and debugstack(2, 12, 0) or nil })
  for i = #db.blocked, 11, -1 do db.blocked[i] = nil end
end))

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and "|cff00ff00on|r" or "|cffff0000off|r" end

SLASH_WARLOCKFOREVER1 = "/wlf"
SLASH_WARLOCKFOREVER2 = "/warlockforever"
SlashCmdList.WARLOCKFOREVER = Guard("command", function(msg)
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
    Say("Drain Soul: casting it from any action bar trims a full soul bag. Pick the WLF Drain Soul macro rank in /wlf.")
    Say("Soulstone macro: /click WarlockForeverSoulstone (uses your soulstone, or creates one).")
  end
end)
