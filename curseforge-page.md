# CurseForge listing: Warlock Forever

**Name:** Warlock Forever
**Summary (one line):** Warlock helpers for WoW Forever: Soul Shards that never overflow, a stone bar that works in combat, pet buttons that follow your demon, a Nightfall alert and a clean buff tracker.
**Category:** Class: Warlock (secondary: Buffs & Debuffs)
**Game versions:** Classic / WoW Forever (Interface 16001)
**License:** MIT

---

## Description (paste into the project page)

**Warlock Forever** is a small set of helpers for warlocks, made for WoW Forever and Classic. It stays out of your way: nothing shows on screen unless it needs you, it never changes your key bindings, and every feature can be turned off.

### Soul Shards that never overflow

Cast Drain Soul from your action bar with your soul bag full, and the Soul Shard in its last slot is deleted in the same press, so the new shard has room instead of landing in your other bags. It only ever deletes Soul Shards, only from your soul bag (never your other bags or the bank), and works with any rank of Drain Soul on any action bar, cast straight or from your own macro: no special button needed. Tip: Rank 1 gives the same shard for much less mana.

Prefer a button? Drag the **Shard Trim** button onto a bar from the settings: a press with your soul bag full deletes one shard, even with auto trim off. Turn on "also delete shards in other bags" and, while the soul bag is full, the button deletes a stray shard from your backpack or another carried bag instead (never the bank), one per press.

### Stone bar

Your Soulstone, Healthstone, Spellstone and Firestone on a small bar of their own (turn it off in settings if you don't want it). One click makes a stone when you have none and uses it when you do, in combat too (Spellstone and Firestone go straight onto your main-hand weapon). The icon follows what a click does as soon as your bags change: the stone with its cooldown, or the Create spell with a + and your Soul Shard count. The Soulstone button shows the 30-minute cooldown even with no soulstone in your bags. In a fight a click tries to make the stone first, so with one already in your bags the game may flash a short red "can't carry any more" line before the same click uses it; that's expected. Only the stones you can make show. Row or column, opening right, left, down or up, or auto (away from the nearest screen edge); click the end tab to close or open it (in combat too), and while closed, a stone the tracker would flag (none in your bags, no weapon stone, soulstone ready) pops out by itself. Drag the end tab to move it, lock it in settings.

### Buttons you drag to your own bars

Open the settings (`/wlf`) and drag any of these onto an action bar, like a spell from the spellbook. No key bindings are changed. The buttons show their real icons and no name text.

| Button | What it does |
|---|---|
| **Shard Trim** | A press with your soul bag full deletes one Soul Shard (optionally a stray one from your other bags first) |
| **Pet 1-4** | Pick an ability or pet command per demon for each button. Pet 1 starts as each demon's key ability (Sacrifice, Seduction, Spell Lock, Fire Shield) and Pet 2 its second; Pet 3 and 4 start empty. The button does the right one for the demon you have out |

### Tracker

A small stack of bars that shows up only when something needs you:

- **Red:** missing
- **Yellow:** ready to use
- **Purple:** up, with the time left

Untick **Only show what needs attention** to keep every bar up. Drag the stack where you like, then lock it.

| Bar | What it tells you |
|---|---|
| **Demon Armor** | Missing, or the time left (Demon Skin until you learn Demon Armor) |
| **Demon** | No demon out (quiet while you're mounted or have sacrificed your demon) |
| **Soul Link** | Missing while your demon is out (with the Soul Link talent) |
| **Weapon stone** | No Firestone or Spellstone on your main-hand weapon (once you can make one) |
| **Soulstone** | Red **Make one** or **Not used** when yours is off cooldown and not on you. Optional timer, off by default: who has it and the time left, ending early when they use or lose it (if they're in your group and nearby) |
| **Healthstone** | None in your bags |
| **Soul Shards** | Fewer than a number you choose |
| **Infernal Stones** | How many you carry (off by default) |
| **Demonic Figurines** | How many you carry (off by default) |

Each bar can be turned off. A bar stays hidden until you've learned the spell or talent it's for.

### Nightfall alert

When Shadow Trance procs (your next Shadow Bolt is instant), the game's own purple proc art shows around your character, like a mage's proc, with an optional sound. Pick the sides, a band across the top, or both; the settings show a live preview with a Noggenfogger skeleton in the middle.

### Crowd control timers

A small bar for each Banish, Fear, Enslave Demon and your Succubus's Seduction, with the time left. It turns red a few seconds before it ends (with an optional warning sound), so you can recast in time. Drag it into place while the settings are open. Turn on a chat line too (off by default) and your party or raid sees "Banishing Doomguard (30 s)", with the raid mark if there is one.

### Give Healthstone

Trading with someone? A "Give Healthstone" button sits above the trade window: one click puts your best Healthstone in the trade. Hover it to see who got one from you this session.

### Summon announce

Off by default: turn it on and casting Ritual of Summoning sends one chat line saying who you're summoning, in party/raid chat (once the summon goes off) or /say (on the key press). Write your own message if you like ({target} is replaced with their name).

### Commands

- `/wlf`: open the settings
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat line on or off
- `/wlf help`: status and help

### Settings

One small window (`/wlf`) in three columns: Soul Shards, summoning and the stone bar; the Nightfall alert, crowd control and Healthstone trades; and the tracker with its bars, with the Pet buttons below. Options under a setting gray out while it's off. It shrinks to fit any screen size or UI scale, and "Restore defaults" puts every option back (where you put the tracker, the stone bar and the crowd control bars, and the buttons on your bars, stay).

### Light and quiet

Works on its own, with no other addons needed. It reacts to game events instead of checking all the time, does nothing for features you turn off, and never shows error popups.

### Fair play

Every action happens from your own key press, one action per press, as Blizzard's add-on policy requires. The addon never casts anything on its own.

### Warlocks only

On any other class Warlock Forever does nothing at all, and its settings window shows a short notice.

### Language

Spell names come from your game, so the stone bar works in any client language. The Pet buttons currently need an English game client.

### Feedback

Found a bug, want a feature, or have an idea? Leave a comment here or open an issue on the Issues link. Every report is read, and player reports have already shaped fixes.
