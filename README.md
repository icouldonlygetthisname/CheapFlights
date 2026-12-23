# CheapFlights

For **WoW Forever** (Interface 16001). On Forever a long flight that passes through several flight masters can cost far more than two shorter flights. For example, Redridge → Menethil Harbor direct costs about 15s, but Redridge → Ironforge followed by Ironforge → Menethil costs about half that. Zygor and RestedXP always take the direct flight. CheapFlights makes them stop halfway when that's cheaper.

## How it works

- **It learns prices.** Each time you open a flight master's map, the addon saves the price to every destination from that flight point (in `CheapFlightsCharDB`, per character, because reputation discounts make prices differ between characters). It can only suggest a stop whose price list it has already seen, so it gets more useful as you play.
- **It splits flights.** When you click a destination, or Zygor or RestedXP auto-takes a flight, the addon checks every flight point you can reach from here as a possible stop. If flying to the stop and then on to the destination is cheaper by at least 20% and 50c, it flies to the stop instead and says so in chat.
- **It continues at the stop.** When you open the flight master at the stop, it takes the onward flight to the guide's destination for you. RestedXP marks its fly step done on take-off, so the guide won't do it. A continuation expires after 30 minutes.
- **It lists cheaper routes in chat.** Opening a flight map prints one line with every cheaper split it knows from there.
- **It adds a tooltip line.** Pointing at a destination on the flight map shows the cheaper route, if it knows one, for when you're flying by hand.

Hold **Shift** while the guide flies, or while opening the flight master, to skip the addon that once.

## Commands

| Command | Effect |
| --- | --- |
| `/cf` | Status |
| `/cf on` / `/cf off` | Turn it on or off |
| `/cf guides` | Split only flights a guide takes |
| `/cf all` | Also split flights you click yourself (the default) |
| `/cf min <percent>` | The minimum saving needed before it splits a flight |
| `/cf announce` | Turn the chat list of cheaper routes (printed when a flight map opens) on or off |
| `/cf cancel` | Drop the pending onward flight |
| `/cf debug` | At a flight master: list each destination, its price, whether prices from there are known, and any cheaper split |

## Notes

- It replaces the global `TakeTaxiNode` at `PLAYER_LOGIN`, after every addon has loaded. Other addons' flight timers (RestedXP, OneForAll, Zygor's LibTaxi) therefore see the stop you actually fly to.
- Each character learns its own prices, so a new character starts with none, even where another character has already flown.

## Deploy

```
robocopy E:\VScode\CheapFlights "E:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\CheapFlights" /E /XD .git
```
