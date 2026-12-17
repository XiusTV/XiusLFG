# Changelog

## [1.0.1]

### Fixed
- Browse chrome uses translucent Group Finder art + tooltip borders instead of flat charcoal fills.
- Has/Needs filters show stock tank/heal/dps role icons (UI-LFG-ICON-ROLES coords), not oval check/slash chrome.
- Removed SetResizable/StartSizing/SetMovable on Blizzard LFGParentFrame to stop ADDON_ACTION_FORBIDDEN on List Self / dungeon queue; drag and resize are point/cursor based; stock size restore stays deferred.

## [1.0.0]

### Added
- Role selection and quick self-listing across Dungeons, Raids, Quests & Zones, Battlegrounds, and Custom activities.
- Dual-pane Group and Solo Player browser with role breakdowns and level, role, activity, and distance sorting.
- Category, activity, playstyle, class icon, role, and level-range filtering with one-click reset.
- Integrated LFG Whispers inbox drawer (`Whispers`) and detachable Details panel showing group roster and listing notes.
- Customizable join-request and recruit whisper templates with dynamic tokens (`[level]`, `[class]`, `[role]`, `[activity]`, `[location]`, `[groupsize]`).
- Configurable modifier click (`Ctrl + LMB`) to hide unwanted listings for the session.
- Full settings integration under **Xius Core** (`/xius`) and `/xlfg` slash command.
- Combat-safe and secret-value-guarded architecture using shared `XiusCore` services.
