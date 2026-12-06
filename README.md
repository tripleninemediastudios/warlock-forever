# Warlock Forever

A small World of Warcraft addon with helpers for warlocks.

## Features
- **Shard Trim:** when your soul bag is full, deletes the Soul Shard in its last slot, so the next shard goes into the soul bag and not your other bags. Only touches soul bags (Soul Pouch, Box of Souls, Felcloth Bag...) and only Soul Shards.

## Drain Soul macro
The game won't let a macro `/run` script delete items, so the macro clicks the addon's button:

```
#showtooltip
/click WarlockForeverShardTrim
/cast Drain Soul(Rank 1)
```

The shard is deleted when you start the cast, so a cast that doesn't kill still costs one shard.

## Commands
- `/wlf`: status and help
- `/wlf trim`: turn Shard Trim on or off
- `/wlf quiet`: turn the chat message on or off

## Dev
`dev-install.cmd` copies the addon into the game's AddOns folder; then `/reload`. A `.toc` change needs a full restart.
