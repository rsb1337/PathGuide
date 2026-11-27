<p align="center"><img src="assets/logo.png" alt="Path Guide" width="220"></p>

# Path Guide

Travel planner addon for **WoW Forever**, for **Alliance and Horde** (detected automatically). Pick a destination zone and Path Guide finds the fastest mix of walking, flight paths, boats, zeppelins and the Deeprun Tram, using only the flight points your character has unlocked.

## Features
- **Best route and Alternative route**: the fastest plan and a genuinely different second option (fewer connections, more time in the air).
- **One step per flight**: "Fly: Wetlands > Eastern Plaguelands", with the real connections shown only as small info ("via Ironforge").
- **Uses your flight points**: learned when you open a flight master map. Without a point, the plan sends you walking the fastest way.
- **Boats, zeppelins and tram** with average wait times.
- **Per character**: each character keeps its own list of learned flight points, and the faction is detected automatically.
- **Zone names, not village names**: Wetlands, Dustwallow Marsh, Darkshore. The village appears as a small hint.
- **Alt+Click on the world map**: open any zone or city map and Alt+Click to route there and open the tracker.
- **Compact tracker** ("Fly to Dustwallow Marsh", "Boat to Wetlands") and a main window with full detail.
- Step progress detected automatically; right-click the tracker to skip a step.

## Install
Copy the `PathGuide` folder into `World of Warcraft\_classic_beta_\Interface\AddOns\` and type `/reload`.

## Commands
`/pg` opens the window. `/pg to <zone>`, `/pg stop`, `/pg replan`, `/pg skip`, `/pg alt`, `/pg best`, `/pg route`, `/pg known`, `/pg tracker`, `/pg lock`, `/pg unlock`, `/pg reset`.

## Notes
Distances and flight times are estimates, so the totals are approximate. Open the flight master map once on each character so Path Guide learns your flight points.

## Changelog
See [CHANGELOG.md](CHANGELOG.md).
