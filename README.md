# Warlock Forever

A small World of Warcraft addon with helpers for warlocks, made for WoW Forever and Classic.

## Features
- **Shard Trim:** when you cast Drain Soul (any rank) from an action bar and your soul bag is full, deletes the Soul Shard in its last slot in that same press, so the new shard has room. Other bags only if you turn on "Also delete shards in my other bags" (off by default, never the bank; only while the soul bag is full, and only when the game's shard count says some are outside it). Tip in settings: put Rank 1 Drain Soul from the spellbook on your bar.
- **Soulstone button:** uses your soulstone if you have one, otherwise casts your best Create Soulstone.
- **Healthstone, Spellstone, Firestone buttons:** use the one you have (Spellstone and Firestone are applied straight to your main-hand weapon in the same press), or create your best rank. With a stone the button shows the stone (bright when ready, its cooldown and tooltip); without one, the Create spell with your Soul Shard count.
- **Nightfall alert:** purple proc art around your character when Shadow Trance procs (both sides, across the top, or both), optional sound.
- **Soulstone tracker:** who has your soulstone and the time left (optional, off by default).
- **Announce summons:** optional party or raid line when you press Ritual of Summoning (on by default, can be turned off).
- **Pet 1-4:** in the settings window, each row is one Pet button (drag its icon onto your action bar) with a drop-down per demon (Voidwalker, Succubus, Felhunter, Imp) to pick its ability or pet command (Pet 1 starts as each demon's key ability: Sacrifice, Seduction, Spell Lock, Fire Shield; Pet 2 its second; Pet 3 and 4 empty). The button uses the ability for the demon you have out.
- **Tracker:** a small stack of bars like Simple Session Tracker's timer bars, one per thing you turn on: Demon Armor, demon out, Soul Link, weapon stone, Soulstone (optional, off by default: who has it and time left), Healthstone, Soul Shards (red below a number you choose), Infernal Stones and Demonic Figurines (these two off by default). Purple with time left when up, yellow when ready to use, red when missing. Only what needs attention shows by default. Drag to move, lock in settings.

On any other class the addon does nothing, and the settings window says so.

## Drag to your bar
The settings window (`/wlf`) has icons for every button: the stones and Pet 1-4. Drag one onto an action bar like a spell from the spellbook. Each becomes a character macro with a blank name (so no text shows on the button), found again by its hidden last line `#wlf <key>`. Icons follow what the button will do.

Shard Trim needs no button: it hooks the game's action bar press, so any Drain Soul you cast from a bar (any rank, the spell or your own macro) trims in that same key press. The shard is deleted when you start the cast, so a cast that doesn't kill still costs one shard.

## Commands
- `/wlf`: open the settings window (`/wlf help` for status and help)
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat message on or off

## Release checklist (CurseForge)
- [x] Final name: Warlock Forever (6 Dec)
- [ ] Tested in game; no saved errors (`ADDON=WarlockForever bash ../check-sst-errors.sh`)
- [x] Pet button defaults decided (6 Dec)
- [x] No test or demo slash commands left (checked 6 Dec)
- [x] CurseForge project created (6 Dec): ID 1857620, in the toc
- [ ] `CF_API_KEY` secret added to this repo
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
- **Safe:** follows Blizzard's add-on policy (one action per key press, no automation); only ever deletes Soul Shards: from the soul bag, plus the backpack and other carried bags only if the player turns that option on (never the bank).
