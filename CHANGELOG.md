# Changelog

## Unreleased

- Healthstone, Spellstone and Firestone buttons: a stone you make during a fight can now be used (a Spellstone or Firestone put on your weapon) with the next press, before the fight ends (the bar button itself uses it in combat). Before, the button stayed on "create" until you left combat, because the game locks addon buttons in combat. Out of combat, the button now switches to "use" the moment the create cast finishes (and back to "create" if no stone turned up, for example with full bags). During a fight the stone's icon is drawn over the bar button as soon as you make it (the game doesn't redraw macro icons in combat); Blizzard bars and Bartender4.
- Empty Pet buttons can now also show the Felhunter's Paranoia icon.
- Summon announce: now off by default (turn it on in settings, "Summoning a player"), and you can choose where the line goes: party/raid chat or /say. Party/raid chat waits until the summon goes off, so a failed or cancelled cast sends nothing; /say is sent on the key press (the game only allows addon /say on a key press outside instances). Clearer wording, and the default message asks people to help click the portal. If you already have it on, it stays on.

## 1.0.1

- Nightfall alert now shows in combat too. The game hides buffs from addons during a fight, so in combat the alert also watches for Shadow Bolt turning instant and the game's own proc signals; casting the instant Shadow Bolt (or 10 seconds) ends it.
- Tracker: the Weapon stone bar shows only once you can make a weapon stone (Firestone or Spellstone), so a low-level warlock no longer sees a "Missing" they can't fix.

## 1.0.0

First release.

- Shard Trim: cast Drain Soul (any rank) from your action bar with your soul bag full, and the Soul Shard in the soul bag's last slot is deleted in the same press so the new one has room. Only ever deletes Soul Shards, only from the soul bag. Optional chat line (off by default). Works with any rank of Drain Soul on any action bar, no special button needed.
- Buttons to drag onto your own action bars from the settings (`/wlf`), with real icons and no name text; no key bindings changed:
  - Soulstone, Healthstone, Spellstone and Firestone: use the one you have (Spellstone and Firestone applied straight to your main-hand weapon), or create your best rank. The button reads true either way: with a stone it shows the stone (bright when ready, its cooldown and tooltip); without one, the Create spell with your Soul Shard count.
  - Pet 1-4: pick an ability or pet command per demon (Pet 1 and 2 start with each demon's two key abilities, Pet 3 and 4 empty); the button follows the demon you have out.
- Tracker: small bars that pop up only when something needs you (red missing, yellow ready to use), or every bar with time left if you prefer. Steady in combat: when the game hides buff details, each bar keeps what it last knew. Demon Armor, demon, Soul Link, weapon stone, Soulstone (optional, off by default: who has it and time left; ends early when they use or lose it, if they're in your group and nearby), Healthstone, Soul Shards (below a number you choose), Infernal Stones and Demonic Figurines (these two off by default). The Soulstone bar turns red ("Make one" or "Not used") only when a soulstone could be used now: off its 30-minute cooldown and not already on you. Drag to move, lock in settings.
- Nightfall alert: the game's purple proc art when Shadow Trance procs, at both sides of your character, in one band across the top, or both; optional sound.
- Summon announce (on by default, can be turned off): one party or raid line when you press Ritual of Summoning, with your own message ({target} becomes the name).
- Settings window in the style of Simple Session Tracker; every feature can be turned off, and the options under it gray out while it is.
- Warlocks only: on any other class it stays idle, and the settings window says so.
- Quiet error handling: no popups, at most a few short chat lines, details saved for bug reports.
- Restore defaults button in the settings.
- Spell names come from the game, so the stone buttons work in any client language (Pet buttons: English client for now).
- Settings fit any screen size or UI scale.
