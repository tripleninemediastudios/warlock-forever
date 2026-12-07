# Changelog

## Unreleased

First release.

- Shard Trim: cast Drain Soul (any rank) from your action bar with your soul bag full, and the Soul Shard in the soul bag's last slot is deleted in the same press so the new one has room. Optional (off by default): while the soul bag is full, also delete Soul Shards that spilled into your backpack and other carried bags (never the bank). Only ever deletes Soul Shards. Optional chat line (off by default). Works with any rank of Drain Soul on any action bar, no special button needed.
- Buttons to drag onto your own action bars from the settings (`/wlf`), with real icons and no name text; no key bindings changed:
  - Soulstone, Healthstone, Spellstone and Firestone: use (or equip) the one you have, or create your best rank.
  - Summon Imp, Voidwalker, Succubus and Felhunter: Fel Domination first when you know it (optional, off by default); once the demon is out and Soul Link is missing, the same button casts Soul Link on your next press (optional, off by default).
  - Pet 1-4: pick an ability or pet command per demon; the button follows the demon you have out.
- Tracker: small bars that pop up only when something needs you (red missing, yellow ready to use), or every bar with time left if you prefer. Steady in combat: when the game hides buff details, each bar keeps what it last knew. Demon Armor, demon, Soul Link, weapon stone, Soulstone (optional, off by default: who has it and time left; ends early when they use or lose it, if they're in your group and nearby), Healthstone, Soul Shards (below a number you choose), Infernal Stones and Demonic Figurines (these two off by default). Drag to move, lock in settings.
- Nightfall alert: the game's purple proc art when Shadow Trance procs, at both sides of your character, in one band across the top, or both; optional sound.
- Summon announce (on by default, can be turned off): one party or raid line when you press Ritual of Summoning, with your own message ({target} becomes the name).
- Settings window in the style of Simple Session Tracker; every feature can be turned off. A Tips tab has warlock tips and tricks by topic, with a search box: when Rank 1 Drain Soul and Rank 1 Rain of Fire are worth it, Soul Shards, Life Tap, leveling, demons, dungeons and PvP.
- Quiet error handling: no popups, at most a few short chat lines, details saved for bug reports.
- Restore defaults button in the settings.
- Spell names come from the game, so the summon and stone buttons work in any client language (Pet buttons: English client for now).
- Settings fit any screen size or UI scale.
