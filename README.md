# Warlock Forever (working name)

A small World of Warcraft addon with helpers for warlocks. Final name to be decided.

## Features
- **Shard Trim:** keeps Soul Shards out of your normal bags. Each click moves stray shards into the soul bag, deletes any that can't fit, and frees the soul bag's last slot when it is full so the next Drain Soul shard lands there. Only touches Soul Shards. Casting Drain Soul from any action bar button (the spell or your own macro) trims in the same press.
- **Soulstone button:** uses your soulstone if you have one, otherwise casts your best Create Soulstone.
- **Pet 1-4:** drag them from the settings onto your own action bars. In Settings > Warlock Forever > Pet Bar you pick what each one does for each demon (abilities or pet commands); they switch with the demon you have out. No extra bar on screen and no key bindings changed.
- **Reminders:** icons when something is missing: Demon Armor or Skin, no demon out, Soul Link, weapon oil or stone, Soulstone ready to use or make. Each one on or off in the settings. Unlocked at first: drag them where you want (they all show while the settings window is open), then tick "Lock reminders in place".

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
The settings window (`/wlf`, or Options > AddOns > Warlock Forever) has icons for Drain Soul, Shard Trim, Soulstone and Pet 1-4. Drag one onto an action bar like a spell from the spellbook. Each becomes a character macro (named WLF ...); Soulstone and pet icons follow what the button will do.

## Commands
- `/wlf`: open the settings window (`/wlf help` for status and help)
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat message on or off

## Dev
`dev-install.cmd` copies the addon into the game's AddOns folder; then `/reload`. A `.toc` change needs a full restart.
