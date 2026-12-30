> [!CAUTION]
> # 🛑 DO NOT CONTACT ME IN GAME ABOUT THIRD-PARTY CONTENT OR ADD-ONS 🛑
> **This means no tells, no party chat, no linkshell chat. Do not bring it up in game at all.**

# EnemyBar2 (EnemyBar Enhanced)

**Version 2.26.3** · Windower 4 addon for Final Fantasy XI

HP bars for your target, subtarget, focus target, pet and everything that's attacking your party, with warnings
for enemy TP moves and spells, debuff timers, a damage meter and more. Every part can be moved, restyled or
turned off in one settings window (`//eb config`).

**New here?** Load it (`//lua load enemybar2`), click the gold **EB2** button for settings, and type `//eb setup`
to drag things where you want them.

## What replaces what

EB2 includes these addons, so unload the old ones to avoid seeing everything twice:

| You used | EB2 has it as | Command |
| --- | --- | --- |
| Debuffing | Debuff icons | `//eb df` |
| TargetInfo | TargetInfo | `//eb ti` |
| PointWatch | Points (plus Sortie muffins) | `//eb pw` |
| giltracker | Gil | `//eb gil` |
| Scoreboard | Scoreboard | `//eb sb` |
| PetTP | Pet bar | `//eb pet` |
| LimbusHelper | Limbus chest tracker | `//eb lh` |
| OdyPro's display | Odyssey panel | `//eb ody` |
| finalAlert | Final alert | `//eb alert` |
| RollTracker, ohShi's roll display | COR rolls | `//eb rolls` |
| ohShi's Abyssea, Voidwatch and Vagary messages | Procs | `//eb aby` |

## Features

### Core Features
- **Target/Subtarget/Focus Target Bars** - Visual HP bars with enhanced information
- **Smart Aggro List** - Intelligent threat-based enemy filtering 
- **HP Prediction System** - Death countdown timers based on damage trends
- **Target colors** - The name's color shows what you're looking at: enemies by claim (yellow, red, purple), NPC green, player white, pet blue ([details](#colors))
- **Final alert** - Enemy TP moves, SP abilities and spells by name, with a countdown bar that learns casting times, a flash, sounds and an SP countdown ([details](#final-alert))
- **Pet bar** - Your pet's HP, with TP and MP under it
- **pDIF** - Whether your melee hits are at the damage cap, with an optional GearSwap PDL swap
- **Kill Timer** - Track time since last kill with chain saver functionality
- **Job-Specific Profiles** - Auto-switching configurations optimized per job
- **Limbus Chest Tracker** - Tracks the four treasure chests in Apollyon and Temenos (formerly the LimbusHelper addon)
- **COR Rolls** - The Phantom Rolls you're under: number (lucky/unlucky/11/bust colored), what it gives, time left, and Double-Up help for your own rolls (from ohShi, data from RollTracker)
- **Procs** - Abyssea weakness hints and procs (Empyrean item farming), Voidwatch Blue/Red gauges, Vagary key to victory (from ohShi)
- **Odyssey Panel** - Segments (this run, total, best run), moglophone timer, Moglophone IIs, amplifiers and your target's resistances, in Rabao and inside Odyssey (the display half of OdyPro)
- **TargetInfo** - Target's ID, hex ID and movement speed (formerly the TargetInfo addon)
- **Target extras** - SP ability countdowns (Mighty Strikes, Perfect Dodge...; ends early on Larceny), monster level (from widescan), Dynamis-Divergence / Orb BCNM / Master Trial monster jobs, and facing arrows (from Bars by Key)
- **Debuff Icons** - Your party's debuffs on the target, as icons with timers, in their own movable spot or on the target bar (formerly the Debuffing addon)
- **Gil** - Your current gil with a coin icon, movable like the other modules (formerly giltracker)
- **Scoreboard** - Alliance damage meter: a bar per player with total, percent and DPS, plus stats and chat reports (formerly the Scoreboard addon)
- **Points** - XP, merits, job points and exemplar points with per-hour rates, Dynamis timer, Abyssea lights, and a Sortie muffin (Gallimaufry) tracker (formerly PointWatch)

### Enhanced Tracking
- **Threat Scoring** - Advanced algorithm considering distance, HP, enmity, and debuffs
- **Party Integration** - Tracks party/alliance member aggro and pets
- **Status Effects** - Visual indicators for sleep, bind, petrify, terror
- **Memory Management** - Automatic cleanup and optimization
- **Error Handling** - Robust error recovery and logging

## Installation

1. Put the whole folder in your Windower addons folder, named `enemybar2`:
   ```
   Windower/addons/enemybar2/
   ```
   The easiest way is to clone this repo with GitHub Desktop. Then updating is just **Pull** and `//lua r enemybar2`.

2. Keep every file that comes with it. Your own settings are created in `data/` the first time you load it, and
   updates never touch them.

3. Load the addon:
   ```
   //lua load enemybar2
   ```

## Settings window

Click the **EB2** button (or type `//eb config` / `//eb ui`) to open a window with every component's
settings. The button looks just like Hub's button and starts right beside it, above the compass. Drag it
to move it, click it to open or close the settings. `//eb button` hides or shows it, `//eb button lock`
stops it from being dragged (a click still opens the settings), and `//eb button reset` puts it back. Components are
listed down the left; click one to see its settings on the right.

- **On/off:** click it, or click its name
- **Numbers:** click **-** or **+**
- **Choices, fonts and colors:** click for the next one, right-click for the previous one
- **Hover** any setting to see what it does on the help line at the bottom
- **Drag** the title bar to move the window; **X** closes it (or type `//eb config` again)

Every change takes effect immediately and is saved. The **General** tab has setup mode (to drag bars
and modules into place), job-profile switching, the kill timer and aggro tracking. **Target colors** and
**Final alert** have tabs of their own.

**Your changes win over job profiles.** Anything you change in the window is remembered as yours, and
the Tank/Healer/DPS/Support profiles never change it on a job change (they still fill in everything
you haven't touched). The help line says "yours" for those settings. To let profiles set everything
again, click **Let profiles set everything again** on the General tab.

Job-profile switching, the kill timer and the alert toggles are now remembered between sessions
(`general` in `data/settings.xml`), as is `//eb profile auto on/off`.

## Colors

The color of the target's name tells you what you're looking at, on the target, subtarget, focus target and aggro bars:

| Target | Color |
| --- | --- |
| Unclaimed enemies | Yellow |
| Enemies claimed by you, your party or your alliance | Red |
| Enemies claimed by anyone else | Purple |
| NPCs, doors and other objects | Green |
| Players and trusts | White |
| Pets: avatars, wyverns, automatons, jug and charmed pets, luopans | Blue |

Enemy move names have colors too: **TP moves** and **SP abilities** are yellow, and **magic** is purple.

Change any of them in `//eb config`: **Target colors** for the names, **Final alert** for the moves. The HP bar
keeps its own **Bar color** (set on each bar's tab). To color the bar by target type as well, turn on **Color the bar too**.

```
//eb colors                          - Show the current colors
//eb colors on / off                 - Color names by target type, or go back to the claim colors
//eb colors bar on / off             - Color the HP bar too (default off)
//eb colors claim on / off           - Enemy names show claim (default on). Off: one enemy color, red-orange
//eb colors <kind> <R G B>           - Change one, 0-255 each, e.g. //eb colors npc 0 200 80
//eb colors <kind> reset             - Put one back to its default
//eb colors reset                    - Put everything on this list back to its default
     Kinds: enemy npc player pet unclaimed claimed others tp sp magic critical interrupt
```

Defeated targets are always grey.

## Final alert

When a monster readies a TP move or starts casting, its name appears on that monster's bar with a colored flash. It
stays until the move lands or is interrupted (green "Interrupted!"), up to a time limit. Every monster on a bar gets
its own alert. Players, pets and trusts never set one off.

- **TP moves** are yellow and **magic** is purple.
- **Critical moves** (Meteor, Death, Self-Destruct, Final Sting...) and any you emphasize flash red, with a sound and a
  chat line. Other dangerous moves get a softer sound and a chat line. Sounds and chat are only for the monster you're fighting.
- **SP countdown**: when a monster uses Mighty Strikes, Perfect Dodge, Invincible and so on, the seconds left show after
  its HP% until it wears off. It ends early if the monster dies or a THF steals it with Larceny.

### Countdown bar (learns casting times)

While an enemy casts, a thin bar above its HP bar shrinks until the spell lands, with the seconds left after the name.

- **It learns.** EB2 times every enemy spell and TP move it sees finish and remembers it per enemy (zone and name). After
  one full cast, the countdown uses that enemy's real time, Fast Cast included. It keeps the last 5 times and uses the middle
  one, so a single odd cast doesn't throw it off.
- **Before it has learned a spell**, it shows an estimate marked `~`: the spell's listed cast time, adjusted for how fast that
  enemy casts its other spells.
- **TP moves** have no listed time, so they get a countdown only after EB2 has seen that enemy use the move once.
- Interrupted casts and casts under Chainspell aren't counted.
- It learns from any enemy nearby, not just your target. It only reads what the game already sends.

```
//eb cast on / off                   - Show or hide the countdown bar
//eb cast learn on / off             - Learn new times, or keep only what it knows
//eb cast list [enemy]               - What it has learned for your target (or a named enemy)
//eb cast forget <enemy|all>         - Forget one enemy, or everything
```

Learned times are saved per character in `data/cast_times_<Name>.txt`.

The **Final alert** tab in `//eb config` has on/off, every color, the flash, the countdown bar and learning, the SP countdown, sounds, chat warnings, the
time limit, and **Test** buttons that show a sample on your current target. Each bar's tab can also turn its own alerts off.

## Commands

### Profile Management
```
//eb profile list                    - Show available profiles
//eb profile tank/healer/dps/support - Apply specific profile  
//eb profile auto [on/off]           - Toggle auto profile switching
```

### Target Management
```
//eb focustarget [name/clear]        - Set/clear focus target
//eb focustarget                     - Set current target as focus
```

### Kill Timer
```
//eb killtimer [toggle]              - Toggle kill timer display
//eb killtimer reset                 - Reset kill timer
//eb killtimer chainsaver [toggle]   - Toggle chain saver
//eb killtimer chainsaver ws [name]  - Set chain saver weapon skill
//eb killtimer status                - Show current settings
```

### Final Alert
```
//eb alert [toggle]                  - Toggle alert system
//eb alert sounds [on/off]           - Toggle alert sounds
//eb alert duration [seconds]        - Set alert duration
//eb alert emphasize add [ability]   - Add emphasized ability
//eb alert emphasize remove [ability] - Remove emphasized ability
//eb alert emphasize list            - List emphasized abilities
//eb alert test [ws/magic/critical]  - Test alert system
//eb alert status                    - Show alert settings
```

### Configuration
```
//eb set <setting> <bar> <value>     - Change a bar setting (saved). //eb set alone lists settings
//eb setup                           - Toggle setup mode (drag bars)
//eb tracking [party/alliance/pets/outside] [on/off] - Aggro tracking scope
```

`<bar>` is `target`/`t`, `subtarget`/`st`, `focustarget`/`ft`, `aggro`/`a`, or `all`.

| Setting | Value | Notes |
| --- | --- | --- |
| `show` | on/off/toggle | Show or hide the bar |
| `show_dist` (`dist`), `show_target` (`target`), `show_target_icon` (`icon`), `show_debuff` (`debuff`), `show_prediction` (`prediction`), `show_kill_timer` (`killtimer`), `show_alerts` (`alerts`) | on/off/toggle | Optional parts of the bar |
| `width`, `font_size` (`size`) | number | |
| `x`, `y` | number | Screen position |
| `prediction_x` | number | Death prediction position, in pixels from the bar's left edge (default: centered). Or drag it sideways in `//eb setup` |
| `font` | font name | |
| `color` | R G B [alpha] | 0-255 each, e.g. `//eb set color t 255 0 0`. Not used with `//eb colors bar on` |
| `count`, `stack_padding` (`padding`), `stack_dir` (`dir`) | number / up or down | Aggro bars only |

Examples: `//eb set dist t on`, `//eb set width aggro 400`, `//eb set count a 4`.
With auto profile switching on, changing jobs can overwrite these (`//eb profile auto off` to keep them).

### Utility
```
//eb help                            - Show command help
//eb demo                            - Toggle demo mode
```

### Pet Bar
Your pet's HP as an EnemyBar2 bar: automaton, avatar, wyvern, jug pet or luopan. Under it, in the same small
bold font as the other EB2 text: HP numbers (automatons), TP (gold at 1000+) and MP. It replaces the PetTP
addon, so you can unload that one (`//lua u pettp`, and take it out of your auto-load list).

| Command | What it does |
|---|---|
| `//eb pet on` / `off` / `toggle` | Show or hide it |
| `//eb pet width <n>` | Bar width (default 250) |
| `//eb pet size <n>` | Name font size (default 12) |

Move it in setup mode (`//eb setup`), like the other bars.

## Points (XP, merits, JP, EP and muffins)

One line of small text at the top of the screen, above the menu bar (where PointWatch sat), in EB2's
bold outlined style. It replaces the PointWatch addon:

- **XP** (only below level 99) with XP per hour
- **Merits** (green when full). At 99 it shows your XP per hour here, since that is what earns merits
- **JP** for your current job, with CP per hour (green at 500)
- **ML** and exemplar points, with EP per hour (only once Master Levels are unlocked)
- **Sparks** and **Accolades** (off by default)

The per-hour rates only show while points are coming in: after your second gain, and until
5 minutes pass with no gains. Merits are remembered per character, so they show right after a reload or login, and the
game refreshes them every time you zone.
- **Dynamis**: time left and which time-extension granules you have (O = have, X = missing)
- **Abyssea**: visitant time and your lights

**Muffins (Gallimaufry).** Shown in Sortie, Leafallia, Ra'Kaznar Inner Court and Silver Knife:

- **Muffins**: how many you hold
- **Run**: muffins earned this Sortie run. The color goes red, orange, yellow, green, blue, then purple at 60,000
- **Best**: your best run on this character

When you leave Sortie, the chat log shows that run's haul, and the module tells you when a run beats your best.
If you reload EB2 in the middle of a run, the run count picks up where it left off.

The module only reads what the game already receives. It never sends anything to the server.
So the muffin total shows `?` until you either earn muffins in Sortie or open the Currencies menu once.
After that it is remembered. Spending muffins updates the total the next time you open the Currencies menu.

| Command | What it does |
|---|---|
| `//eb pw on` / `off` / `toggle` | Show or hide the module |
| `//eb pw xp` / `merits` / `cp` / `ep` / `sparks` / `accolades` `[on/off]` | Show or hide one part |
| `//eb pw muffins always` / `sortie` / `off` | Where muffins show (default: Sortie and its home zones) |
| `//eb muffins` | Muffins held, this run and best run |
| `//eb pw muffins resetrun` / `resetbest` | Zero this run, or clear your best run |
| `//eb pw line` / `stack` | Everything on one line, or one part per line |
| `//eb pw size <n>` | Font size (default 9; 0 = match the target bar) |
| `//eb pw reset` | Reset the per-hour rates |

Move it in setup mode (`//eb setup`), like the other bars. `//eb points` works the same as `//eb pw`.

If you used PointWatch, unload it (`//lua u pointwatch`) and take it out of `scripts/init.txt`.
PointWatch's custom format strings in its settings.xml are not used. Use the toggles above instead.

## Limbus Chest Tracker
`//eb lh` and `//eb limbus` both work.
```
//eb lh reset [apollyon/temenos/all]  - Reset tracking (no argument: current zone, or both outside Limbus)
//eb lh sector <sector>               - Toggle a sector between Opened and Unopened
//eb lh sector <sector> <3000/5000>   - Log a chest result by hand (5000 logs a bonus)
//eb lh show / hide / toggle          - Show both zones outside Limbus
//eb lh on / off                      - Enable or disable the module
//eb lh pos                           - Print position, detected sector and distance to its chest
//eb lh debug                         - Echo incoming text in Limbus (troubleshooting)
//eb lh help                          - Show Limbus commands
```

### TargetInfo
`//eb ti` and `//eb targetinfo` both work.
```
//eb ti on / off          - Enable or disable the module
//eb ti id [on/off]       - Full ID line
//eb ti hex [on/off]      - Hex ID line
//eb ti speed [on/off]    - Movement speed line
//eb ti name [on/off]     - Claim / target name line (off by default)
//eb ti help              - Show TargetInfo commands
```

### pDIF
`//eb pdif` and `//eb pd` both work.
```
//eb pdif on / off        - Show or hide the pDIF line
//eb pdif reset           - Clear recorded hits
//eb pdif samples <n>     - Hits needed before an estimate (default 30)
//eb pdif status          - Print the numbers behind the current estimate
//eb pdif debug           - Log each recorded hit
//eb pdif autoswap on/off - Let GearSwap use your PDL set when you're capped (off by default)
//eb pdif memory [on/off]  - List what's remembered per enemy, or turn memory on/off
//eb pdif forget <name|all> - Forget an enemy (or everything)
//eb gs install           - Copy EB2-GearSwap.lua into GearSwap (see GEARSWAP_GUIDE.md)
```

### Debuffs
`//eb df`, `//eb debuffs` and `//eb debuffing` all work.
```
//eb df on / off                      - Show or hide the debuff icons
//eb df timer [on/off]                - Timers under the icons
//eb df th [on/off]                   - Treasure Hunter level next to the icons
//eb df badges [on/off]               - Tier mark on icons (III = Dia III, F = Frazzle, D = Distract)
//eb df th_x <pixels>|auto            - TH position on the bar when attached (auto = follows the icon row)
//eb df size <12-40>                  - Icon size (default 20)
//eb df max <1-20>                    - Most icons shown (default 10)
//eb df spacing <0-30>                - Gap between icons in pixels (default 6)
//eb df detach / attach               - Icons in their own spot you drag anywhere (default), or on the target bar
//eb df anchor left|right             - Which end the icons start from; the newest is at that end (default left)
//eb df x <pixels>                    - Distance from that end (or drag the icons in //eb setup)
//eb df y <pixels>                    - Nudge the icons up (-) or down (+)
//eb df details [on/off]              - Details panel (Helix, Kaustra, elemental damage, shots)
//eb df shots [on/off]                - Include elemental shots in the details panel
//eb df keep_buff [on/off]            - Keep expired debuffs with a +seconds counter
//eb df auto [on/off]                 - Auto-learn real durations, longer or shorter (also turns keep_buff on/off)
//eb df auto_profiles [on/off]        - Per-main-job duration profiles
//eb df learn <1-20>                  - Average this many measurements per spell (default 5; 1 = last only)
//eb df learned {Spell}|ID [clear]    - Show (or clear) a spell's measurements, average and timer
//eb df {Spell Name}|ID <secs|remove> - Set or remove a duration override
//eb df save|load|delete <name>, list - Duration profiles
//eb df reset                         - Remove all duration overrides
//eb df test {Spell}|ID [damage] [remove] - Simulate a debuff (damage for Helix/Kaustra)
//eb df test clear                    - Remove simulated debuffs
//eb df clear                         - Wipe all tracked debuffs
```

## Debuff Icons

Tracks the debuffs your party and pets land on enemies (spells, blue magic, absorbs, steps,
blood pacts, Angon/Tomahawk-type abilities) and shows the ones on your current target as
status icons, in their own movable spot (default) or on the target bar (`//eb df attach`):

- The icons start from an anchor point. With the default left anchor, the newest
  debuff sits at the anchor and older ones shift right (`anchor right` mirrors this).
- A timer under each icon counts down (in minutes from 100 seconds up) and turns orange in the last 10 seconds.
  With `keep_buff` on, an expired debuff stays with a green `+seconds` overtime counter until
  the game says it wore off, which is how real durations are learned.
- Step debuffs show the daze icon for their current level.
- The Treasure Hunter level (e.g. `TH4`) appears just past the end of the icon row, or at its
  own spot on the bar once you drag it sideways in `//eb setup` (`th_x auto` to follow the row again).
- Debuffs clear when they wear off, when the mob dies or despawns, and when Erase-type
  abilities remove them; sleep, petrify and terror clear when the mob acts.
- If a debuff spell gets "No effect" on a mob EB2 isn't tracking that debuff on (the mob
  already has it, e.g. after a reload or when someone outside the party applied it), the
  debuff is shown with a `?` timer until it wears off, capped at the spell's full duration.
- Stun shows for its 5-second base duration (cleared sooner by its wear-off message; set your
  own with `//eb df {Stun} <seconds>`), and Sleepga / Sleepga II use Sleep / Sleep II's duration. Any other debuff that lands with no known duration (e.g.
  Jubaku, Hojo, Kurayami, Dokumori, Venom Shell, Hysteric Barrage) shows a `?` timer until it wears off (at most
  3 minutes); with `keep_buff` or `auto` on, its real duration is learned when it wears off.
- **Learning durations** (`//eb df auto on`): every time the game says a debuff wore off,
  how long it really lasted is recorded (base + overtime if it outlasted its timer, or the
  time since it landed if it ended early; within 2s of the timer counts as on time). EB2 keeps
  the last 5 measurements per spell (`//eb df learn <n>`) and changes the timer only when
  their rounded average differs from the one in use. Only genuine wear-offs count: deaths,
  overwrites and erases don't, and effects that damage or actions can break (sleep, lullaby,
  bind, stun, petrify, terror) are never shortened. Measurements are per character, or per job
  with `auto_profiles`. Without `auto`, `keep_buff` prints the average as a `//eb df` hint.
- Tracked debuffs survive `//lua reload enemybar2`: they're saved on unload and restored on
  load if you're still in the same zone (within 30 minutes), with their timers intact.

In `//eb setup`, sample icons appear; drag them anywhere. With `//eb df attach` they follow the target
bar instead, and dragging slides them along it. `x`, `y` and `size` fine-tune them.

### Details panel
Things an icon can't show appear in a separate text panel, hidden whenever there's nothing to show:

- **Helix**: damage and remaining tocks, in the element's color (e.g. `Ionohelix II 3.2k · 4 tocks`)
- **Kaustra**: damage and remaining ticks
- **Elemental damage bonuses**: e.g. `Fire Damage +15% · 42s`, climbing as it stacks
- **Elemental shots**: which shot enhanced which debuff (e.g. `Burn: Fire Shot x2`)

It uses the same outlined text as the other modules, matches the target bar's font size by
default, and is dragged separately in `//eb setup`. Settings live under `debuff_details` in
`data/settings.xml` (`pos`, `font`, `font_size`, `show`, `show_shots`).

Learned durations and profiles are saved in `data/debuff_durations.xml` and
`data/debuff_profiles.xml`. Learned values take effect immediately but are written to disk in
batches (at most every 30 seconds, and right away on zone, logout, reload or any `//eb df`
command), so busy fights don't cause a burst of file writes. On first load these are imported from the Debuffing addon's
`data/` folder if it's installed. Settings live under `debuffs` in `data/settings.xml`.

If you used the standalone Debuffing addon, unload it (`//lua unload debuffing`) and remove it from
`scripts/init.txt`.

## TargetInfo

Shows memory information for your subtarget, or your target if you have no subtarget,
in EB2's bold outlined text:

- **ID**: The full ID, which includes zone information and mob category
- **Hex ID**: The mob's index in hex, the ID usually used for NM placeholders
- **Speed**: Deviation from normal movement speed, green when faster (+x%), red when slower (-x%)
- **Claim / Target** (optional): who has claim on the mob, or who it's targeting

It hides when you have no target. Drag it in `//eb setup` like the other bars; its position is saved.
Settings (`targetinfo_bar` in `data/settings.xml`): `pos`, `font`, `font_size`, `show`,
`show_full_id`, `show_hex_id`, `show_speed`, `show_target_name`. `font_size` 0 (the default)
matches the target bar's font size and follows it if that changes.

If you used the standalone TargetInfo addon, unload it (`//lua unload targetinfo`) and remove it from
`scripts/init.txt`.

## Gil

Shows your current gil with a coin icon to its right, in the same bold outlined text and size as the Points line. The coin stays put and the amount grows to the left as you gain digits. It starts in the bottom-right
corner; drag it anywhere in `//eb setup` (grab the coin or the number), and its position is saved.

**Click the coin or the number to hide the amount** (handy when streaming): the coin stays as a
placeholder, and clicking it brings the amount back. This is remembered across reloads and relogs.

```
//eb gil on / off            Show or hide the whole display
//eb gil hide / show         Hide just the amount (same as clicking), or show it again
//eb gil sep <comma|period|space|none|character>   Thousands separator (default comma)
//eb gil hidekey [on/off]    Scroll Lock hides and shows it, as in giltracker (on by default)
//eb gil size <n>            Font size; 0 (the default) matches the Points line (XP/merits/muffins)
//eb gil nudge <px>          Fine-tune the amount against the coin: + lower, - higher (0 = centred)
//eb gil reset               Put it back in the bottom-right corner
```

It hides during cutscenes and while logged out, and updates within a second when your gil changes.
Settings (`gil_bar` in `data/settings.xml`): `pos`, `font`, `font_size`, `show`, `separator`, `hide_key`, `masked`.

**Coming from giltracker:** unload it (`//lua unload giltracker`) and remove it from `scripts/init.txt`.
giltracker anchored its text to the bottom-right corner and left it draggable. Windower's drag handling
gets that kind of text wrong, so a click could throw the number off-screen (and save it there) while the
coin stayed put. In EB2 nothing moves except in `//eb setup`, and the coin always moves with the number.

## Scoreboard (damage meter)

A live damage meter for your alliance, drawn in EB2's style: one bar per player, filled to their share of
the top damage, with total damage, percent and DPS. Your own row is gold, pets green, skillchains purple.
It counts the alliance's damage whether or not you're engaged, so it works from the back line. The DPS
clock runs while anyone in the alliance (or their pet) is engaged.

```
//eb sb on / off            Turn it on or off (off = no parsing at all)
//eb sb show / hide         Show or hide the display; it keeps counting while hidden
//eb sb reset               Clear all damage and the DPS clock
//eb sb report [p|l|l2|s|echo|t <name>]        Send the damage summary to chat
//eb sb rs <stat> [player] [p|l|... |t <name>] Send a stat to chat
//eb sb stat <stat> [player]                   Show a stat in your chat log
     Stats: mavg mrange critavg critrange ravg rrange rcritavg rcritrange acc racc crit rcrit wsavg wsacc
//eb sb filter add <mob...> / clear / show     Only count matching mobs (substrings or Lua patterns)
//eb sb box [off|10|25|50|75|100]              Dark box behind it (box alone steps through the values)
//eb sb box autohide        Hide the box while there's no data
//eb sb mode [dps|acc|crit|ws|racc]  What the meter shows (no name = next); also the Mode button
//eb sb button [on|off|reset]  Floating SB button: click to show/hide the meter, drag to move
//eb sb autohide [on|off|<1-10>]  Hide the meter after that many minutes with no new damage (on, 2 by default);
                            it comes back as soon as anyone does damage
//eb sb players <n> / width <n> / size <n>     Rows shown (1-18), bar width, font size
//eb sb pets combine|owner|separate            One "Pets" row, credit the owner, or a row per pet
//eb sb compactsc / fellow / allidps / resetfilters / oneperline [on|off]
//eb sb save [filename]     Save the parse to data/parses/ (never overwrites)
```

Move it with `//eb setup` like the other modules. Settings are under `scoreboard_bar` in `data/settings.xml`.

**Coming from Scoreboard:** unload it (`//lua unload scoreboard`) and remove it from `scripts/init.txt`,
or you'll have two meters. Based on Scoreboard by Suji (BSD license, see `licenses/scoreboard-LICENSE.txt`).

## pDIF (are your hits at the cap?)

Shows whether your melee damage on your current target is hitting the **pDIF cap**, worked out from
your own hits. It appears while you're engaged on a monster:

- **FULLY CAPPED**: more Attack adds nothing; **PDL** (Physical Damage Limit) adds damage
- **Partly capped (x% of hits)**: both Attack and PDL help
- **At the cap edge**: your top hits are right at the cap
- **Not capped**: more Attack adds damage. Also shows the attack/defense ratio, the target's
  effective Defense, and roughly how much more Attack would make your hits start reaching the cap

**How it works.** Each attack round, the first swing (always your main hand) is recorded if it's a
normal, non-crit hit. Your Attack comes straight from the game (the number on your status screen).
Hits are grouped by target, by the Defense-lowering debuffs on it (Dia, Defense Down, Box Step) and by
your Attack and weapon, so a debuff landing or a buff wearing off starts a fresh group instead of
mixing data. After 30 hits it fits BG-Wiki's melee pDIF model to them (`pdif_math.lua`).

**How accurate.** Checked against thousands of simulated fights: the "fully capped" and "partly capped"
verdicts were right every time at 30 hits; the share of capped hits is within about 5 points at
40 hits; the ratio is within about 0.15 when you're not capped. Once you're fully capped the exact
ratio can't be known (every higher ratio gives the same damage), so it isn't shown. "Effective Defense"
and "Attack to reach cap" include the target's level penalty and are approximate.

Drag it in `//eb setup` like the other bars. Settings (`pdif_bar` in `data/settings.xml`): `pos`,
`font`, `font_size` (0 = match the target bar), `show`, `min_samples`, `gs_autoswap`.

### Memory (skips the wait next time)
Each verdict is remembered per enemy (zone + name), weapon type and Defense-lowering debuffs, as two Attack
thresholds: the **lowest Attack you were fully capped at** and the **highest Attack you weren't**. Next time you
fight that enemy, if your Attack is clearly past a threshold (3% margin), the verdict shows right away as
`FULLY CAPPED (remembered)` or `Not fully capped (remembered)`, and GearSwap auto-swap uses it, so there's no
30-hit wait. Live hits always win: once 30 fresh hits come in, the live estimate takes over, and a result
that contradicts a threshold removes it. Saved per character in `data/pdif_memory_<Name>.txt`.

Bosses that share a name across difficulty levels (e.g. Odyssey Gaol V15/V25) have different Defense; the
3% margin and live correction cover that, or use `//eb pdif forget <name>`.

### GearSwap auto-swap (optional)
EB2 can tell your GearSwap lua to put on your **PDL** gear for weapon skills when your hits are **fully** capped
(90%+ of hits at the cap; when only partly capped, the WSD/Attack you'd give up usually costs more than PDL adds).
It works with Mote's framework, Selindrile's framework, or a lua with no framework:

1. `//eb gs install` copies `EB2-GearSwap.lua` into `GearSwap\libs\`.
2. Add `include('EB2-GearSwap.lua')` to the bottom of your globals file or job lua.
3. Add a `sets.PDL` with just the pieces to swap in (optionally `sets.PDL['Savage Blade']` per weapon skill).
4. `//gs reload`, then `//eb pdif autoswap on`. Check with `//gs c eb2 status`.

**Step-by-step guide (easy reading): [GEARSWAP_GUIDE.md](GEARSWAP_GUIDE.md)**

It only adds pieces on top of the weapon skill set your lua already chose, only for weapon skills, and only on
the monster EB2 measured. Your own `//gs c` commands keep working. EB2 makes the decision, so improvements to
EB2's math never require changes to your lua.

## Moving parts off their bar

On the target, subtarget and focus target bars, two parts can leave their bar and go wherever you like:

- **Final alert**: the move name and its countdown strip (the flash stays behind the bar it's warning about)
- **SP timer**: the SP ability countdown (otherwise after the HP%)

Turn off "Final alert on bar" or "SP timer on bar" in that bar's tab of `//eb config` (or `//eb set alertonbar|sponbar <target|subtarget|focustarget|all> off`). The part starts exactly where it was; drag it in `//eb setup` (a sample Final alert shows there so you can grab it). Moving the bar afterwards leaves it where you put it.

## Target extras

On the target, subtarget, focus target and aggro bars (each can be turned on or off per bar in `//eb config`, or with `//eb set <sp|job|level|facing> <target|subtarget|focustarget|aggro|all> on|off`):

- **SP ability timer**: when a monster (or player) uses Mighty Strikes, Hundred Fists, Perfect Dodge, Invincible and so on, a countdown shows after its HP% until it wears off. It ends early if the monster dies, the effect wears off, or a THF steals it with Larceny. The final alert still flashes when it's used; the timer is what follows.
- **Monster job**: Dynamis-Divergence (Volte NMs and the dual-job standard mobs), Orb BCNM, Master Trial and Sinister Reign monsters show their job after the name.
- **Monster level**: shown after the name for monsters you've widescanned (EB2 reads the widescan results; it never scans by itself).
- **Facing arrows** (target bar, on by default): two arrows left of the distance. The first is where the monster is from where you face (green = ahead of you). The second is where you are from where the monster faces (green = behind it, red = in front of it), for Sneak Attack, Trick Attack and staying out of front cones.

SP durations, the monster job list and the facing math come from **Bars** by Key (Keylesta@Valefor), github.com/iLVL-Key/FFXI (BSD 3-Clause, `licenses/Bars-LICENSE.txt`).

## COR Rolls

Shows while a Phantom Roll is on you, one line per roll:

    Chaos Roll  4  Lucky  +25% Attack  4:51

The number is green when lucky, orange when unlucky, gold on 11 and red on a bust (with the bust penalty). Rolls from another COR show their name. For your own latest roll, while you can still Double-Up, it adds the seconds left and the chance a Double-Up busts (or "Lucky - keep it"), plus an optional 1-11 strip with lucky/unlucky marked and your number boxed. The time left comes from the game's own buff timers, so rolls already on you show correctly after a reload or zoning. A roll leaves the panel the moment its effect wears off you.

Settings in `//eb config` → COR rolls, or:

```
//eb rolls on / off              - The panel
//eb rolls others [on|off]       - Rolls from other CORs that land on you
//eb rolls du [on|off]           - Double-Up countdown and bust chance
//eb rolls track [on|off]        - The 1-11 strip
//eb rolls chat [on|off]         - A chat line per roll / Double-Up (who got it, circled number, lucky, Crooked Cards, bonus)
//eb rolls plus <n>              - Your Phantom Roll+ from gear, added to your own rolls
//eb rolls duration <seconds>    - Fallback length, used only when the game hasn't sent the real time left (default 300)
//eb rolls bolter [on|off]       - Your Bolter's Roll missed someone in the party: a /p line for each of them
//eb rolls bolter msg <text>     - That line (%s = their name); //eb rolls bolter reset for the default
```

Roll values from RollTracker by Balloon (BSD 3-Clause, `licenses/RollTracker-LICENSE.txt`); based on ohShi by Ricky Gall.

## Procs (Abyssea, Voidwatch, Vagary)

Appears when Abyssea gives a hint while you work a mob for its procs (red / yellow / blue lights), e.g. for Empyrean weapon and armor items:

    Weak to  Fire elemental magic  (highly)
    Proc!  Linktri devastated the fiend

"Extremely" hints are red, "highly" orange. It also shows Voidwatch's Blue / Red proc gauges (`Voidwatch  Blue 40%  Red 25%`) and Vagary's weakness hint (`Vagary  Physical is the key to victory`); player chat (tells, party, linkshell) is ignored. Each line stays 90 seconds (`//eb aby time <seconds>`), and the panel clears when you zone. It reads the game's chat messages, so don't filter them out. Settings in `//eb config` → Procs. Message patterns from ohShi by Ricky Gall.

## Odyssey Panel

Shows in Rabao and inside Odyssey (turn either off in `//eb config`, Odyssey tab):

- **Segments** you hold, earned **this run** (colored red to purple as it grows past 2,500 / 5,000 / 7,500 / 12,000 / 14,000), and your **best run**.
- **Moglophone**: Held, Ready, or how long until you can pick up the next one, with a chat note when it's ready.
- **Moglophone IIs** out of 3 and how many **Moogle Amplifiers** you hold (counted across every bag), and in Sheol Gaol whether you're **Amplified**.
- Inside Sheol A/B/C: your target's **slashing / piercing / blunt** resistances (best in green, worst in red) and its **weak and strong elements**.

It's passive: it reads what the game already sends. Segments update as you earn them, and whenever you open the Currencies menu. The moglophone timer is shared with **SeggsyTime** (the Odyssey automation addon), so either addon keeps the other up to date.

```
//eb ody on / off              - The panel
//eb ody rabao [on|off]        - Show it in Rabao
//eb ody anywhere [on|off]     - Show it everywhere
//eb ody res [on|off]          - Target resistances inside Sheol
//eb ody alert [on|off]        - Chat note when your next moglophone is ready
//eb ody mog [hours]           - Time to your next moglophone (or set it by hand)
//eb ody best reset            - Clear your best run
//eb ody style compact         - One status line + the target as a list in its own box
//eb ody style classic         - The 3-line panel with the target under it
//eb ody layout stacked|line   - The panel on 3 lines or 1
//eb ody target rows|list      - The target part: 2 lines, or one item per line
//eb ody target detach|attach  - Target part in its own box (default; move it with //eb setup), or stuck under the panel
//eb ody run|best|elements [on|off] - Show this run / best run / weak & strong elements
```

Every option is also in `//eb config` → Odyssey.

Resistance data from SheolHelper by Marian Arlt (BSD 3-Clause, `licenses/SheolHelper-LICENSE.txt`), with additions. Odyssey facts (segment message, key item numbers) as established by OdyPro. No OdyPro code is used. If you use OdyPro for its display, you can unload it.

## Limbus Chest Tracker

Each zone in Limbus has four treasure-chest sectors. Opening a chest gives either the
standard reward (3,000 units) or the bonus reward (5,000 units). The tracker shows which
sectors you've opened, highlights the bonus, and resets the zone 5 seconds after a bonus so
you can start looking for the next one.

- **Sectors**: Apollyon `NW NE SW SE`, Temenos `N W E C`
- **Automatic detection**: Reads the "Acquired ... Units" message and works out the sector from
  the nearest chest. Rewards from anything that isn't near a chest (such as a ???) are ignored,
  and so are lines typed in player chat.
- **Display**: One line per sector in EB2's bold, outlined text
  - Red: Unopened
  - Green: Opened
  - Gold "BONUS!": the bonus chest, shown for the 5 seconds before the zone resets
- **Visibility**: Shows automatically in Apollyon and Temenos. `//eb lh show` (or `toggle`) also shows
  both zones everywhere else; `//eb lh hide` turns that off again.
- **Moving it**: `//eb setup` shows a sample of the module; drag it anywhere like the other bars
  (hold Ctrl to snap to a 10-pixel grid). Its position is saved.
- **Saved progress**: Per character in `data/limbus_<CharName>.xml`, so several characters running at
  once never overwrite each other. A reset interrupted by a reload or crash finishes on the next load.
- **Settings** (`limbus_bar` in `data/settings.xml`): `pos`, `font`, `font_size`,
  `row_spacing`, `show`, `show_anywhere`

If you previously used the standalone LimbusHelper addon, unload it (`//lua unload limbushelper`) and
remove it from `scripts/init.txt` so the two don't both draw an overlay.

## Job Profiles

Profiles adjust details like widths, alerts and what each bar displays. They never turn a bar
on or off: whether a bar is shown is your choice (`//eb set show <bar> on/off`, e.g.
`//eb set show st off` to hide the subtarget bar) and stays that way through job changes.

### Tank Profile (PLD, NIN, RUN)
- **Focus**: Threat management and party protection
- **Features**: Enhanced enmity tracking, action alerts, expanded aggro list
- **Optimized for**: Maintaining aggro, monitoring dangerous abilities

### Healer Profile (WHM, RDM, SCH, GEO)  
- **Focus**: Party safety and dangerous enemy actions
- **Features**: Prominent action alerts, kill timer, reduced clutter
- **Optimized for**: Healing timing, emergency response

### DPS Profile (WAR, MNK, THF, DRK, BST, RNG, SAM, DRG, BLM, SMN, BLU, PUP, DNC)
- **Focus**: Target efficiency and damage optimization
- **Features**: Kill timer, chain saver, death prediction, debuff tracking
- **Optimized for**: Target switching, skill chain timing

### Support Profile (BRD, COR, GEO, RDM)
- **Focus**: Maximum battlefield awareness
- **Features**: All tracking enabled, comprehensive aggro list
- **Optimized for**: Party support, crowd control, buff management

## Bar Configuration

### Target Bar
- Shows current target information
- HP prediction with death countdown
- Final alert for enemy TP moves and spells
- Configurable size, position, and display options

### Subtarget Bar  
- Displays subtarget information
- Integrated with threat tracking
- Smaller, streamlined interface

### Focus Target Bar
- Persistent tracking of chosen target
- Useful for monitoring specific enemies
- Independent of current target selection

### Aggro Bars
- Smart filtered list of threatening enemies
- Threat-based sorting and display
- Configurable count and stacking direction

## Tracking Settings

### Party Tracking
Each option takes `on`/`off`, or toggles with no value. Settings are saved.
```
//eb tracking            - Show current tracking settings
//eb tracking party      - Party/alliance only (the opposite of outside)
//eb tracking alliance   - Include alliance parties 2 and 3
//eb tracking pets       - Include party members' pets
//eb tracking outside    - Include mobs on players outside your party/alliance
```

By default EB2 tracks your party, alliance and pets, and ignores mobs on outside players.
With `outside` on, those mobs appear on the aggro list at a lower priority than mobs on your party.

## Technical Features

### Performance Optimizations
- **Throttled Updates**: 10 FPS update rate vs continuous
- **Position Caching**: Reduces distance calculations
- **Memory Limits**: Automatic cleanup of old data
- **Batch Processing**: Grouped UI updates

### Error Handling
- Graceful packet parsing failures
- Protected function calls with error logging
- Automatic recovery from UI errors
- Memory leak prevention

### Architecture
- **Modular Design**: Separated concerns (UI, logic, data)
- **Event-Driven**: Efficient packet and game event handling
- **Configurable**: Extensive customization options
- **Backwards Compatible**: Legacy file support

## Troubleshooting

### Common Issues

**Bars not showing:**
- Check if addon is loaded: `//lua list`
- Verify you're not in a cutscene
- Try toggling setup mode: `//eb setup`

**Performance issues:**
- Reduce aggro bar count: `//eb set count aggro [number]`
- Disable unused features in profile settings

**Tracking problems:**
- Verify party tracking settings: `//eb tracking`
- Check if you're in a party/alliance
- Reset tracked data: zone change or relog

### Debug Commands
```
//eb demo              - Test with sample data
//eb alert test        - Test alert system  
//eb killtimer status  - Check timer state
```

## File Structure

```
enemybar2/
├── enemybar2.lua             - Main file: events, commands, profiles, settings
├── bars.lua                  - Draws the bars
├── barcolors.lua             - Target, TP move, SP and magic colors
├── actionTracking.lua        - Enemy moves, final alert, threat, kill timer
├── casttimes.lua             - Learned casting times and the countdown
├── targetextras.lua          - SP countdown, monster level/job, facing arrows
├── mob_jobs.lua              - Monster job list
├── targetinfo.lua            - Target ID / hex ID / speed
├── petbar.lua                - Pet bar
├── debuffs.lua               - Debuff tracking and icons
├── debuffs_bluemagic.lua     - Blue magic data for debuff tracking
├── pdif.lua, pdif_math.lua   - pDIF estimate
├── EB2-GearSwap.lua          - GearSwap adapter (installed with //eb gs install)
├── GEARSWAP_GUIDE.md         - Step-by-step GearSwap guide
├── points.lua, points_data.lua - XP/merits/JP/EP, Dynamis, Abyssea, Sortie muffins
├── gil.lua                   - Gil display
├── scoreboard.lua            - Damage meter
├── rolls.lua, roll_data.lua  - COR rolls
├── abyssea.lua               - Abyssea, Voidwatch and Vagary procs
├── limbus.lua                - Limbus chest tracker
├── odyssey.lua, odyssey_resistances.lua, odyssey_types.lua - Odyssey panel
├── config_ui.lua             - Settings window (//eb config)
├── linkui.lua                - Shared window toolkit (LinkUI)
├── icons/, sounds/, *.png    - Images and alert sounds
├── licenses/                 - Licenses of the addons EB2 includes
├── data/                     - Your settings, created on first load
└── gui_settings.lua, targetBar.lua, subtargetBar.lua - Old files, no longer used
```

## Version History

### v2.26 (Current)
- COR rolls: when your Bolter's Roll misses someone in the party, a `/p` line calls out each of them. Edit it or turn it off with `//eb rolls bolter`.
- COR rolls use the real time left from the game's buff timers, so rolls lasting past 5 minutes aren't cut short.
- Rolls already on you are picked up on load, reload and after zoning.

### v2.25
- Procs panel adds Voidwatch's Blue / Red gauges and Vagary's key to victory. Player chat is ignored.
- COR rolls: a chat line per roll and Double-Up (`//eb rolls chat`), with Crooked Cards tracked.

### v2.24
- Added the COR rolls panel (`//eb rolls`) and the Abyssea procs panel (`//eb aby`), each with its own spot and settings tab.

### v2.23
- Removed the separate current-action text. The Final alert covers it.

### v2.22
- The Final alert and SP timer can leave their bar and be dragged anywhere in setup mode.

### v2.21
- Enemy names show claim by default: yellow = unclaimed, red = you, your party or alliance, purple = anyone else. Each has its own color setting.
- Alliance claims show as yours even when aggro tracking leaves out parties 2 and 3.
- The target bar is orange on every job. Job profiles no longer change its color.
- Fixed: the target bar could turn from orange to red after logging in or switching characters, because re-reading the settings overwrote the job profile's color.

### v2.20
- Target colors now apply to the name only, and the HP bar keeps its own color. `//eb colors bar on` colors the bar too.
- Enemy names use the enemy color instead of claim colors. `//eb colors claim on` brings claim back.
- Brighter default green, blue and red-orange, so the names are easier to read.

### v2.19
- Countdown bar for enemy spells and TP moves, above the HP bar with the seconds left. It learns each enemy's real casting times. `//eb cast`, or the Final alert tab.
- An alert for a cast longer than the time limit now stays until the spell should land.
- Fixed: alerts for some enemies (those with high IDs, and humanoids using weapon skills) stayed up after the move landed.

### v2.18
- Bars are colored by target type: enemies red-orange, NPCs green, players and trusts white, pets blue. `//eb colors off` goes back to one color per bar.
- TP moves and SP abilities are yellow and magic is purple, on the bar and in the final alert. The move name on the bar used to be repainted in the target name's color.
- Settings window: new **Target colors** and **Final alert** tabs (colors, flash, SP countdown, sounds, chat warnings, time limit, test buttons). The alert settings moved there from General.
- Fixed: turning off a bar's alerts or death countdown had no effect. The switches work now. The aggro list's alert switch was turned on once so it keeps showing alerts as before.
- Fixed: `//eb alert toggle` and `//eb alert sounds` are remembered after a reload.
- Fixed: a monster readying a player weapon skill showed "Unknown" as the move name on the bar.

### v2.17
- Debuff icons have their own movable spot by default, with timers, badges and TH level. `//eb df attach` puts them back on the target bar.

### v2.16
- Target extras: SP ability countdown, monster level, monster jobs and facing arrows.
- Debuff timers show minutes from 100 seconds up.

### v2.14 - v2.15
- Added the Odyssey panel (`//eb ody`), then its layout options and separate target box.
- Gil amount lines up with the coin; `//eb gil nudge` to fine-tune.

### v2.11 - v2.13
- Scoreboard display modes: a Mode button (left of Report) switches the meter between DPS, Accuracy (Hits / Swings / Acc), Crit rate (Crits / Hits / Crit), Weapon skills (WS / WS Acc / Avg) and Ranged accuracy; right-click goes back. Each mode sorts by its main number and shows the alliance figure in the footer. Report sends whatever is showing. `//eb sb mode [dps|acc|crit|ws|racc]` or the settings window.
- Scoreboard: a Report button next to Reset sends the damage summary to party chat (once every 3 seconds at most; also in the settings window). A floating "SB" button, styled like the Hub and EB2 buttons, shows and hides the meter (gold = showing, dim = hidden; also brings it back from idle). Its spot is its own, beside the EB2 button to start; drag it anywhere. `//eb sb button on|off|reset`.
- Scoreboard: the "Adventuring fellow" setting is now "Adventuring fellow/Trusts" and also decides whether trusts' damage counts. The Mode button only shows while there's damage on the meter.
- EB2 and SB buttons: same 46x20 size as the Hub, Trust and DI buttons, labels centered, and they snap flush beside, above or below each other (and those buttons) when dropped within 12 pixels. Default row: Hub, EB2 (x 160), SB (x 210), Trust, DI. Buttons still at the old starting spots move to the new row once.

### v2.10
- Action alerts audit: TP moves now stay on the bar until they land (EB2 had them finished the moment they were readied); an alert lasts until the move lands or is interrupted (capped by the alert time limit, default 10s, in the settings window); every monster on a bar gets its own alert, not just your target; trusts never alert; interrupted casts no longer leave an "Unknown" action; alert sounds actually play (sounds/warning.wav and critical.wav) for the monster you're fighting; one chat line per critical/dangerous move and no "Interrupted!" spam; overlay transparency fixed; emphasized abilities and the time limit are remembered.
- Last kill timer hides itself when there's nothing to count (no kill yet, or none that gave points in 5 minutes) and comes back on the next one. Setup mode still shows it for positioning.

### v2.9
- Debuff icons show a small tier badge in the top-left corner: III for Dia III, II for Slow II, F/D for Frazzle/Distract (FIII, DIII). Toggle with `//eb df badges` or in the settings window.
- A small dot in the icon's top-right corner marks a debuff strengthened by Quick Draw (e.g. Light Shot on Dia). The shot boosts the debuff without changing its wear-off timer, and Light Shot counts even when its Sleep has no effect (sleep-immune NMs). pDIF treats a Light Shot as a Defense change.
- Light Shot does one or the other: on a mob with Dia (or any damage-over-time effect) it only strengthens the Dia; on a mob with none it can put the mob to sleep, tracked as a sleep icon with a 60-second timer, removed when the mob wakes up.
- Last kill timer follows the points you're earning: Exemplar, else Capacity, else Limit, else Experience (whichever you've gained in the last 5 minutes), and shows which, e.g. "Last Kill (CP): 12s". It used to reset only on Exemplar points. Only your own gains count.
- Settings window (General): Chain saver on/off and its weapon skill, picked from the weapon skills you have now. Remembered between sessions, also when set with //eb kt chainsaver.
- Points: chained XP ("EXP chain #N!") now counts toward XP and its rate.
- Fixed: Blue Magic damage spells (Silent Storm, Water Bomb, Tenebral Crush, Sweeping Gouge, Paralyzing Triad, Entomb...) showed their debuff on every hit. They now show it only when the game reports the "Additional effect" landed. A mob that starts casting also drops any Silence EB2 thought it had.
- Scoreboard: a small Reset button on the footer row, right-aligned under the Total / Pct / DPS columns (shown while there's damage to clear), and "Reset the scoreboard" in the settings window's Scoreboard tab.
- Fixed: Bio landing on a Diaga'd mob left a stale Diaga icon (Diaga is now compared as Dia for overwrites, like Poisonga as Poison).
- Added the settings window (`//eb config`, or the Hub-style **EB2** button): every component's settings in one MacroBuilder-style window, built on the shared LinkUI toolkit. Changes apply immediately and are saved.
- Settings you change in the window are yours: job profiles no longer override them.
- Job-profile switching, the kill timer and alert toggles are remembered between sessions.

### v2.8
- Added the Scoreboard damage meter module (`//eb sb`).

### v2.7
- Added the Gil module (from giltracker): gil with a coin icon, draggable in setup mode, click the coin to hide/show the amount (for streaming), hidden in cutscenes, optional Scroll Lock hide key. Fixes giltracker's display vanishing after a click.

### v2.6
- Added the Points module: PointWatch's XP/merit/CP/EP readout with per-hour rates, Dynamis and Abyssea, plus a Sortie muffin (Gallimaufry) tracker with this run and best run. Passive only.

### v2.5
- Added the pDIF module with GearSwap auto-swap, and the Pet bar
- Added debuff icons with timers on the target bar (tracking ported from the Debuffing addon)
- Icons anchor to either end of the bar and slide sideways in setup mode
- Details panel for Helix/Kaustra damage, elemental damage bonuses and elemental shots

### v2.4
- Added the TargetInfo module (based on Arcon's TargetInfo addon), with its own draggable position

### v2.3
- `//eb set` now actually changes bar settings (it previously only redrew the bars)
- `//eb tracking` options now take effect and are saved; added `pets`
- Added the Limbus chest tracker module (ported from LimbusHelper v1.06): text-only, with its own draggable position

### v2.2
- Performance optimizations and memory management
- Enhanced error handling and stability  
- Modular architecture refactor
- Improved action alert system
- Better party/alliance tracking

### Previous Versions
- v2.1: Added job profiles and smart filtering
- v2.0: Introduced HP prediction and kill timer
- v1.x: Basic enemy bar functionality

## Credits

**Original Authors**: Mmckee, Akaden, Twisted, Linktri  
**Enhanced Version**: Claude (AI Assistant)  
**Limbus module**: Based on LimbusHelper by Kaius @ Bahamut and Linktri @ Asura  
**TargetInfo module**: Based on TargetInfo by Arcon (Copyright © 2013-2017, Windower; BSD 3-clause license)  
**Debuffs module**: Tracking from Debuffing (Xathe's Debuffed, Auk's Debuffing, Nsane's overhaul, maintained by Linktri; BSD 3-clause, see `licenses/Debuffing-LICENSE.txt`)  
**Points module**: Based on PointWatch by Byrthnoth (Copyright (c) 2014; BSD 3-clause, see `licenses/PointWatch-LICENSE.txt`); muffin tracking idea from Gallionaire by Staticvoid  
**Gil module**: Based on giltracker by sylandro (Copyright © 2017; BSD 3-clause, see `licenses/giltracker-LICENSE.txt`), including its coin icon  
**Scoreboard module**: Based on Scoreboard by Suji (BSD, see `licenses/scoreboard-LICENSE.txt`)  
**Target extras**: From Bars by Key (Keylesta@Valefor) (BSD 3-clause, see `licenses/Bars-LICENSE.txt`)  
**Odyssey resistances**: From SheolHelper by Marian Arlt (BSD 3-clause, see `licenses/SheolHelper-LICENSE.txt`)  
**Final alert**: Idea from the finalAlert addon  
**Status icons**: From XivParty's assets, which credit KenshiDRK's partybuffs  
**Framework**: Windower 4 for Final Fantasy XI

## License

This addon is provided as-is for the FFXI community. Use at your own discretion.

## Support

For issues or feature requests, refer to the Windower community forums or FFXI addon development communities.

---

*EnemyBar2, maintained by Linktri.*
