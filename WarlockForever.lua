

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
local defaults = { shardTrim = true, announce = true, healthstone = true, spellstone = true,
  firestone = true, nightfall = true, nightfallSound = true, shardMin = 5, felDom = true,
  ssTracker = true, summonAnnounce = false }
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
-- The spell an action bar slot casts (the spell itself, or the one its macro shows).
local function ActionSpell(slot)
  local kind, id = GetActionInfo(slot)
  if kind == "macro" and GetMacroSpell then return GetMacroSpell(id) end
  if kind == "spell" then return id end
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
-- 2b. More one-button stones (each optional): Healthstone, Spellstone, Firestone.
-- Have one: use it (a Spellstone or Firestone in your bags gets equipped, used when
-- equipped). Have none: create your best rank. Secure buttons, switched out of combat.
---------------------------------------------------------------------------
local STONE_BUTTONS = {
  { key = "healthstone", name = "WarlockForeverHealthstone", label = "Healthstone",
    ranks = { -- best first: { create spell, item IDs (plain, Improved Healthstone 1/2) }
      { 11730, 9421, 19012, 19013 }, { 11729, 5510, 19010, 19011 }, { 5699, 5509, 19008, 19009 },
      { 6202, 5511, 19006, 19007 }, { 6201, 5512, 19004, 19005 } } },
  { key = "spellstone", name = "WarlockForeverSpellstone", label = "Spellstone",
    ranks = { { 17728, 13603 }, { 17727, 13602 }, { 2362, 5522 } } },
  { key = "firestone", name = "WarlockForeverFirestone", label = "Firestone",
    ranks = { { 17953, 13701 }, { 17952, 13700 }, { 17951, 13699 }, { 6366, 1254 } } },
}
for _, s in ipairs(STONE_BUTTONS) do
  s.button = CreateFrame("Button", s.name, UIParent, "SecureActionButtonTemplate")
  s.button:RegisterForClicks("AnyDown")
end

local function UpdateStoneButton(s)
  local b = s.button
  b:SetAttribute("item", nil)
  b:SetAttribute("spell", nil)
  b:SetAttribute("type", nil)
  s.icon = nil
  if not db[s.key] then return end
  for _, r in ipairs(s.ranks) do
    for k = 2, #r do
      if GetItemCount(r[k]) > 0 then
        b:SetAttribute("type", "item")
        b:SetAttribute("item", "item:" .. r[k])
        s.icon = GetItemIcon(r[k])
        return
      end
    end
  end
  for _, r in ipairs(s.ranks) do
    if Known(r[1]) then
      b:SetAttribute("type", "spell")
      b:SetAttribute("spell", r[1])
      s.icon = GetSpellTexture(r[1])
      return
    end
  end
end

local function UpdateStoneButtons()
  if InCombatLockdown() or not db then return end
  for _, s in ipairs(STONE_BUTTONS) do Safe(UpdateStoneButton, s) end
end

---------------------------------------------------------------------------
-- 2d. Ritual of Summoning: optional party/raid line when you start a summon.
-- Sent from your own key press (never on its own); off by default.
---------------------------------------------------------------------------
local RITUAL_OF_SUMMONING = 698
local function AnnounceSummon()
  if not (db and db.summonAnnounce) or not IsInGroup() then return end
  local who = UnitExists("target") and UnitName("target")
  if not who or (issecretvalue and issecretvalue(who)) then who = "your target" end
  SendChatMessage("Summoning " .. who .. ", please click the portal.", IsInRaid() and "RAID" or "PARTY")
end

-- Pressing an action bar button: Drain Soul trims a full soul bag, Ritual of Summoning
-- can announce. Runs after the game's own UseAction, in that same key press.
if UseAction then
  hooksecurefunc("UseAction", function(slot)
    Safe(function()
      local id = ActionSpell(slot)
      if not id then return end
      if DRAIN_SOUL[id] then TrimShards() end
      if id == RITUAL_OF_SUMMONING then AnnounceSummon() end
    end)
  end)
end

---------------------------------------------------------------------------
-- 2e. Soulstone tracker: who has your soulstone and how long it lasts (30 min),
-- started from your own Soulstone cast. Optional; shows under the reminders.
---------------------------------------------------------------------------
local SOULSTONE_USE = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true }
local SOULSTONE_TIME = 30 * 60
local ssTrack = CreateFrame("Frame", nil, UIParent)
ssTrack:SetSize(160, 24)
ssTrack:Hide()
ssTrack.icon = ssTrack:CreateTexture(nil, "ARTWORK")
ssTrack.icon:SetSize(22, 22)
ssTrack.icon:SetPoint("LEFT")
ssTrack.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
ssTrack.text = ssTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ssTrack.text:SetPoint("LEFT", ssTrack.icon, "RIGHT", 6, 0)
ssTrack.left = 0
-- Its own spot: drag it anywhere while the reminders are unlocked (same lock as them).
ssTrack:SetMovable(true)
ssTrack:SetClampedToScreen(true)
ssTrack:RegisterForDrag("LeftButton")
ssTrack:SetScript("OnDragStart", Guard("soulstone tracker", function(self)
  if db and not db.remindLocked then self:StartMoving() end
end))
ssTrack:SetScript("OnDragStop", Guard("soulstone tracker", function(self)
  self:StopMovingOrSizing()
  local point, _, rel, x, y = self:GetPoint()
  db.ssPos = { point, rel, x, y }
end))
ssTrack:SetScript("OnEnter", Guard("soulstone tracker", function(self)
  if db.remindLocked then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:SetText("Soulstone tracker")
  GameTooltip:AddLine("Drag to move. Lock it with the reminders in /wlf settings.", 1, 1, 1, true)
  GameTooltip:Show()
end))
ssTrack:SetScript("OnLeave", GameTooltip_Hide)
local function PlaceSoulstoneTrack(anchor)
  ssTrack:ClearAllPoints()
  local p = db and db.ssPos
  if p then
    ssTrack:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    ssTrack:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -8) -- default: under the reminders
  end
  ssTrack:EnableMouse(not (db and db.remindLocked))
end
ssTrack:SetScript("OnUpdate", Guard("soulstone tracker", function(self, elapsed)
  self.tick = (self.tick or 0) + elapsed
  if self.tick < 1 then return end -- once a second is plenty
  self.tick = 0
  local left = db and db.ssUntil and (db.ssUntil - time()) or 0
  if left <= 0 or not db.ssTracker then self:Hide() return end
  self.text:SetText((db.ssName or "?") .. "  |cffbbbbbb" .. string.format("%d:%02d", left / 60, left % 60) .. "|r")
end))

local function StartSoulstoneTrack(name)
  if not db then return end
  db.ssName, db.ssUntil = name, time() + SOULSTONE_TIME
  if db.ssTracker then
    ssTrack.icon:SetTexture(GetItemIcon(16896))
    ssTrack.tick = 1
    ssTrack:Show()
  end
end

local function ResumeSoulstoneTrack()
  if db and db.ssTracker and db.ssUntil and db.ssUntil > time() then
    ssTrack.icon:SetTexture(GetItemIcon(16896))
    ssTrack.tick = 1
    ssTrack:Show()
  else
    ssTrack:Hide()
  end
end

---------------------------------------------------------------------------
-- 2c. Nightfall alert: when Shadow Trance procs (instant Shadow Bolt), the game's own
-- purple Nightfall art shows at both sides of your character, like a mage's proc.
---------------------------------------------------------------------------
local SHADOW_TRANCE = 17941
local NIGHTFALL_ART = 449492 -- Textures\SpellActivationOverlays\Nightfall
local nightfall = CreateFrame("Frame", nil, UIParent)
nightfall:SetSize(256, 256)
nightfall:SetPoint("CENTER")
nightfall:SetFrameStrata("BACKGROUND")
nightfall:Hide()
do
  local left = nightfall:CreateTexture(nil, "ARTWORK")
  left:SetSize(128, 256)
  left:SetPoint("RIGHT", nightfall, "LEFT")
  left:SetTexture(NIGHTFALL_ART)
  local right = nightfall:CreateTexture(nil, "ARTWORK")
  right:SetSize(128, 256)
  right:SetPoint("LEFT", nightfall, "RIGHT")
  right:SetTexture(NIGHTFALL_ART)
  right:SetTexCoord(1, 0, 0, 1) -- mirrored
  -- fade in, then a soft pulse while it's up
  local fade = nightfall:CreateAnimationGroup()
  local a = fade:CreateAnimation("Alpha")
  a:SetFromAlpha(0)
  a:SetToAlpha(1)
  a:SetDuration(0.25)
  local pulse = nightfall:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local p = pulse:CreateAnimation("Alpha")
  p:SetFromAlpha(1)
  p:SetToAlpha(0.6)
  p:SetDuration(0.7)
  nightfall:SetScript("OnShow", function() fade:Play() pulse:Play() end)
  nightfall:SetScript("OnHide", function() fade:Stop() pulse:Stop() end)
end

local function HasShadowTrance()
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, SHADOW_TRANCE)
    if ok then return aura ~= nil end
  end
  return false
end

local function UpdateNightfall()
  if not db then return end
  local up = db.nightfall and HasShadowTrance()
  if up and not nightfall:IsShown() then
    nightfall:Show()
    if db.nightfallSound and SOUNDKIT and SOUNDKIT.UI_POWER_AURA_GENERIC then
      PlaySound(SOUNDKIT.UI_POWER_AURA_GENERIC, "SFX")
    end
  elseif not up and nightfall:IsShown() then
    nightfall:Hide()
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
  { key = "rShards", label = "Soul Shards low", icon = function() return GetItemIcon(SHARD_ID) end,
    check = function() return Known(1120) and GetItemCount(SHARD_ID) < (db.shardMin or 5) end },
  { key = "rInfernal", label = "No Infernal Stone", icon = function() return GetItemIcon(5565) end,
    check = function() return Known(1122) and GetItemCount(5565) == 0 end },
  { key = "rFigurine", label = "No Demonic Figurine", icon = function() return GetItemIcon(16583) end,
    check = function() return Known(18540) and GetItemCount(16583) == 0 end },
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
-- Healthstone, Spellstone, Firestone: same idea as Soulstone (each one optional).
local STONE_ACTIONS = {}
for _, s in ipairs(STONE_BUTTONS) do
  local fallback = s.ranks[#s.ranks][2]
  local a = { key = s.key, label = s.label, macro = "WLF " .. s.label, body = "/click " .. s.name,
    icon = function() return s.icon or GetItemIcon(fallback) end }
  ACTIONS[#ACTIONS + 1] = a
  STONE_ACTIONS[#STONE_ACTIONS + 1] = a
end
-- Summon buttons: Fel Domination first when you know it (and it's turned on), then the summon,
-- in one press. The game allows both because Fel Domination is instant and off the global cooldown.
local FEL_DOMINATION = 18708
local SUMMON_ACTIONS = {}
for _, d in ipairs({ { "Imp", 688 }, { "Voidwalker", 697 }, { "Succubus", 712 }, { "Felhunter", 691 } }) do
  local spell = "Summon " .. d[1]
  local a = { key = "summon" .. d[1], label = d[1], macro = "WLF " .. spell,
    body = function()
      local fd = db and db.felDom and Known(FEL_DOMINATION) and "/cast Fel Domination\n" or ""
      return "#showtooltip " .. spell .. "\n" .. fd .. "/cast " .. spell
    end,
    icon = function() return "INV_Misc_QuestionMark" end,
    panelIcon = function() return GetSpellTexture(d[2]) end }
  ACTIONS[#ACTIONS + 1] = a
  SUMMON_ACTIONS[#SUMMON_ACTIONS + 1] = a
end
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
  o:SetSize(830, 400) -- three columns; height set at the end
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
    ssTrack:EnableMouse(not db.remindLocked)
    UpdateReminders()
  end

  local function DragRow(list)
    for i, a in ipairs(list) do DragButton(a, x + (i - 1) * 62, y, true) end
    y = y - 56
  end

  -- Column 1: Soul Shards, the main drag icons, stones
  Section("Soul Shards")
  Box("Shard Trim", "shardTrim", "When you cast Drain Soul from an action bar and your soul bag is full, "
    .. "deletes the Soul Shard in the soul bag's last slot so the new one has room. Never touches any other bag "
    .. "or any other item.")
  Box("Chat line when a shard is deleted", "announce", nil, 18)
  y = y - 8
  Section("Drag to your action bar")
  DragRow({ ACTIONS[1], ACTIONS[2], ACTIONS[3] })
  local rl = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  rl:SetPoint("TOPLEFT", x + 4, y)
  rl:SetText("Drain Soul macro rank")
  y = y - 16
  Dropdown(150, x, y, function()
    return { { 1, "Rank 1" }, { 2, "Rank 2" }, { 3, "Rank 3" }, { 4, "Rank 4" }, { 0, "Highest you know" } }
  end, function() return db.drainRank end, function(v)
    db.drainRank = v
    Safe(UpdateMacroIcons)
  end)
  y = y - 36
  Section("Stones  |cff888888(use one, or create it when you have none)|r")
  local function StoneChanged()
    UpdateStoneButtons()
    Safe(UpdateMacroIcons)
  end
  for _, s in ipairs(STONE_BUTTONS) do
    Box(s.label .. " button", s.key, "Turn off and the " .. s.label .. " button does nothing.", nil, StoneChanged)
  end
  DragRow(STONE_ACTIONS)
  local col1Y = y

  -- Column 2: summons and alerts
  x, y = 290, -36
  Section("Summon buttons")
  Box("Fel Domination first", "felDom", "When you know Fel Domination, each summon button casts it first "
    .. "(instant, off the global cooldown), so the demon comes in fast.", nil, function() Safe(UpdateMacroIcons) end)
  DragRow(SUMMON_ACTIONS)
  y = y - 4
  Section("Alerts")
  Box("Nightfall alert", "nightfall", "When Shadow Trance procs (your next Shadow Bolt is instant), "
    .. "purple art shows at both sides of your character, like a mage's proc.", nil, UpdateNightfall)
  Box("Sound", "nightfallSound", "Play the game's proc sound with the Nightfall alert.", 18)
  Box("Soulstone tracker", "ssTracker", "After you soulstone someone: their name and the 30 minutes left, "
    .. "under the reminder icons.", nil, ResumeSoulstoneTrack)
  Box("Announce summons", "summonAnnounce", "When you press Ritual of Summoning on your bar, one party or raid "
    .. "line: \"Summoning <target>, please click the portal.\" Off unless you turn it on.")
  local col2Y = y

  -- Column 3: reminders
  x, y = 560, -36
  Section("Reminders  |cff888888(icons when something is missing)|r")
  Box("Show reminders", "reminders", "Small icons on screen when something you'd want up is missing.", nil, RemindRefresh)
  for _, r in ipairs(REMINDERS) do
    Box(r.label, r.key, nil, 18, RemindRefresh)
    if r.key == "rShards" then
      local t = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      t:SetPoint("TOPLEFT", x + 46, y - 4)
      t:SetText("when fewer than")
      local e = CreateFrame("EditBox", nil, o, "InputBoxTemplate")
      e:SetSize(32, 18)
      e:SetPoint("TOPLEFT", x + 150, y)
      e:SetAutoFocus(false)
      e:SetNumeric(true)
      e:SetMaxLetters(2)
      local function Save(self)
        db.shardMin = tonumber(self:GetText()) or db.shardMin or 5
        self:SetText(tostring(db.shardMin))
        Safe(RemindRefresh)
      end
      e:SetScript("OnEnterPressed", function(self) Save(self) self:ClearFocus() end)
      e:SetScript("OnEditFocusLost", Save)
      e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
      refreshers[#refreshers + 1] = function() e:SetText(tostring(db.shardMin or 5)) end
      y = y - 22
    end
  end
  Box("Lock in place", "remindLocked", "Unlocked: drag the icons to move them. All of them show while this window is open so you can place them.",
    nil, RemindRefresh)
  local col2Y = math.min(col2Y, y)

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
  UpdateStoneButtons()
  Safe(UpdateNightfall)
  Safe(ResumeSoulstoneTrack)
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
    PlaceSoulstoneTrack(remind)
    self:UnregisterEvent("ADDON_LOADED")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET",
      "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
      self:RegisterEvent(e)
    end
    self:RegisterUnitEvent("UNIT_AURA", "player", "pet") -- only your own and your pet's buffs
    self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    RefreshAll()
  elseif event == "UNIT_AURA" then
    if arg1 == "player" then Safe(UpdateNightfall) end -- right away: a proc should show at once
    QueueReminders()
  elseif event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    QueueReminders()
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(UpdateSoulstone)
    UpdateStoneButtons()
    Safe(UpdateMacroIcons)
    QueueReminders()
  elseif event == "UNIT_PET" and arg1 ~= "player" then
    return
  else
    RefreshAll()
  end
end)
GuardScripts(events, "events")

-- Your own casts: the Soulstone tracker learns who you put your soulstone on.
-- SENT gives the target's name, SUCCEEDED confirms the cast went off.
local casts = CreateFrame("Frame")
casts:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
casts:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
casts:SetScript("OnEvent", Guard("casts", function(self, event, unit, a2, a3, a4)
  if event == "UNIT_SPELLCAST_SENT" then
    local target, spellID = a2, a4
    if Hidden(spellID) or not SOULSTONE_USE[spellID] then return end
    if Hidden(target) or not target or target == "" then target = UnitName("player") end
    self.pending = target
  elseif self.pending then
    local spellID = a3 -- SUCCEEDED: unit, castGUID, spellID
    if not Hidden(spellID) and SOULSTONE_USE[spellID] then
      StartSoulstoneTrack(self.pending)
      self.pending = nil
    end
  end
end))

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
