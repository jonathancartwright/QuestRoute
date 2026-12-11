<p align="center"><img src=".github/banner.png" alt="Party Quest Route: get your whole party through the zone without missing quests" width="100%"></p>

# Party Quest Route

Pick your quests, get a short route through them, and see where your party is on each one. For World of Warcraft: Forever.

Press Ctrl+M, type `/qr`, or click the minimap button. Ctrl+M replaces the game's music on/off key; change it under Options > Keybindings > Party Quest Route.

## Features

- **Plan your route.** Quests are grouped by zone, with a map preview you can zoom and drag. Quests that send you to another zone are marked.
- **Fastest order.** Builds a short route, always with a turn-in after its objectives. Reorder it however you like.
- **Navigation.** An arrow points to the current step and moves on as you finish. Numbered stops show on the world map.
- **Paths or venture.** Follow roads, flights and boats with Shortest Path Forever, or head straight there. `/qr venture` and `/qr paths`
- **Next steps on screen.** A small list of what's coming up, with as many steps as you like.
- **Pause and side trips.** Pause the route, or take a quick detour and have the route carry on afterwards.
- **Nearby quests.** Find quests in your zone you don't have yet, and go pick them up. Filters show profession, reputation, repeatable, holiday and low-level quests too.
- **Waits for your party.** If someone hasn't finished a step, the route stays on it and tells you who. Skip to move on anyway.
- **Party.** See who is missing a quest, share it with one click, and see what each person still needs.
- **Gathering.** With GatherMate2, pick herbs, ore and more, and follow a route through the nodes in your zone, or to the closest one if there are none. `/qr gather`
- **Plans.** Save routes, load them later, and send them to your group. Receivers can save their own route first and restore it afterwards. Friends without Party Quest Route can be sent the plan's quests instead.

## Install

1. Download `PartyQuestRoute-0.11.0.zip` from the [latest release](https://github.com/jonathancartwright/QuestRoute/releases/latest). Don't use the green "Code" button: that folder has the wrong name for the game.
2. Unzip it into your WoW Forever addons folder, usually `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`. You should end up with `AddOns\PartyQuestRoute\PartyQuestRoute.toc`. If you have an older `QuestRoute` folder there, delete it.
3. Install **QuestieDB** from CurseForge.
4. Restart the game, then type `/qr`.

## What you need

**The minimum: Party Quest Route and QuestieDB.** That gives you route planning, the arrow, party quest progress and route sharing. Each person in your group installs both.

| Addon | Needed? | What it provides |
| --- | --- | --- |
| Party Quest Route | Yes | Route planning, the arrow, party quest progress, saving and sharing routes |
| QuestieDB | Yes | Where quest monsters, items and turn-ins are |
| Shortest Path Forever | Optional | Travel directions using roads, flights and boats, in place of a straight line |
| OpenMap | Optional | Your route drawn on its seamless, zoomable world map |
| Queston Forever | Optional | Shows quest counts for friends who use Queston instead of Party Quest Route |

Only want to share quest progress and routes? Party Quest Route alone does that, but without QuestieDB some steps will have no location.

`/qr setup` shows which of these are installed and turned on.

## Commands

| Command | Does |
| --- | --- |
| `/qr` | Open or close the window |
| `/qr pause` | Pause the route |
| `/qr resume` | Carry on |
| `/qr nearby` | Quests you can turn in or pick up here |
| `/qr party` | Party quest progress |
| `/qr plans` | Saved and shared routes |
| `/qr setup` | Required addons and settings |
| `/qr skip` | Move the current step to the end |
| `/qr stop` | Stop navigating |
| `/qr arrow` | Show or hide the arrow |
| `/qr minimap` | Show or hide the minimap button |
| `/qr reset` | Put windows back where they started |

## Artwork

The paper, icons and banner were generated with Z-Image Turbo in ComfyUI.

## Credits

Party Quest Route works alongside these addons and includes none of their code or data:
[QuestieDB](https://github.com/Questie/Questie) by the Questie team and contributors,
[Shortest Path Forever](https://github.com/cjber/shortest-path-forever) by cjber,
[OpenMap](https://github.com/openmap-world/openmap) by its contributors, and
Queston Forever by hvnithecrevture / hwalflor.

## License

Copyright (C) 2026 Jonathan

This program is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. It is distributed without any warranty. See the `LICENSE` file.
