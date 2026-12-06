-- Warlock Forever (working name): small helpers for warlocks.
--
-- 1. Shard Trim: keeps Soul Shards out of your other bags. Moves stray shards into the
--    soul bag, deletes ones that can't fit, and frees the soul bag's last slot when it
--    is full so the next Drain Soul shard lands there. The game blocks item deletes from
--    macro /run scripts, so this runs from a button: /click WarlockForeverShardTrim.
-- 2. Soulstone: one button that uses your soulstone, or creates one if you have none.
-- 3. Pet bar: 4 buttons whose abilities follow the demon you have out.

local ADDON = ...
local SHARD_ID = 6265
local SOUL_BAG_FAMILY = 0x4
local FIRST_BAG, LAST_BAG = 1, 5 -- bag 5 covers the extra bag slot on this client

local C = C_Container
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
    if IsSpellKnown(s[2]) then
      stone:SetAttribute("item", nil)
      stone:SetAttribute("type", "spell")
      stone:SetAttribute("spell", s[2])
      return
    end
  end
end

---------------------------------------------------------------------------
-- 3. Pet bar: 4 buttons, abilities follow the demon you have out.
---------------------------------------------------------------------------
local PET_SPELLS = {
  Imp        = { "Firebolt", "Fire Shield", "Phase Shift", "Blood Pact" },
  Voidwalker = { "Torment", "Suffering", "Sacrifice", "Consume Shadows" },
  Succubus   = { "Seduction", "Lash of Pain", "Soothing Kiss", "Lesser Invisibility" },
  Felhunter  = { "Spell Lock", "Devour Magic", "Tainted Blood", "Paranoia" },
}
local PET_BUTTONS = 4
local SIZE, GAP = 36, 4

local bar = CreateFrame("Frame", "WarlockForeverPetBar", UIParent)
bar:SetSize(PET_BUTTONS * SIZE + (PET_BUTTONS - 1) * GAP, SIZE)
bar:SetPoint("CENTER", 0, -180)
bar:SetMovable(true)
bar:SetClampedToScreen(true)

local petButtons = {}
for i = 1, PET_BUTTONS do
  local b = CreateFrame("Button", "WarlockForeverPet" .. i, bar, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:SetPoint("LEFT", (i - 1) * (SIZE + GAP), 0)
  b:RegisterForClicks("AnyDown")
  b:RegisterForDrag("LeftButton")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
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

-- Finds a pet ability on the pet's own action bar (slots 1-10).
local function FindPetSlot(spellName)
  for slot = 1, NUM_PET_ACTION_SLOTS or 10 do
    local name, texture = GetPetActionInfo(slot)
    if name == spellName then return slot, texture end
  end
end

local function UpdatePetBar()
  if InCombatLockdown() then return end
  local family = UnitExists("pet") and UnitCreatureFamily("pet")
  local spells = family and PET_SPELLS[family]
  bar:SetShown(db and db.petBar and spells ~= nil)
  for i, b in ipairs(petButtons) do
    local slot, texture
    if spells and spells[i] then slot, texture = FindPetSlot(spells[i]) end
    b.petSlot = slot
    if slot then
      b:SetAttribute("type", "pet")
      b:SetAttribute("action", slot)
    else
      b:SetAttribute("type", nil)
      b:SetAttribute("action", nil)
    end
    b.icon:SetTexture(texture)
    local key = GetBindingKey("CLICK WarlockForeverPet" .. i .. ":LeftButton")
    b.key:SetText(key and GetBindingText(key, true) or "")
  end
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
-- Events
---------------------------------------------------------------------------
local function RefreshAll()
  Safe(UpdateSoulstone)
  Safe(UpdatePetBar)
  Safe(UpdatePetCooldowns)
end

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
    self:UnregisterEvent("ADDON_LOADED")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET", "UPDATE_BINDINGS", "PET_BAR_UPDATE_COOLDOWN" }) do
      self:RegisterEvent(e)
    end
    RefreshAll()
  elseif event == "PET_BAR_UPDATE_COOLDOWN" then
    Safe(UpdatePetCooldowns)
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(UpdateSoulstone)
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
  else
    Say("Shard Trim " .. OnOff(db.shardTrim) .. ", pet bar " .. OnOff(db.petBar))
    Say("/wlf trim | quiet | pet | lock")
    Say("Drain Soul macro: /click WarlockForeverShardTrim above /cast Drain Soul(Rank 1).")
    Say("Soulstone macro: /click WarlockForeverSoulstone (uses your soulstone, or creates one).")
    Say("Key bindings: Options > Key Bindings > AddOns > Warlock Forever.")
  end
end
