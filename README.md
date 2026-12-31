# HIVE Combat

Combat HUD for all nine classes in **World of Warcraft: Forever**. It reads your talents and shows what your spec is waiting for, what each proc hit for and what you're missing.

[CurseForge](https://www.curseforge.com/wow/addons/hive-combat) · [Releases](https://github.com/hive-guild/hive-combat/releases/latest) · [Changelog](CHANGELOG.md) · [Report a bug](https://github.com/hive-guild/hive-combat/issues)

![HIVE Combat at Gahz'rilla: Retribution class tile and proc cards beside the target](.previews/01-overview.png)

## Install

- **CurseForge:** search for HIVE Combat.
- **WoWUp:** Get Addons → Install from URL → `https://github.com/hive-guild/hive-combat`
- **By hand:** unzip the [latest release](https://github.com/hive-guild/hive-combat/releases/latest) into `_forever_/Interface/AddOns`.

Restart WoW once. One `/reload` sets up the combat log for damage cards. English and German (deDE) in-game.

## What it shows

- **Class tile:** your next step, like `TWIST`, `OP`, `WEAVE` or `HOLD FLAY`. Survival checks if a swing fits before Auto Shot.
- **Multi-DoT:** an optional list of your other targets and the next DoT or bleed to expire on each one.
- **Proc cards:** each hit on its own at your target, like both Windfury hits or a seal.
- **Warnings:** missing buffs, wrong aura, wrong stance.
- **Trinket Menu:** both trinkets on screen, with swap lists for every spec.
- **Groups:** pull light, pre-cast timer, raid debuffs and a consumable bar.

Each part has its own switch. **Warnings Only** turns off the rest.

## Commands

| Command | |
| --- | --- |
| `/hc` | Settings |
| `/hc unlock` | Move things |
| `/hc kb` | Bind keys to trinkets and consumables |
| `/hc guide` | What your class gets |
| `/hc check` | Report for a bug: no names, no damage numbers, no chat |

## Development

The addon is plain Lua in `HIVECombat/` and needs no build step or library.

```sh
lua5.1 tests/load.lua           # every file loads, for each class, in English and German
sh tools/lint.sh                # luacheck, Lua 5.1 limits, wowlua_ls
python3 -I tools/package.py     # dist/HIVECombat-<version>.zip
```

`tools/*_font*.py` build the fonts from the sources in `tools/fonts`. The tests that replay recorded fights aren't in this repository.

## How it's made

Most of the code is written with AI tools. I decide what goes in and what stays out.

[MIT](LICENSE), except for the fonts, the HIVE logo and a few other files named there. My other addon: [HIVE Farm](https://github.com/hive-guild/hive-farm).

Both HIVE addons are free. If you’d like to say thanks, you can [buy me a coffee](https://ko-fi.com/hiveaddons).
