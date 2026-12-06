-- Warlock Forever: small helpers for warlocks.
-- Feature 1, Shard Trim: when a soul bag is full, delete the Soul Shard in its last
-- slot so the next shard lands in the soul bag, not your other bags.
-- The game blocks item deletes from macro /run scripts, so this runs from a button:
-- put "/click WarlockForeverShardTrim" in your Drain Soul macro, above the /cast line.

local ADDON = ...
local SHARD_ID = 6265
local SOUL_BAG_FAMILY = 0x4
local FIRST_BAG, LAST_BAG = 1, 5 -- bag 5 covers the extra bag slot on this client

local C = C_Container
local defaults = { shardTrim = true, announce = true }
local db

local function Say(msg)
  print("|cff9482c9Warlock Forever:|r " .. msg)
end

-- Errors stay quiet: one short chat line, nothing pops up.
local function Safe(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then Say("skipped an error (" .. tostring(err):sub(1, 120) .. ")") end
end

local function IsSoulBag(bag)
  local free, family = C.GetContainerNumFreeSlots(bag)
  return family and bit.band(family, SOUL_BAG_FAMILY) ~= 0, free
end

local function TrimShards()
  if not (db and db.shardTrim) or GetCursorInfo() then return end
  for bag = FIRST_BAG, LAST_BAG do
    local soul, free = IsSoulBag(bag)
    if soul and free == 0 then
      local slot = C.GetContainerNumSlots(bag)
      if slot > 0 and C.GetContainerItemID(bag, slot) == SHARD_ID then
        C.PickupContainerItem(bag, slot)
        if GetCursorInfo() == "item" then
          DeleteCursorItem()
          if db.announce then Say("soul bag full, deleted 1 Soul Shard.") end
        end
        ClearCursor()
      end
    end
  end
end

-- The button macros /click. Registered for down and up: a second click finds the bag
-- no longer full and does nothing, so it never deletes two shards.
local button = CreateFrame("Button", "WarlockForeverShardTrim", UIParent)
button:RegisterForClicks("AnyDown", "AnyUp")
button:SetScript("OnClick", function() Safe(TrimShards) end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
  if name ~= ADDON then return end
  WarlockForeverDB = WarlockForeverDB or {}
  db = WarlockForeverDB
  for k, v in pairs(defaults) do
    if db[k] == nil then db[k] = v end
  end
  self:UnregisterEvent("ADDON_LOADED")
end)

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
    Say("delete message " .. OnOff(db.announce))
  else
    Say("Shard Trim " .. OnOff(db.shardTrim) .. ", delete message " .. OnOff(db.announce))
    Say("/wlf trim: turn Shard Trim on or off. /wlf quiet: turn the delete message on or off.")
    Say("Macro: /click WarlockForeverShardTrim above /cast Drain Soul(Rank 1).")
  end
end
