# Changelog

## [1.2.0]

### Added
- Integrated Chat / Whisper Messenger module (Modules/Chat/) with lockdown whisper lineID capture and post-combat replay.
- Queued outgoing whispers during chat/combat lockdown, failed-whisper detection (ERR_CHAT_PLAYER_NOT_FOUND_S), and UTF-8 / hyperlink-safe 255-byte message splitting.


## [1.1.0]

### Added
- Guild Blacklist in **Custom Whispers** to ignore specific guilds in Browse listings and whispers, with optional automatic whisper replies using `[guild]` and `[reason]` tokens.
- Right-click **Ignore Guild** option in Browse listings when a player's guild is known.

### Fixed
- Invite and join whispers now fill `[activity]` from your queued or selected dungeons instead of picking the first dungeon on the other player's listing.
- Fixed Custom Whispers settings page not refreshing immediately after adding or removing a blacklisted guild.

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
