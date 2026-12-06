# Warlock Forever (working name)

A small World of Warcraft addon with helpers for warlocks. Final name to be decided.

## Features
- **Shard Trim:** keeps Soul Shards out of your normal bags. Each click moves stray shards into the soul bag, deletes any that can't fit, and frees the soul bag's last slot when it is full so the next Drain Soul shard lands there. Only touches Soul Shards. Casting Drain Soul from any action bar button (the spell or your own macro) trims in the same press.
- **Soulstone button:** uses your soulstone if you have one, otherwise casts your best Create Soulstone.
- **Pet bar:** up to 6 buttons. In Settings > Warlock Forever > Pet Bar you pick what each button does for each demon (abilities or pet commands); the bar switches with the demon you have out. Cooldowns and key binding labels shown; Shift-drag to move.

- **Reminders:** icons when something is missing: Demon Armor or Skin, no demon out, Soul Link, weapon oil or stone, Soulstone ready to use or make. Each one on or off in the settings; Shift-drag to move.

## Macros
The game won't let a macro `/run` script delete items, so the Drain Soul macro clicks the addon's button:

```
#showtooltip
/click WarlockForeverShardTrim
/cast Drain Soul(Rank 1)
```

The shard is deleted when you start the cast, so a cast that doesn't kill still costs one shard.

Soulstone: `/click WarlockForeverSoulstone` (or bind a key).

## Drag to your bar
The settings window (`/wlf`, or Options > AddOns > Warlock Forever) has icons for Drain Soul, Shard Trim, Soulstone and Pet 1-6. Drag one onto an action bar like a spell from the spellbook. Each becomes a character macro (named WLF ...); Soulstone and pet icons follow what the button will do.

## Key bindings
Options > Key Bindings > AddOns > Warlock Forever: Shard Trim, Soulstone, Pet ability 1-6.

## Commands
- `/wlf`: open the settings window (`/wlf help` for status and help)
- `/wlf trim`: Shard Trim on or off
- `/wlf quiet`: Shard Trim chat message on or off
- `/wlf pet`: pet bar on or off
- `/wlf lock`: lock or unlock the pet bar

## Dev
`dev-install.cmd` copies the addon into the game's AddOns folder; then `/reload`. A `.toc` or `Bindings.xml` change needs a full restart.
