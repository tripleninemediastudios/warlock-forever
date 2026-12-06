# Warlock Forever (working name)

A small World of Warcraft addon with helpers for warlocks. Final name to be decided.

## Features
- **Shard Trim:** when you cast Drain Soul (any rank) from an action bar and your soul bag is full, deletes the Soul Shard in the soul bag's last slot in that same press, so the new shard has room. Never touches any other bag.
- **Soulstone button:** uses your soulstone if you have one, otherwise casts your best Create Soulstone.
- **Healthstone, Spellstone, Firestone buttons:** use (or equip) the one you have, or create your best rank. Each can be turned off.
- **Summon buttons:** one per demon, casting Fel Domination first when you know it (optional).
- **Nightfall alert:** purple proc art at both sides of your character when Shadow Trance procs, optional sound.
- **Soulstone tracker:** who has your soulstone and the time left.
- **Announce summons:** optional party or raid line when you press Ritual of Summoning (off by default).
- **Pet 1-4:** in the settings window, each row is one Pet button (drag its icon onto your action bar) with a drop-down per demon (Imp, Voidwalker, Succubus, Felhunter) to pick its ability or pet command. The button uses the ability for the demon you have out.
- **Tracker:** a small stack of bars like Simple Session Tracker's timer bars, one per thing you turn on: Demon Armor, demon out, Soul Link, weapon oil or stone, Soulstone (who has it and time left), Healthstone, Soul Shards (count of your soul bag), Infernal Stones, Demonic Figurines. Purple with time left when up, yellow when ready to use, red when missing. Option to show only what needs attention. Drag to move, lock in settings.

## Macros
The game won't let a macro `/run` script delete items, so the Drain Soul macro clicks the addon's button:

```
#showtooltip
/click WarlockForeverShardTrim
/cast Drain Soul(Rank 1)
```

The shard is deleted when you start the cast, so a cast that doesn't kill still costs one shard.

Soulstone: `/click WarlockForeverSoulstone`.

## Drag to your bar
The settings window (`/wlf`, a small window like Simple Session Tracker's) has icons for Drain Soul, Shard Trim, Soulstone and Pet 1-4. Drag one onto an action bar like a spell from the spellbook. Each becomes a character macro (named WLF ...); Soulstone and pet icons follow what the button will do.

## Commands
- `/wlf`: open the settings window (`/wlf help` for status and help)
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat message on or off

## Dev
`dev-install.cmd` copies the addon into the game's AddOns folder; then `/reload`. A `.toc` change needs a full restart.

**Branches and releases (same process as Simple Session Tracker):**
- `main`: released code only. Never commit to it directly.
- `dev`: where all work happens. Every push builds a test zip (GitHub Actions, nothing uploaded).
- `feature/<name>`: for a bigger change that should be tested on its own; branched off `dev`, merged back into `dev`.
- `hotfix/<version>`: an urgent fix for a released version; branched off `main`, released, then `main` merged back into `dev`.
- Changes go under `## Unreleased` in CHANGELOG.md as they are made.
- Release only when Jack says he is happy: PR `dev` -> `main`, set the changelog heading to the version, merge, tag `vX.Y.Z` on main. The tag builds the zip and the GitHub release (and uploads to CurseForge once the project ID and CF_API_KEY are set). Versions bump the patch number (1.0.1, 1.0.2...).

## Guidelines (how this addon is built)
Modeled on Simple Session Tracker, adjusted to what a warlock needs first and foremost.
- **Performance:** event driven; batch bursts of events; no per-frame work unless something is on screen and needs it (then throttled, e.g. once a second); nothing runs for features that are off.
- **Not intrusive:** nothing new on screen unless it needs you; no key bindings or extra bars; macros only when you drag one out; chat only from your own key press.
- **Everything optional:** every feature has a toggle in /wlf.
- **Quiet errors:** wrapped scripts, no popups, at most 3 short chat lines a session, details saved for debugging.
- **Look:** SST's flat dark own-window settings style; game icons, clean bars.
- **Safe:** follows Blizzard's add-on policy (one action per key press, no automation); only ever deletes Soul Shards, only from the soul bag.
