# Warlock Forever

A small World of Warcraft addon with helpers for warlocks, made for WoW Forever and Classic.

## Features
- **Shard Trim:** when you cast Drain Soul (any rank) from an action bar and your soul bag is full, deletes the Soul Shard in its last slot in that same press, so the new shard has room. Never touches any other bag or the bank.
- **Shard Trim button** (drag to your bar): a press with your soul bag full deletes one Soul Shard from its last slot, even with auto trim off. Optional, off by default: the button deletes a stray Soul Shard from your backpack or another carried bag instead (never the bank), one per press, while the soul bag is full.
- **Stone bar:** Soulstone, Healthstone, Spellstone and Firestone on a small bar of their own (optional, on by default). One click makes a stone when you have none and uses it when you do, in combat too (Spellstone and Firestone go straight onto your main-hand weapon). The icon follows what a click does as soon as your bags change: the stone with its cooldown, or the Create spell with a + and your Soul Shard count. The Soulstone button shows the 30-minute cooldown even with no soulstone in your bags. In a fight a click tries to make the stone first, so with one already in your bags the game may flash a short red "can't carry any more" line before the same click uses it; that's expected. Only the stones you can make show. Row or column, opening right, left, down or up, or auto (away from the nearest screen edge); click the end tab to close or open it (in combat too), and while closed, a stone the tracker would flag (none in your bags, no weapon stone, soulstone ready) pops out by itself. Drag the end tab to move it (unlocked), lock in settings.
- **Nightfall alert:** purple proc art around your character when Shadow Trance procs (both sides, across the top, or both), optional sound.
- **Soulstone tracker:** who has your soulstone and the time left (optional, off by default).
- **Announce summons:** optional chat line saying who you're summoning when you cast Ritual of Summoning, in party/raid chat or /say (off by default).
- **Crowd control timers:** a small bar for each Banish, Fear, Enslave Demon and your Succubus's Seduction (from your own casts), turning red a few seconds before it ends (optional warning sound). The game hides other units' effects from addons in a fight, so a bar runs its full length even if the effect breaks early; a resisted Banish or Fear still shows one. A recast (or the same spell on someone else) replaces the bar; Enslave ends when your demon leaves you (or right away if it's resisted), Seduction when your demon changes, Fear and Seduction when the fight ends. Optional party/raid chat line (instance chat in battlegrounds) with the raid mark (off by default); an autocast Seduction sends no line.
- **Give Healthstone button:** above the trade window; one click puts your best Healthstone in the first free trade slot. Its tooltip lists who got one from you this session (finished trades only).
- **Pet 1-4:** in the settings window, each row is one Pet button (drag its icon onto your action bar) with a drop-down per demon (Voidwalker, Succubus, Felhunter, Imp) to pick its ability or pet command (Pet 1 starts as each demon's key ability: Sacrifice, Seduction, Spell Lock, Fire Shield; Pet 2 its second; Pet 3 and 4 empty). The button uses the ability for the demon you have out.
- **Tracker:** a small stack of bars like Simple Session Tracker's timer bars, one per thing you turn on: Demon Armor, demon out, Soul Link, weapon stone (once you can make one), Soulstone (who has it and time left, optional and off by default; red "Make one" or "Not used" when yours is off cooldown and not on you), Healthstone, Soul Shards (red below a number you choose), Infernal Stones and Demonic Figurines (these two off by default). Purple with time left when up, yellow when ready to use, red when missing. Only what needs attention shows by default. Drag to move, lock in settings.

On any other class the addon does nothing, and the settings window says so.

## Drag to your bar
The settings window (`/wlf`) has icons for the Shard Trim button and Pet 1-4 (the stones have their own bar). Drag one onto an action bar like a spell from the spellbook. Each becomes a character macro with a blank name (so no text shows on the button), found again by its hidden last line `#wlf <key>`. Icons follow what the button will do.

Auto Shard Trim needs no button (the Shard Trim button is optional): it hooks the game's action bar press, so any Drain Soul you cast from a bar (any rank, the spell or your own macro) trims in that same key press. The shard is deleted when you start the cast, so a cast that doesn't kill still costs one shard.

## Commands
- `/wlf`: open the settings window (`/wlf help` for status and help)
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat message on or off

## Release checklist (CurseForge)
- [x] Final name: Warlock Forever (6 Dec)
- [x] Tested in game; no saved errors (`ADDON=WarlockForever bash ../check-sst-errors.sh`)
- [x] Pet button defaults decided (6 Dec)
- [x] No test or demo slash commands left (checked 6 Dec)
- [x] CurseForge project created (6 Dec): ID 1857620, in the toc
- [x] `CF_API_KEY` secret added to this repo
- [x] Logo (art/logo.png, made by art/make_logo.py)
- [ ] Screenshots for the project page (in game)
- [x] Repo public, so the CurseForge page links to the source
- [x] Changelog heading set to 1.0.0 (6 Dec)
- [ ] PR dev -> main merged; tag v1.0.0

## Dev
`dev-install.cmd` copies the addon into the game's AddOns folder; then `/reload`. A `.toc` change needs a full restart.

**Branches and releases (same process as Simple Session Tracker):**
- `main`: released code only. Never commit to it directly.
- `dev`: what gets played and tested (dev-install.cmd installs from it). Every push builds a test zip (GitHub Actions, nothing uploaded).
- `feature/<name>`: every new feature or change starts here, branched off `dev`; merged into `dev` (and installed) to see and test.
- `hotfix/<version>`: an urgent fix for a released version; branched off `main`, released, then `main` merged back into `dev`.
- Changes go under `## Unreleased` in CHANGELOG.md as they are made.
- Release only once it has been tested and approved: PR `dev` -> `main`, set the changelog heading to the version, merge, tag `vX.Y.Z` on main. The tag builds the zip and the GitHub release (and uploads to CurseForge once the project ID and CF_API_KEY are set). Versions bump the patch number (1.0.1, 1.0.2...).

## Guidelines (how this addon is built)
Modeled on Simple Session Tracker, adjusted to what a warlock needs first and foremost.
- **Performance:** event driven; batch bursts of events; no per-frame work unless something is on screen and needs it (then throttled, e.g. once a second); nothing runs for features that are off.
- **Not intrusive:** nothing new on screen unless it needs you; no key bindings or extra bars; macros only when you drag one out; chat only from your own key press.
- **Everything optional:** every feature has a toggle in /wlf.
- **Quiet errors:** wrapped scripts, no popups, at most 3 short chat lines a session, details saved for debugging.
- **Look:** SST's flat dark own-window settings style; game icons, clean bars.
- **Safe:** follows Blizzard's add-on policy (one action per key press, no automation); only ever deletes Soul Shards, and only from the soul bag (never other bags or the bank); one delete per key press.
