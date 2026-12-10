

-- Warlock Forever: small helpers for warlocks.
--
-- 1. Shard Trim: when you cast Drain Soul (any rank) from an action bar and your soul
--    bag is full, deletes the Soul Shard in the soul bag's last slot in that same press,
--    so the new shard has room. Never touches any other bag (or the bank).
-- 2. Stone bar (Soulstone, Healthstone, Spellstone, Firestone): one click makes the stone
--    when you have none and uses it when you do, in combat too.
-- 3. Pet 1-4: drag-to-bar macros whose ability you choose per demon.
-- 4. Tracker bars for missing buffs and stones, Nightfall alert, summon announce
--    (each one optional).
-- 5. Group tools: crowd control timers (and chat line), Give Healthstone button in trades.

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
  ssTracker = false, summonAnnounce = false, summonChannel = "group", shardOtherBags = false }
local db
-- Warlocks only: on any other class the addon stays idle (no events, no deleting, no
-- macros, no tracker) and the settings window says so. Known once the addon has loaded.
local isLock = true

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
--  1. the bag is one you carry: an equipped bag, or the backpack only for a stray from the
--     Shard Trim button with "other bags" turned on (never the bank),
--  2. the game says it is a soul bag (a stray: the game says it is not one),
--  3. nothing is on your cursor,
--  4. the item in that slot is a Soul Shard,
--  5. after picking it up, the item on the cursor is still a Soul Shard.
-- If any check fails after the pickup, the item is put straight back.
local BACKPACK = 0
local function DeleteShardAt(bag, slot, stray)
  if type(bag) ~= "number" or type(slot) ~= "number" then return false end
  if bag < (stray and BACKPACK or FIRST_BAG) or bag > LAST_BAG then return false end
  if bag ~= BACKPACK then
    local soul, _, known = IsSoulBag(bag)
    if not known or soul ~= not stray then return false end
  end
  local id = C.GetContainerItemID(bag, slot)
  if Hidden(id) or id ~= SHARD_ID then return false end
  if GetCursorInfo() then return false end -- never delete something you are holding
  C.PickupContainerItem(bag, slot)
  local kind, cursorID = GetCursorInfo()
  if kind == "item" and not Hidden(cursorID) and cursorID == SHARD_ID then
    DeleteCursorItem()
    if GetCursorInfo() then ClearCursor() return false end -- the game refused: put it back
    return true
  end
  ClearCursor() -- not a shard after all: put it back
  return false
end

-- When every soul bag is full, deletes the one Soul Shard in the last slot so the next
-- shard has room. The game allows one delete per key press (a second one is blocked).
-- One trim per key press: the button fires on key down and up, and the action bar hook
-- runs too, while the game may not have updated the bag yet. After a run, further runs
-- wait until the bag has updated (or 1.5 s), so one press can never delete twice.
-- button: pressed from the Shard Trim button (works even with auto trim off). With "other
-- bags" on, that press deletes a stray Soul Shard (backpack or a carried bag, never the bank)
-- instead, while the soul bag is full; with room in the soul bag, strays are good shards and
-- stay. One per press, so a press never both trims and cleans.
local trimBusyUntil = 0
local function TrimLog(what, bag, slot)
  db.trimLog = db.trimLog or {}
  table.insert(db.trimLog, 1, { when = date("%Y-%m-%d %H:%M:%S"), what = what, bag = bag, slot = slot })
  while #db.trimLog > 20 do table.remove(db.trimLog) end
end
local function FindStray(isSoul)
  for bag = BACKPACK, LAST_BAG do
    if not isSoul[bag] then
      for slot = 1, C.GetContainerNumSlots(bag) do
        local id = C.GetContainerItemID(bag, slot)
        if not Hidden(id) and id == SHARD_ID then return bag, slot end
      end
    end
  end
end
local function TrimShards(button)
  if not (isLock and db) or GetCursorInfo() then return end
  if not button and not db.shardTrim then return end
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
  if #soulBags == 0 or free > 0 then return end -- no soul bag, or room in it: nothing to do
  local what, bag, slot
  -- the game's shard count says some are outside the soul bag: only then look for one
  local total = GetItemCount(SHARD_ID)
  if button and db.shardOtherBags and (Hidden(total) or total > inSoul) then
    local b, s = FindStray(isSoul)
    if b and DeleteShardAt(b, s, true) then what, bag, slot = "other bag", b, s end
  end
  if not what then
    for _, b in ipairs(soulBags) do
      local s = C.GetContainerNumSlots(b)
      if DeleteShardAt(b, s) then
        what, bag, slot = "soul bag full", b, s
        break
      end
    end
  end
  if what then
    TrimLog(what, bag, slot)
    trimBusyUntil = GetTime() + 1.5 -- until the bag has updated
    if db.announce then
      Say(what == "other bag" and "deleted 1 Soul Shard from your other bags."
        or "soul bag full, deleted 1 Soul Shard from its last slot.")
    end
  end
end

-- The Shard Trim button (drag it to your bar from the settings, or /click it in your own
-- macro). A plain button: deleting needs your key press, and the press comes with the click.
local trimButton = CreateFrame("Button", "WarlockForeverShardTrim", UIParent)
trimButton:RegisterForClicks("AnyDown", "AnyUp") -- one delete per press either way (trimBusyUntil)
trimButton:SetScript("OnClick", function() Safe(TrimShards, true) end)

-- Drain Soul from any action bar button (the spell itself or your own macro) also
-- trims, in the same key press. The hook runs after the game's own UseAction.
local DRAIN_SOUL = { [1120] = true, [8288] = true, [8289] = true, [11675] = true }
-- The spell an action bar slot casts (the spell itself, or the one its macro shows).
local function ActionSpell(slot)
  local kind, id, subType = GetActionInfo(slot)
  if kind == "spell" then return id end
  if kind ~= "macro" then return end
  -- This client gives a macro that shows a spell as subType "spell" with the spell ID as id
  -- (not the macro index); other macros (items) don't cast Drain Soul. Older clients: no subType.
  if subType == "spell" then return id end
  if subType and subType ~= "" then return end
  if GetMacroSpell then return GetMacroSpell(id) end
end

---------------------------------------------------------------------------
-- 2. Stones: what each one is (the stone bar, 4b, and the tracker use these).
---------------------------------------------------------------------------
local SOULSTONES = { -- best first: { item ID, Create Soulstone spell ID }
  { 16896, 20757 }, -- Major
  { 16895, 20756 }, -- Greater
  { 16893, 20755 }, -- Soulstone
  { 16892, 20752 }, -- Lesser
  { 5232, 693 },    -- Minor
}
local STONE_BUTTONS = { -- Healthstone, Spellstone, Firestone
  { key = "healthstone", label = "Healthstone",
    ranks = { -- best first: { create spell, item IDs (plain, Improved Healthstone 1/2) }
      { 11730, 9421, 19012, 19013 }, { 11729, 5510, 19010, 19011 }, { 5699, 5509, 19008, 19009 },
      { 6202, 5511, 19006, 19007 }, { 6201, 5512, 19004, 19005 } } },
  { key = "spellstone", label = "Spellstone", apply = true,
    ranks = { { 17728, 13603 }, { 17727, 13602 }, { 2362, 5522 } } },
  { key = "firestone", label = "Firestone", apply = true,
    ranks = { { 17953, 13701 }, { 17952, 13700 }, { 17951, 13699 }, { 6366, 1254 } } },
}

---------------------------------------------------------------------------
-- 2d. Ritual of Summoning: optional party/raid or /say line when you start a summon.
-- Sent from your own key press (never on its own); off by default, turn it on in settings.
---------------------------------------------------------------------------
local RITUAL_OF_SUMMONING = 698
-- Your own message (settings); {target} becomes the name. Empty: this default.
local SUMMON_MSG_DEFAULT = "Summoning {target}..."
-- Party/raid chat (default) waits until the summon really goes off, so a failed or cancelled
-- cast sends nothing. /say goes out on the key press: outside instances the game lets an addon
-- /say only during a key press.
local function SummonSay() return db and db.summonChannel == "say" end
-- who you're summoning: your target when you pressed it
local function SummonTarget()
  local who = UnitExists("target") and UnitName("target")
  if not who or Hidden(who) then who = "your target" end
  return who
end
local function AnnounceSummon(who, channel)
  if not (isLock and db and db.summonAnnounce) or not IsInGroup() then return end
  local msg = db.summonMsg
  if type(msg) ~= "string" or not msg:find("%S") then msg = SUMMON_MSG_DEFAULT end
  msg = msg:gsub("{target}", function() return who end):sub(1, 255)
  SendChatMessage(msg, channel)
end

-- Pressing an action bar button: Drain Soul trims a full soul bag, Ritual of Summoning
-- can announce. Runs after the game's own UseAction, in that same key press.
if UseAction then
  hooksecurefunc("UseAction", function(slot)
    if not isLock then return end
    Safe(function()
      local id = ActionSpell(slot)
      if not id then return end
      if DRAIN_SOUL[id] then TrimShards() end
      if id == RITUAL_OF_SUMMONING and SummonSay() then AnnounceSummon(SummonTarget(), "SAY") end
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
  if db then db.ssName, db.ssUntil, db.ssUsedAt = name, time() + SOULSTONE_TIME, time() end
end
-- A soulstone can be used again 30 minutes after the last one (the game's own item cooldown, or
-- our note of your last Soulstone, which also holds while you have none in your bags)
local function SoulstoneReady()
  if db and db.ssUsedAt and time() - db.ssUsedAt < SOULSTONE_TIME then return false end
  for _, s in ipairs(SOULSTONES) do
    local start = (C_Container and C_Container.GetItemCooldown or GetItemCooldown)(s[1])
    if start and start ~= 0 then return false end
  end
  return true
end

---------------------------------------------------------------------------
-- 2c. Nightfall alert: when Shadow Trance procs (instant Shadow Bolt), the game's own
-- purple Nightfall art shows at both sides of your character, like a mage's proc.
---------------------------------------------------------------------------
local SHADOW_TRANCE = 17941
local NIGHTFALL_ART = 449492 -- Textures\SpellActivationOverlays\Nightfall
local nightfall = CreateFrame("Frame", nil, UIParent)
nightfall:SetSize(150, 150)
nightfall:SetPoint("CENTER")
nightfall:SetFrameStrata("BACKGROUND")
nightfall:Hide()
do
  local left = nightfall:CreateTexture(nil, "ARTWORK")
  left:SetSize(75, 150)
  left:SetPoint("RIGHT", nightfall, "LEFT")
  left:SetTexture(NIGHTFALL_ART)
  local right = nightfall:CreateTexture(nil, "ARTWORK")
  right:SetSize(75, 150)
  right:SetPoint("LEFT", nightfall, "RIGHT")
  right:SetTexture(NIGHTFALL_ART)
  right:SetTexCoord(1, 0, 0, 1) -- mirrored
  -- the same art turned on its side: one horizontal band across the top
  local top = nightfall:CreateTexture(nil, "ARTWORK")
  top:SetSize(150, 75)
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

-- This client hides auras from addons in combat, so the buff check alone misses every
-- proc in a fight. In combat the alert also goes by: Shadow Bolt turning instant, and the
-- game's own proc signals (overlay / Shadow Bolt glow). A Shadow Bolt cast without a cast
-- bar (the instant one) or 10 seconds (the buff's length) ends it.
local SHADOW_BOLT = { [686] = true, [695] = true, [705] = true, [1088] = true, [1106] = true,
  [7641] = true, [11659] = true, [11660] = true, [11661] = true, [25307] = true }
local TRANCE_TIME = 10
local trance = { seen = false } -- what the in-combat signals say

local function InFight()
  if InCombatLockdown() then return true end
  local c = UnitAffectingCombat("player")
  return Hidden(c) or c == true
end

-- true when Shadow Bolt is instant right now, nil when the game won't say.
local function ShadowBoltInstant()
  if not (C_Spell and C_Spell.GetSpellInfo) then return nil end
  local ok, info = pcall(C_Spell.GetSpellInfo, 686)
  if not ok or type(info) ~= "table" then return nil end
  local t = info.castTime
  if Hidden(t) or type(t) ~= "number" then return nil end
  return t == 0
end

local function HasShadowTrance()
  if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, SHADOW_TRANCE)
    if ok and not Hidden(aura) then
      if aura ~= nil then return true end
      if not InFight() then trance.seen = false return false end -- out of combat the buff check is the truth
    end
  end
  if ShadowBoltInstant() then return true end
  return trance.seen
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
  if not db or not isLock then return end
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

-- The in-combat signals. Cheap: only your own casts and the game's rare proc events.
do
  local function SetTrance(on)
    trance.seen = on
    if trance.timer then trance.timer:Cancel() trance.timer = nil end
    if on then
      trance.timer = C_Timer.NewTimer(TRANCE_TIME, function()
        trance.timer, trance.seen = nil, false
        Safe(UpdateNightfall)
      end)
    end
    Safe(UpdateNightfall)
  end
  -- A Shadow Bolt with a cast bar doesn't use up the proc. hardCast = its castGUID, or true
  -- when the game hides the GUID; cleared when that cast ends either way.
  local hardCast
  local queued = false -- SPELL_UPDATE_USABLE fires on every mana change: one check per burst
  local function Recheck()
    queued = false
    Safe(UpdateNightfall)
  end
  local f = CreateFrame("Frame")
  f:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
  f:RegisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
  f:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
  f:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
  f:RegisterEvent("SPELL_UPDATE_USABLE")
  f:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
  f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  f:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
  f:SetScript("OnEvent", Guard("nightfall", function(_, event, a1, a2, a3)
    if not isLock or not db or not db.nightfall then return end
    if event == "SPELL_UPDATE_USABLE" then
      if InFight() and not queued then -- Shadow Bolt may have turned instant
        queued = true
        C_Timer.After(0.1, Recheck)
      end
    elseif event == "UNIT_SPELLCAST_START" then
      if not Hidden(a3) and SHADOW_BOLT[a3] then hardCast = Hidden(a2) and true or a2 end
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
      -- only that cast's own interrupt (key presses during a cast fire FAILED, never this)
      if hardCast and not Hidden(a3) and SHADOW_BOLT[a3]
        and (hardCast == true or (not Hidden(a2) and a2 == hardCast)) then hardCast = nil end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      if Hidden(a3) or not SHADOW_BOLT[a3] then return end
      -- instant = no cast bar went with it; when the GUIDs can't be compared, trust the cast bar
      local instant = not hardCast or (hardCast ~= true and not Hidden(a2) and a2 ~= hardCast)
      hardCast = nil
      if instant and trance.seen then SetTrance(false) end
    else
      local id = a1
      if Hidden(id) then return end
      local mine = id == SHADOW_TRANCE or (event:find("GLOW") and SHADOW_BOLT[id])
      if not mine then return end
      SetTrance(event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
    end
  end))
end

---------------------------------------------------------------------------
-- 2f. Crowd control: a small timer bar for each Banish, Fear, Enslave Demon and your
-- Succubus's Seduction, from your own casts (the game won't show addons other units' auras
-- in a fight). Turns red near the end so you can recast in time. Optional party/raid line.
---------------------------------------------------------------------------
defaults.ccTimers = true
defaults.ccWarn = true
defaults.ccSound = true
defaults.ccAnnounce = false
local CC_SPELLS = { -- spell ID: kind, seconds (full length: a player in PvP gets less, and
  -- Improved Succubus makes Seduction a little longer than the bar shows)
  [710] = { "banish", 20 }, [18647] = { "banish", 30 },
  [5782] = { "fear", 10 }, [6213] = { "fear", 15 }, [6215] = { "fear", 20 },
  [1098] = { "enslave", 300 }, [11725] = { "enslave", 300 }, [11726] = { "enslave", 300 },
  [6358] = { "seduce", 15 },
}
local CC_KIND = { -- name, verb for the chat line, seconds left when the bar turns red
  banish = { "Banish", "Banishing", 5 }, fear = { "Fear", "Fearing", 3 },
  enslave = { "Enslave Demon", "Enslaving", 20 }, seduce = { "Seduction", "Seducing", 3 },
}
local CC = { bars = {}, active = {}, MAX = 5, W = 190, H = 18 }
CC.frame = CreateFrame("Frame", "WarlockForeverCC", UIParent)
CC.frame:SetSize(CC.W, CC.H)
CC.frame:SetPoint("TOP", UIParent, "CENTER", 0, -260) -- bars stack downward from the top
CC.frame:SetClampedToScreen(true)
CC.frame:SetMovable(true)
CC.frame:RegisterForDrag("LeftButton")
CC.frame:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
CC.frame:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  self:SetUserPlaced(false) -- our saved spot is the only one
  -- saved by its top-left corner, so more or fewer bars never move the first one
  local left, top = self:GetLeft(), self:GetTop()
  if not (left and top) then return end
  self:ClearAllPoints()
  self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  if db then db.ccPos = { "TOPLEFT", "BOTTOMLEFT", left, top } end
end)
CC.frame:Hide()
GuardScripts(CC.frame, "crowd control")

function CC.Bar(i)
  if CC.bars[i] then return CC.bars[i] end
  local b = CreateFrame("StatusBar", nil, CC.frame)
  b:SetSize(CC.W - CC.H - 2, CC.H)
  b:SetPoint("TOPLEFT", CC.frame, "TOPLEFT", CC.H + 2, -(i - 1) * (CC.H + 2))
  b:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0, 0, 0, 0.55)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(CC.H, CC.H)
  b.icon:SetPoint("RIGHT", b, "LEFT", -2, 0)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.text:SetPoint("LEFT", 4, 0)
  b.text:SetPoint("RIGHT", -34, 0)
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.time:SetPoint("RIGHT", -4, 0)
  CC.bars[i] = b
  return b
end

-- Draws the bars; drops the ones that ran out. Runs a few times a second while any are up.
function CC.Draw()
  local now = GetTime()
  for i = #CC.active, 1, -1 do
    if CC.active[i].ends <= now then table.remove(CC.active, i) end
  end
  local list = CC.active
  if CC.preview and #list == 0 then -- settings window open: a sample bar to drag into place
    list = { { kind = "banish", spell = 18647, who = "Drag to move", ends = now + 22, length = 30, sample = true } }
  end
  for i = 1, CC.MAX do
    local b, e = CC.bars[i], list[i]
    if e then
      b = b or CC.Bar(i)
      local left = math.max(0, e.ends - now)
      b:SetMinMaxValues(0, e.length)
      b:SetValue(left)
      b.icon:SetTexture(GetSpellTexture(e.spell))
      b.text:SetText(e.who) -- "your target" when the game hid the name
      local secs = math.ceil(left)
      b.time:SetText(secs >= 60 and string.format("%d:%02d", math.floor(secs / 60), secs % 60) or secs)
      local late = left <= CC_KIND[e.kind][3]
      if db.ccWarn and late then b:SetStatusBarColor(0.85, 0.15, 0.15) else b:SetStatusBarColor(0.55, 0.36, 0.85) end
      if late and not e.warned then
        e.warned = true
        if db.ccSound and not e.sample and SOUNDKIT and SOUNDKIT.RAID_WARNING then
          PlaySound(SOUNDKIT.RAID_WARNING, "SFX")
        end
      end
      b:Show()
    elseif b then
      b:Hide()
    end
  end
  local shown = #list > 0 and db.ccTimers and isLock
  CC.frame:SetShown(shown and true or false)
  CC.frame:SetHeight(math.max(1, math.min(#list, CC.MAX)) * (CC.H + 2))
  CC.frame:EnableMouse(CC.preview and true or false) -- click-through, except while you place it
  CC.frame:SetFrameStrata(CC.preview and "FULLSCREEN_DIALOG" or "MEDIUM") -- above the settings window while placing
  return #CC.active > 0
end
do
  local wait = 0
  CC.frame:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - elapsed
    if wait > 0 then return end
    wait = 0.1
    local ok, more = pcall(CC.Draw)
    if not ok then -- never an error popup ten times a second: drop the bars, note it once
      Oops("crowd control", more)
      CC.active = {}
      CC.frame:Hide()
      return
    end
    if not more and not CC.preview then CC.frame:Hide() end -- nothing left: stops updating
  end)
end

-- The settings window shows a sample bar (and lets you drag it) while it's open.
function CC.Preview(on)
  CC.preview = on and db and db.ccTimers or nil
  Safe(CC.Draw)
end

-- Party/raid line. A name the game hides isn't sent: then the raid mark alone, or no line.
local function CCAnnounce(e)
  if not (db and db.ccAnnounce) or not IsInGroup() then return end
  local mark = e.mark and ("{rt" .. e.mark .. "} ") or ""
  local who = e.named and (e.who .. " ") or ""
  if who == "" and mark == "" then return end
  local channel = (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and "INSTANCE_CHAT"
    or (IsInRaid() and "RAID" or "PARTY")
  SendChatMessage((mark .. CC_KIND[e.kind][2] .. " " .. who .. "(" .. e.length .. " s)"):sub(1, 255), channel)
end

local function CCDrop(kind)
  for i = #CC.active, 1, -1 do if CC.active[i].kind == kind then table.remove(CC.active, i) end end
end
-- A cast went off: a new bar. Each of these holds one target at a time, so it replaces the
-- old bar of its kind (a recast, or the same spell on someone else).
local function CCStart(spell, who, named, mark, quiet)
  local info = CC_SPELLS[spell]
  if not info then return end
  local kind, length = info[1], info[2]
  local e = { kind = kind, spell = spell, who = who, named = named, mark = mark, length = length,
    ends = GetTime() + length }
  if db.ccTimers then
    CCDrop(kind)
    table.insert(CC.active, 1, e)
    while #CC.active > CC.MAX do table.remove(CC.active) end
    if kind == "enslave" then
      CC.enslavedAt = GetTime()
      C_Timer.After(2, function() -- resisted: no demon came with it
        if not UnitExists("pet") then CCDrop("enslave") Safe(CC.Draw) end
      end)
    end
    CC.Draw()
  end
  if not quiet then CCAnnounce(e) end
end

-- who (and whether the game let us read the name) and which raid mark, for a unit
local function CCTarget(unit)
  local who = UnitExists(unit) and UnitName(unit)
  local named = not Hidden(who) and type(who) == "string" and who ~= ""
  local mark = GetRaidTargetIndex and GetRaidTargetIndex(unit)
  if Hidden(mark) or type(mark) ~= "number" then mark = nil end
  return named and who or "your target", named, mark
end

do
  local f = CreateFrame("Frame")
  f:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
  f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "pet")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:RegisterUnitEvent("UNIT_PET", "player")
  local last -- your last crowd control press: spell, castGUID, who, named, mark, when
  f:SetScript("OnEvent", Guard("crowd control", function(_, event, unit, a2, a3, a4)
    if not isLock or not db or not (db.ccTimers or db.ccAnnounce) then return end
    if event == "UNIT_SPELLCAST_SENT" then -- unit, target name, castGUID, spellID
      if Hidden(a4) or not CC_SPELLS[a4] then return end
      local who, named, mark = CCTarget("target")
      if Hidden(a2) then -- can't tell who it went on: don't borrow your target's name or mark
        who, named, mark = "your target", false, nil
      elseif type(a2) == "string" and a2 ~= "" and (not named or a2 ~= who) then
        -- cast on someone other than your target (mouseover, focus): their name, no mark
        who, named, mark = a2, true, nil
      end
      last = { spell = a4, guid = not Hidden(a3) and a3 or nil, who = who, named = named, mark = mark, at = GetTime() }
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then -- unit, castGUID, spellID
      if Hidden(a3) or not CC_SPELLS[a3] then return end
      if unit == "pet" then -- Seduction: your demon's target. Cast by autocast (not your press): no chat line
        local auto -- true/false when the game says whether autocast is on; nil when it won't
        if C_Spell and C_Spell.GetSpellAutocast then
          auto = select(3, pcall(C_Spell.GetSpellAutocast, a3)) -- ok, canAutocast, isAutocast
        elseif GetSpellAutocast then
          local name = (C_Spell and C_Spell.GetSpellName or GetSpellInfo)(a3)
          if name and not Hidden(name) then auto = select(3, pcall(GetSpellAutocast, name, "pet")) end
        end
        if Hidden(auto) then auto = nil end
        local who, named, mark = CCTarget("pettarget")
        CC.seducerGUID = not Hidden(UnitGUID("pet")) and UnitGUID("pet") or nil
        return CCStart(a3, who, named, mark, auto ~= false)
      end
      local s = last
      last = nil
      local same = s and s.spell == a3 and GetTime() - s.at < 10
        and (not s.guid or Hidden(a2) or s.guid == a2)
      if same then CCStart(a3, s.who, s.named, s.mark) else CCStart(a3, CCTarget("target")) end
    elseif event == "UNIT_PET" then -- your demon changed: Seduction is over; with none out, Enslave too
      if CC.enslavedAt and GetTime() - CC.enslavedAt < 3 then return end
      local guid = UnitGUID("pet")
      if not UnitExists("pet") or Hidden(guid) or guid ~= CC.seducerGUID then CCDrop("seduce") end -- a new demon
      if not UnitExists("pet") then CCDrop("enslave") end
      CC.Draw()
    else -- the fight is over: Fear and Seduction are done with
      for i = #CC.active, 1, -1 do
        local k = CC.active[i].kind
        if k == "fear" or k == "seduce" then table.remove(CC.active, i) end
      end
      CC.Draw()
    end
  end))
end

---------------------------------------------------------------------------
-- 2g. Healthstone trades: a "Give Healthstone" button on the trade window. One click puts
-- your best Healthstone in the first free trade slot. Remembers who got one this session
-- (the game doesn't let addons see other players' bags: only trades you finished count).
---------------------------------------------------------------------------
defaults.hsTrade = true
local HS = { given = {}, rank = {} }
do -- item ID -> how good it is (bigger is better): best rank first, Improved before plain
  local n = 0
  local ranks = STONE_BUTTONS[1].ranks
  for r = #ranks, 1, -1 do
    for i = 2, #ranks[r] do
      n = n + 1
      HS.rank[ranks[r][i]] = n
    end
  end
end
local function BestHealthstone() -- bag, slot of your best Healthstone, or nil (one pass)
  local best, bb, bs = 0
  for bag = 0, LAST_BAG do
    for slot = 1, C.GetContainerNumSlots(bag) or 0 do
      local id = C.GetContainerItemID(bag, slot)
      local r = not Hidden(id) and id and HS.rank[id]
      if r and r > best then best, bb, bs = r, bag, slot end
    end
  end
  return bb, bs
end
local function TradePartner()
  local who = UnitName("NPC") -- during a trade the game calls the other player "NPC"
  if Hidden(who) or type(who) ~= "string" or who == "" then return nil end
  return who
end
local function HSInTrade() -- true when one of your trade slots holds a Healthstone
  for i = 1, 6 do
    local link = GetTradePlayerItemLink(i)
    if not Hidden(link) and type(link) == "string" and HS.rank[tonumber(link:match("item:(%d+)"))] then
      return true
    end
  end
  return false
end
function HS.Give()
  if GetCursorInfo() then return Say("put down what's on your cursor first.") end
  local bag, slot = BestHealthstone()
  if not bag then return Say("no Healthstone in your bags.") end
  for i = 1, 6 do
    if not GetTradePlayerItemLink(i) then
      C.PickupContainerItem(bag, slot)
      if not GetCursorInfo() then return Say("couldn't pick up the Healthstone (try again in a moment).") end
      ClickTradeButton(i)
      if GetCursorInfo() then ClearCursor() end -- it didn't go in: never leave it on the cursor
      return
    end
  end
  Say("no free trade slot.")
end
function HS.Update()
  local b = HS.button
  if not b then return end
  if not (TradeFrame and TradeFrame:IsShown()) then return b:Hide() end -- no trade: nothing to check
  local show = isLock and db and db.hsTrade and not HSInTrade() and BestHealthstone() ~= nil
  b:SetShown(show and true or false)
  local who = TradePartner()
  b:SetText(who and HS.given[who] and "Give another Healthstone" or "Give Healthstone")
end
local function HSMake()
  if HS.button or not TradeFrame then return end
  local b = CreateFrame("Button", "WarlockForeverTradeHS", TradeFrame, "UIPanelButtonTemplate")
  b:SetSize(170, 22)
  b:SetPoint("BOTTOMRIGHT", TradeFrame, "TOPRIGHT", 0, 2)
  b:SetScript("OnClick", Guard("healthstone trade", HS.Give))
  b:SetScript("OnEnter", Guard("healthstone trade", function(self)
    local names = {}
    for name in pairs(HS.given) do names[#names + 1] = name end
    table.sort(names)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Give Healthstone")
    GameTooltip:AddLine("Puts your best Healthstone in the trade (one per person: they can't carry two "
      .. "of the same). Given this session: " .. (#names > 0 and table.concat(names, ", ") or "nobody yet") .. ".",
      1, 1, 1, true)
    GameTooltip:Show()
  end))
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:Hide()
  HS.button = b
  TradeFrame:HookScript("OnShow", function() Safe(HS.Update) end) -- the trade window can open after TRADE_SHOW
end
do
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "TRADE_SHOW", "TRADE_CLOSED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE",
    "UI_INFO_MESSAGE", "BAG_UPDATE_DELAYED" }) do f:RegisterEvent(e) end
  local pending -- who gets your Healthstone if this trade completes (kept up to date as it changes)
  local accepted, token = false, 0 -- someone accepted (slots may empty as it goes through); which trade
  f:SetScript("OnEvent", Guard("healthstone trade", function(_, event, a1, a2)
    if not isLock or not db then return end
    if event == "TRADE_SHOW" then
      pending, accepted, token = nil, false, token + 1
      if db.hsTrade then HSMake() end
    elseif event == "TRADE_PLAYER_ITEM_CHANGED" then -- you added or took out an item
      if HSInTrade() then pending = TradePartner() or pending elseif not accepted then pending = nil end
    elseif event == "TRADE_ACCEPT_UPDATE" then -- only ever sets it: slots may empty as the trade goes through
      accepted = a1 == 1 or a2 == 1
      if HSInTrade() then pending = TradePartner() or pending elseif not accepted then pending = nil end
    elseif event == "UI_INFO_MESSAGE" then -- type, message (older clients: message only)
      if not pending then return end -- only matters right after a trade with a stone in it
      local msg = a2
      if type(msg) ~= "string" then msg = a1 end
      if not Hidden(msg) and type(msg) == "string" and msg == ERR_TRADE_COMPLETE then
        HS.given[pending] = true
        pending = nil
      end
      return
    elseif event == "TRADE_CLOSED" then
      local mine = token
      C_Timer.After(1, function() if token == mine then pending = nil end end) -- "trade complete" comes just after
    end
    Safe(HS.Update)
  end))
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
  "inv_misc_firedancer_01", "spell_frost_frostarmor", "ability_warlock_demonicempowerment",
  "spell_shadow_auraofdarkness" } -- the last one: the Felhunter's Paranoia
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
  if family and not Hidden(family) and PET_ABILITIES[family] then
    -- out: a pick it doesn't have on its bar yet (not learned) still shows that pick's icon
    return ChoiceIcon(PetLayout(family)[i])
  end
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
      -- only once you can make a weapon stone (Firestone at 28, Spellstone at 36): before that a
      -- red "Missing" would be something you can't fix
      local canMake
      for i = 2, 3 do -- STONE_BUTTONS: Spellstone, Firestone
        for _, r in ipairs(STONE_BUTTONS[i].ranks) do canMake = canMake or Known(r[1]) end
      end
      if not canMake then return end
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
    eval = function(b)
      local left = db.ssUntil and db.ssUntil - time() or 0
      if left > 0 and db.ssTracker then
        return "ok", left / SOULSTONE_TIME, Clock(left), "Soulstone: " .. (db.ssName or "?")
      end
      -- "Not used" / "Make one" only when a soulstone could be used now: off cooldown, and not
      -- already on you (Soulstone Resurrection, any rank)
      if b and HasAny(b, 20707, 20762, 20763, 20764, 20765) then return end
      if not SoulstoneReady() then return end
      for _, s in ipairs(SOULSTONES) do
        if GetItemCount(s[1]) > 0 then return "bad", 1, "Not used" end
      end
      for _, s in ipairs(SOULSTONES) do
        if Known(s[2]) then
          if GetItemCount(SHARD_ID) > 0 then return "bad", 1, "Make one" end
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
  if not isLock then remind:Hide() return end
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
-- 4b. Stone bar (optional): our own small bar of stone buttons. A click on it goes straight
-- to the game (no macro on a bar in between). One click: make the stone when you have none,
-- use it when you have one, in combat too (see SB.Attrs; set before a fight starts, as
-- PLAYER_REGEN_DISABLED fires just before the game locks buttons). The icon follows what a
-- click will do the moment your bags change, in combat too: the stone with its cooldown, or
-- the Create spell with a "+" and your Soul Shard count. Collapsible; collapsed, a stone the
-- tracker would flag (none in your bags, no weapon stone, soulstone ready) pops out by itself.
-- Showing, hiding and moving buttons only happens out of combat (the game's rule).
---------------------------------------------------------------------------
defaults.stoneBar = true
defaults.stoneBarGrow = "rowAuto" -- row or column; which way it opens (auto: away from the nearest edge)
defaults.stoneBarCollapsed = false
defaults.stoneBarAuto = true
defaults.stoneBarLocked = false

local SB = { BTN = 32, GAP = 3, HANDLE = 14, list = {} }
SB.frame = CreateFrame("Frame", "WarlockForeverStoneBar", UIParent)
SB.frame:SetSize(SB.BTN, SB.BTN)
SB.frame:SetPoint("CENTER", 0, -180)
SB.frame:SetMovable(true)
SB.frame:SetClampedToScreen(true)
SB.frame:Hide()

-- the four stones: { create spell, item IDs... } best first; which tracker bar says it's needed
-- The bar's order, from the tab out; in a fight the waiting spots use it too (SB.CombatStart).
SB.defs = {
  { key = "healthstone", label = "Healthstone", need = "rHealthstone", ranks = STONE_BUTTONS[1].ranks },
  { key = "stone", label = "Soulstone", need = "rSoulstone", ranks = {} },
  { key = "spellstone", label = "Spellstone", need = "rWeapon", apply = true, ranks = STONE_BUTTONS[2].ranks },
  { key = "firestone", label = "Firestone", need = "rWeapon", apply = true, ranks = STONE_BUTTONS[3].ranks },
}
for i, s in ipairs(SOULSTONES) do SB.defs[2].ranks[i] = { s[2], s[1] } end

-- the stone you hold (item ID) and your best create rank ({ spell, items... }), either may be nil
function SB.State(d)
  local held, create
  for _, r in ipairs(d.ranks) do
    for k = 2, #r do
      if not held and GetItemCount(r[k]) > 0 then held = r[k] end
    end
  end
  for _, r in ipairs(d.ranks) do
    if Known(r[1]) then create = r break end
  end
  return held, create
end

-- What a left-click uses: the stone you hold, else your best rank's stone by name (a Healthstone
-- made with the Improved Healthstone talent is its own item with the same name).
function SB.UseName(held, create)
  if held then return "item:" .. held end
  if not create then return end
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(create[2])
  if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(create[2]) end
  if type(name) ~= "string" or name == "" or Hidden(name) then return "item:" .. create[2] end
  return name
end

-- The click setup (out of combat only). One click: make a stone when you have none, use it
-- when you have one. Out of combat the button is set to exactly one of the two.
-- combat: the fight is starting, and nothing can change until it ends, so the click tries both,
-- make first: the stones are unique, so with one in your bags "make" fails at once (the game
-- may show a short red "can't carry any more" line) and the same click uses it; with none,
-- it starts making one and the next click uses it.
function SB.Attrs(b, combat)
  if InCombatLockdown() then return end
  local d = b.def
  local held, create = SB.State(d)
  local use = SB.UseName(held, create)
  local apply = d.apply and "\n/use 16" or "" -- a weapon stone goes onto the main-hand weapon
  for _, k in ipairs({ "type", "spell", "item", "macrotext" }) do b:SetAttribute(k, nil) end
  if combat and create and use then
    local name = SpellName(create[1])
    if type(name) == "string" and name ~= "" and not Hidden(name) then
      b:SetAttribute("type", "macro")
      b:SetAttribute("macrotext", "/cast " .. name .. "()\n/use " .. use .. apply)
      return
    end
  end
  if held then
    if d.apply then
      -- only while you hold one, so a click never fires a weapon's own on-use effect out of combat
      b:SetAttribute("type", "macro")
      b:SetAttribute("macrotext", "/use " .. use .. apply)
    else
      b:SetAttribute("type", "item")
      b:SetAttribute("item", use)
    end
  elseif create then
    b:SetAttribute("type", "spell")
    b:SetAttribute("spell", create[1])
  end
end

-- Icon, count and cooldown: plain textures, so this works in combat too.
function SB.Paint(b)
  local d = b.def
  local held, create = SB.State(d)
  local id = held or (create and create[2]) or d.ranks[#d.ranks][2]
  b.held, b.create, b.itemID = held, create, id
  -- have one: the stone itself, bright. None: the Create spell with a "+" and your Soul Shard
  -- count, gray when you have no shard to make one with.
  local shards = GetItemCount(SHARD_ID)
  local tex = held and GetItemIcon(held) or (create and GetSpellTexture(create[1])) or GetItemIcon(id)
  b.icon:SetTexture(tex or 134400)
  b.icon:SetDesaturated(not held and shards == 0)
  b.plus:SetShown(not held and create and true or false)
  b.count:SetText((not held and create) and tostring(shards) or "")
  SB.Cooldown(b)
end

-- Just the cooldown swipe (item cooldowns change often: this stays cheap).
function SB.Cooldown(b)
  local d, id = b.def, b.itemID
  if not id then return end
  local start, dur = (C_Container and C_Container.GetItemCooldown or GetItemCooldown)(id)
  if Hidden(start) or Hidden(dur) then start, dur = nil, nil end
  if d.key == "stone" and not (start and dur and dur > 1.5) and db.ssUsedAt then
    local ago = time() - db.ssUsedAt -- our note of your last Soulstone, while you hold none
    if ago < SOULSTONE_TIME then start, dur = GetTime() - ago, SOULSTONE_TIME end
  end
  if start and dur and dur > 1.5 then b.cd:SetCooldown(start, dur) else b.cd:Clear() end
end

-- Does the tracker flag this stone right now? (same check as its tracker bar, on or off)
function SB.Needed(d, buffs)
  for _, r in ipairs(REMINDERS) do
    if r.key == d.need then
      local ok, status = pcall(r.eval, buffs)
      if ok and status == "?" then return "?" end -- the game hides it right now (combat): can't tell
      return ok and (status == "bad" or status == "warn")
    end
  end
end

function SB.Make(d, i)
  local b = CreateFrame("Button", "WarlockForeverStoneBar" .. i, SB.frame, "SecureActionButtonTemplate")
  b:SetSize(SB.BTN, SB.BTN)
  b:RegisterForClicks("AnyDown", "AnyUp") -- the game acts on one of the two ("cast on key down" setting)
  b.def = d
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetPoint("TOPLEFT", -1, 1)
  bg:SetPoint("BOTTOMRIGHT", 1, -1)
  bg:SetColorTexture(0, 0, 0, 0.8)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  local over = CreateFrame("Frame", nil, b) -- text above the cooldown swipe
  over:SetAllPoints()
  over:SetFrameLevel(b.cd:GetFrameLevel() + 1)
  b.plus = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.plus:SetPoint("TOPLEFT", 2, -1)
  b.plus:SetText("|cff66ff66+|r")
  b.count = over:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
  b:SetScript("OnEnter", Guard("stone bar", function(self)
    if self:GetAlpha() == 0 then return end -- a reserved spot (closed bar, in combat): not there yet
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.held then GameTooltip:SetItemByID(self.held)
    elseif self.create then GameTooltip:SetSpellByID(self.create[1])
    else GameTooltip:SetText(d.label) end
    GameTooltip:AddLine(" ")
    if InCombatLockdown() then
      GameTooltip:AddLine("Click: make one if you have none, else use it", 1, 1, 1)
    else
      GameTooltip:AddLine(self.held and "Click: use" or "Click: make one", 1, 1, 1)
    end
    if d.apply then GameTooltip:AddLine("Goes onto your main-hand weapon.", 0.7, 0.7, 0.7) end
    GameTooltip:Show()
  end))
  b:SetScript("OnLeave", GameTooltip_Hide)
  return b
end
for i, d in ipairs(SB.defs) do SB.list[i] = SB.Make(d, i) end

-- The handle: click to open or close the bar, drag to move it (unlocked, out of combat).
-- A secure handler, so open/close works in combat too: the game lets this small snippet show,
-- hide and place our buttons during a fight. Both layouts (open, closed) are worked out before
-- (SB.Layout); the snippet only switches between them.
SB.handle = CreateFrame("Button", "WarlockForeverStoneBarTab", SB.frame, "SecureHandlerClickTemplate")
do
  local h = SB.handle
  local bg = h:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.12, 0.12, 0.14, 0.9)
  h.text = h:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  h.text:SetPoint("CENTER")
  h:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  h:RegisterForClicks("AnyUp")
  h:RegisterForDrag("LeftButton")
  for i, b in ipairs(SB.list) do h:SetFrameRef("b" .. i, b) end
  h:SetAttribute("count", #SB.list)
  h:SetAttribute("_onclick", [=[
    local closed = not self:GetAttribute("closed")
    self:SetAttribute("closed", closed)
    local grow = self:GetAttribute("grow")
    for i = 1, self:GetAttribute("count") do
      local b = self:GetFrameRef("b" .. i)
      local off = b:GetAttribute(closed and "wlf-closed" or "wlf-open")
      b:ClearAllPoints()
      if off then
        if grow == "left" then b:SetPoint("RIGHT", self, "LEFT", -off, 0)
        elseif grow == "down" then b:SetPoint("TOP", self, "BOTTOM", 0, -off)
        elseif grow == "up" then b:SetPoint("BOTTOM", self, "TOP", 0, off)
        else b:SetPoint("LEFT", self, "RIGHT", off, 0) end
        b:Show()
      else
        b:Hide()
      end
    end
  ]=])
  -- after the snippet: remember it, update the tab's sign and the icons (plain parts, any time)
  h:HookScript("OnClick", Guard("stone bar", function(self)
    db.stoneBarCollapsed = self:GetAttribute("closed") and true or false
    self.text:SetText(db.stoneBarCollapsed and "+" or "-")
    if InCombatLockdown() then SB.PaintAll() else SB.Layout() end
  end))
  h:SetScript("OnDragStart", Guard("stone bar", function()
    if db.stoneBarLocked or InCombatLockdown() then return end
    SB.moving = true
    SB.frame:StartMoving()
  end))
  -- only a move that started (never in combat: the game blocks moving the bar then)
  -- (a drag still going when a fight starts is finished by SB.Layout once the fight is over)
  h:SetScript("OnDragStop", Guard("stone bar", function() SB.StopMove() end))
  h:SetScript("OnEnter", Guard("stone bar", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Warlock Forever stones")
    GameTooltip:AddLine(db.stoneBarCollapsed and "Click: open" or "Click: close", 1, 1, 1)
    if not db.stoneBarLocked then GameTooltip:AddLine("Drag: move (lock it in /wlf)", 1, 1, 1) end
    GameTooltip:Show()
  end))
  h:SetScript("OnLeave", GameTooltip_Hide)
end

function SB.StopMove(fromLayout)
  if not SB.moving or InCombatLockdown() then return end
  SB.moving = false
  SB.frame:StopMovingOrSizing()
  local point, _, rel, x, y = SB.frame:GetPoint()
  db.stoneBarPos = { point, rel, x, y }
  if not fromLayout and (db.stoneBarGrow == "rowAuto" or db.stoneBarGrow == "colAuto") then
    SB.Layout() -- auto: may turn around
  end
end

-- Which way the bar opens from its tab: right, left, down or up. Auto: a row opens away from
-- the nearer side of the screen, a column away from the nearer top or bottom.
function SB.Grow()
  local g = db.stoneBarGrow or "rowAuto"
  if g ~= "rowAuto" and g ~= "colAuto" then return g end
  local x, y = SB.frame:GetCenter()
  if not x then return g == "rowAuto" and "right" or "down" end
  if g == "rowAuto" then return x > UIParent:GetWidth() / 2 and "left" or "right" end
  return y > UIParent:GetHeight() / 2 and "down" or "up"
end
function SB.Place(b, h, grow, off)
  if grow == "left" then b:SetPoint("RIGHT", h, "LEFT", -off, 0)
  elseif grow == "down" then b:SetPoint("TOP", h, "BOTTOM", 0, -off)
  elseif grow == "up" then b:SetPoint("BOTTOM", h, "TOP", 0, off)
  else b:SetPoint("LEFT", h, "RIGHT", off, 0) end
end

-- Which buttons show, in a row or a column (out of combat only). Each button keeps its place
-- for both states (wlf-open, wlf-closed; none = hidden) for the tab's in-combat switch.
function SB.Layout()
  if InCombatLockdown() or not db then return end
  if SB.moving then SB.StopMove(true) end
  local f, h = SB.frame, SB.handle
  if not (isLock and db.stoneBar) then f:Hide() return end
  local grow, collapsed = SB.Grow(), db.stoneBarCollapsed and true or false
  local vertical = grow == "down" or grow == "up"
  local buffs = db.stoneBarAuto and PlayerBuffs() or nil
  local nOpen, nClosed, any = 0, 0, false
  local step = SB.BTN + SB.GAP
  for _, b in ipairs(SB.list) do
    local held, create = SB.State(b.def)
    local usable = (held or create) and true or false
    any = any or usable
    local openOff, closedOff
    if usable then
      openOff = SB.GAP + nOpen * step
      nOpen = nOpen + 1
      if db.stoneBarAuto and SB.Needed(b.def, buffs) then
        closedOff = SB.GAP + nClosed * step
        nClosed = nClosed + 1
      end
      SB.Attrs(b, false)
    end
    b:SetAttribute("wlf-open", openOff)
    b:SetAttribute("wlf-closed", closedOff)
    local off = collapsed and closedOff or (not collapsed and openOff) or nil
    b:ClearAllPoints()
    b:SetAlpha(1)
    if off then
      SB.Place(b, h, grow, off)
      b:Show()
    else
      b:Hide()
    end
  end
  h:SetAttribute("grow", grow)
  h:SetAttribute("closed", collapsed)
  -- the frame is just the tab: it stays where you put it, and the stones grow out from it
  if vertical then f:SetSize(SB.BTN, SB.HANDLE) else f:SetSize(SB.HANDLE, SB.BTN) end
  h:ClearAllPoints()
  h:SetAllPoints(f)
  h.text:SetText(collapsed and "+" or "-")
  f:SetShown(any) -- nothing you can make yet (low level): no bar
  Safe(SB.PaintAll)
end

-- The fight is starting: every click now makes-or-uses (the last moment buttons can change).
-- All of them, shown or not, as the tab can open the bar mid-fight.
-- Closed bar: buttons can't be shown during a fight, so every stone you can make gets a spot
-- now (the ones needed first), and the others wait there invisible until the tracker check
-- flags them (a Healthstone used, a weapon stone run out, a soulstone ready). The game doesn't
-- let us turn a button's clicks off in combat, so a waiting spot still takes a click.
SB.WAIT_ORDER = { healthstone = 1, stone = 2, spellstone = 3, firestone = 4 }
function SB.CombatStart()
  if not (db and db.stoneBar and SB.frame:IsShown()) then return end
  local list, h = {}, SB.handle
  local grow = h:GetAttribute("grow")
  for _, b in ipairs(SB.list) do
    if b:GetAttribute("wlf-open") then
      SB.Attrs(b, true)
      b.wasNeeded = b:GetAttribute("wlf-closed") ~= nil -- what it shows when the game hides the answer
      list[#list + 1] = b
    end
  end
  -- Needed ones keep their places; the rest line up after them, most likely needed mid-fight
  -- first (a button can't move during a fight, so a waiting one ahead would leave a gap):
  -- Healthstone, Soulstone, Spellstone, Firestone.
  table.sort(list, function(a, b)
    local ca, cb = a:GetAttribute("wlf-closed"), b:GetAttribute("wlf-closed")
    if (ca ~= nil) ~= (cb ~= nil) then return ca ~= nil end
    if ca then return ca < cb end
    return SB.WAIT_ORDER[a.def.key] < SB.WAIT_ORDER[b.def.key]
  end)
  -- "Pop out what you need" off: a closed bar stays closed (only the tab), in a fight too.
  -- The setting is read once here: a change during the fight applies when it ends.
  SB.fightAuto = db.stoneBarAuto and true or false
  if not SB.fightAuto then SB.Fade(true) return end
  for i, b in ipairs(list) do b:SetAttribute("wlf-closed", SB.GAP + (i - 1) * (SB.BTN + SB.GAP)) end
  if h:GetAttribute("closed") then
    for _, b in ipairs(list) do
      b:ClearAllPoints()
      SB.Place(b, h, grow, b:GetAttribute("wlf-closed"))
      b:SetAlpha(b.wasNeeded and 1 or 0)
      b:Show()
    end
  end
  SB.Fade(true) -- the fight is starting (the lock comes right after this event)
end

-- In a fight with the bar closed: a stone shows only while the tracker check flags it.
-- (SetAlpha is allowed in combat.) Open bar, or out of combat: everything shown is visible.
function SB.Fade(fight)
  local closed = (fight or InCombatLockdown()) and SB.handle:GetAttribute("closed")
  local buffs = closed and PlayerBuffs() or nil
  for _, b in ipairs(SB.list) do
    if not closed then
      b:SetAlpha(1)
    elseif b:IsShown() then
      local need = SB.fightAuto and SB.Needed(b.def, buffs)
      if need ~= "?" then b:SetAlpha(need and 1 or 0) end -- can't tell: keep what it shows
    end
  end
end

function SB.PaintAll()
  if not (db and db.stoneBar and SB.frame:IsShown()) then return end
  for _, btn in ipairs(SB.list) do
    if btn:GetAttribute("wlf-open") then Safe(SB.Paint, btn) end -- hidden ones too: the tab may open them
  end
  if InCombatLockdown() then Safe(SB.Fade) end
end

function SB.CooldownAll()
  if not (db and db.stoneBar and SB.frame:IsShown()) then return end
  for _, btn in ipairs(SB.list) do
    if btn:GetAttribute("wlf-open") then Safe(SB.Cooldown, btn) end
  end
end

-- Many events at once (bags, auras): one layout a moment later.
SB.queued = false
function SB.Queue()
  if SB.queued or not (isLock and db and db.stoneBar) then return end
  SB.queued = true
  C_Timer.After(0.25, function()
    SB.queued = false
    if InCombatLockdown() then Safe(SB.PaintAll) else Safe(SB.Layout) end
  end)
end


---------------------------------------------------------------------------
-- Draggable actions: the settings window makes a character macro and puts it on your
-- cursor, so you drop it on any action bar like a spell. Shard Trim and Pet 1-4 (the stones
-- have their own bar, 4b).
---------------------------------------------------------------------------
local ACTIONS = {
  { key = "trim", label = "Shard Trim", macro = "WLF Shard Trim", body = "/click WarlockForeverShardTrim",
    icon = function() return GetItemIcon(SHARD_ID) end },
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
    local tag = type(body) == "string" and not Hidden(body) and body:match("#wlf (%S+)%s*$")
    if tag then map[tag] = i elseif type(name) == "string" and not Hidden(name) then map["name:" .. name] = i end
  end
  return map
end
local function FindMacro(a, map)
  map = map or MacroIndexes()
  return map[a.key] or map["name:" .. a.macro] or 0
end

-- Makes (or refreshes) the macro and picks it up. Called from a click or drag.
local function PickupAction(a)
  if not isLock then return Say("this character isn't a warlock: the buttons only work on warlocks.") end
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
  if not isLock or InCombatLockdown() then return end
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

-- 1.0.2 replaced the drag-to-bar stone macros with the stone bar, so an old one left on an
-- action bar does nothing now. While the character still has one: a popup at every login
-- (a few seconds after it) offers to delete them, and pressing one shows a red chat line.
local OLD_STONE_MACROS = { stone = "WLF Soulstone", healthstone = "WLF Healthstone",
  spellstone = "WLF Spellstone", firestone = "WLF Firestone" }
local function OldStoneSay()
  Say("|cffff4040your stones now have their own bar (settings in /wlf). The old stone buttons from earlier "
    .. "versions no longer work: type /wlf clean to remove them (your Shard Trim and pet buttons stay).|r")
end
-- The old stone macros' indexes, last first (so deleting in that order moves none still to come).
-- Character macros only: that's where earlier versions made them.
local function OldStoneIndexes()
  local old, list = {}, {}
  for tag, oldName in pairs(OLD_STONE_MACROS) do old[tag], old["name:" .. oldName] = true, true end
  local _, perChar = GetNumMacros()
  local first = (MAX_ACCOUNT_MACROS or 120) + 1
  for i = first + (perChar or 0) - 1, first, -1 do
    local name, _, body = GetMacroInfo(i)
    local tag = type(body) == "string" and not Hidden(body) and body:match("#wlf (%S+)%s*$")
    local named = type(name) == "string" and not Hidden(name) and "name:" .. name
    if (tag and old[tag]) or (not tag and named and old[named]) then list[#list + 1] = i end
  end
  return list
end
local ShowOldStonePopup -- set below
local afterFight = CreateFrame("Frame") -- a popup put off by a fight shows once it ends
afterFight:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  Safe(ShowOldStonePopup)
end)
-- /wlf clean and the popup's "Delete them": deletes only the old stone macros (which also
-- takes them off the action bars).
local function OldStoneClean()
  if InCombatLockdown() then
    afterFight:RegisterEvent("PLAYER_REGEN_ENABLED") -- ask again after the fight
    return Say("can't change macros in combat: asking again after the fight (or type /wlf clean).")
  end
  local list = OldStoneIndexes()
  for _, i in ipairs(list) do DeleteMacro(i) end
  if #list > 0 then
    StaticPopup_Hide("WARLOCKFOREVER_OLD_STONES") -- /wlf clean while the popup is up
    if not db.stoneBar then -- the bar takes their place
      db.stoneBar = true
      Safe(SB.Layout)
      if panel and panel:IsShown() and panel.Refresh then Safe(panel.Refresh) end
    end
    Say("removed " .. #list .. " old stone button" .. (#list == 1 and "" or "s") .. ". Your stones are on the stone bar.")
  else
    Say("no old stone buttons found.")
  end
end
local oldNoticeQueued = false
StaticPopupDialogs["WARLOCKFOREVER_OLD_STONES"] = {
  text = "|cff8788eeWarlock Forever|r\n\nYour stones now have a bar of their own (settings in /wlf).\n\n"
    .. "You still have %s from an earlier version: they no longer work.\n\nDelete them? Only the old "
    .. "stone buttons go: your Shard Trim and pet buttons stay. The stone bar turns on if it's off.",
  button1 = "Delete them",
  button2 = "Not now",
  OnAccept = function() Safe(OldStoneClean) end,
  timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
-- The popup, while the character still has old stone macros. In a fight: the red line now and
-- the popup after it. "Not now" asks again at the next login.
ShowOldStonePopup = function()
  if select(2, UnitClass("player")) ~= "WARLOCK" then return end
  local found = #OldStoneIndexes()
  if found == 0 then return end
  if InCombatLockdown() then
    afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
    return OldStoneSay()
  end
  StaticPopup_Show("WARLOCKFOREVER_OLD_STONES", found == 1 and "1 old stone button" or found .. " old stone buttons")
end
-- The old macros /click these names. Plain stand-ins (not secure: they can't cast or use
-- anything) that only show the line; a press clicks twice (key down and up), so once a second.
do
  local lastSaid = 0
  local function Pressed()
    if select(2, UnitClass("player")) ~= "WARLOCK" or GetTime() - lastSaid < 1 then return end
    lastSaid = GetTime()
    OldStoneSay()
  end
  for _, name in ipairs({ "WarlockForeverSoulstone", "WarlockForeverHealthstone", "WarlockForeverSpellstone",
    "WarlockForeverFirestone", "WLFHealthstone", "WLFSpellstone", "WLFFirestone" }) do
    if not _G[name] then
      local b = CreateFrame("Button", name, UIParent)
      b:Hide() -- never seen; /click still reaches it
      b:RegisterForClicks("AnyDown", "AnyUp")
      b:SetScript("OnClick", Guard("old stone button", Pressed))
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

local function BuildPanel()
  local o = CreateFrame("Frame", "WarlockForeverOptions", UIParent)
  panel = o
  o:SetSize(830, 400) -- three columns; height set at the end
  o:SetPoint("CENTER", 0, 100) -- a little above the middle (kept on screen by SetClampedToScreen)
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

  local TOP = isLock and -36 or -64
  if not isLock then
    local strip = o:CreateTexture(nil, "ARTWORK")
    strip:SetPoint("TOPLEFT", 0, -26)
    strip:SetPoint("TOPRIGHT", 0, -26)
    strip:SetHeight(26)
    strip:SetColorTexture(0.45, 0.08, 0.08, 0.9)
    local warn = o:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    warn:SetPoint("LEFT", strip, "LEFT", 12, 0)
    warn:SetPoint("RIGHT", strip, "RIGHT", -12, 0)
    warn:SetJustifyH("LEFT")
    warn:SetText("|cffffd100Not a warlock:|r Warlock Forever does nothing on this character. "
      .. "Settings here are shared with your warlocks.")
  end
  local y, x = TOP, 14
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
    .. "is full, deletes the Soul Shard in its last slot so the new one has room. Never touches any other item "
    .. "or any other bag.")
  Box("Chat line when a shard is deleted", "announce", nil, 18)
  do -- the Shard Trim button: drag it to your bar, with its own option beside it
    local b = DragButton(ACTIONS[1], x + 2, y, false)
    b:SetSize(30, 30)
    local t = o:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -1)
    t:SetWidth(COL_WIDTH - 44)
    t:SetJustifyH("LEFT")
    t:SetText("Shard Trim button: drag onto a bar. A press with your soul bag full deletes one Soul Shard "
      .. "(works with auto trim off too).")
    y = y - math.max(34, math.ceil(t:GetStringHeight()) + 6)
  end
  Box("Button: also delete shards in other bags", "shardOtherBags", "Only for the Shard Trim button. While your soul "
    .. "bag is full, a press deletes a Soul Shard from your backpack or another carried bag instead (never the bank), "
    .. "one per press. With room in the soul bag they're left alone. Only Soul Shards, each one checked twice. "
    .. "Leave it off if you keep extra shards outside the soul bag on purpose.")
  Gap()

  Section("Summoning a player")
  Hint("When you cast Ritual of Summoning (/say: from an action bar).")
  Box("Announce summons", "summonAnnounce", "Sends one chat line saying who you're summoning. Party/raid: once the summon goes off (a failed or cancelled cast sends nothing). /say: when you press it, as the game only lets addons /say on a key press outside instances. "
    .. "Choose below. Off by default.")
  local chanDD, chanLabel = DropRow("Send to", 130, function()
    return { { "group", "Party / raid" }, { "say", "Say (/s)" } }
  end, function() return db.summonChannel end, function(v) db.summonChannel = v end)
  DependsOn("summonAnnounce", chanDD, chanLabel)
  if not chanDD then DependsOn("summonAnnounce", chanLabel) end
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
      Tip(self, "Summon message", "Write your own line. {target} is replaced with the name of who you're summoning. "
        .. "Leave it empty to use: " .. SUMMON_MSG_DEFAULT)
    end)
    e:SetScript("OnLeave", GameTooltip_Hide)
    refreshers[#refreshers + 1] = function() e:SetText(db.summonMsg or "") ShowPlaceholder() end
    DependsOn("summonAnnounce", e)
    y = y - 22
    local h = o:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    h:SetPoint("TOPLEFT", x + 26, y)
    h:SetText("{target} = their name. Leave empty for the default.")
    DependsOn("summonAnnounce", h)
    y = y - 16
  end
  Gap()

  Section("Stone bar")
  Hint("Your stones on a small bar of their own. One click makes a stone when you have none and uses it when "
    .. "you do, in combat too. Click the end tab to open or close it.")
  local function BarRefresh() Safe(SB.Layout) end
  Box("Show the stone bar", "stoneBar", "Soulstone, Healthstone, Spellstone and Firestone: only the ones you can make. "
    .. "The icon shows what a click does: the stone, or the Create spell with a + and your Soul Shard count.", nil, BarRefresh)
  local growDD, growLabel = DropRow("Opens", 150, function()
    return { { "rowAuto", "Row, auto" }, { "right", "Row, to the right" }, { "left", "Row, to the left" },
      { "colAuto", "Column, auto" }, { "down", "Column, downward" }, { "up", "Column, upward" } }
  end, function() return db.stoneBarGrow end, function(v) db.stoneBarGrow = v BarRefresh() end)
  DependsOn("stoneBar", growDD, growLabel)
  if not growDD then DependsOn("stoneBar", growLabel) end
  DependsOn("stoneBar", Box("Pop out what you need while closed", "stoneBarAuto", "While the bar is closed, a stone "
    .. "the tracker would flag (none in your bags, no weapon stone, soulstone ready) shows by itself. Changes out "
    .. "of combat, as the game locks buttons during a fight.", 18, BarRefresh))
  DependsOn("stoneBar", Box("Lock in place", "stoneBarLocked", "Unlocked: drag the end tab to move the bar.", 18, BarRefresh))
  local col1Y = y

  ---------------------------------------------------------------- Column 2: alerts
  x, y = 290, TOP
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

  Section("Crowd control")
  Hint("Banish, Fear, Enslave Demon and your Succubus's Seduction, from your own casts.")
  local function CCRefresh() CC.Preview(o:IsShown()) end
  Box("Timer bars", "ccTimers", "A small bar for each one with the time left. Drag it into place while this window "
    .. "is open. The game hides other units' effects from addons in a fight, so a bar runs its full length even if "
    .. "the effect breaks early; a recast starts it over.", nil, CCRefresh)
  local warn = Box("Turn red before it ends", "ccWarn", "Red a few seconds before it ends (Enslave Demon: 20 "
    .. "seconds), so you can recast in time.", 18, CCRefresh)
  DependsOn("ccTimers", warn)
  DependsOn("ccTimers", Box("Warning sound", "ccSound", "The raid warning sound a few seconds before a bar ends.", 18))
  Box("Announce in party/raid", "ccAnnounce", "One chat line when it goes off, with the raid mark if there is one: "
    .. "\"Banishing Doomguard (30 s)\". A name the game hides in a fight isn't sent (then the mark alone). Off by default.")
  Gap()

  Section("Healthstone trades")
  Hint("When someone trades with you.")
  Box("Give Healthstone button", "hsTrade", "A button above the trade window: one click puts your best Healthstone "
    .. "in the trade. Its tooltip lists who got one from you this session.", nil, function()
      if db.hsTrade then Safe(HSMake) end
      Safe(HS.Update)
    end)
  Gap()

  local col2Y = y

  ---------------------------------------------------------------- Column 3: the tracker, options then its bars
  x, y = 560, TOP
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
    Safe(SB.Layout)
    Safe(UpdateNightfall)
    Safe(UpdatePetBar)
    Safe(UpdateMacroIcons)
    for _, f in ipairs(refreshers) do Safe(f) end
    Safe(RemindRefresh)
    Safe(CC.Preview, o:IsShown())
    Safe(HS.Update)
    if WatchSoulstone then Safe(WatchSoulstone) end -- "Who has it" is off again: stop following
    Say("settings restored to their defaults.")
  end)
  restore:SetScript("OnEnter", function(self)
    Tip(self, "Restore defaults", "Puts every option back to how the addon ships. Where you placed the tracker, "
      .. "the stone bar and the crowd control bars, and the buttons on your bars, stay.")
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
    Safe(RollPetEmpty) -- new random icons for empty Pet buttons
    Safe(UpdateMacroIcons)
    Safe(o.Fit)
    for _, f in ipairs(refreshers) do Safe(f) end
    Safe(RemindRefresh)
    Safe(CC.Preview, true) -- a sample timer bar to drag into place
  end)
  o:SetScript("OnHide", function()
    Safe(CC.Preview, false)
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
  Safe(UpdateNightfall)
  Safe(UpdatePetBar)
  Safe(UpdateMacroIcons)
  Safe(UpdateReminders)
  Safe(SB.Layout)
end

-- Many events can fire at once (auras especially): batch them into one check.
local reminderQueued = false
local function QueueReminders()
  if reminderQueued or not (isLock and db and db.reminders) then return end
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
  if trackTicks % 5 == 0 then SB.Queue() end -- a weapon stone or soulstone cooldown running out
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
    if db.stoneBarVertical ~= nil then -- a test-build option: "Up and down" became "Opens"
      if db.stoneBarVertical and db.stoneBarGrow == "rowAuto" then db.stoneBarGrow = "colAuto" end
      db.stoneBarVertical = nil
    end
    if db.remindPos then
      remind:ClearAllPoints()
      remind:SetPoint(db.remindPos[1], UIParent, db.remindPos[2], db.remindPos[3], db.remindPos[4])
    end
    if db.stoneBarPos then
      SB.frame:ClearAllPoints()
      SB.frame:SetPoint(db.stoneBarPos[1], UIParent, db.stoneBarPos[2], db.stoneBarPos[3], db.stoneBarPos[4])
    end
    if type(db.ccPos) == "table" then
      CC.frame:ClearAllPoints()
      CC.frame:SetPoint(db.ccPos[1], UIParent, db.ccPos[2], db.ccPos[3], db.ccPos[4])
    end
    self:UnregisterEvent("ADDON_LOADED")
    local _, class = UnitClass("player")
    isLock = class == nil or class == "WARLOCK" -- unknown this early: count as a warlock
    if not isLock then
      remind:Hide()
      return -- not a warlock: nothing else is listened to, nothing runs
    end
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
      "SPELLS_CHANGED", "PET_BAR_UPDATE", "UNIT_PET",
      "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_REGEN_DISABLED", "BAG_UPDATE_COOLDOWN" }) do
      self:RegisterEvent(e)
    end
    self:RegisterUnitEvent("UNIT_AURA", "player", "pet") -- only your own and your pet's buffs
    self:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
    RefreshAll()
  elseif event == "UNIT_AURA" then
    if arg1 == "player" then Safe(UpdateNightfall) end -- right away: a proc should show at once
    if arg1 == "player" and not UnitExists("pet") then QueueMacros() end -- a sacrifice changes the Pet icons
    QueueReminders()
    SB.Queue()
  elseif event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    QueueReminders()
    SB.Queue()
  elseif event == "PLAYER_REGEN_DISABLED" then
    Safe(SB.CombatStart) -- the last moment the stone bar's clicks can change
  elseif event == "BAG_UPDATE_COOLDOWN" then
    Safe(SB.CooldownAll) -- only the swipes: the icons follow bags and buffs (SB.Queue)
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(SB.PaintAll) -- the icons follow your bags at once, in combat too
    SB.Queue()
    Safe(UpdateMacroIcons)
    QueueReminders()
  elseif event == "UNIT_PET" and arg1 ~= "player" then
    return
  else
    RefreshAll()
    if event == "PLAYER_ENTERING_WORLD" and not oldNoticeQueued then
      oldNoticeQueued = true -- once a session, after the login settles
      C_Timer.After(5, function() Safe(ShowOldStonePopup) end)
    end
  end
end)
GuardScripts(events, "events")

-- Your own casts: the Soulstone tracker learns who you put your soulstone on, and the summon
-- announce (party/raid) waits for Ritual of Summoning to go off.
-- SENT gives the target's name, SUCCEEDED confirms the cast went off.
local casts = CreateFrame("Frame")
casts:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
casts:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
casts:SetScript("OnEvent", Guard("casts", function(self, event, unit, a2, a3, a4)
  if not isLock then return end
  local summonID = event == "UNIT_SPELLCAST_SENT" and a4 or a3
  if not Hidden(summonID) and summonID == RITUAL_OF_SUMMONING then
    if event == "UNIT_SPELLCAST_SENT" then
      self.summonWho, self.summonAt = SummonTarget(), GetTime() -- who, as you pressed it
    elseif self.summonWho and GetTime() - self.summonAt < 30 then
      if not SummonSay() then AnnounceSummon(self.summonWho, IsInRaid() and "RAID" or "PARTY") end
      self.summonWho = nil
    end
    return
  end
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
    if not isLock then return end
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
  elseif msg == "clean" then
    OldStoneClean()
  elseif msg == "" then
    OpenSettings()
  else
    Say("Shard Trim " .. OnOff(db.shardTrim))
    Say("/wlf: settings window. /wlf trim | quiet | clean | help")
    Say("/wlf clean: removes the old stone buttons from earlier versions.")
    Say("Drain Soul: casting any rank from an action bar trims a full soul bag.")
    Say("Stones: the stone bar (options in /wlf). Shard Trim and Pet buttons: drag them onto your bar from /wlf.")
  end
end)
