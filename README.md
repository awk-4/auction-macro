<h1><img src="images/app-icon.png" width="56" height="56" align="center" alt=""> Auction Macro</h1>

<p><img src="images/anime-pixel-legends.png" width="40" height="40" align="center" alt=""> For <b>Anime Pixel Legends</b> on Roblox</p>

A small app for Mac and Windows that repeats the "put an item up for auction" steps in a Roblox game's Auction House until it gets in or you stop it.
Made for Roblox in full screen. Measured on 1920 x 1080; other screen sizes are scaled from that.

## Download

**Mac:** get `auction-macro-mac.zip` from Releases, unzip it and open `Auction Macro.app`.
The first time, right-click the app and choose Open, then allow it in System Settings > Privacy & Security > Accessibility.

**Windows:** get `auction-macro-windows.zip` from Releases, unzip it and open `Auction Macro.exe`.
If Windows shows "Windows protected your PC", click More info, then Run anyway.

## Use

<img src="images/app-window.png" width="465" alt="The Auction Macro window: Slot, Starting price, Buy now price, Minutes, and the On, Off, Start and Stop buttons">

1. Fill in Slot (which square, counted left to right, top to bottom, 6 per row), Starting price, Buy now price (0 = no buy now) and Minutes (15, 30, 60 or 120).
2. In Roblox, open the Auction House Sell tab.
3. Press `'` or Start to start, Backspace or Stop to stop.

On / Off decides whether the `'` key starts it. While On, the app keeps listening after its window is closed.
It only clicks while Roblox is the front app.

## Files

- `windows.cs`: the Windows version (window and macro in one file), built by `.github/workflows/windows.yml`
- `ui.swift`: the Mac window
- `main.swift`: the Mac macro (`auction-lister`)
- `build-app.sh`: builds `Auction Macro.app` for Apple-chip and Intel Macs
- `AppIcon.icns`: the icon
