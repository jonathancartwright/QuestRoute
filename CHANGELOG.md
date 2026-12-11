# Change log

## 0.11.0

- New choice between staying on travel paths and venturing. Venture keeps the arrow and the map line but points straight there, without Shortest Path's road-by-road route. Untick "Stay on travel paths" in Setup, or type `/qr venture` (`/qr paths` to switch back). Trips that need a boat or zeppelin still show the way.

## 0.10.0

- New Gather tab (needs GatherMate2): pick herbs, ore, fishing spots or treasure, tick the ones you want, and follow a route through them in your zone. If your zone has none, it tells you where the closest one is and points you there.

## 0.9.4

- Hide the on-screen navigator with the X on it, in Setup, or with `/qr arrow`.
- The "waiting for your party" warning has moved from the navigator to the next steps list. It shows there even if you've turned the list off.

## 0.9.3

- When you move to another step, the game's focused quest and the preview map move with it. Turn this off in Setup.

## 0.9.2

- New name: Party Quest Route. `/qr` still opens it.
- The addon folder is now `PartyQuestRoute`. Delete the old `QuestRoute` folder. To keep your saved plans, rename `QuestRoute.lua` to `PartyQuestRoute.lua` in your `WTF` SavedVariables folders while the game is closed.

## 0.9.1

Safety and smoothness, after a review of the code.

- Only messages from your group are read. Before, a stranger could whisper your addon a fake route or fake quest progress.
- Limits on how much another player's addon can send, and one route pop-up per person every 10 seconds.
- The Nearby search now takes only a few milliseconds of each frame, to avoid stutter on slower computers.

## 0.9.0

- Sharing a plan with someone who doesn't have Quest Route? It now offers to share the plan's quests with them, one click each.

## 0.8.0

- New icon and minimap button: three party pins on a map.
- The route waits when someone in your party hasn't finished a step, and tells you who. Skip, or click the step list, to move on anyway. Turn it off in Setup.

## 0.7.0

- New look: a torn, aged-paper window and step list with a calm centre that's easy to read, a compass icon, and a new minimap button.

## 0.6.1

- Press Ctrl+M to open Quest Route. This replaces the game's music on/off key; change it in Options > Keybindings > Quest Route.

## 0.6.0

- Nearby tab: tick boxes to also show profession, reputation, repeatable, holiday and low-level quests.
- Preview map: scroll to zoom, drag to move, click a zone on a continent map to open it, right-click to go back.

## 0.5.0

- On-screen list of your next steps. Choose how many in Setup. Click one to do it now.
- Pause your route and resume it later.
- Nearby tab: finished quests ready to turn in, and quests in your zone you don't have yet. Go takes you there, and your route carries on afterwards.

## 0.4.1

- Easier to read: lighter background, darker text and a larger font.

## 0.4.0 (first public release)

- Pick quests grouped by zone, with a map preview and a warning for quests that leave the zone.
- Build the quickest order, or arrange the steps yourself.
- Arrow navigation and numbered stops on the world map. Works with Shortest Path Forever and OpenMap.
- Party tab: who needs a quest shared, and what each person still has to do.
- Save, load and share routes. Receivers are asked to save their own route and reminded to restore it.
- Setup tab that checks for required addons.
- Parchment-style window and a minimap button.
