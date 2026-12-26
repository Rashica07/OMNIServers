# Step 6: built (2026-12-26)

Phases are in [design.md](design.md), section 12.

## Done in both apps

- One page frame (760 wide, 900 with a chart), text and icon sizes by role (a test fails on a hand-written size).
- The four windows: Add a server, Change version or loader, Duplicate (Mac only), Move to OMNIHost.
- A question before restoring or deleting backups, snapshots, worlds, files, mods and add-ons, and before removing
  Cross-play, in the same words (a test compares them). Not asked: deleting a saved port preset (both apps).
- Mac: the port preset buttons are even rows of three, so no name is cut off.
- Settings: General, Privacy, Account, Updates, Java, Backups, Diagnostics, About, with the server page's rows.
- Permission questions: router port (both), Playit, other devices, lid closed (Mac, where the switch exists).
- Windows/Linux: a backup is taken and checked before a version change, as the Mac already did.

Tests: Mac 554 pass, 2 fail (the old backup-cleanup tests), 6 live tests skipped. The 4 launch tests passed earlier
on 2026-12-26 and fail since the screen locked (the likely reason: they need to bring a window to the front).
Windows/Linux 750 pass, then the router sentence changed and the 113 page and window tests passed again.

## After step 6 (2026-12-26): the four UI complaints and steps 7 to 9

- Window buttons: macOS's own, at its own place. The code that moved them is deleted, and so are the toolbars of two
  pages (server Settings and Add-ons): a toolbar on the main window moves the buttons 10 points in and down (measured
  with a small test app). A test keeps toolbars to sheets. In the real app only the main window's first page was compared.
- Sidebar button: one spot in both widths, both apps. The sidebar glides open and shut.
- Movement: the list is in design.md section 4. Step 9's report is [consistency.md](consistency.md).
- Website: looked at in WebKit at 390, 820 and 1440 px, dark and light. Fixed: footer links wrapping on a phone, the 404
  page's buttons touching its text, the questions list filling only part of the row.
- Tests: Mac 556 pass, 2 fail (`testPruneKeepsNewestAndSparesPreRestore`, `testPruneKeepsRecentWindowAndThinsOlderToOnePerDay`,
  unchanged test and code), 6 live tests skipped. The 4 launch tests did not run: the screen was locked.
- **The new Mac build is not in `/Applications`.** Over SSH the signing key is locked, and an unsigned build cannot load
  the updater library. `KIQA APPS/Install OMNIServers (new look).command` builds, signs and installs it at the Mac.

## Not done

- **Not looked at on real Windows or Linux.** Nothing there has been run.
- **Not tried on a real server:** version change, duplicate, move to OMNIHost, the router and Playit.
- Keyboard and VoiceOver walk-through.
- Asking before notifications and before the first search for other computers (design.md section 9).
- After "Don't allow" on the router, no manual steps are shown.
- New servers still go to `Documents/CraftPanel Servers` (the real folder; renaming it must not move anyone's servers).
- The site and `README-linux.txt` say Linux has no in-app updates, but `AppUpdater.cs` handles `linux-v` releases.
- `_before-step6/` holds copies from before the night's edits; it can be deleted.
