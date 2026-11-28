# Changelog

## 0.1.17
- Compact tracker: removed the hover tooltip.
- Compact tracker: the route selector list no longer closes by itself, so you can pick Best, Alternative or Hearthstone.

## 0.1.16
- Compact tracker: new route selector next to the title. Click it to switch between Best, Alternative and Hearthstone, each with its time.
- Compact tracker: removed the close button and the skip step / shift shortcuts. Right-click now just closes the window.
- Main window: removed the Cancel route, Re-plan and Scan flight map buttons. Only the Tracker button is left.

## 0.1.15
- Hearthstone route: a third option next to Best route and Alternative. The addon reads where your Hearthstone is bound and its cooldown, uses it as the first step and plans the rest from there. The quickest of the three options is highlighted.
- If the Hearthstone is on cooldown, its remaining time is added to the route; the option is unavailable if you have no Hearthstone or the bind location is unknown.
- New commands: `/pg hearth` (select the Hearthstone route) and `/pg bind` (save your position as the Hearthstone location, for inns the addon can't place by itself).

## 0.1.14
- Alt+Click anywhere on the open world map (zone or city) routes to that zone and opens the tracker. If the zone has no flight point, the closest one to the clicked spot is used.
- Removed the flight point click detection and the `/pg pins` and `/pg focus` commands.

## 0.1.13
- Shift+Click on a flight point in the world map starts the route right away (a plain click still shows the "Track in PathGuide" button).

## 0.1.12
- Fixed a Lua error in `/pg focus` when no tooltip was shown.

## 0.1.11
- World map: the flight point under the mouse is now detected from the tooltip and the hovered frame, so the "Track in PathGuide" click works with any map icon type.
- New `/pg focus` command to see what the game reports under the mouse.

## 0.1.10
- Click a flight point on the world map and choose "Track in PathGuide" to start the route and open the tracker.
- Compact tracker: removed the round logo and added more space under the title.
- New `/pg pins` command to list the flight points the addon sees on the open map.

## 0.1.9
- Main window header uses the logo lettering instead of plain text.

## 0.1.8
- New logo: eagle emblem on the minimap button, the main window, the compact tracker and the AddOns list.

## 0.1.7
- Horde support: faction detected automatically (Horde flight network, Orgrimmar / Undercity / Grom'gol zeppelins, Horde destination list).
- Flights inside one zone show the villages ("Booty Bay > Grom'gol").

## 0.1.6
- Renamed from Best Route to Path Guide (commands `/pg`, `/pathguide`, `/route`). Saved data starts fresh.

## 0.1.5
- Compact tracker shows short text: "Fly to X", "Boat to Y".

## 0.1.4
- Best route / Alternative route toggle; footer buttons re-laid out.

## 0.1.3 and earlier (as Best Route)
- Zone labels, merged flights, Watchdog-style UI, learned flight points, planner over the Forever flight network.
