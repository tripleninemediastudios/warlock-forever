

-- Warlock Forever: small helpers for warlocks.
--
-- 1. Shard Trim: when you cast Drain Soul (any rank) from an action bar and your soul
--    bag is full, deletes the Soul Shard in the soul bag's last slot in that same press,
--    so the new shard has room. Other bags only if you turn that on (never the bank).
-- 2. Stone buttons (Soulstone, Healthstone, Spellstone, Firestone): use the one you have,
--    or create one when you have none.
-- 3. Pet 1-4: drag-to-bar macros whose ability you choose per demon.
-- 4. Tracker bars for missing buffs and stones, Nightfall alert, summon announce
--    (each one optional).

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
local defaults = { shardTrim = true, announce = false,
  nightfall = true, nightfallSound = true, shardMin = 5,
  ssTracker = false, summonAnnounce = true,
  shardOtherBags = false }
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

-- Returns isSoulBag, freeSlots, known. known = false when the game hides the bag's type:
-- then it is neither trimmed as a soul bag nor cleaned as an "other" bag.
local function IsSoulBag(bag)
  local free, family = C.GetContainerNumFreeSlots(bag)
  if Hidden(free) or Hidden(family) or type(family) ~= "number" or type(free) ~= "number" then
    return false, 0, false
  end
  return bit.band(family, SOUL_BAG_FAMILY) ~= 0, free, true
end

-- The only place anything is deleted. Every guard must pass, or nothing happens:
--  1. the bag is one you carry: an equipped bag, or the backpack only when you turned on
--     "other bags" (never the bank),
--  2. the game says it is a soul bag (unless you turned on "other bags"),
--  3. nothing is on your cursor,
--  4. the item in that slot is a Soul Shard,
--  5. after picking it up, the item on the cursor is still a Soul Shard.
-- If any check fails after the pickup, the item is put straight back.
local BACKPACK = 0
local function DeleteShardAt(bag, slot, anyBag)
  if type(bag) ~= "number" or type(slot) ~= "number" then return false end
  local first = anyBag and BACKPACK or FIRST_BAG
  if bag < first or bag > LAST_BAG then return false end
  if not anyBag and not IsSoulBag(bag) then return false end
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

-- When every soul bag is full, deletes the one Soul Shard in the last slot so the next
-- shard has room. Optionally (off unless you turn it on), while the soul bag is full, Soul
-- Shards that spilled into your backpack or other carried bags are deleted too (never the bank).
-- One trim per key press: the button fires on key down and up, and the action bar hook
-- runs too, while the game may not have updated the bag yet. After a run, further runs
-- wait until the bag has updated (or 1.5 s), so one press can never delete twice.
local trimBusyUntil = 0
local function TrimLog(what, bag, slot)
  db.trimLog = db.trimLog or {}
  table.insert(db.trimLog, 1, { when = date("%Y-%m-%d %H:%M:%S"), what = what, bag = bag, slot = slot })
  while #db.trimLog > 20 do table.remove(db.trimLog) end
end
local function TrimShards()
  if not (db and db.shardTrim) or GetCursorInfo() then return end
  if GetTime() < trimBusyUntil then return end
  trimBusyUntil = GetTime() + 0.3 -- the same press (down, up, action bar hook)
  local soulBags, isSoul, free, inSoul = {}, {}, 0, 0
  for bag = FIRST_BAG, LAST_BAG do
    local slots = C.GetContainerNumSlots(bag)
    if slots > 0 then
      local soul, f, known = IsSoulBag(bag)
      if not known then return end -- a bag's type is hidden right now: do nothing at all
      if soul then
        free = free + f
        inSoul = inSoul + slots - f -- a soul bag only holds shards
        soulBags[#soulBags + 1] = bag
        isSoul[bag] = true
      end
    end
  end
  if #soulBags == 0 then return end -- no soul bag: never delete anything
  local deleted, spilled = false, 0
  if free == 0 then
    for _, bag in ipairs(soulBags) do
      local slot = C.GetContainerNumSlots(bag)
      if DeleteShardAt(bag, slot) then
        deleted = true
        TrimLog("soul bag full", bag, slot)
        break
      end
    end
  end
  -- Strays: only while the soul bag is full (with room, a stray is still a good shard you can
  -- move in), and only when the game's shard count says some are outside the soul bag, so
  -- most presses skip the search completely.
  if db.shardOtherBags and free == 0 then
    local n = GetItemCount(SHARD_ID)
    local strays = Hidden(n) and 1 or (n - inSoul) -- count hidden: look anyway
    -- the count may already include the delete above: then look anyway (a wasted search, never a missed one)
    if deleted then strays = strays + 1 end
    if strays > 0 then
      for bag = BACKPACK, LAST_BAG do
        local _, _, known = IsSoulBag(bag)
        -- never a soul bag found above, and only bags whose type the game shows right now
        if not isSoul[bag] and (known or bag == BACKPACK) and C.GetContainerNumSlots(bag) > 0 then
          for slot = 1, C.GetContainerNumSlots(bag) do
            if DeleteShardAt(bag, slot, true) then
              spilled = spilled + 1
              TrimLog("other bag", bag, slot)
            end
          end
        end
      end
    end
  end
  if deleted or spilled > 0 then trimBusyUntil = GetTime() + 1.5 end -- until the bag has updated
  if db.announce then
    if deleted then Say("soul bag full, deleted 1 Soul Shard from its last slot.") end
    if spilled > 0 then
      Say("deleted " .. spilled .. (spilled == 1 and " Soul Shard" or " Soul Shards") .. " from your other bags.")
    end
  end
end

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
stone:RegisterForClicks("AnyDown", "AnyUp") -- like the Pet buttons: a macro /click is an up-click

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
-- 2b. More one-button stones: Healthstone, Spellstone, Firestone.
-- Have one: use it (a Spellstone or Firestone is applied straight to your main-hand
-- weapon in the same press). Have none: create your best rank. Secure buttons,
-- switched out of combat.
---------------------------------------------------------------------------
local STONE_BUTTONS = {
  { key = "healthstone", name = "WarlockForeverHealthstone", label = "Healthstone",
    ranks = { -- best first: { create spell, item IDs (plain, Improved Healthstone 1/2) }
      { 11730, 9421, 19012, 19013 }, { 11729, 5510, 19010, 19011 }, { 5699, 5509, 19008, 19009 },
      { 6202, 5511, 19006, 19007 }, { 6201, 5512, 19004, 19005 } } },
  { key = "spellstone", name = "WarlockForeverSpellstone", label = "Spellstone", apply = true,
    ranks = { { 17728, 13603 }, { 17727, 13602 }, { 2362, 5522 } } },
  { key = "firestone", name = "WarlockForeverFirestone", label = "Firestone", apply = true,
    ranks = { { 17953, 13701 }, { 17952, 13700 }, { 17951, 13699 }, { 6366, 1254 } } },
}
for _, s in ipairs(STONE_BUTTONS) do
  s.button = CreateFrame("Button", s.name, UIParent, "SecureActionButtonTemplate")
  s.button:RegisterForClicks("AnyDown", "AnyUp") -- a macro /click is an up-click
end

local function UpdateStoneButton(s)
  local b = s.button
  b:SetAttribute("item", nil)
  b:SetAttribute("spell", nil)
  b:SetAttribute("type", nil)
  b:SetAttribute("macrotext", nil)
  s.icon, s.have = nil, false
  for _, r in ipairs(s.ranks) do
    for k = 2, #r do
      if GetItemCount(r[k]) > 0 then
        b:SetAttribute("type", "item")
        b:SetAttribute("item", "item:" .. r[k])
        s.have = true -- Spellstone / Firestone: the bar macro then puts it on your weapon (/use 16)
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
-- Sent from your own key press (never on its own); on by default, can be turned off.
---------------------------------------------------------------------------
local RITUAL_OF_SUMMONING = 698
-- Your own message (settings); {target} becomes the name. Empty: this default.
local SUMMON_MSG_DEFAULT = "Summoning {target}, please click the portal."
local function AnnounceSummon()
  if not (db and db.summonAnnounce) or not IsInGroup() then return end
  local who = UnitExists("target") and UnitName("target")
  if not who or Hidden(who) then who = "your target" end
  local msg = db.summonMsg
  if type(msg) ~= "string" or not msg:find("%S") then msg = SUMMON_MSG_DEFAULT end
  msg = msg:gsub("{target}", function() return who end):sub(1, 255)
  SendChatMessage(msg, IsInRaid() and "RAID" or "PARTY")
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
-- 2e. Soulstone tracker data: who has your soulstone and until when (30 min),
-- learned from your own Soulstone cast. Shown as the Soulstone bar in the tracker.
---------------------------------------------------------------------------
local SOULSTONE_USE = { [20707] = true, [20762] = true, [20763] = true, [20764] = true, [20765] = true }
local SOULSTONE_TIME = 30 * 60
local WatchSoulstone -- set further down: follows the person who has your soulstone
local function StartSoulstoneTrack(name)
  if db then db.ssName, db.ssUntil = name, time() + SOULSTONE_TIME end
end

---------------------------------------------------------------------------
-- 2c. Nightfall alert: when Shadow Trance procs (instant Shadow Bolt), the game's own
-- purple Nightfall art shows at both sides of your character, like a mage's proc.
---------------------------------------------------------------------------
local SHADOW_TRANCE = 17941
local NIGHTFALL_ART = 449492 -- Textures\SpellActivationOverlays\Nightfall
local nightfall = CreateFrame("Frame", nil, UIParent)
nightfall:SetSize(220, 220)
nightfall:SetPoint("CENTER")
nightfall:SetFrameStrata("BACKGROUND")
nightfall:Hide()
do
  local left = nightfall:CreateTexture(nil, "ARTWORK")
  left:SetSize(110, 220)
  left:SetPoint("RIGHT", nightfall, "LEFT")
  left:SetTexture(NIGHTFALL_ART)
  local right = nightfall:CreateTexture(nil, "ARTWORK")
  right:SetSize(110, 220)
  right:SetPoint("LEFT", nightfall, "RIGHT")
  right:SetTexture(NIGHTFALL_ART)
  right:SetTexCoord(1, 0, 0, 1) -- mirrored
  -- the same art turned on its side: one horizontal band across the top
  local top = nightfall:CreateTexture(nil, "ARTWORK")
  top:SetSize(220, 110)
  top:SetPoint("BOTTOM", nightfall, "TOP")
  top:SetTexture(NIGHTFALL_ART)
  top:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) -- rotated a quarter turn, the bright edge facing down
  nightfall.left, nightfall.right, nightfall.top = left, right, top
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

-- Which art shows: "sides" (left and right), "top" (one band across the top) or "both".
defaults.nightfallStyle = "sides"
local function NightfallStyle()
  local style = db and db.nightfallStyle or "sides"
  local sides, top = style ~= "top", style ~= "sides"
  nightfall.left:SetShown(sides)
  nightfall.right:SetShown(sides)
  nightfall.top:SetShown(top)
end

local function UpdateNightfall()
  if not db then return end
  NightfallStyle()
  local proc = HasShadowTrance()
  local up = db.nightfall and proc
  if up and not nightfall:IsShown() then
    nightfall:Show()
    if proc and db.nightfallSound and SOUNDKIT and SOUNDKIT.UI_POWER_AURA_GENERIC then
      PlaySound(SOUNDKIT.UI_POWER_AURA_GENERIC, "SFX")
    end
  elseif not up and nightfall:IsShown() then
    nightfall:Hide()
  end
end

---------------------------------------------------------------------------
-- 3. Pet 1-4: you pick what each one does for each demon (/wlf, "Buttons for your bar");
-- it switches with the demon you have out.
---------------------------------------------------------------------------
local PET_FAMILIES = { "Voidwalker", "Succubus", "Felhunter", "Imp" } -- the order of the columns in settings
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

-- Defaults: Pet 1 = each demon's key ability, Pet 2 = its second; 3 and 4 empty.
local PET_DEFAULTS = {
  Voidwalker = { "Sacrifice", "Suffering" },
  Succubus   = { "Seduction", "Lesser Invisibility" },
  Felhunter  = { "Spell Lock", "Devour Magic" },
  Imp        = { "Fire Shield", "Phase Shift" },
}
local function PetLayout(family)
  db.petLayout = db.petLayout or {}
  local layout = db.petLayout[family]
  if not layout then
    layout = {}
    local d = PET_DEFAULTS[family] or {}
    for i = 1, PET_BUTTONS do layout[i] = d[i] or false end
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
    if texture and layout[i] then -- remember it, for when no demon is out
      db.petIcons = db.petIcons or {}
      db.petIcons[layout[i]] = texture
    end
  end
end

-- The icon for Pet button i: the ability it does for the demon you have out; with no
-- demon out, the last icon seen for one of its choices (or the demon's summon icon).
-- An empty Pet button (the demon that's out has nothing on it, or nothing is set at all) shows
-- one of these, never a "?" and never another demon's ability. Each button gets a different
-- one, picked at random when you log in and again each time the settings window opens (never one
-- shown on an empty button last time, when there are enough left).
local PET_EMPTY_POOL = { "Spell_Nature_RemoveDisease", "Ability_Creature_Poison_05",
  "INV_Misc_Bone_ElfSkull_01", "Spell_Shadow_SoulLeech_3", "INV_Misc_Bag_28_Halloween",
  "Spell_Frost_SummonWaterElemental", "INV_Misc_Bone_Skull_01", "INV_Misc_CandySkull",
  "INV_Misc_Bone_HumanSkull_02", "Achievement_Halloween_Ghost_01", "Spell_Holy_TurnUndead",
  "inv_inscription_tarotundeath", "spell_deathknight_unholypresence", "achievement_boss_ladydeathwhisper",
  "spell_deathknight_strangulate", "spell_shadow_deathsembrace", "spell_shadow_devouringplague",
  "spell_shadow_demonicempathy", "spell_shadow_skull", "spell_fire_totemofwrath", "spell_fire_lavaspawn",
  "inv_misc_firedancer_01", "spell_frost_frostarmor", "ability_warlock_demonicempowerment" }
local petEmpty = {}
-- Icons for picks while that demon isn't out: the one remembered from when it was, else these.
local CHOICE_ICONS = {
  ["Torment"] = "Spell_Shadow_GatherShadows", ["Suffering"] = "Spell_Shadow_BlackPlague",
  ["Sacrifice"] = "Spell_Shadow_SacrificialShield", ["Consume Shadows"] = "Spell_Shadow_AntiShadow",
  ["Firebolt"] = "Spell_Fire_FireBolt", ["Fire Shield"] = "Spell_Fire_FireArmor",
  ["Phase Shift"] = "Spell_Shadow_ImpPhaseShift", ["Blood Pact"] = "Spell_Shadow_BloodBoil",
  ["Seduction"] = "Spell_Shadow_MindSteal", ["Lash of Pain"] = "Spell_Shadow_Curse",
  ["Soothing Kiss"] = "Spell_Shadow_SoothingKiss", ["Lesser Invisibility"] = "Spell_Magic_LesserInvisibilty",
  ["Spell Lock"] = "Spell_Shadow_MindRot", ["Devour Magic"] = "Spell_Nature_Purge",
  ["Tainted Blood"] = "Spell_Shadow_LifeDrain", ["Paranoia"] = "Spell_Shadow_AuraOfDarkness",
  PET_ACTION_ATTACK = "Ability_GhoulFrenzy", PET_ACTION_FOLLOW = "Ability_Tracking",
  PET_ACTION_WAIT = "Spell_Nature_TimeStop", PET_MODE_PASSIVE = "Ability_Seal",
  PET_MODE_DEFENSIVE = "Ability_Defend", PET_MODE_AGGRESSIVE = "Ability_Racial_BloodRage",
}
local function ChoiceIcon(choice)
  if not choice then return nil end
  return (db.petIcons and db.petIcons[choice]) or CHOICE_ICONS[choice]
end
-- Demonic Sacrifice: which demon you sacrificed, from the buff it left on you (nil if none)
local SACRIFICE_BUFFS = { [18789] = "Imp", [18790] = "Voidwalker", [18791] = "Succubus", [18792] = "Felhunter" }
local function SacrificedDemon()
  local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
  if not get then return nil end
  for id, family in pairs(SACRIFICE_BUFFS) do
    local ok, aura = pcall(get, id)
    if ok and aura and not Hidden(aura) then return family end
  end
end
-- The icon of what this button does right now, or nil when it is empty.
local function PetPickIcon(i)
  if petButtons[i].texture then return petButtons[i].texture end -- the demon that's out: its ability
  if not db then return nil end
  local family = UnitExists("pet") and UnitCreatureFamily("pet")
  if family and not Hidden(family) and PET_ABILITIES[family] then return nil end -- out, nothing set
  -- No demon out. Sacrificed one (Demonic Sacrifice buff up): that demon's pick, or empty.
  local sac = SacrificedDemon()
  if sac then return ChoiceIcon(PetLayout(sac)[i]) end
  -- Otherwise the first pick from left to right (Voidwalker, Succubus, Felhunter, Imp).
  for _, f in ipairs(PET_FAMILIES) do
    local icon = ChoiceIcon(PetLayout(f)[i])
    if icon then return icon end
  end
end
local function PetIcon(i)
  return PetPickIcon(i) or petEmpty[i] or PET_EMPTY_POOL[1]
end

-- New random icons for the empty buttons: never one shown on an empty button the last time
-- (remembered across reloads), unless there aren't enough left; then the ones shown longest
-- ago come back first. Every button gets a different one.
local function Shuffle(t)
  for k = #t, 2, -1 do
    local j = math.random(k)
    t[k], t[j] = t[j], t[k]
  end
  return t
end
-- An icon this game client doesn't have would show as "?": those are skipped. The game
-- tells us by giving no file for the icon's path. Checked once per icon, then remembered.
local iconOK = {}
local function IconExists(name)
  if iconOK[name] == nil then
    if GetFileIDFromPath then
      local ok, id = pcall(GetFileIDFromPath, "Interface\\Icons\\" .. name)
      iconOK[name] = (ok and id and id ~= 0) and true or false
    else
      iconOK[name] = true -- can't check in this client: trust the list
    end
  end
  return iconOK[name]
end
local function RollPetEmpty()
  local last = {}
  for _, icon in ipairs(db and db.petEmptyLast or {}) do last[icon] = true end
  local fresh, stale = {}, {}
  for _, icon in ipairs(PET_EMPTY_POOL) do
    if not IconExists(icon) then -- missing in this client: skip it, the next one is used
    elseif last[icon] then stale[#stale + 1] = icon else fresh[#fresh + 1] = icon end
  end
  if #fresh + #stale == 0 then fresh[1] = "Spell_Shadow_SoulLeech_3" end -- never happens, but never a "?"
  Shuffle(fresh); Shuffle(stale)
  for _, icon in ipairs(stale) do fresh[#fresh + 1] = icon end -- fresh first, then the old ones
  local n, shown = 0, {}
  for i = 1, PET_BUTTONS do -- empty buttons get the freshest icons
    if not PetPickIcon(i) then
      n = n + 1
      petEmpty[i] = fresh[n] or fresh[1]
      shown[#shown + 1] = petEmpty[i]
    end
  end
  for i = 1, PET_BUTTONS do -- the rest too, in case one becomes empty later
    if PetPickIcon(i) then
      n = n + 1
      petEmpty[i] = fresh[n] or fresh[((n - 1) % #fresh) + 1]
    end
  end
  if db then db.petEmptyLast = shown end
end
RollPetEmpty()

---------------------------------------------------------------------------
-- 4. Tracker window: a small stack of bars, like Simple Session Tracker's timer bars.
-- Each row you turn on shows its state: purple with the time left when it's up,
-- yellow when something is ready to use, red when it's missing. Drag to move (unlocked).
---------------------------------------------------------------------------
local SpellName = (C_Spell and C_Spell.GetSpellName) or function(id) return (GetSpellInfo(id)) end

-- Your buffs by name: { exp = end time, dur = length } (parts the game hides are left out).
-- Returns nil when a name is hidden (it is in some places): buff rows then stay quiet.
local function PlayerBuffs()
  local list = {}
  for i = 1, 40 do
    local name, dur, exp
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
      if not ok then return nil end
      if a then name, dur, exp = a.name, a.duration, a.expirationTime end
    else
      local _
      name, _, _, _, dur, exp = UnitBuff("player", i)
    end
    if name == nil then break end
    if Hidden(name) then return nil end
    if Hidden(dur) then dur = nil end
    if Hidden(exp) then exp = nil end
    list[name] = { dur = dur, exp = exp }
  end
  -- no buffs at all while in combat is far more likely hidden than real: treat as "can't tell"
  if next(list) == nil and (InCombatLockdown() or UnitAffectingCombat("player")) then return nil end
  return list
end

-- The first of these buffs you have (any rank: the name is the same), or nil.
local function HasAny(buffs, ...)
  for i = 1, select("#", ...) do
    local n = SpellName((select(i, ...)))
    if n and buffs[n] then return buffs[n] end
  end
end

local function ItemReady(id)
  local start = (C_Container and C_Container.GetItemCooldown or GetItemCooldown)(id)
  return start == 0
end

local function Clock(sec)
  sec = math.max(0, math.floor(sec))
  if sec >= 3600 then return string.format("%d:%02d:%02d", sec / 3600, (sec % 3600) / 60, sec % 60) end
  return string.format("%d:%02d", sec / 60, sec % 60)
end

-- A timed buff: fill and time left, or a full bar when the game hides its timer.
local function Timed(aura)
  if aura.exp and aura.dur and aura.dur > 0 and aura.exp > 0 then
    local left = aura.exp - GetTime()
    return "ok", left / aura.dur, Clock(left)
  end
  return "ok", 1, "On"
end

local function SoulBagSlots()
  local slots = 0
  for bag = FIRST_BAG, LAST_BAG do
    local soul = IsSoulBag(bag)
    if soul then slots = slots + C.GetContainerNumSlots(bag) end
  end
  return slots
end

-- Each row: eval(buffs) returns status ("ok" / "warn" / "bad"), fill (0-1), right-hand text,
-- or nothing to hide the row (e.g. a spell you don't know yet).
local weaponMax = 30 * 60
local REMINDERS = {
  { key = "rArmor", label = "Demon Armor",
    icon = function() return GetSpellTexture(Known(706) and 706 or 687) end,
    eval = function(b)
      if not (Known(687) or Known(706)) then return end
      if not b then return "?" end -- buffs hidden (in combat): keep what it showed
      local a = HasAny(b, 706, 687)
      if a then return Timed(a) end
      return "bad", 1, "Missing"
    end },
  { key = "rPet", label = "Demon", icon = function() return GetSpellTexture(688) end,
    eval = function(b)
      if not Known(688) then return end
      if not b then return "?" end
      if UnitExists("pet") and not UnitIsDead("pet") then return "ok", 1, UnitCreatureFamily("pet") or "Out" end
      if IsMounted() or HasAny(b, 18789, 18790, 18791, 18792) then return end -- no pet on purpose
      return "bad", 1, "None out"
    end },
  { key = "rSoulLink", label = "Soul Link", icon = function() return GetSpellTexture(19028) end,
    eval = function(b)
      if not Known(19028) or not UnitExists("pet") or UnitIsDead("pet") then return end
      if not b then return "?" end
      if HasAny(b, 19028) then return "ok", 1, "On" end
      return "bad", 1, "Missing"
    end },
  { key = "rWeapon", label = "Weapon stone",
    icon = function() return GetInventoryItemTexture("player", 16) or GetItemIcon(20749) end,
    eval = function()
      if not GetInventoryItemID("player", 16) then return end
      local ok, has, ms = pcall(GetWeaponEnchantInfo)
      if not ok or Hidden(has) then return "?" end -- hidden: keep what it showed
      if has then
        local left = (not Hidden(ms) and ms or 0) / 1000
        weaponMax = math.max(weaponMax, left)
        return "ok", left / weaponMax, Clock(left)
      end
      return "bad", 1, "Missing"
    end },
  { key = "rSoulstone", label = "Soulstone", icon = function() return GetItemIcon(16896) end,
    eval = function()
      local left = db.ssUntil and db.ssUntil - time() or 0
      if left > 0 and db.ssTracker then
        return "ok", left / SOULSTONE_TIME, Clock(left), "Soulstone: " .. (db.ssName or "?")
      end
      for _, s in ipairs(SOULSTONES) do
        if GetItemCount(s[1]) > 0 then
          if ItemReady(s[1]) then return "warn", 1, "Ready" end
          return
        end
      end
      for _, s in ipairs(SOULSTONES) do
        if Known(s[2]) then
          if GetItemCount(SHARD_ID) > 0 and ItemReady(s[1]) then return "warn", 1, "Make one" end
          return
        end
      end
    end },
  { key = "rHealthstone", label = "Healthstone", icon = function() return GetItemIcon(5509) end,
    eval = function()
      local known
      for _, r in ipairs(STONE_BUTTONS[1].ranks) do
        for k = 2, #r do if GetItemCount(r[k]) > 0 then return "ok", 1, "Have one" end end
        known = known or Known(r[1])
      end
      if known then return "bad", 1, "None" end
    end },
  { key = "rShards", label = "Soul Shards", icon = function() return GetItemIcon(SHARD_ID) end,
    eval = function()
      if not Known(1120) then return end
      local n = GetItemCount(SHARD_ID)
      local cap = math.max(SoulBagSlots(), n, 1)
      return n < (db.shardMin or 5) and "bad" or "ok", n / cap, n .. " / " .. cap
    end },
  { key = "rInfernal", label = "Infernal Stones", off = true, icon = function() return GetItemIcon(5565) end,
    eval = function()
      if not Known(1122) then return end
      local n = GetItemCount(5565)
      return n > 0 and "ok" or "bad", 1, tostring(n)
    end },
  { key = "rFigurine", label = "Demonic Figurines", off = true, icon = function() return GetItemIcon(16583) end,
    eval = function()
      if not Known(18540) then return end
      local n = GetItemCount(16583)
      return n > 0 and "ok" or "bad", 1, tostring(n)
    end },
}
for _, r in ipairs(REMINDERS) do defaults[r.key] = not r.off end -- off = not on by default
defaults.reminders = true
defaults.remindLocked = false -- unlocked at first so you can drag it where you want
defaults.trackAttention = true -- on: bars only pop up when something is missing or ready

local COLORS = {
  ok = { 0.58, 0.40, 0.85 },   -- warlock purple
  warn = { 0.95, 0.75, 0.20 }, -- ready to use
  bad = { 0.85, 0.20, 0.20 },  -- missing
}
local ROW_W, ROW_H, ROW_GAP = 210, 20, 2

local remind = CreateFrame("Frame", "WarlockForeverTracker", UIParent)
remind:SetSize(ROW_W, ROW_H)
remind:SetPoint("CENTER", 0, 120)
remind:SetMovable(true)
remind:SetClampedToScreen(true)
remind:RegisterForDrag("LeftButton")
remind:SetScript("OnDragStart", function(self) if db and not db.remindLocked then self:StartMoving() end end)
remind:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, rel, x, y = self:GetPoint()
  db.remindPos = { point, rel, x, y }
end)
remind:SetScript("OnEnter", function(self)
  if db.remindLocked then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  GameTooltip:SetText("Warlock Forever tracker")
  GameTooltip:AddLine("Drag to move. Lock it in /wlf settings.", 1, 1, 1, true)
  GameTooltip:Show()
end)
remind:SetScript("OnLeave", GameTooltip_Hide)
remind.rows = {}
-- shown only while the settings window is open and the tracker is unlocked
remind.hint = remind:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
remind.hint:SetPoint("BOTTOM", remind, "TOP", 0, 4)
remind.hint:SetText("Drag to move")

local function TrackRow(i)
  local f = remind.rows[i]
  if f then return f end
  f = CreateFrame("Frame", nil, remind)
  f:SetSize(ROW_W, ROW_H)
  f:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW_H + ROW_GAP))
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.05, 0.05, 0.06, 0.8)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(ROW_H, ROW_H)
  f.icon:SetPoint("LEFT")
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.fill = f:CreateTexture(nil, "BORDER")
  f.fill:SetPoint("TOPLEFT", ROW_H, 0)
  f.fill:SetPoint("BOTTOMLEFT", ROW_H, 0)
  f.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.label:SetPoint("LEFT", f.icon, "RIGHT", 5, 0)
  f.label:SetPoint("RIGHT", -52, 0)
  f.label:SetJustifyH("LEFT")
  f.label:SetWordWrap(false)
  f.time = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.time:SetPoint("RIGHT", -5, 0)
  remind.rows[i] = f
  return f
end

local timedShown = false -- a row with a countdown is up: tick it every second
local function UpdateReminders()
  if not db then return end
  local preview = remind.preview
  local shown = 0
  timedShown = false
  if db.reminders and (preview or (not UnitIsDeadOrGhost("player") and not UnitOnTaxi("player"))) then
    local buffs = PlayerBuffs()
    for _, r in ipairs(REMINDERS) do
      if db[r.key] then
        local ok, status, fill, right, label = pcall(r.eval, buffs)
        -- "?": the game hides what this bar needs right now (it does in combat on WoW Forever).
        -- Keep showing what it last knew instead of the bar vanishing and coming back.
        if ok and status == "?" then
          local last = r.last
          if last then status, fill, right, label = last[1], last[2], last[3], last[4] else status = nil end
        elseif ok then
          r.last = status and { status, fill, right, label } or false
        end
        if ok and status and (status ~= "ok" or not db.trackAttention or preview) then
          shown = shown + 1
          local f = TrackRow(shown)
          local c = COLORS[status] or COLORS.ok
          local iok, icon = pcall(r.icon)
          f.icon:SetTexture(iok and icon or 134400) -- 134400: the question-mark icon
          f.fill:SetColorTexture(c[1], c[2], c[3], status == "ok" and 0.55 or 0.45)
          f.fill:SetWidth(math.max(1, (ROW_W - ROW_H) * math.min(1, math.max(0, fill or 1))))
          f.label:SetText(label or r.label)
          f.time:SetText(right or "")
          f:Show()
          if right and right:find(":") then timedShown = true end
        end
      end
    end
  end
  for i = shown + 1, #remind.rows do remind.rows[i]:Hide() end
  local unlocked = not db.remindLocked
  remind:EnableMouse(unlocked)
  remind.hint:SetShown(preview and unlocked)
  remind:SetHeight(math.max(ROW_H, shown * (ROW_H + ROW_GAP) - ROW_GAP))
  remind:SetFrameStrata(preview and "FULLSCREEN_DIALOG" or "MEDIUM")
  remind:SetShown(shown > 0)
end


---------------------------------------------------------------------------
-- Draggable actions: the settings window makes a character macro that clicks our
-- button and puts it on your cursor, so you drop it on any action bar like a spell.
-- Soulstone and pet macros keep their icons in step with what the button will do.
---------------------------------------------------------------------------
-- Spell names come from the game, so the macros work in any client language.
local function LocalName(id, fallback)
  local fn = C_Spell and C_Spell.GetSpellName
  local name = fn and fn(id)
  if type(name) ~= "string" or name == "" or Hidden(name) then return fallback end
  return name
end

-- A stone macro clicks its secure button twice: once as a key-down, once as a key-up.
-- The game's "cast on key down" setting (ActionButtonUseKeyDown, on by default) makes a
-- secure button act on only one of the two, so exactly one press goes through either way.
-- (A plain /click is a key-up only, which the button ignores when the setting is on.)
local function ClickBody(name)
  return "/click " .. name .. " LeftButton 1\n/click " .. name .. " LeftButton"
end
-- Soul Shard count on the stone buttons: the tooltip line names your best "Create ...stone"
-- spell, and a spell that needs a reagent shows the reagent count (your shards) on the button.
-- The "()" ends the name, so "(Major)" in it isn't read as a rank. The icon stays our own.
local function ShardCountLine(createIDs)
  for _, id in ipairs(createIDs) do
    if Known(id) then
      local name = LocalName(id, nil)
      if name then return "#showtooltip " .. name .. "()\n" end
    end
  end
  return ""
end
local SOULSTONE_CREATE = {}
for i, s in ipairs(SOULSTONES) do SOULSTONE_CREATE[i] = s[2] end

local ACTIONS = {
  { key = "stone", label = "Soulstone", macro = "WLF Soulstone",
    body = function() return ShardCountLine(SOULSTONE_CREATE) .. ClickBody("WarlockForeverSoulstone") end,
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
  local creates = {}
  for i, r in ipairs(s.ranks) do creates[i] = r[1] end
  local a = { key = s.key, label = s.label, macro = "WLF " .. s.label,
    -- Spellstone / Firestone you have: use it, then /use 16 targets your equipped weapon (main
    -- hand), so it's applied in the same press. Only added while you have one, so it never
    -- fires a weapon's own on-use effect.
    body = function()
      local body = ShardCountLine(creates) .. ClickBody(s.name)
      if s.apply and s.have then return body .. "\n/use 16" end
      return body
    end,
    icon = function() return s.icon or GetItemIcon(fallback) end }
  ACTIONS[#ACTIONS + 1] = a
  STONE_ACTIONS[#STONE_ACTIONS + 1] = a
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
    icon = function() return PetIcon(i) end,
    panelIcon = function() return PetIcon(i) end }
  ACTIONS[#ACTIONS + 1] = a
  PET_ACTIONS[i] = a
end

local function MacroIcon(a) return a.icon() or "INV_Misc_QuestionMark" end
-- The macro's name is a blank space so no text shows on your action button. Each one is
-- found by its last line instead, "#wlf <key>" (a # line the game ignores).
local BLANK_NAME = " "
local function MacroBody(a)
  return (type(a.body) == "function" and a.body() or a.body) .. "\n#wlf " .. a.key
end

-- Your character macros: tag -> index, plus the old "WLF ..." names so macros already
-- on your bars get renamed in place and stay there.
local function MacroIndexes()
  local map = {}
  local _, perChar = GetNumMacros()
  local first = (MAX_ACCOUNT_MACROS or 120) + 1
  for i = first, first + (perChar or 0) - 1 do
    local name, _, body = GetMacroInfo(i)
    local tag = body and body:match("#wlf (%S+)%s*$")
    if tag then map[tag] = i elseif name then map["name:" .. name] = i end
  end
  return map
end
local function FindMacro(a, map)
  map = map or MacroIndexes()
  return map[a.key] or map["name:" .. a.macro] or 0
end

-- Makes (or refreshes) the macro and picks it up. Called from a click or drag.
local function PickupAction(a)
  if InCombatLockdown() then return Say("can't make macros in combat.") end
  local index = FindMacro(a)
  if index == 0 then
    local _, perChar = GetNumMacros()
    if perChar >= (MAX_CHARACTER_MACROS or 18) then
      return Say("your character macro list is full. Delete one and try again.")
    end
    index = CreateMacro(BLANK_NAME, MacroIcon(a), MacroBody(a), true)
  else
    EditMacro(index, BLANK_NAME, MacroIcon(a), MacroBody(a))
    index = FindMacro(a) -- an edit can reorder the list
  end
  if index and index > 0 then PickupMacro(index) end
end

-- Keeps existing macros current: icons, bodies, blank names (out of combat only).
local macroState = {}
local panel -- the settings window, once built (declared here so the macro refresh can see it)
local function UpdateMacroIcons()
  if panel and panel:IsShown() and panel.RefreshPetIcons then Safe(panel.RefreshPetIcons) end
  if InCombatLockdown() then return end
  local map = MacroIndexes()
  for _, a in ipairs(ACTIONS) do
    local index = FindMacro(a, map)
    local icon, body = MacroIcon(a), MacroBody(a)
    local state = tostring(icon) .. "|" .. body
    if index > 0 and (macroState[a.key] ~= state or not map[a.key]) then
      macroState[a.key] = state
      EditMacro(index, BLANK_NAME, icon, body)
      map = MacroIndexes() -- an edit can reorder the list
    end
  end
end

---------------------------------------------------------------------------
-- Settings window (/wlf): its own small window in the same flat style as
-- Simple Session Tracker. Built on first open only, so it costs nothing until used.
---------------------------------------------------------------------------
local panelError

local function Tip(owner, title, text)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title)
  if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
  GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Tips tab: warlock tips and tricks, read-only text in the settings window.
-- Built once with the window; a Settings | Tips switch sits in the title bar.
---------------------------------------------------------------------------
-- One topic at a time: a list of topics on the left, the chosen one on the right.
-- Each tip is a bullet: a short gold key phrase, then the why.
local function SpellIcon(id) return function() return GetSpellTexture(id) end end
local function ItemIcon(id) return function() return GetItemIcon(id) end end
local TIPS = {
  { cat = "Spell ranks", title = "Lower ranks", icon = SpellIcon(172),
    intro = "Top rank for damage. A lower rank when the spell only needs to land.",
    bullets = {
      { "Top rank for damage.", "It hits hardest and gets the most from spell damage gear." },
      { "Lower rank to save mana.", "When the size of the spell doesn't matter, only that it lands, a low rank costs a fraction of the mana." },
      { "The level 20 rule.", "Spells you learned before level 20 get less from spell damage gear." },
      { "Claim a mob cheaply.", "Rank 1 Corruption or Curse of Agony tags a contested mob for almost no mana." },
      { "Small pet heals.", "A lower Health Funnel is cheaper when your demon only needs a little health." },
      { "Not Life Tap.", "Use your top rank: lower ranks only give less mana per cast, so you tap more often." },
    } },
  { cat = "Spell ranks", title = "Rank 1 Drain Soul", icon = SpellIcon(1120),
    intro = "The cheapest way to farm Soul Shards.",
    bullets = {
      { "Same shard, less mana.", "You get a shard when the target dies while you channel. The damage doesn't matter, so Rank 1 is enough." },
      { "Time it.", "Start it at about 20-25% health so the mob dies mid-channel. If it lives through the channel, no shard." },
      { "Gray mobs don't count.", "The target must give experience or honor." },
      { "Bonus shards.", "On WoW Forever, Drain Soul sometimes gives more than one. Shard Trim keeps a full soul bag from spilling." },
      { "Put it on your bar.", "Drag Rank 1 from your spellbook onto an action bar. Shard Trim works with every rank." },
    } },
  { cat = "Spell ranks", title = "Rank 1 Rain of Fire", icon = SpellIcon(5740),
    intro = "Cheap area damage for when the size doesn't matter.",
    bullets = {
      { "Tag a pack.", "One Rank 1 cast tags everything in the circle; then switch to your top rank or Hellfire." },
      { "Flush out stealth.", "Damage breaks stealth. Rank 1 in a doorway, on a flag route or at a node reveals rogues and druids." },
      { "Stand still.", "It's channeled: moving stops it." },
    } },
  { cat = "Shards & mana", title = "Soul Shards", icon = ItemIcon(6265),
    intro = "Keep a stack ready before you need it.",
    bullets = {
      { "What uses them.", "Summon Voidwalker, Succubus and Felhunter (not the Imp), every stone, Ritual of Summoning, Shadowburn and Soul Fire." },
      { "Shadowburn refund.", "It gives the shard back if the target dies within 5 seconds (and gives experience or honor)." },
      { "Before a dungeon.", "Summons, a soulstone and healthstones for the group add up fast: farm a stack first." },
    } },
  { cat = "Shards & mana", title = "Life Tap & mana", icon = SpellIcon(1454),
    intro = "Your health comes back on its own, so treat it as mana.",
    bullets = {
      { "Never sit at full health without full mana.", "Life Tap it. Health regen is really mana regen." },
      { "Tap at the right time.", "While your Voidwalker tanks or right after a fight, then eat. Warlocks drink far less than other casters." },
      { "Drain to keep going.", "Drain Life (and Siphon Life or Dark Pact if you take them) keep you from sitting." },
      { "In a group.", "Tap when the healer has mana to spare, never right before a pull." },
    } },
  { cat = "How to play", title = "Leveling", icon = SpellIcon(686),
    intro = "Let your demon and your DoTs do the work.",
    bullets = {
      { "Voidwalker tanks, you DoT.", "Corruption and Curse of Agony, then Shadow Bolt or your wand." },
      { "Several mobs?", "DoT each one and let them tick while you finish the first." },
      { "Stop runners.", "Curse of Recklessness keeps a mob from fleeing at low health. It also ignores Fear, so don't use both." },
      { "Wand when low.", "Free damage while your mana comes back." },
      { "Nightfall.", "This Affliction talent lets Corruption and Drain Life proc an instant Shadow Bolt. The Nightfall alert shows it." },
    } },
  { cat = "How to play", title = "Your demons", icon = SpellIcon(697),
    intro = "Pick the demon for the job.",
    bullets = {
      { "Imp.", "Blood Pact (more stamina for the party) and Fire Shield on the tank. Great in groups." },
      { "Voidwalker.", "Your leveling tank. Sacrifice (once learned) trades it for a big damage shield in an emergency." },
      { "Succubus.", "Seduction holds a humanoid out of the fight, in dungeons and PvP." },
      { "Felhunter.", "Spell Lock interrupts casters and Devour Magic removes magic. The usual PvP pick." },
      { "Fel Domination.", "This Demonology talent makes your next summon much faster. Handy when your demon dies mid-fight." },
    } },
  { cat = "How to play", title = "Dungeons & groups", icon = ItemIcon(5232),
    intro = "Small jobs that make the whole run smoother.",
    bullets = {
      { "Soulstone the healer.", "Before big pulls, and recast every 30 minutes." },
      { "Soulstone yourself before you log out.", "The buff is still on you when you log back in, and if you were gone 30 minutes or more the cooldown is ready again." },
      { "Healthstones for everyone.", "They don't share the potion cooldown, so players can use both." },
      { "Take one out.", "Banish holds a demon or elemental; Enslave Demon turns a demon to your side for a while." },
      { "Summoning.", "The person must be in your group, and two other members click the portal." },
      { "Share the curses.", "With more than one warlock, agree who keeps up Elements, Shadow and Recklessness on bosses." },
    } },
  { cat = "How to play", title = "PvP", icon = SpellIcon(5782),
    intro = "Control the fight and keep your distance.",
    bullets = {
      { "Your escapes.", "Fear, Howl of Terror and Death Coil. Death Coil heals you too." },
      { "Curses that matter.", "Curse of Tongues slows a caster's casting; Curse of Exhaustion (talent) slows a runner." },
      { "Shadow Ward.", "Soaks shadow damage: put it up against shadow priests and other warlocks." },
      { "Find stealthers.", "Rank 1 Rain of Fire breaks stealth in an area for very little mana." },
    } },
  { cat = "Extras", title = "Handy extras", icon = SpellIcon(5697),
    intro = "Utility spells that are easy to forget.",
    bullets = {
      { "Unending Breath.", "Breathe underwater, for you or a friend." },
      { "Detect Invisibility.", "Spots invisible enemies." },
      { "Eye of Kilrogg.", "Scout ahead without moving." },
      { "Stone buttons.", "On the Settings tab they use the stone you have, or make your best rank when you have none." },
    } },
}

local function BuildTips(o, title)
  local page = CreateFrame("Frame", nil, o)
  page:SetPoint("TOPLEFT", 0, -26)
  page:SetPoint("BOTTOMRIGHT")
  page:SetFrameLevel(o:GetFrameLevel() + 60) -- above every settings control and the Nightfall preview
  page:EnableMouse(true) -- clicks never reach the settings underneath
  page:Hide()
  local pbg = page:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints()
  pbg:SetColorTexture(0.06, 0.06, 0.07, 1)

  -- left: the list of topics on a slightly lighter panel
  local NAV_W = 200
  local nav = CreateFrame("Frame", nil, page)
  nav:SetPoint("TOPLEFT", 0, 0)
  nav:SetPoint("BOTTOMLEFT", 0, 0)
  nav:SetWidth(NAV_W)
  local nbg = nav:CreateTexture(nil, "BACKGROUND")
  nbg:SetAllPoints()
  nbg:SetColorTexture(0.10, 0.09, 0.12, 1)
  local navHead = nav:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  navHead:SetPoint("TOPLEFT", 14, -14)
  navHead:SetText("Warlock Tips & Tricks")
  local foot = nav:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  foot:SetPoint("BOTTOMLEFT", 14, 12)
  foot:SetWidth(NAV_W - 28)
  foot:SetJustifyH("LEFT")
  foot:SetText("General Classic warlock tips. A few may play a little differently on WoW Forever.")

  -- right: the chosen topic, scrolls if the window is small
  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", NAV_W + 24, -16)
  scroll:SetPoint("BOTTOMRIGHT", -32, 14)
  local child = CreateFrame("Frame", nil, scroll)
  local CW = o:GetWidth() - NAV_W - 24 - 40
  child:SetSize(CW, 10)
  scroll:SetScrollChild(child)

  local icon = child:CreateTexture(nil, "ARTWORK")
  icon:SetSize(36, 36)
  icon:SetPoint("TOPLEFT", 0, 0)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local head = child:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  head:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -1)
  local intro = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  intro:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -5)
  intro:SetWidth(CW - 48)
  intro:SetJustifyH("LEFT")
  intro:SetTextColor(0.75, 0.75, 0.78)
  local line = child:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.58, 0.40, 0.85, 0.55)
  line:SetSize(CW, 1)
  if PixelUtil then PixelUtil.SetHeight(line, 1) end
  line:SetPoint("TOPLEFT", 0, -50)

  local rows = {} -- reused for every topic: a purple dot and one wrapped line of text
  local function Row(i)
    if rows[i] then return rows[i] end
    local dot = child:CreateTexture(nil, "ARTWORK")
    dot:SetSize(6, 6)
    dot:SetColorTexture(0.70, 0.50, 0.95, 1)
    local t = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetWidth(CW - 22)
    t:SetJustifyH("LEFT")
    t:SetSpacing(3)
    rows[i] = { dot = dot, text = t }
    return rows[i]
  end

  -- rows: one bullet per line of the list, the key phrase in gold, an optional gray topic name after it
  local function Lay(list)
    local y = -64
    for i, b in ipairs(list) do
      local r = Row(i)
      r.text:SetText("|cffffd100" .. b[1] .. "|r  " .. b[2] .. (b[3] and ("  |cff8a8a8a(" .. b[3] .. ")|r") or ""))
      r.text:ClearAllPoints(); r.text:SetPoint("TOPLEFT", 22, y)
      r.dot:ClearAllPoints(); r.dot:SetPoint("TOPLEFT", 6, y - 5)
      r.text:Show(); r.dot:Show()
      y = y - r.text:GetStringHeight() - 14
    end
    for i = #list + 1, #rows do rows[i].text:Hide(); rows[i].dot:Hide() end
    child:SetHeight(-y + 10)
    scroll:SetVerticalScroll(0)
  end

  local current, query = 1, ""
  local navButtons = {}
  local function Show(n)
    current = n
    local tip = TIPS[n]
    local ok, tex = pcall(tip.icon)
    icon:SetTexture(ok and tex or 134400)
    head:SetText(tip.title)
    intro:SetText(tip.intro)
    Lay(tip.bullets)
    for i, b in ipairs(navButtons) do b:SetSelected(i == n); b:SetMatch(true) end
  end
  -- search: every tip in every topic whose words contain what you typed
  local function ShowSearch(q)
    local found, hits = {}, {}
    for i, tip in ipairs(TIPS) do
      local inTitle = tip.title:lower():find(q, 1, true)
      for _, b in ipairs(tip.bullets) do
        if inTitle or (b[1] .. " " .. b[2]):lower():find(q, 1, true) then
          found[#found + 1] = { b[1], b[2], tip.title }
          hits[i] = true
        end
      end
    end
    icon:SetTexture("Interface\\Icons\\INV_Misc_Spyglass_03")
    head:SetText("Search: " .. q)
    intro:SetText(#found == 0 and "No tips match. Try a shorter word."
      or (#found .. (#found == 1 and " tip found." or " tips found.") .. " Click a topic on the left to see it whole."))
    Lay(found)
    for i, b in ipairs(navButtons) do b:SetSelected(false); b:SetMatch(hits[i]) end
  end

  local search = CreateFrame("EditBox", nil, nav, "InputBoxTemplate")
  search:SetSize(NAV_W - 34, 20)
  search:SetPoint("TOPLEFT", 20, -36)
  search:SetAutoFocus(false)
  search:SetMaxLetters(40)
  local hint = search:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  hint:SetPoint("LEFT", 2, 0)
  hint:SetText("Search tips...")
  local function Refresh()
    local text = search:GetText() or ""
    hint:SetShown(text == "" and not search:HasFocus())
    query = text:lower():match("^%s*(.-)%s*$")
    if query == "" then Show(current) else ShowSearch(query) end
  end
  search:SetScript("OnTextChanged", function() Safe(Refresh) end)
  search:SetScript("OnEditFocusGained", function() hint:Hide() end)
  search:SetScript("OnEditFocusLost", function() hint:SetShown((search:GetText() or "") == "") end)
  search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
  search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

  -- topics, grouped under their category
  local y, lastCat = -66, nil
  for i, tip in ipairs(TIPS) do
    if tip.cat ~= lastCat then
      lastCat = tip.cat
      local c = nav:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
      c:SetPoint("TOPLEFT", 14, y - 6)
      c:SetText(tip.cat:upper())
      c:SetTextColor(0.62, 0.55, 0.75)
      y = y - 22
    end
    local b = CreateFrame("Button", nil, nav)
    b:SetSize(NAV_W - 16, 24)
    b:SetPoint("TOPLEFT", 8, y)
    y = y - 25
    local sel = b:CreateTexture(nil, "BACKGROUND")
    sel:SetAllPoints()
    sel:SetColorTexture(0.58, 0.40, 0.85, 0.30)
    local bar = b:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)
    bar:SetColorTexture(0.70, 0.50, 0.95, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetSize(18, 18)
    ic:SetPoint("LEFT", 10, 0)
    ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local ok, tex = pcall(tip.icon)
    ic:SetTexture(ok and tex or 134400)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", ic, "RIGHT", 8, 0)
    label:SetText(tip.title)
    local selected = false
    b.SetSelected = function(_, on)
      selected = on
      sel:SetShown(on); bar:SetShown(on)
      if on then label:SetTextColor(1, 0.82, 0) else label:SetTextColor(0.85, 0.85, 0.85) end
    end
    b.SetMatch = function(_, on) -- while searching, topics with no match fade out
      b:SetAlpha(on and 1 or 0.35)
    end
    b:SetScript("OnClick", function()
      if search:GetText() ~= "" then search:SetText("") end -- clears the search, then shows this topic
      search:ClearFocus()
      Show(i)
    end)
    navButtons[i] = b
  end
  -- text heights are only right once the window is on screen: lay out when the tab opens
  page:SetScript("OnShow", function() Safe(Refresh) end)

  -- Settings | Tips switch in the title bar
  title:SetText("Warlock Forever")
  local tabs = {}
  local function Pick(which)
    page:SetShown(which == "tips")
    for k, t in pairs(tabs) do
      if k == which then t.text:SetTextColor(1, 0.82, 0) t.line:Show()
      else t.text:SetTextColor(0.6, 0.6, 0.6) t.line:Hide() end
    end
  end
  local prev = title
  for _, k in ipairs({ "settings", "tips" }) do
    local t = CreateFrame("Button", nil, o)
    t:SetFrameLevel(o:GetFrameLevel() + 61)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t.text:SetPoint("CENTER")
    t.text:SetText(k == "settings" and "Settings" or "Tips")
    t:SetSize(t.text:GetStringWidth() + 16, 22)
    t:SetPoint("LEFT", prev, "RIGHT", prev == title and 18 or 4, 0)
    t.line = t:CreateTexture(nil, "ARTWORK")
    t.line:SetColorTexture(0.58, 0.40, 0.85, 0.9)
    t.line:SetPoint("BOTTOMLEFT", 4, -2)
    t.line:SetPoint("BOTTOMRIGHT", -4, -2)
    t.line:SetHeight(2)
    t:SetScript("OnClick", function() Pick(k) end)
    t:SetScript("OnEnter", function(self) if not self.line:IsShown() then self.text:SetTextColor(1, 1, 1) end end)
    t:SetScript("OnLeave", function() Pick(page:IsShown() and "tips" or "settings") end)
    tabs[k] = t
    prev = t
  end
  Pick("settings")
  o.ShowTab = Pick -- the window's own OnShow calls it (a HookScript would be lost to GuardScripts)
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
  -- a section header: gold title with a thin purple line under it
  local function Section(text, width)
    y = y - 2
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h:SetPoint("TOPLEFT", x, y)
    h:SetText(text)
    local line = o:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.58, 0.40, 0.85, 0.55)
    line:SetSize(width or 250, 1)
    if PixelUtil then PixelUtil.SetHeight(line, 1) end -- a crisp 1-pixel line at any UI scale
    line:SetPoint("TOPLEFT", x, y - 16)
    y = y - 24
  end
  local function Box(label, key, tip, indent, after)
    local cb = CreateFrame("CheckButton", nil, o, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x + (indent or 0), y)
    local t = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    t:SetText(label)
    cb.label = t
    cb:SetScript("OnClick", function(self)
      -- a sub-option can't change while the option above it is off
      if self.parentKey and not db[self.parentKey] then
        self:SetChecked(db[key])
        return
      end
      db[key] = self:GetChecked() and true or false
      if after then Safe(after) end
      if o.UpdateDeps then
        Safe(o.UpdateDeps)
        C_Timer.After(0, function() Safe(o.UpdateDeps) end) -- again next frame, after the click settles
      end
    end)
    if tip then
      cb:SetScript("OnEnter", function(self) Tip(self, label, tip) end)
      cb:SetScript("OnLeave", GameTooltip_Hide)
    end
    refreshers[#refreshers + 1] = function() cb:SetChecked(db[key]) end
    y = y - 24
    return cb
  end

  -- Sub-options gray out (and can't be clicked) while the option above them is off.
  -- They keep their value, so turning the option back on brings them back as they were.
  local deps = {}
  local function DependsOn(key, widget, label)
    if not widget then return end
    if widget.SetChecked then widget.parentKey = key end -- a checkbox: also refuses clicks while off
    deps[#deps + 1] = { key = key, w = widget, label = label or widget.label }
  end
  local function GrayOne(d)
    local on = db[d.key] and true or false
    if d.w.Enable then
      if on then d.w:Enable() else
        if d.w.ClearFocus then d.w:ClearFocus() end
        d.w:Disable()
      end
    end
    d.w:SetAlpha(on and 1 or 0.45)
    if d.label and d.label.SetTextColor then
      if on then d.label:SetTextColor(1, 1, 1) else d.label:SetTextColor(0.5, 0.5, 0.5) end
    end
  end
  o.UpdateDeps = function()
    for _, d in ipairs(deps) do Safe(GrayOne, d) end -- one odd widget never stops the rest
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

  local function DragRow(list)
    for i, a in ipairs(list) do DragButton(a, x + (i - 1) * 62, y, true) end
    y = y - 56
  end

  local COL_WIDTH = 250
  -- a short gray line under a header that says what the section is for
  local function Hint(text)
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", x + 2, y)
    h:SetWidth(COL_WIDTH)
    h:SetJustifyH("LEFT")
    h:SetText(text)
    y = y - math.ceil(h:GetStringHeight()) - 8
  end
  -- a label on the left with a drop-down beside it, on one line
  local function DropRow(label, width, options, get, set)
    local t = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", x + 4, y - 6)
    t:SetText(label)
    local dd = Dropdown(width, x + COL_WIDTH - width, y, options, get, set)
    y = y - 32
    return dd, t
  end
  local function Gap() y = y - 10 end

  ---------------------------------------------------------------- Column 1: shards and summoning
  Section("Soul Shards")
  Box("Auto shard trim on Drain Soul", "shardTrim", "When you cast Drain Soul from an action bar and your soul bag "
    .. "is full, deletes the Soul Shard in its last slot so the new one has room. Never touches any other item, "
    .. "or any other bag unless you turn that on below.")
  DependsOn("shardTrim", Box("Chat line when a shard is deleted", "announce", nil, 18))
  DependsOn("shardTrim", Box("Also delete shards in my other bags", "shardOtherBags", "On a Drain Soul press with your soul bag full, also "
    .. "deletes every Soul Shard in your backpack and other carried bags (never the bank). With room in the soul "
    .. "bag they're left alone. Only Soul Shards, each one checked twice. "
    .. "Leave it off if you keep extra shards outside the soul bag on purpose.", 18))
  Hint("Tip: put Rank 1 Drain Soul from your spellbook on your bar. Same shard for much less mana, and "
    .. "Shard Trim works with every rank.")
  Gap()

  Section("Summoning a player")
  Hint("Ritual of Summoning pressed from your bar.")
  Box("Announce in party or raid", "summonAnnounce", "One line in party or raid chat when you press Ritual of Summoning. "
    .. "On by default; untick to stay quiet.")
  do -- your own message; {target} becomes the name, empty uses the default (shown grayed)
    local e = CreateFrame("EditBox", nil, o, "InputBoxTemplate")
    e:SetSize(COL_WIDTH - 24, 20)
    e:SetPoint("TOPLEFT", x + 24, y)
    e:SetAutoFocus(false)
    e:SetMaxLetters(200)
    local ph = e:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", 2, 0)
    ph:SetPoint("RIGHT", -2, 0)
    ph:SetJustifyH("LEFT")
    ph:SetWordWrap(false)
    ph:SetText(SUMMON_MSG_DEFAULT)
    local function ShowPlaceholder() ph:SetShown(e:GetText() == "" and not e:HasFocus()) end
    local function Save(self)
      local text = self:GetText():gsub("^%s+", ""):gsub("%s+$", "")
      db.summonMsg = text ~= "" and text or nil
      self:SetText(db.summonMsg or "")
      ShowPlaceholder()
    end
    e:SetScript("OnEditFocusGained", ShowPlaceholder)
    e:SetScript("OnEditFocusLost", Save)
    e:SetScript("OnTextChanged", ShowPlaceholder)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self) self:SetText(db.summonMsg or "") self:ClearFocus() end)
    e:SetScript("OnEnter", function(self)
      Tip(self, "Summon message", "Your own line. {target} becomes the name of who you're summoning. "
        .. "Leave it empty to use: " .. SUMMON_MSG_DEFAULT)
    end)
    e:SetScript("OnLeave", GameTooltip_Hide)
    refreshers[#refreshers + 1] = function() e:SetText(db.summonMsg or "") ShowPlaceholder() end
    DependsOn("summonAnnounce", e)
    y = y - 22
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", x + 26, y)
    h:SetText("{target} becomes their name. Empty: the default.")
    DependsOn("summonAnnounce", h)
    y = y - 16
  end
  local col1Y = y

  ---------------------------------------------------------------- Column 2: alerts
  x, y = 290, -36
  Section("Nightfall alert")
  Hint("Purple proc art when Shadow Trance procs (your next Shadow Bolt is instant).")
  Box("Show the alert", "nightfall", "Like a mage's proc, in warlock purple.", nil, UpdateNightfall)
  DependsOn("nightfall", Box("Sound", "nightfallSound", "Play the game's proc sound with the alert.", 18))
  -- the style picker, with a live preview under it: a Noggenfogger skeleton seen from behind,
  -- with the art around it, so the real art never covers the settings
  local mini, MiniRefresh
  local styleDD, styleLabel = DropRow("Style", 130, function()
    return { { "sides", "Both sides" }, { "top", "Across the top" }, { "both", "Sides and top" } }
  end, function() return db.nightfallStyle end, function(v)
    db.nightfallStyle = v
    Safe(UpdateNightfall)
    Safe(MiniRefresh)
  end)
  DependsOn("nightfall", styleDD, styleLabel)
  if not styleDD then DependsOn("nightfall", styleLabel) end
  mini = CreateFrame("Frame", nil, o)
  DependsOn("nightfall", mini)
  mini:SetSize(COL_WIDTH, 110)
  mini:SetPoint("TOPLEFT", x, y)
  do
    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.45)
    local center = CreateFrame("Frame", nil, mini)
    center:SetSize(68, 68)
    center:SetPoint("BOTTOM", 0, 6)
    local model = CreateFrame("PlayerModel", nil, mini)
    model:SetAllPoints(center)
    mini.model = model
    local glow = CreateFrame("Frame", nil, mini) -- holds the art, so it pulses as one
    glow:SetAllPoints()
    glow:SetFrameLevel(model:GetFrameLevel() + 1)
    local function Art(w, h, ...)
      local t = glow:CreateTexture(nil, "ARTWORK")
      t:SetSize(w, h)
      t:SetPoint(...)
      t:SetTexture(NIGHTFALL_ART)
      return t
    end
    mini.left = Art(34, 68, "RIGHT", center, "LEFT")
    mini.right = Art(34, 68, "LEFT", center, "RIGHT")
    mini.right:SetTexCoord(1, 0, 0, 1)
    mini.top = Art(68, 34, "BOTTOM", center, "TOP")
    mini.top:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local p = pulse:CreateAnimation("Alpha")
    p:SetFromAlpha(1)
    p:SetToAlpha(0.6)
    p:SetDuration(0.7)
    mini:SetScript("OnShow", function() pulse:Play() end)
    mini:SetScript("OnHide", function() pulse:Stop() end)
  end
  MiniRefresh = function()
    local style = db.nightfallStyle or "sides"
    local sides, top = style ~= "top", style ~= "sides"
    mini.left:SetShown(sides)
    mini.right:SetShown(sides)
    mini.top:SetShown(top)
    -- a Noggenfogger skeleton (model 7550) facing away, as you see your character in game;
    -- your own character if that model can't load
    local m = mini.model
    m:ClearModel()
    if not pcall(m.SetDisplayInfo, m, 7550) then m:SetUnit("player") end
    m:SetFacing(math.pi)
    m:SetPortraitZoom(0)
    m:SetCamDistanceScale(1.1)
  end
  refreshers[#refreshers + 1] = MiniRefresh
  mini:SetScript("OnEnter", function(self)
    Tip(self, "Preview", "How the alert looks around your character. The real one shows when Shadow Trance procs.")
  end)
  mini:SetScript("OnLeave", GameTooltip_Hide)
  mini:EnableMouse(true)
  y = y - 120
  Gap()

  local col2Y = y

  ---------------------------------------------------------------- Column 3: the tracker, options then its bars
  x, y = 560, -36
  Section("Tracker")
  Hint("Small bars on screen: red when missing, yellow when ready to use.")
  Box("Show the tracker", "reminders", "A small stack of bars on screen, one for each bar you turn on below.", nil, RemindRefresh)
  local attn = Box("Only show what needs attention", "trackAttention", "On: a bar only pops up when something is missing (red) "
    .. "or ready to use (yellow). Off: every bar stays up, with time left on the purple ones.", 18, RemindRefresh)
  DependsOn("reminders", attn)
  local lock = Box("Lock in place", "remindLocked", "Unlocked: drag the tracker to move it. Every bar you turned on shows "
    .. "while this window is open so you can place it.", 18, RemindRefresh)
  DependsOn("reminders", lock)
  Gap()
  Hint("Bars to show:")
  for _, r in ipairs(REMINDERS) do
    local cb = Box(r.label, r.key, nil, nil, RemindRefresh)
    if r.key == "rSoulstone" then
      local who = Box("Who has it, and time left", "ssTracker", "After you soulstone someone, the bar shows their name and the "
        .. "30 minutes counting down. It ends early when they use it or lose it, if they're in your group and nearby.", 18, function()
          RemindRefresh()
          if WatchSoulstone then WatchSoulstone() end -- start or stop following who has it
        end)
      DependsOn("rSoulstone", who)
    elseif r.key == "rShards" then
      local t = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      t:SetPoint("TOPLEFT", x + 28, y - 4)
      t:SetText("Red when fewer than")
      local e = CreateFrame("EditBox", nil, o, "InputBoxTemplate")
      e:SetSize(32, 18)
      e:SetPoint("TOPLEFT", x + 150, y)
      e:SetAutoFocus(false)
      e:SetNumeric(true)
      e:SetMaxLetters(2)
      -- always shows your number; grayed out and not clickable while the Soul Shards bar is off
      local function Show() e:SetText(tostring(db.shardMin or 5)) end
      local function Save(self)
        local n = tonumber(self:GetText())
        if n == 0 then
          -- 0 means "never warn": the Soul Shards bar goes off, your last number is kept
          db[r.key] = false
          cb:SetChecked(false)
          Safe(o.UpdateDeps)
        elseif n then
          db.shardMin = n
        end
        Show()
        Safe(RemindRefresh)
      end
      e:SetScript("OnEnterPressed", function(self) Save(self) self:ClearFocus() end)
      e:SetScript("OnEditFocusLost", Save)
      e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
      DependsOn(r.key, e, t)
      refreshers[#refreshers + 1] = Show
      y = y - 22
    end
  end
  local col2Y = math.min(col2Y, y)
  refreshers[#refreshers + 1] = function() Safe(o.UpdateDeps) end

  -- Full width: Pet buttons. Rows = buttons (drag icon), columns = demons.
  x, y = 14, math.min(col1Y, col2Y) - 14
  Section("Buttons for your bar", 796)
  -- a small gold label with a gray note beside it, one line
  local function Sub(text, note)
    local s = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    s:SetPoint("TOPLEFT", x + 2, y)
    s:SetText(text)
    local n = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    n:SetPoint("LEFT", s, "RIGHT", 8, 0)
    n:SetText(note)
    y = y - 20
  end
  Sub("Stones", "Drag onto an action bar. Uses the stone you have, or creates one when you have none.")
  DragRow({ ACTIONS[1], STONE_ACTIONS[1], STONE_ACTIONS[2], STONE_ACTIONS[3] })
  y = y - 4
  Sub("Pet 1-4", "Drag onto an action bar, then pick what each does for each demon. It follows the demon you have out.")
  local COL_W, LEFT = 150, 70
  for c, family in ipairs(PET_FAMILIES) do
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", LEFT + (c - 1) * COL_W + 4, y)
    h:SetText(family)
  end
  y = y - 16
  local petIcons = {}
  -- demon summoned, dismissed or sacrificed while the window is open: icons follow at once
  o.RefreshPetIcons = function() for _, icon in ipairs(petIcons) do icon:Refresh() end end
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
  -- Every option back to how it ships; where you put the tracker and your macros stay.
  local restore = CreateFrame("Button", nil, o, "UIPanelButtonTemplate")
  restore:SetSize(140, 22)
  restore:SetPoint("TOPRIGHT", -14, y)
  restore:SetText("Restore defaults")
  restore:SetScript("OnClick", function()
    if InCombatLockdown() then return Say("can't change that in combat.") end
    for k, v in pairs(defaults) do db[k] = v end
    db.petLayout, db.summonMsg = nil, nil
    UpdateStoneButtons()
    Safe(UpdateNightfall)
    Safe(UpdatePetBar)
    Safe(UpdateMacroIcons)
    for _, f in ipairs(refreshers) do Safe(f) end
    Safe(RemindRefresh)
    if WatchSoulstone then Safe(WatchSoulstone) end -- "Who has it" is off again: stop following
    Say("settings restored to their defaults.")
  end)
  restore:SetScript("OnEnter", function(self)
    Tip(self, "Restore defaults", "Puts every option back to how the addon ships. Where you placed the tracker "
      .. "and the buttons on your bars stay.")
  end)
  restore:SetScript("OnLeave", GameTooltip_Hide)
  y = y - 34

  o:SetHeight(-y)
  -- a change made outside the window (/wlf trim, /wlf quiet) shows at once if it's open
  o.Refresh = function() for _, f in ipairs(refreshers) do Safe(f) end end
  -- Any screen size or UI scale: when the window is taller or wider than the screen,
  -- it shrinks to fit (never grows past its normal size).
  o.Fit = function()
    local sw, sh = UIParent:GetWidth() - 20, UIParent:GetHeight() - 20
    o:SetScale(math.min(1, sw / o:GetWidth(), sh / o:GetHeight()))
  end
  local watch = CreateFrame("Frame", nil, o) -- only listens while the window is open
  watch:SetScript("OnShow", function(self)
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
    self:RegisterEvent("UI_SCALE_CHANGED")
  end)
  watch:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
  watch:SetScript("OnEvent", function() C_Timer.After(0.2, function() Safe(o.Fit) end) end)
  o:SetScript("OnShow", function()
    if o.ShowTab then Safe(o.ShowTab, "settings") end -- opens on Settings every time
    Safe(RollPetEmpty) -- new random icons for empty Pet buttons
    Safe(UpdateMacroIcons)
    Safe(o.Fit)
    for _, f in ipairs(refreshers) do Safe(f) end
    Safe(RemindRefresh)
  end)
  o:SetScript("OnHide", function()
    remind.preview = false
    Safe(UpdateReminders)
  end)
  Safe(BuildTips, o, title) -- the Tips tab and the Settings | Tips switch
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

-- Macro refresh (icons and bodies of the stone and pet buttons), batched the same way.
local macrosQueued = false
local function QueueMacros()
  if macrosQueued then return end
  macrosQueued = true
  C_Timer.After(0.3, function()
    macrosQueued = false
    Safe(UpdateMacroIcons)
  end)
end

-- Countdowns tick once a second while a timed bar is up; otherwise a check every 5 seconds
-- catches things that change without an event (weapon stones, soulstone cooldowns).
local trackTicks = 0
C_Timer.NewTicker(1, function()
  trackTicks = trackTicks + 1
  if timedShown or trackTicks % 5 == 0 then QueueReminders() end
end)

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
  elseif event == "UNIT_AURA" then
    if arg1 == "player" then Safe(UpdateNightfall) end -- right away: a proc should show at once
    if arg1 == "player" and not UnitExists("pet") then QueueMacros() end -- a sacrifice changes the Pet icons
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
      QueueReminders()
      self.pending = nil
      if WatchSoulstone then Safe(WatchSoulstone) end
    end
  end
end))

-- Soulstone ended early (used, or removed): watches only the one person who has it, and
-- only when their buffs change, so it costs next to nothing. It only ends the timer when
-- it can really see that person (in your group and nearby) and the buff is gone; when
-- it can't tell, the 30-minute timer carries on as before.
do
  local watch = CreateFrame("Frame")
  local unit, since, queued = nil, 0, false
  local function Short(name) return name and (name:match("^([^%-]+)") or name) end
  local function FindUnit(name)
    name = Short(name)
    if not name then return nil end
    if UnitName("player") == name then return "player" end
    local prefix, count = "party", 4
    if IsInRaid() then prefix, count = "raid", 40 end
    for i = 1, count do
      local u = prefix .. i
      local n = UnitExists(u) and UnitName(u)
      if n and not Hidden(n) and n == name then return u end
    end
  end
  -- true: has a soulstone, false: surely doesn't, nil: can't tell
  local function HasSoulstone(u)
    if not (UnitExists(u) and UnitIsConnected(u) and UnitIsVisible(u)) then return nil end
    if not (C_UnitAuras and C_UnitAuras.GetBuffDataByIndex) then return nil end
    for i = 1, 40 do
      local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, u, i)
      if not ok then return nil end
      if not a then return false end
      local id = a.spellId
      if Hidden(id) then return nil end
      if SOULSTONE_USE[id] then return true end
    end
    return false
  end
  local function Check()
    queued = false
    if not (db and db.ssUntil and db.ssUntil > time() and unit) then return end
    if time() - since < 5 then return end -- just cast: the buff may not have landed yet
    if HasSoulstone(unit) == false then
      db.ssUntil = nil
      QueueReminders()
      watch:UnregisterEvent("UNIT_AURA")
      unit = nil
    end
  end
  WatchSoulstone = function()
    watch:UnregisterEvent("UNIT_AURA")
    unit = nil
    if not (db and db.ssTracker and db.ssUntil and db.ssUntil > time()) then return end
    unit = FindUnit(db.ssName)
    since = db.ssUntil - SOULSTONE_TIME
    if unit then watch:RegisterUnitEvent("UNIT_AURA", unit) end
  end
  watch:RegisterEvent("GROUP_ROSTER_UPDATE")
  watch:RegisterEvent("PLAYER_ENTERING_WORLD")
  watch:SetScript("OnEvent", Guard("soulstone watch", function(_, event)
    if event == "UNIT_AURA" then
      if not queued then -- a burst of buff changes is checked once
        queued = true
        C_Timer.After(0.5, function() Safe(Check) end)
      end
    else
      WatchSoulstone()
    end
  end))
end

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
    if panel and panel:IsShown() and panel.Refresh then panel.Refresh() end
  elseif msg == "quiet" then
    db.announce = not db.announce
    Say("Shard Trim chat message " .. OnOff(db.announce))
    if panel and panel:IsShown() and panel.Refresh then panel.Refresh() end
  elseif msg == "" then
    OpenSettings()
  else
    Say("Shard Trim " .. OnOff(db.shardTrim))
    Say("/wlf: settings window. /wlf trim | quiet | help")
    Say("Drain Soul: casting any rank from an action bar trims a full soul bag.")
    Say("Stone and Pet buttons: drag them onto your bar from /wlf.")
  end
end)
