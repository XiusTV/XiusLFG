# Wuber and Wyft ride protocol

Read-only references are the installed Wuber 4.2.0 and Wyft 2.9.33 copies. Protocol files are Core/Base.lua, Net/Base.lua, Net/Transport.lua, Net/Inbox.lua, Net/Beacons.lua, Net/Requests.lua, Net/Rides.lua and Net/Portal.lua in each folder.

| Mode | Ride prefix | Crew prefix | Discovery channel namespace |
|---|---|---|---|
| Wuber and Wyft Open Market | WUBER | WUBERT | WuberNet and the Wuber channel rotation |
| Wyft Exclusive | WYFT | WYFTT | WyftNet and the Wyft channel rotation |

Both use `kind~1~field~field` over SendAddonMessage. Empty fields are positional. Senders remove bars, normalize whitespace and truncate text on UTF-8 boundaries. Individual text fields start at 60 bytes, with the text budget shrinking by 8 bytes to meet the 255-byte message limit. Numbers are encoded as whole numbers. Ride IDs are six ASCII letters. Whisper targets use dash-separated name components.

| Room | Stock traffic |
|---|---|
| CHANNEL | D, X, Q, W, U, VG, H, E and network control extensions, on the Wuber/Wyft custom network channels. The rotating names combine the brand, Ride/Lift/Road/Trip/Fare/Route/Wheel/Lane/Mile/Path/Hop/Way, the faction suffix a/h/x, and a round suffix starting at 2. Legacy and community discovery channels also exist. |
| WHISPER addon | Direct discovery replies and ride exchanges, plus gossip, prices, portals, travel, voucher and crew extensions. |
| PARTY, RAID, GUILD addon | Q and K on the ride prefix. Crew traffic uses the separate crew prefix over PARTY, RAID and WHISPER. |
| Plain WHISPER | Stock client templates, manual booking and thank-you text. SAY and YELL are human adverts and observations, outside the serialized booking exchange. |

Stock Net.Base defaults include a 4-message burst, 1 message/second refill, 40 queued messages, 150-second driver expiry, ~60-second beacons with 10 seconds of jitter, 5-second beacon gap, 20-second discovery query gap, and one request retry at 8 seconds followed by a 40-second request timeout. Driver Q replies are normally spaced 15 seconds apart.

## Ride messages

| Kind | Fields in wire order |
|---|---|
| D | destination, UI map ID, normalized x × 1000, normalized y × 1000, copper, service, state, team size, seats, faction A/H, client version, badge, queue, channel flag, realm, listed flag, summoner, danger level:seconds, pass flag, emblem, mean summon time, rank, note, on-call flag, VIG flag, order, scale, riders ahead, ruleset, glow, guild-house flag, realm claim, Wuber Hour, VIG proof, scale bridge, and optional extension field 36. |
| X | Sign-off. A transport order may occupy field 26. |
| Q | Query flags and optional extensions for versions, cold requests, realm claims, destination calls and known rows. A bare Q requests legacy discovery. |
| R | ride ID, destination, requested copper, rider tier, rides, client version, Wyft voucher or empty, offer copper or empty, optional g for a grouped repeat. |
| A | ride ID, accepted copper, ETA, optional voucher accepted flag, optional Wuber Hour flag. The fifth field retains the empty fourth slot when needed. |
| N/C | ride ID, optional reason. Stock cancel reasons include t for timeout and n for rejecting a summon. |
| P | ride ID, queue position (1–40), ETA in seconds. |
| S | ride ID, stage, optional payee and crew. Stages include invited, summoning, portal, arrived, paid, done and failed. Gift and crew are special stages. |
| G | ride ID, ritual phase q/t/c/h/s/f/w, clicks so far, clicks needed, caster, danger. |
| Y/L/T | ride ID for summon accepted or landed. T appends the star rating. |
| U | ride ID, BALLER mode 0 off / 1 on / 2 tip paid / 3 hide cosmetic / 4 advertise remaining cosmetic time, optional seconds or tip fields. |
| B | Booking notice that suppresses further discovery replies to the rider. |

Wuber asks 10,000 copper or more when setting a regular fare and recognizes incoming fares at 5,000 copper and above. Wuber Hour uses 6,700 copper. Wuber can explicitly agree to a zero-copper gift. Wyft permits fares starting at zero. Its optional D field 36 can restore an actual sub-5,000 fare when field 5 carries a 5,000 compatibility value. G-prefixed field 36 can instead carry a group size. A is the agreed fare. Xius rejects an acceptance above the rider's chosen maximum or explicit offer. Its R packet advertises the legacy 2.3.0 ride capability level so stock drivers can send G ritual updates.

## Placement

The Rides subtab uses XiusCore settings controls and the existing XiusLFG account root. Protocol, session/transport and options code load ahead of Options.lua in both manifests. The shared toggle covers both Wuber and any Wyft client using Open Market because they intentionally share the same prefix. The Wyft Exclusive toggle covers the separate private network. No additional global or per-character SavedVariables are required.

## Interoperability boundary

The ride exchange supports discovery, fixed or offered fares, acceptance, progress, cancellation, completion, and rider acknowledgements. The stock crew protocol, voucher redemption, BALLER tips and cosmetics, delivery orders, gifting rules beyond plain zero fares, automatic group/trade/cast actions, proof and reputation, and the stock automatic channel rotation/federation are separate features. Xius can use already joined network channels or an explicit discovery channel. The stock addon source remains read-only.
