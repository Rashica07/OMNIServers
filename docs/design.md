# OMNIServers design (justOS family)

Status: **approved by Kiqa on 2026-12-25, with crimson main buttons. Phase 1 (section 12) is built** in the Mac and the Windows/Linux app. The list of every screen and how it looked before is in [ui-inventory.md](ui-inventory.md).
This file is the source of truth for how OMNIServers looks and behaves. The colour values themselves are in [design-tokens.json](design-tokens.json); `scripts/gen_tokens.py` writes them into both apps and the website. The old `docs/DESIGN_TOKENS.md` (the orange CraftPanel palette) is gone.

Every value below is marked with where it comes from:

- **UI** = just UI, the web library behind ui.justapps.it (`@justapps-it/ui` 0.1.2)
- **OS** = justOS's own native kit and design guide. Used where just UI has no value, mainly light theme and tested greys
- **OMNI** = not defined by either, so this is our proposal, using the closest existing value

## 0. Words used here

| Word | Meaning |
|---|---|
| Token | A named design value, for example "main text colour". Screens use the name, so changing the value once changes it everywhere |
| Component | A reusable piece of interface: a button, a switch, a list row |
| Glass / pane | A see-through dark panel with a picture behind it |
| Radius | How round a corner is, in points (pt). "Pill" means fully round ends |
| Accent | The one colour that marks the main action |
| Contrast | How easy text is to read on its background. 4.5 or more is the accepted minimum for normal text |
| Focus ring | The outline that shows which control the keyboard is on |
| State | How a component looks in a situation: hovered, focused, disabled, loading, empty, error |

## 1. The look in short

1. The app is **two dark glass panes** (sidebar and content) with a small gap, over a quiet picture.
2. **Crimson is the one action colour.** The main button is crimson with white text, and people can pick another accent. Everything else is white and grey, and what is selected is grey too. Other colours are kept for state: green running, yellow warning, red error.
3. **The corner game.** Items that belong together sit 3 to 4 pt apart. Corners on the outside of the group are large, corners that touch a neighbour are small. The selected item becomes a pill and its neighbours round slightly towards it.
4. One font (Allo), one icon set (Lucide), soft movement that slows at the end.

## 2. Decisions

| # | Clash | Decision | Why |
|---|---|---|---|
| D1 | Our main button is crimson `#C83246`. In just UI it is white | **Crimson by default** (Kiqa, 2026-12-25). White is one of the nine accents people can choose | It is the brand colour. Crimson is close to danger red, so a dangerous button is never a filled one: it is a red tint with red text, and its words name the action |
| D2 | We have 4 themes. just UI is dark only, justOS has dark and light | **Dark and Light, plus an accent choice.** Midnight becomes Dark + Blue, Sunset becomes Dark + Yellow, and existing choices are converted | Nobody loses their colour, and we maintain two palettes instead of four |
| D3 | just UI puts Dolomites photos behind the glass | **Our own picture:** the OMNI cube, blurred and darkened | Those photos are justOS's identity, and Minecraft artwork belongs to Mojang |
| D4 | On Mac, a running Java server gets a public internet tunnel as soon as its page is open, without asking | **Ask the first time**, including people who already use the app | See section 9. It breaks the justOS rule and contradicts our own website |

## 3. Colour tokens

Existing names are kept on every platform (SKILLS.md forbids casual renames), only values change. "New" marks a token that has to be added.

| Role | Dark | Light | From | Mac `CPColor` | Desktop `Cp.` | Android `OmniColor` | Site |
|---|---|---|---|---|---|---|---|
| Behind the panes | `#07090E` + picture | `#EAEAEE` + picture | UI / OMNI | `backdrop` (new) | `Backdrop` (new) | `bg` | `--bg` |
| Content pane | `#0C0E14` 86% | `#F7F7F9` 91% | OS | `bg` | `Bg` | `bg` (solid) | `--pane` (new) |
| Sidebar pane | `#10121A` 84% | `#EAEAEE` 91% | OS | `surface` | `Surface` | `surface` | `--surface` |
| Card, row | white 3.5% | black 3% | UI + OS | `surface2` | `Surface2` | `surface2` | `--surface-2` |
| Card, row hovered | white 5.5% | black 5% | UI / OMNI | `surface3` | `Surface3` | `surface3` | `--surface-3` |
| Selected item | white 16% | black 10% | UI + OS | `surface4` | `Surface4` | `surface4` | `--selected` (new) |
| Menus, toasts, sticky headers | `#0D0F16` 96% | `#F4F4F7` 96% | UI / OMNI | `overlay` (new) | `Overlay` (new) | `overlay` (new) | `--overlay` (new) |
| Solid version (glass off) | `#17171D` | `#F7F7F9` | UI / OS | `solid` (new) | `Solid` (new) | not needed | `--solid` (new) |
| Text field | black 45% | white 75% | UI + OS | `field` (new) | `Field` (new) | `field` (new) | `--field` (new) |
| Console | `#08090D` | same as dark | OS / OMNI | `console` | `Console` | `console` | `--console` (new) |
| Console text: main / second / third, line | `#FFFFFF` / `#B4B4BC` / `#A6A6AE`, white 12% | same as dark | UI + OS | `consoleInk` `consoleDim` `consoleFaint` `consoleLine` | `ConsoleInk` ... | later | later |
| Console colours: OK / warning / error / command | `#4ADE80` / `#FCD34D` / `#F87171` / `#F0707F` | same as dark | UI / OMNI | `consoleOk` `consoleWarn` `consoleBad` `consoleAccent` | `ConsoleOk` ... | later | later |
| Soft line / line / strong line | white 9 / 12 / 24% | black 6 / 10 / 20% | UI, light OS / OMNI | `lineSoft` `line` `lineStrong` | same | same | `--line` `--line-strong` |
| Main text | `#FFFFFF` | `#1D1D1F` | UI + OS | `ink` | `Ink` | `ink` | `--ink` |
| Second text | `#B4B4BC` | `#4E4E54` | OS | `inkDim` | `InkDim` | `inkDim` | `--ink-2` |
| Third text | `#A6A6AE` | `#59595F` | OS | `inkFaint` | `InkFaint` | `inkFaint` | `--ink-3` |
| Disabled | the control at 40% | same | OS | `inkGhost` | `InkGhost` | `inkGhost` | `opacity: .4` |
| Accent (D1) | `#C83246` | `#C83246` | OMNI | `accent` | `Accent` | `accent` | `--accent` (new) |
| Accent hovered / pressed | `#B42D3F` / `#A02838` | same | OMNI, 10% and 20% darker | `accentHover` `accentPress` | same | later | later |
| Accent as text or icon | `#F0707F` | `#962634` | OMNI | `accentSoft` | `AccentSoft` | `accentSoft` | later |
| Text on accent | `#FFFFFF` | `#FFFFFF` | OMNI | `onAccent` | `OnAccent` | `onAccent` (new) | `--on-accent` (new) |
| Running, success | `#4ADE80` | `#176A35` | UI, light is our current value | `ok` | `Ok` | `ok` | `--ok` |
| Warning | `#FCD34D` | `#6E4C00` | UI, light is our current `warnSoft` | `warn` | `Warn` | `warn` | `--warn` (new) |
| Error | `#F87171` | `#B0243A` | UI, light is our current value | `bad` | `Bad` | `bad` | `--bad` (new) |
| State background / border | state colour 10 to 14% / 25 to 30% | same | UI | `okMuted` ... | `OkMuted` ... | same | derived |
| Danger button | `#EF4444` 14%, border 30%, text `#FCA5A5` | `#B0243A` 10%, border 30%, text `#991F32` | UI / OMNI | `danger...` (new) | `Danger...` (new) | same | not used |
| Keyboard focus ring | `#FFFFFF` | `#1D1D1F` | UI | `focus` (new) | `Focus` (new) | later | later |
| Chart line (CPU, one series) | `#0A84FF` | same | OS | `chart` (new) | `Chart` (new) | later | later |

**Accent choices** (OS): Neutral, Purple `#8652FF`, Blue `#0A84FF`, Teal `#30B0C7`, Green `#30D158`, Yellow `#FFB020`, Orange `#FF6A14`, Pink `#FF375F`. We add one, **Crimson `#C83246`**, and it is the default. Text on an accent is black or white, whichever has more contrast. justOS paints selected items in the accent; we keep them grey, so the accent always means "this does something". Other accents get lighter on hover, because their text is black.

**Not defined anywhere, so proposed:**
- *Info blue.* Neither system has an "info" state. Informational messages become neutral (`info` `infoSoft` `infoMuted` hold the greys), and blue is used only for chart lines (`#0A84FF`).
- *just UI's greys `#888` and `#666`.* On our panes they score 3.4 to 5.2 and 2.1 to 3.2, too low for small text. We use justOS's greys, which score 4.4 to 8.9.
- *State colours in light.* justOS defines one set only. Its green on a light pane scores 1.2 to 1.5, which is unreadable, so our current light values stay.

### Measured contrast

Text on a card, with the picture behind it at its darkest (black) and brightest (pure white, worse than we will ever ship):

| Text | Content pane | Sidebar pane |
|---|---|---|
| `#FFFFFF` | 18.3 to 11.9 | 17.8 to 10.5 |
| `#B4B4BC` | 8.9 to 5.8 | 8.6 to 5.1 |
| `#A6A6AE` | 7.6 to 4.9 | 7.4 to 4.4 |
| `#4ADE80` | 10.5 to 6.8 | 10.2 to 6.0 |
| `#F87171` | 6.6 to 4.3 | 6.4 to 3.8 |

The brightest case is a limit test, not a goal. Some values there fall under 4.5 (error text 3.8, third text 4.4), so **our picture gets a brightness limit**, and the automatic test uses the brightest and darkest pixels of the picture we really ship.

Light theme, text on a card, picture black to white:

| Text | Content pane | Sidebar pane |
|---|---|---|
| `#1D1D1F` | 12.1 to 14.8 | 10.8 to 13.4 |
| `#4E4E54` | 5.9 to 7.3 | 5.3 to 6.6 |
| `#59595F` | 5.0 to 6.1 | 4.5 to 5.5 |
| `#176A35` | 4.8 to 5.9 | 4.3 to 5.3 |
| `#B0243A` | 4.8 to 5.9 | 4.3 to 5.3 |

The light green and red fell just under 4.5 on their own tinted badges over the real picture (4.3 and 4.2), so words in those colours use a slightly darker `okSoft` `#166432` and `badSoft` `#A42136`, and danger buttons `#991F32`. The test `LookTests.cs` checks every text on every surface, for all nine accents, on the real picture.

White on crimson is 5.25, which passes. Crimson as text on the dark pane is 2.3 to 3.5, which fails, so crimson is only ever a fill, never text.
just UI's thinner panes (68%) drop second text to 3.0 on a bright picture. That is why we use justOS's thicker ones.

## 4. Type, spacing, corners, movement, icons

**Font: Allo**, by Josh Puckett, SIL Open Font License 1.1. We may ship it inside the apps and host it on the site as long as its licence file goes with it, and the file declares no reserved name. Checked in the font file: weights 100 to 900, equal-width digits (`tnum`), Albanian, Italian, German, Polish and Cyrillic letters. Greek is missing and falls back to the system font.
- Mac and Desktop ship fixed cuts (Regular, Medium, SemiBold, Bold), because we have not verified that Avalonia handles the variable file.
- Code and console: the system's monospaced font, then DejaVu Sans Mono, which is what justOS uses.
- This replaces Space Grotesk (apps), Instrument Sans and JetBrains Mono (site). Done in all four.

| Style | Size / weight | From | Used for |
|---|---|---|---|
| View title | 32 semibold, tracking -3% (site: 35) | OS / UI | Overview, server name |
| Section title | 24 semibold | UI | Wizard step, settings page |
| Card / row title | 16 bold | OS | Server card, setting row |
| Body, buttons | 14 regular / 14 medium, main button 14 bold | OS | Everything normal |
| Description | 12 regular | OS | Second line in rows |
| Group label | 11 semibold capitals, tracking +9% | OS / UI | "Your servers" |
| Big number | 26 semibold, equal-width digits | UI | Overview tiles |

**Spacing.** just UI has no named spacing scale, only values per component, so our `CPSpace` names stay. Fixed distances: gap between panes 9, inside a group 3 (nav) or 4 (cards), card padding 18 to 24, row padding 22 by 18, content padding 32.

**Corners** (UI + OS)

| Where | Outer | Touching a neighbour | Next to the selected item |
|---|---|---|---|
| Window panes | 26 | 10 | |
| Cards, list rows | 24 | 6 | |
| Nav items, button groups | 20 | 6 | 14 |
| Compact rows | 14 | 6 | |
| Menus 18, alerts 14, fields 12, buttons and the selected item: pill | | | |

**Sizes** (OS): button 40 high (small 32), nav item 46, row 57 or 74 with a description, switch 54 by 34, side panel 384 wide.

**Movement.** Hover and corner changes 0.35 s with `cubic-bezier(.16,1,.3,1)` (UI). Menus 140 ms, closing 170, opening a window or sheet 420 (OS). Buttons lift 1 pt on hover and shrink to 98% when pressed. With "Reduce motion" on, only fades remain.
On the same curve and time, in the Mac and Windows/Linux apps (2026-12-26): the sidebar opening and closing, a new page or section fading in as it rises 10 pt (the old one leaves at once), and a server arriving in the sidebar. A dialog rises as it opens (0.42 s) and a menu fades in (0.14 s); on the Mac the sheets use macOS's own movement.
Also in both (added later the same day): the chosen row changing its corners, new rows of backups, installed add-ons and mods fading in, the console's warnings sliding in, and the picture breathing while a server is created.
Mac only: a removed row fading out, and a short shake on a server type that can't run on a Mac (on Windows and Linux every type can run).
Windows/Linux draws none of this in Light mode.

**Icons: Lucide**, 2 pt line. 16 in fields, 18 in buttons, 20 in rows. Desktop already uses Lucide. The Mac app uses more than 100 different Apple symbols, which move to the same icon paths Desktop has. Exception: the Mac menu bar item, where Apple's style belongs.

## 5. How the glass is made

Real live blur is slow while a game server uses the machine, and it looks different on each system. So the picture is **blurred once, in advance**, and the panes are plain see-through colour on top. It looks the same on Mac, Windows and Linux and costs almost nothing.

- **Light mode** (our existing low-power setting), "Reduce transparency" on Mac and the high-contrast setting switch to the solid colours, with no picture.
- **Two kinds of surface, never mixed.** Cards and rows are thin tints *on* a pane. Anything content can scroll *under* (menus, toasts, sticky headers) uses `overlay`, which is nearly solid (96%). just UI blurs what lies behind it. We do not blur, so words behind would shine through; both apps therefore paint `overlay` on top of `solid`. Today's sidebar header hides rows with a solid colour, so giving it a thin tint would let text show through.

## 6. Component mapping

| OMNIServers element | justOS component | Where we use it | Notes |
|---|---|---|---|
| `CPButtonStyle` primary / secondary / danger | `Button` | everywhere | Rounded rectangles become pills. One main button per screen or card |
| ghost, subtle, quiet buttons | `Button` secondary, or `IconButton` | toolbars, banners | Six variants become three plus the icon button |
| New server + arrow | two joined buttons (corner game) | sidebar | Same place on Mac and Desktop (today top and bottom) |
| Start / Stop | `Button`, large | server header | Restyled in phase 5 with Kiqa's OK: a 44 high pill |
| `CPField`, `TextBox`, `OmniField` | `Input` + `Field` | all forms | Error text sits under the field with an icon |
| Search and filter fields | `SearchBar` | add-ons, console, modpacks | |
| `CPToggle`, `ToggleSwitch`, checkbox rows | `SettingRow` | all settings | The whole row is the switch. On = text colour (`ink`) with a `solid` knob, as in just UI, not crimson |
| `CPSegmentedPicker`, seg buttons | `ButtonGroup` | Live / Log file, filters | |
| Picker, ComboBox | **missing** → button + menu glass | version, difficulty | Menu: `overlay`, radius 18, 140 ms |
| `CPSlider`, RamPicker | **missing** → `TokenBox` bar + round handle | memory | Must work with arrow keys |
| `SettingsCard` | `ModularPanel` | settings, network, players | The tinted icon tile goes, a plain icon stays |
| `CPSettingRow` | `List` / `ListItem` / `DetailRow` | settings | |
| Sidebar + icon rail | `Sidebar`, `SidebarNavItem` | main window | |
| Server section rail (up to 13) | `ButtonGroup`, vertical and compact | server detail | See section 7 |
| Overview number strip | `WidgetTile`, `Metric` | Overview | A block of tiles 4 apart. just UI has no such block; the corners are its corner game, going both ways |
| Server card | `ModularPanel` + `StatusPill` | Overview | |
| Status square | **kept as is** | lists, cards, menu bar | OMNI identity. Always with a word next to it |
| `Badge` | `Tag`, or `StatusPill` for state | headers, lists | |
| `CPBanner`, crash and lag messages | `Alert` (error) / `Notice` (info) | console, overview | |
| `CPEmptyState`, `CPStateBlock` | `ListEmpty`, `SkeletonList`, `Spinner` | every list | |
| `ToastOverlay` | `Toaster`, `UndoToast` | everywhere | One at a time. Must not cover the console's Send button, as it does now |
| Wizard steps | `TabBar` in `steps` mode | create flow | Back, dots, Next / Create |
| Card or row to choose one from | **missing** → the look of `is-selected` on a corner-game block | create flow | just UI has no card to choose with. Colours, line and corners are its values, and the tick is ours. Mac `CreateServerWizard`, Desktop `ChoiceCard` and `PickList` |
| Box to agree with | **missing** → our checkbox in the colours of `Input` and the switch | EULA, "Test versions too" | Space or a click ticks it. The EULA's box ignores Enter |
| Bulk selection bar | `TabBar` in `selection` mode | Overview | Our words instead of icons, because "Back up" has no icon everybody knows |
| Sheets | `SidePanel` | change version, duplicate, transfer | Edit without leaving the page |
| Native alerts | **missing** → justOS confirm window | delete, restore, stop | A question naming the thing, then Cancel and the verb ("Delete Survival SMP"). On Mac a sheet without a title bar; on Windows/Linux a window that keeps the system's title bar |
| Number field | **missing** → `Input` with two `IconButton`s | players, ports | Minus, the number, plus. Also typed or changed with the arrow keys |
| Delete server, wipe world | `SlideConfirm` + confirm | settings, worlds | Also works with the keyboard |
| Context menu | **missing** → same menu glass | server rows, files | Native on Mac |
| Console, log | **missing** → `well` surface, mono font | console | See section 8 |
| Performance chart | **missing** → 2 pt line, 10% fill | performance | The `chart` token (blue) for one series, accent colours for more. White would vanish in the light theme |
| Tables (site compare) | **missing** → `List` rows | landing page | |
| Command palette, NBT editor, file editor | `SearchBar` + `List` in `overlay` | | No direct equivalent |
| Lock screen | `CodeInput`, `Standby` | app lock | |

## 7. Surface by surface

**Server list and dashboard.** Two panes, the same in both apps. Every number below is in the code of both.

| Part | Layout |
|---|---|
| Sidebar, 250 wide, 14 inside | Logo and running count, New server (two joined buttons), then three corner-game groups (3 apart, outer 20, touching 6, beside the selected one 14, the selected one a pill of 23): Overview and Play Minecraft; "Your servers"; Help, Report an issue, Settings. The last group is pinned at the bottom, the other two scroll together |
| Sidebar row | 46 high, 14 inside, an 18 icon, 12 gap, 14 medium. Rows with a second line use 11 for it |
| Server row | The status square stands where the icon stands. On the right a word when it is not simply stopped (Running, Starting, Stopping, Crashed) and under it the players, "1/20" |
| Icon sidebar, 76 wide | The same groups in the same order, tiles 52 by 46. Name, type and state are in the tooltip and spoken name |
| Overview, 32 inside (24 when the pane is narrower than 700), at most 1180 wide | Title 32 and "1 of 3 servers running". On the right Start all and Stop all, from two servers up |
| Tiles | Four equal ones in one corner-game row (4 apart, outer 24, touching 6, 18 inside): Servers, Running, Players online, Memory in use ("4 of 18 GB" and a 6 high bar in the text colour). When a tile would get narrower than 170 they become two rows of two |
| Server cards | A block of cards 4 apart with the same corners. As many as fit at 260 or wider, never more than three across, and the rows share the cards out evenly (four are 2 and 2, five are 3 and 2), so the block always fills the width |
| Card | Tick box (from two servers up), square, name, state pill; type, version and memory; while running the address, players, memory, CPU and uptime; Start or Stop, and Open. A card alone in its row and at least 520 wide has its buttons at the top right |
| Ticked servers | A bar 60 high, 14 above the bottom edge. A toast comes up just above it (measured on Windows/Linux, same numbers in the Mac code). In the bar: "2 selected", Start, Stop, Back up, Clear. It only acts on servers it can act on. The result is one toast. The ticks go after Start and Stop, stay after a backup, and are forgotten when the page is left |
| Crashed | Red pill, "See why" on the card, and an `Alert` above the tiles with "See what happened". Both open the console |
| No servers | One centred card: the cube, three steps, "Create my server", "Choose a version, modpack or game mode", and the launcher link. While it works the button turns ("Creating…") and the line under it says how far it is; if it fails an `Alert` says why |
| Loading | None: both apps read the list from disk before the window is drawn |

Where the two apps differ, and why:

- The window buttons are each system's own, in its own place: on the Mac the panes start under the title bar (changed 2026-12-26; before, the buttons were moved by hand into a strip of the sidebar).
- The button that shrinks the sidebar stands left of the name, and at the same spot in the narrow strip, so it never moves. That leaves no room for "1 running": the pill says "1" and the rest is in its tooltip and spoken name.
- Addresses are in the system's own fixed-width font: SF Mono on the Mac, Cascadia Mono on Windows.
- Right-clicking a server gives the same menu in the same words. On the Mac it is drawn by the system.
- Before a start the Windows/Linux app checks for Java and asks to install it when it is missing. The Mac app uses a matching Java it finds by itself, and offers to install one on the server's own page instead of asking. When several servers are started together neither app asks; on Windows and Linux the toast names the server that has no Java.
- The Mac answers "Reduce motion" by fading instead of sliding. Avalonia can't read that setting; Light mode turns the slides off there.
- A server's address uses the port from its own settings file, also for Bedrock, Terraria and FiveM. The page of the server shows the same one.

The table for rows and corners is tested in both apps with the same numbers (`HomeRulesTests.swift`, `HomeTests.cs`).

**Server detail.** At just UI's full size, 13 sections need about 634 pt, and at our smallest window (900 by 600 on both) roughly 440 is free. So the rail uses compact rows (40 high, 556 in total) and scrolls. When space is tight the players list closes first, then the rail becomes icons with tooltips. The trigger is the width left for the section itself (proposed: under 520), not the window width, because the window can never be smaller than 900. The order of the sections does not change. The rail sits **inside** the content pane: a "3-column app" look was rejected earlier, so there is never a third glass pane.

**The server page (phase 5).** The header, then the list of pages beside the page itself.

| Part | Layout |
|---|---|
| Header | 24 at the sides. Name (24 below 700 pane width, else 32), the state pill, type, version and "2 online". While running a line with the address (a click copies it) and Play; while starting the launch steps |
| Start / Stop | A pill 44 high, at least 112 wide, top right, beside a round "…" of 44. Start is crimson; Stop is the second kind, as on the Overview card; "Stopping…" turns a ring and can't be pressed |
| "…" menu | Copy invite, Restart server, Change version or loader…, (Duplicate server… on the Mac, Open folder on Windows/Linux), a line, Force kill |
| Pages | Rows 40 high, 3 apart, with the sidebar's corners. 176 wide with names, 60 with icons only (the name in the tooltip) |
| Players | 200 wide, only while running: who is online and Invite |
| Narrow window | The players list closes first. Then the pages show icons. The page itself keeps at least 520 |
| Console | One row of tools under the header: Live console / Log file, then errors, lines, search and the icons. A low row of memory, CPU (and tick rate on the Mac). Notices. The output on the console colour, dark in both themes, mono 12, the time and thread faint. Below it the command field and Send, 64 high in all, so a toast never lies over them |
| Chat | Who is online, the messages, the field and Send, the same shape |

Where the two apps differ here, and why:

- The tick rate and the crash box ("Disable it", "Find …") exist only on the Mac: the Windows/Linux app has no code that measures the one or reads crash reports. Windows/Linux shows what the log says is wrong in both console views; the Mac only with the log file.
- "Accept and start" on Windows/Linux starts the server; "Accept EULA" on the Mac only accepts it. Both have "Read it".
- Duplicate exists only on the Mac.
- A reattached server takes commands on Windows/Linux (over RCON), not on the Mac.

The layout and button rules are written once per app (`ServerPage.swift`, `ServerPage.cs`) and tested with the same tables.

**Create server.** One window for every way to make a server, the same in both apps: 700 by 720, never smaller than 560 by 520, 24 inside. On a small screen it is the free height minus 80. The quick start is a way through this window and no longer a window of its own on the Mac.

| Part | Layout |
|---|---|
| Top | What this step asks (24, display) and one line under it (13). No numbers and no toolbar. On the Mac a round close button stands at the top right on every step but Working, because a window that hangs from another has no title bar there; Windows and Linux have the window's own. Esc closes in both |
| Steps | Own type: Type, Version, Setup. Ready-made game mode: Type, Game mode, Setup. Modpack: Type, Modpack, Setup. OMNIHost, Terraria, FiveM: Type, Setup |
| Step bar, at the bottom | just UI's `TabBar` in `steps` mode in the size of our bulk bar: 60 high, 8 inside, buttons 44. Left Back, a round arrow that is faded on the first step like just UI's. Right Next, and on the last step Create server (crimson). Between them the dots (7 round, 7 apart, the current one 22 wide) and under them "Step 2 of 3", or what is still missing when Next can't be pressed |
| Choice card | A corner-game block (4 apart, outer 24, touching 6), 16 inside: icon 18, name 15 semibold, `Tag`, two or three lines of 12, and for Minecraft types a line with speed (five small bars in the text colour), Plugins and Mods |
| Chosen | just UI's `is-selected`: 12% white, a 22% line, all four corners 24, the corners beside it 14. Plus a tick in a circle at the top right, so it is not told by colour alone |
| Type | OMNIHost across the full width, then Paper and Vanilla, Fabric and NeoForge, Forge and Bedrock. "Ready-made": Game mode and Modpack. "Other games": Terraria and FiveM. Paper is chosen to begin with. What the computer can't run is faded and says why |
| Version, modpack | Search on top, then rows 3 apart with the corners of the sidebar. The newest stable version is chosen to begin with, and the chosen one is always one you can see: a search that hides it chooses the first result. Loading: grey bars. Nothing found and no connection: a dashed box or an `Alert` with a button |
| Setup | Cards: Setup (name, where it goes with "Change…", Java), Memory, Your world. A card stands only where it does something: no Java and no memory for OMNIHost, Bedrock, Terraria and FiveM, no world for a modpack or game mode. The name follows the choice until somebody types one. Where it goes is always a folder that is still free: a second "Survival" gets "Survival-2", so trying again after an error works. Under them, always in sight above the step bar: an `Alert` if it went wrong, and the EULA line |
| Working | The cube, "Setting up …", a bar 6 high in the text colour, what is happening now. If it fails the window goes back to Setup with an `Alert`, and nothing typed is lost |

Clicking a card or a row chooses it; Next, Enter or a double click goes on. In the modpack search Enter searches. While the EULA box is empty Enter does nothing.

Nothing is made on disk before Create is pressed, not even the folder for servers.

Where the two apps differ here, and why:

- On Windows and Linux the window has the system's own title bar and close button, so there is no round one.
- On Windows and Linux the window can be closed while a server is being made: that stops the download or the program that was running (tested) and leaves the half-made folder where it is. On the Mac the window can't be closed until the work is done or has failed.
- "This PC" and "This Mac", and `~` for the home folder only where the system knows it. A path that is too long is shortened in the middle: by letters on the Mac, by whole folders on Windows and Linux.
- Bedrock and FiveM can be chosen on Windows and Linux. On the Mac they are faded and say why.

The choices, words and rules are written once per app (`CreateFlow.swift`, `CreateFlow.cs`). A test on the Desktop side reads the Mac file and fails when the choices or the words differ; the rules have the same tests on both sides (`CreateFlowTests.swift`, `CreateTests.cs`).

**The other pages, Settings and the four windows (phase 6).** One set of rules for both apps.

| Rule | What it means |
|---|---|
| Page frame | One column in the middle, at most 760 wide (900 with a chart), 24 at the sides, 20 above and below, 16 between cards. Files fills the width, with the same 24 at the sides. Mac `CPPage` |
| Text sizes | Screens ask for a role: title 32, section 24 (page or window title), card title 16 bold, body 14, description 12, group label and small print 11, big number 26, code 11 to 13. No other sizes |
| Icon sizes | 12 beside small print, 14, 16 in fields, 18 in buttons, 20 in rows, 28 alone in an empty box |
| Card | Icon 18, title 16 bold, description 12, 18 inside, corners 24 |
| Crimson | The one main action of a card. Buttons repeated on every row (Install, Restore, Remove) are the second kind or red-tinted |
| Deleting and restoring | Ask first, in the confirm window: a question naming the thing, what happens to it, Cancel and the verb. Backup restore and delete, snapshot restore and delete, world delete, file delete, mod and add-on removal, cross-play removal. The same words in both apps |
| States | Loading: skeleton or a ring beside words. Empty: dashed box with what goes here. Error: red `Alert` with what happened and a retry. Stopped server: say what still works |
| Settings menu | The server page's rows (40 high, 3 apart, 176 wide, icons only when narrow): General, Privacy, Account, Updates, Java, Backups, Diagnostics, About |
| Windows | Add a server, Change version or loader, Duplicate (Mac only), Move to OMNIHost: 520 wide, 24 inside, title 24 and one line under it, cards, then an `Alert` if something failed, then Cancel and the crimson verb side by side. The button turns while working, nothing typed is lost after a failure, Esc closes. On the Mac a round close button top right; Windows and Linux keep the title bar |

**The Privacy page.** Four cards, in this order, with these words:

| Card (icon) | Description | Inside |
|---|---|---|
| Opening servers to the internet (globe) | A free tunnel through bore.pub gives a Java server an address that works from anywhere. | Switch "Open a free join link automatically" with the status line under it, the note on where the address is used, "Ask me again" once answered |
| Downloading and running servers (download) | OMNIServers downloads server files, and Java if it is missing, and runs them on this computer. | "You allowed this." / "Not asked: you already had a server." / "Asked when you make your first server." |
| Minecraft's EULA (file) | The licence of Mojang, who make Minecraft. | "Never remembered. You are asked for every new server." |
| Updates (refresh) | | Switch "Look for updates automatically", hint "Asks GitHub for the newest version when OMNIServers opens." |

**Performance and Worlds on a small window.** The three Performance tiles are the Overview's, at 200 or wider each (our own number: the memory line needs more room than the Overview's 170), so below a page width of 608 they stand 2 and 1. World buttons stand under the name and share the row.

**Console and logs.** Dark in both themes, because Minecraft's own chat colours are made for a dark background. It gets **its own fixed text colours** and does not follow the theme.

**Settings.** App settings and server settings share one pattern: group label, `List`, `SettingRow`. A new page, "Privacy and permissions", lists every answer given.

**Downloads page.** One large main button for the visitor's system, the rest as `List` rows. While GitHub is asked: `SkeletonList` instead of "Loading…". If GitHub does not answer: `Alert` with a direct link.

**Landing page.** Same order and text. The app preview in the hero is redrawn, because today it shows tabs the app no longer has.

**Privacy, terms, 404.** One centred `ModularPanel`, body 16, lines no longer than about 70 characters. There is no separate docs page. Help lives in the app.

**Android.** Already closest in shape. It takes the solid colours (just UI's phone components use solid ones too), Allo and the corner game.

## 8. States

Every component must have all of these before its phase is done.

| State | Rule | From |
|---|---|---|
| Hover | One step lighter. Buttons lift 1 pt | UI |
| Pressed | 98% size | UI |
| Example text in an empty field | Text colour at 60% | UI |
| Focus | 2 pt ring, 2 pt away, with the corners of the thing itself: white in dark, `#1D1D1F` in light. Sidebar rows stand only 3 apart, so there the ring lies on their edge | UI. The site uses purple, their brand colour, so we take the white of the phone components |
| Selected | Pill, 16% white, semibold | UI |
| Disabled | 40%, with the reason next to it or in a tooltip | OS / OMNI |
| Loading | `SkeletonList` for lists, `Spinner` inside the button for actions: a 16 pt ring (14 in small buttons) 8 pt before the words, once round in 0.8 s, button not faded and not pressable. Mac `cpButton(busy:)`, Desktop `Classes.busy`. With "Reduce motion" on the Mac it only fades; Avalonia 12.1.3 has no such setting to read, so Windows/Linux always turns. Only the pressed button shows it: a page with several actions keeps which one is running, not a yes/no | UI |
| Empty | Dashed box: what goes here and one button | UI |
| Error | `Alert`: what happened, what to do, a retry | UI |

Problems in today's app that this fixes:

- Our custom controls define no focus ring of their own on Mac or Desktop. What a keyboard user sees depends on the system's default, and nobody has tested it.
- (Server rows and cards: fixed in phase 3. Wizard versions: fixed in phase 4.) On Mac, server rows and cards, wizard versions, toasts, file paths and palette results are plain click areas, not real buttons, so they are likely missed by keyboard and VoiceOver. The memory slider can only be dragged.
- In the Desktop light theme, normal console lines are nearly invisible (contrast 1.7). On Mac, text and background are the same colour (`#1E1A16`) in the code, so the console should be unreadable there too, and the log file nearly so (1.7). **Fixed in phase 5:** the console colours are the same in both themes, seen in light and dark pictures of console, log file (Windows/Linux) and chat.
- Switches and segmented controls do not react to hover.
- In places, running or stopped is shown by colour only.

## 9. Permissions

The justOS rule: an app starts with no permissions. At the first need the action pauses and a window asks one question, with three answers.

> **[icon] Open Survival SMP to the internet?**
> Friends anywhere can then join with a link. It goes through bore.pub, a free public service. "Allow" counts for all your Java servers. You can change it in Settings, Privacy.
>
> [ Allow ]  [ Only this time ]  [ Don't allow ]

"Don't allow" has the focus, and Esc means the same. Picking a file or folder yourself counts as permission.

**Built for the tunnel in phase 2, both apps:**
- "Allow" is remembered for all Java servers. "Only this time" ends when that server stops. After two "Don't allow" the app stops asking, and the button in Network says so and points to Settings.
- Settings, Privacy (phase 6; it was on General) has the switch and "Ask me again", which forgets the answer.
- On Mac the app also asks by itself, once after opening, when there is a Java server and nobody has answered. "Only this time" then lasts until the app quits, and one "Don't allow" is enough until the next launch. The Windows/Linux app never opens a tunnel by itself, so it only asks when "Start tunnel" is pressed.

**Built in phase 6: the questions whose buttons sit on a page.** Two answers, "Allow" and "Don't allow" (which has the focus). Asked the first time the button is pressed, never by the app on its own; a yes is remembered, a no is not counted. Whoever had the thing switched on already has said yes.

| Question | Message |
|---|---|
| Use Playit for <server>? | Friends anywhere can then join through playit.gg, another company's free service. OMNIServers downloads their helper and you link a free Playit account. It runs only while the server runs. |
| Open port <n> on your router? (asked per port) | OMNIServers asks your router to send that port to this computer, so friends anywhere can reach the server. |
| Let other devices control your servers? | Phones and computers on your network can then start, stop and send commands to your servers, if they have your token. Your computer may ask about the network too. |
| Keep running with the lid closed? (Mac) | The Mac won't sleep when you close the lid, until you switch this back. Next it asks for your Mac password. Keep it plugged in and somewhere it can breathe. |

Not built yet: asking before notifications, and the question before the first search for other computers. The live map keeps its own checkbox.

**Honest limit:** justOS enforces this in the system. Mac, Windows and Linux do not for most of these, so our window is **the app's own promise**, not a lock. The "Who asks" column shows the difference.

| Permission | When it is needed | Today | New | If refused | Who asks |
|---|---|---|---|---|---|
| **Open to the internet** (tunnel) | A Java server is running and its page is open, or the button in Network | Before phase 2 Mac opened it by itself. Desktop only by button | Ask (**built**) | Server runs, local address only | App |
| Playit | Turning it on in Network | By button | Ask, then their sign-in | Stays off | App + Playit |
| Router port | Button in Network | By button | Ask, naming the port | Manual steps shown | App |
| **Run programs and download** | **Creating** the first server: it downloads the server and Java, may run an installer, and starts the server once | Just does it | Ask once: "OMNIServers needs to download the server files and Java, and run them on this computer" | Nothing is created, reason shown | App |
| Add-ons, mods, modpacks | Install button | By button | Covered by the question above. The source (Modrinth, CurseForge) is shown | Not installed | App |
| Live map | Turning on the map | Asks already, with a checkbox | Same, in the new window | No map | App |
| Removing macOS's "downloaded file" mark | Installing OMNIHost or OMNI Launcher | Done silently, after a checksum or signature check | Said in the install question | Not installed | App |
| Files and folders | Choosing a folder, import, export | System picker | No change, the choice is the permission | Nothing happens | System |
| Default servers folder | First server | Created in Documents | Shown in Setup with "Change" | Choose another | App, and macOS may ask |
| **Minecraft EULA** | Creating a server by any of the four routes: own type, quick start, modpack, and "Create my server" on the empty Overview | Before phase 4 **accepted for the user**. The custom and modpack routes did not say so beforehand, at most a progress line appeared. Quick start mentioned it | A checkbox with the link, on all four. Never ticked beforehand and not remembered for the next server | Cannot create | App |
| Local network | Showing the address, remote control | macOS asks | One line of explanation first | Address typed by hand | macOS + app |
| Remote control from other devices | Settings switch | Off by default | Ask when turned on | Stays off | App |
| Several computers together (cluster) | Desktop only | Code exists for finding other computers and a firewall rule. No screen for it found | Ask before the first search | Stays alone | App + Windows |
| Windows firewall | Making a server reachable | Windows admin prompt | Explain first | Local only | Windows |
| Notifications | First player joins | macOS asks with no explanation | Ask after the first successful start | In-app toasts only | macOS |
| Stay awake, lid closed | Settings switch | Admin password on Mac | Explain first | Sleeps normally | System |
| Keychain, Touch ID | Turning on app lock | System asks | No change | Lock stays off | System |
| App updates | Automatic check | On by default, asks to install | Listed in Privacy with a switch | Manual check | App |
| Opening OMNI Launcher | "Play" | Asks to install | Same, in the new window | Address is copied | App |
| Android app | Always | Internet access only | No change. It controls a server you connect to yourself | | Android |

**The EULA rule (phase 4, both apps).** Every server from Mojang's own files needs it: Vanilla, Paper, Fabric, NeoForge, Forge, Bedrock, modpacks and game modes. OMNIHost, Terraria and FiveM contain nothing of Mojang's, so they do not show it. The code that builds a server takes the answer as a value it cannot do without, and stops before it makes a folder or downloads anything when the answer is no. `eula=true` is written in one place per app, also for "Accept" in the console.

**Download and run (phase 4, both apps).** Asked when Create is pressed and there is no server yet. Two answers, not three: after "Only this time" there would be a server, and whoever has one is not asked again. "Don't allow" is not counted, because nothing happens here without pressing Create. The words name Java only for a server that needs it. When the memory question comes too, it comes first.

**A question must never keep a server down.** Servers also start on a schedule, after a crash, or from the phone, when nobody is at the computer.
- The tunnel question never delays a start. Until it is answered the server runs with its local address only.
- People who already have servers are asked about the tunnel at the next app launch, and are not asked again about running and downloading.
- Whoever already set the "Open a free join link automatically" switch, on or off, has answered. Only people who never touched it are asked.

**One difference from the brief.** It asks for separate, explicit requests for files, network and processes. Downloading and running are merged here, because a first server always needs both and two windows in a row teach people to click Allow. If you prefer them separate, that is a small change.

**Text that must match.** The home page says "Nothing leaves your machine", and the privacy page says a tunnel exists only "if you turn on a tunnel". With today's Mac default both are wrong. Asking first makes the privacy page true. The home page line still needs softening, because downloads, update checks and tunnels do use the internet. The privacy page also names Google Fonts, which goes away when we host Allo ourselves.

## 10. What stays OMNI

The name, the crimson cube, the square status block, Minecraft's chat colours, the wording (except where section 9 says so), every feature and keyboard shortcut.

## 11. Same design, four technologies

| | How | Why not just UI's own code |
|---|---|---|
| Mac | SwiftUI: new values in `CPTheme.swift`, new shapes in `CPKit.swift` | The `JustUI` Swift package is iOS 18 only |
| Desktop | Avalonia: `Palette.cs`, `Controls.axaml` | No Avalonia version exists |
| Android | Compose: `Theme.kt`, `Components.kt` | Their Compose module is not published |
| Site | Plain HTML and one CSS file | just UI needs React, far too heavy for five static pages |

**Licence.** just UI is AGPL-3.0-only, OMNIServers is GPL-3.0. We write our own code from the *values* and paste none of theirs. The owner says Andrea (QuelloViola, justOS) gave permission to use it; no written copy is kept here. Still open: getting it in writing, and checking who can give it, because the package names "ticly" as its author.

## 12. Plan

Order inside each phase: Mac, then Desktop. After each phase: tests, screenshots before and after, tokens used, what does not match and why, and a stop for Kiqa to look.

| Phase | What | Done when |
|---|---|---|
| 1 (built 2026-12-25) | Tokens, Allo, Lucide, background, light and dark, accents | Contrast test passes for every text and surface pair, on the picture we ship. A parity test proves Mac and Desktop have the same values |
| 2 (built 2026-12-25) | Buttons, fields, switches, cards, menus, toasts, confirm and **permission window**, first used for the tunnel | Every state in section 8 exists, keyboard works, permission logic has tests |
| 3 (built 2026-12-25) | Sidebar and Overview | Same layout and words in both apps, laid side by side. Rows and corners have the same tests. Keyboard and spoken names are tested on Windows/Linux; on the Mac they are real buttons with names, but nobody has gone through them with Tab or VoiceOver yet |
| 4 (built 2026-12-25) | Create flow, quick start, EULA checkbox | Same layout and words in both apps, laid side by side, and no route that needs the EULA can build a server without it (tested with made-up downloads). **Still open: a real server created on the Mac.** That downloads files and accepts Mojang's licence, so Kiqa does it |
| 5 (built 2026-12-26) | Server detail, console, logs, chat | Light-theme console readable, toasts clear of Send |
| 6 (built 2026-12-26) | All other sections (marked 6 in ui-inventory.md), app settings, Privacy page, help, lock, menu bar, the four windows. What still differs between the apps and what is untried: [phase6-worklist.md](phase6-worklist.md) | No hand-written colours or sizes left (Minecraft's chat colours stay) |
| 7 (built 2026-12-26, seen in WebKit) | Website, five pages | Checked at phone, tablet and desktop width |
| 8 (built 2026-12-26) | Android | Tests pass and the app builds. Not yet seen on a phone or emulator |
| 9 (done 2026-12-26) | Consistency pass over everything | Report of what still does not match: [consistency.md](consistency.md) |

**Every Mac phase replaces the app in `/Applications`**, as usual. Between phases the app will look half old, half new.

**Bigger than it looks.** Changing token values restyles most colours at once, but the Mac code also has about 190 hand-written font sizes, more than 100 Apple symbols and many native fields and pickers that need changing one by one.

**Risks.** Glass over a busy picture hurts reading (fixed picture and contrast test). Drawing cost while a server runs (no live blur; about 1% CPU with an empty window, still to be measured with a running server). Windows and Linux are tested headless and in CrossOver only, not on real PCs.

**Will not be done.** No new features, no React, no renaming of code identifiers, no change to server logic beyond the permission questions, no copied just UI code.

**Needs an OK each time.** Committing, pushing, any pull request, publishing the site (pushing `main` publishes it), releasing an app version, writing to Andrea.
