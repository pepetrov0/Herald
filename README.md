# Herald

> Announces your major cooldowns in your own chat frame — and whispers the player they land on.

[![WoW](https://img.shields.io/badge/WoW-WotLK%203.3.5a-8b5cf6?style=flat-square)](https://wowpedia.fandom.com/wiki/WoWWiki:WoW_3.3.5)
[![Interface](https://img.shields.io/badge/Interface-30300-3c873a?style=flat-square)](#installation)
[![Lua](https://img.shields.io/badge/Lua-5.1-blue?style=flat-square)](#)

A World of Warcraft addon for WotLK 3.3.5a that calls out the cooldowns that matter. When you — or a party/raid member — pop a big defensive, offensive or raid cooldown it prints a line in your chat frame, private by default. When the cooldown lands on another player — Innervate, a Hand, Earth Shield, Power Infusion — that player also gets a whisper telling them it's on them (and who cast it).

## How it works

Herald watches `SPELL_CAST_SUCCESS` combat-log events from you and, by default, from your party and raid members, and matches them against a spell list. Every listed spell is one of two kinds:

| Kind     | Example                                   | What happens                                        |
| -------- | ----------------------------------------- | --------------------------------------------------- |
| `self`   | Avenging Wrath, Bloodlust, Shield Wall    | Announced in the chosen channel                     |
| `target` | Innervate, Hand of Freedom, Earth Shield  | Announced, **and** the player it landed on is whispered |

With the default **Self** channel a paladin sees:

```
Lethhonel: Divine Sacrifice
Lethhonel -> Rex: Hand of Protection
```

Rex receives:

```
Hand of Protection on you!
```

When a group member pops one, the line names them instead — and the target is told who cast it:

```
Tank: Divine Sacrifice
Tank -> Rex: Hand of Protection
```

```
Hand of Protection on you (from Tank)!
```

Choosing `party`, `raid`, `say`, `yell`, `guild` or `instance` sends the announcement lines to that channel instead; the whispers are unchanged. Group watching is toggled with **Watch group casts**, and the `(from Name)` whisper with **Whisper their targets** — both on by default.

Spells are matched by spell ID first and by name as a fallback, so rank casts and localized spell names both work. Repeated announcements of the same spell on the same target are throttled (2 seconds) so a double log never spams chat.

## Features

- **About 140 major cooldowns built in** — every class, defensive/offensive/raid cooldowns, plus targeted buffs
- **Whisper the target** — the player a targeted cooldown lands on gets `<spell> on you!`
- **Group casts** — party/raid members' listed cooldowns are announced too (on by default)
- **"(from Name)" whispers** — targets of group casts can be told who cast it
- **Channel of your choice** — self (your chat frame, the default), auto (raid → party → say), raid, party, instance group, say, yell, guild, or off
- **Group-aware** — auto mode stays quiet while solo unless you tell it otherwise
- **Per-spell toggles** — a spellbook-style window with one tab per class
- **Cross-faction safe** — never tries to whisper the opposite faction
- **ElvUI skin** — optional, applied automatically when ElvUI is loaded
- **Persistent settings** — `HeraldDB` SavedVariables
- **Import / export** — share your setup as a base64 string
- **Zero dependencies** — no Ace, no LibStub

## Installation

1. Copy the `Herald` folder into your addons directory:

   ```
   Interface/AddOns/Herald
   ```

2. Restart WoW (or `/reload` if you're already logged in)
3. Confirm the addon shows up in the character screen's addon list

## Usage

### Quick start

```
/herald              # open the options window
/herald channel auto # optional: send the lines to raid/party chat as well
```

The defaults are sensible: enabled, **self** channel (private lines), target whispers on, group watching and `(from Name)` whispers on, and every built-in cooldown switched on. Groups only applies to the auto channel. Open `/herald` and uncheck anything you don't want announced.

### Commands

| Command                          | Description                                              |
| -------------------------------- | -------------------------------------------------------- |
| `/herald`                        | Open or close the options window                         |
| `/herald on` / `off` / `toggle`  | Enable, disable, or flip the addon                       |
| `/herald channel <c>`            | `self`, `auto`, `raid`, `party`, `instance`, `say`, `yell`, `guild`, `off` |
| `/herald whisper on\|off`        | Whisper the target of targeted cooldowns                 |
| `/herald grouped on\|off`        | Auto channel: announce only while grouped                |
| `/herald group on\|off`          | Watch party/raid members' cooldowns too                  |
| `/herald groupwhisper on\|off`   | Whisper targets of group casts with `(from Name)`        |
| `/herald list`                   | Print the enabled spells                                 |
| `/herald test [spell]`           | Send a test announcement to the current channel          |
| `/herald reset`                  | Restore all defaults                                     |
| `/herald status`                 | Show enabled state, channel and spell count              |

### Options window

`/herald`, or the shout tab low on the spellbook's right edge (the window then closes with the spellbook), opens a window in the style of the spellbook, docked on the left like the game's own panels, with two staggered columns of icon tabs on its right edge:

- **one tab per class** (it opens on yours), twelve spells to a page: click a spell to track or untrack it, Ctrl-click to mute its whisper
- **a Settings tab**: the **Enabled**, **Whisper the target**, **Watch group casts**, **Whisper their targets** and **Groups only (auto channel)** checkboxes, the **Announce to** dropdown, **Reset defaults**, and **Export** / **Import** dialogs to copy your settings and spell choices as a base64 string (another character or a friend pastes it in)

## Notes

- Detection is per successful cast, so a cooldown that fails or is interrupted announces nothing.
- In **Self** mode nothing is sent to party or raid — the two announcement lines are printed locally and the whisper is the only outgoing message.
- Whispers are skipped for yourself, pets/NPCs, and the opposite faction.
- Group watching identifies party/raid members by GUID and only scans the roster after a listed spell was cast, so unrelated combat-log traffic costs nothing. Outsiders are ignored.
- If a group member casts a targeted cooldown on themselves, the announcement still prints (`Tank: Divine Sacrifice`) but nobody is whispered.
- The line formats live in `Announce()` and `WhisperTarget()` in `Herald.lua` if you want to reword them.
- `Rebirth` whispers the player being resurrected, which is usually the point.
- The built-in spell list lives in `CATALOG` at the top of `Herald.lua` — edit it to change the list permanently.

## Project layout

```
Herald/
├── Herald.toc   # Addon metadata (Interface 30300, SavedVariables)
├── Herald.lua   # Spell catalog, combat-log detection, chat/whisper, slash commands
├── UI.lua       # Options window (built lazily on first /herald)
└── Skin.lua     # Optional ElvUI skin
```

## License

[MIT](LICENSE)
