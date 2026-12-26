# Step 9: what still does not match (2026-12-26)

The plan is in [design.md](design.md), section 12. This is the pass over all four: Mac, Windows/Linux, Android, website.

## What matches

- Colours come from one file (`design-tokens.json`); `python3 scripts/gen_tokens.py --check` passes. No old orange and no
  old font (Space Grotesk, Instrument Sans, JetBrains Mono) is left in the apps or the site.
- Mac and Windows/Linux: same sidebar, sidebar button, Overview, create flow, server page, permission questions and words.

## Mac and Windows/Linux pages that hold different things

The controls, sizes and colours match. These pages still hold different cards in a different order. Making them the same
means rebuilding those pages, which has not been done.

| Page | Mac | Windows/Linux |
|---|---|---|
| Server settings | starts with Launch, then Move to OMNIHost | starts with General (name, folder, message of the day), then OMNIHost |
| Network | "Tell your friends to join" with a QR code; preset rows of three | "How friends join", no QR code there; presets wrap |
| Players | Remote console, Message players, Ops | Online now, Add a player, Everyone who has played |
| Worlds | a "Bring in a world" card | one Worlds card with an "Add a world" menu |
| Backups | two tabs and Smart retention | one page with "Keep the newest" |
| Add-ons | Browse and Installed tabs, Modrinth and CurseForge | Browse card, then Installed card |
| Change version | a drop-down list | search, list and a Snapshots box |
| Performance | two charts, longer ranges, its own "Server is off" card | one chart, 1m to 4h |

Also: Java rows say "Reveal" on the Mac and "Remove" on Windows/Linux. Windows/Linux has no Touch ID or remote access.

## Android

Same colours, font, crimson buttons, corners, status square, cube and status words. It stays dark only, as before. Differences:

- Tile values are 16 bold, not 26: a software name does not fit at 26 on a phone. Tiles stand two by two.
- While a server is starting the button says "Starting…" and can't be pressed; on the Mac it can be pressed to stop.
- A server page can say "Nobody online" or "Nothing printed yet" for a moment before the data arrives.
- "Probe guest Java" shows no spinner. Some things to tap are 36 to 40 dp high, under Android's advised 48.

## Movement

- Both desktop apps: sidebar, page change, a server arriving, the chosen row, new rows of backups, installed add-ons
  and mods, console warnings, the picture while a server is created, dialogs, menus, hover and press.
- Mac only: a removed row fading out, and the shake on a server type that can't run on a Mac.
- Windows/Linux moves nothing in Light mode. The Mac keeps only fades with "Reduce motion".

## Smaller things

- Player pictures in Chat have a colour worked out from the player's name, so it is not one of the token colours.
- Website: the comparison table scrolls sideways on a phone. The site and `README-linux.txt` say Linux has no in-app
  updates, but the updater code handles Linux releases; nobody has tried it on a Linux PC.
- The site's little picture of the app is drawn in HTML, so it has to be changed by hand when the app changes.

## Not looked at

- Windows and Linux on real PCs (tested without a screen, on the Mac).
- Android on a phone or emulator: only drawings made on the Mac.
- Keyboard and VoiceOver walk-through.
- A real server: create, version change, duplicate, move to OMNIHost, router, Playit.
- The new Mac build in `/Applications` (see `phase6-worklist.md`).
