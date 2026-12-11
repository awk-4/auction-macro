# auction-macro

Repeats the "put an item up for auction" steps in a Roblox game's Auction House until Backspace is pressed.
Made for Roblox full screen on a 1920 x 1080 Mac screen.

## Files

- `main.swift` — the macro (`auction-lister`)
- `hotkey.swift` — small helper: pressing `'` in Roblox starts the macro
- `settings.txt` — what to list
- `build.sh` — builds the macro

## Settings (`settings.txt`)

```
slot=2          which square, counted left to right, top to bottom, 6 per row
start=600000    starting price
buy=800000      buy now price (0 or none = click NO BUY NOW)
minutes=15      15, 30, 60 or 120
running=on      off = the macro does nothing
```

## Build

```
swiftc -O main.swift -o auction-lister
swiftc -O hotkey.swift -o auction-hotkey
```

The app that starts it needs Accessibility permission (System Settings > Privacy & Security).

## Use

Start `./auction-hotkey` once. In Roblox, with the Auction House Sell tab open, press `'` to start and Backspace to stop.
It only clicks while Roblox is the front app.
