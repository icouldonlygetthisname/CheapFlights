# CheapFlights

The user's own addon, for WoW Forever only (`## Interface: 16001`). It deploys to the `_forever_` AddOns folder, not `_retail_`. README.md describes what it does and its commands.

## Why it exists

On Forever, a direct multi-hop flight can cost far more than flying to a stop and taking a second flight from there. Redridge → Menethil direct was about 15s, while Redridge → Ironforge → Menethil was about half that. Zygor and RestedXP always auto-take the direct flight.

## Things learned the hard way

- **Hook the flight map when it opens, not at login.** On Forever, `TaxiFrame` and `TaxiNodeOnButtonEnter` may not exist yet at `PLAYER_LOGIN`. A login-time `hooksecurefunc("TaxiNodeOnButtonEnter")` skipped itself without an error, and v1.0.0 showed no tooltips. Hook each `TaxiButtonN` with `HookScript` on `TAXIMAP_OPENED` instead, as ShortestPathForever does.
- **Don't trust Gethe's `forever` branch about which flight map Forever uses.** It's a Mainline-layout copy that holds both `TaxiFrame` and `Blizzard_FlightMap`. The real client shows the stock `TaxiFrame` (ShortestPathForever confirms this, and so did the in-game tooltip). The addon also hooks `FlightMap_FlightPointPinMixin`, just in case.
- **RestedXP marks its `.fly` step done as soon as you take off**, so it won't take the second leg. That's why the addon remembers a `pending` destination and takes the onward flight itself on the next `TAXIMAP_OPENED`.
- **Replace `TakeTaxiNode` at `PLAYER_LOGIN`, after the other addons' `hooksecurefunc`s.** That way their flight timers (RestedXP Timers, OneForAll Flights, Zygor LibTaxi) see the stop you actually fly to. Neither guide caches `TakeTaxiNode` in a local, so replacing the global works.
- Guide calls are detected with `debugstack(2)` containing `RXPGuides` or `ZygorGuides`.
- Prices are keyed by `TaxiNodeName` (English client) and saved **per character** (`CheapFlightsCharDB`). Reputation discounts make them differ between characters: 1.0.x kept one account-wide list, which mixed characters' prices. 1.1.0 drops that list on load. Settings stay account-wide in `CheapFlightsDB`.

## Checking

- `luac -p CheapFlights.lua`, then lua-language-server as in the workspace CLAUDE.md.
- Offline: load the SavedVariables file `CheapFlights.lua` with plain `lua` and run the same "two legs cheaper than direct" comparison. That shows which routes should be flagged.
- In game: `/cf debug` at a flight master.
