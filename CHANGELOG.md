# Changelog

## Unreleased

- Fix: the Demon Armor bar keeps counting down during a fight instead of switching to a plain "On" when the game hides the buff's timer.
- Fix: the Soul Link bar no longer turns red after a /reload in the middle of a fight; it remembers whether Soul Link was up. Summoning or enslaving a new demon still ends it, in a fight too.
- Fix: your soulstone timer, Soulstone cooldown and your demons' spell ranks are now kept per character. Before, every warlock on the account shared them, so an alt could see your main's soulstone cooldown or a pet button could ask for a rank that character's demon doesn't know yet.
- Summon announce: if the game hides your target's name, the line says "a group member" instead of "your target".

## 1.0.5

- Fix: Pet buttons cast the rank of each ability your demon actually knows (for example Spell Lock after you learn a new rank), so the button keeps working when a new rank is learned.

## 1.0.4

- Tracker in combat: the game hides your buffs from addons during a fight, and the whole tracker used to freeze until it ended. Now the Demon bar follows your demon the whole time (red right away if it dies), countdowns keep counting, and bars refresh every second while you fight. Buff bars (Demon Armor, Soul Link) keep what they showed until the fight ends rather than guess, and casting either one clears its red bar right away, in a fight too. Soul Link shows red whenever it isn't up, even with no demon out (a reminder for after you summon; not while mounted or after Demonic Sacrifice), and in a fight once your demon changes or leaves (that always ends it), until you cast it again. Demonic Sacrifice (the talent) keeps the Demon and Soul Link bars quiet while its buff lasts (until you summon again); the Voidwalker's own Sacrifice doesn't (you can summon again). The Soulstone bar no longer blinks off in a fight while you cast.

## 1.0.3

- If your character still has the old stone buttons (macros) from 1.0.1 or earlier, which stopped working when the stone bar replaced them in 1.0.2, a popup at login now explains the stone bar and offers to delete them (only those: your Shard Trim and pet buttons stay). Pressing one shows a red chat line, and `/wlf clean` removes them (out of combat). Deleting them turns the stone bar on if you had turned it off.

## 1.0.2

- New stone bar (on by default, turn it off in settings): your Soulstone, Healthstone, Spellstone and Firestone on a small bar of their own. One click makes a stone when you have none and uses it when you do, in combat too (Spellstone and Firestone go straight onto your main-hand weapon). The icon follows what a click does as soon as your bags change: the stone with its cooldown, or the Create spell with a + and your Soul Shard count. The Soulstone button shows the 30-minute cooldown even with no soulstone in your bags. In a fight a click tries to make the stone first, so with one already in your bags the game may flash a short red "can't carry any more" line before the same click uses it; that's expected. Only the stones you can make show. Row or column, opening right, left, down or up, or auto (away from the nearest screen edge); click the end tab to close or open it (in combat too), and while closed, a stone the tracker would flag (none in your bags, no weapon stone, soulstone ready) pops out by itself, during a fight too (a Healthstone you use, a weapon stone that runs out, a soulstone that's ready again).
- The stone buttons you dragged onto your action bars are replaced by the stone bar: they couldn't switch between make and use during a fight. Remove the old "WLF" stone buttons from your bars (they no longer do anything); Pet 1-4 stay as they are.
- Shard Trim button is back: drag it onto a bar from the settings (or `/click WarlockForeverShardTrim` in your own macro). A press with your soul bag full deletes one Soul Shard from its last slot, even with auto trim off. New option for this button only, off by default: "also delete shards in other bags": while the soul bag is full, a press deletes a stray Soul Shard from your backpack or another carried bag instead (never the bank), one per press.
- Shard Trim: Drain Soul cast from your own macro on an action bar now trims too (the game reports those macros differently on this client, so they were missed).
- Empty Pet buttons can now also show the Felhunter's Paranoia icon.
- Summon announce: now off by default (turn it on in settings, "Summoning a player"), and you can choose where the line goes: party/raid chat or /say. Party/raid chat waits until the summon goes off, so a failed or cancelled cast sends nothing; /say is sent on the key press (the game only allows addon /say on a key press outside instances). Clearer wording, and a shorter default message: "Summoning <name>...". If you already have it on, it stays on.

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
