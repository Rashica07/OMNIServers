# OMNIServers: every screen today

Written 2026-12-25 from `origin/main` (`d6fbc09`), before any redesign. "Phase" is the phase in [design.md](design.md), section 12, that changes it.
Mac and Android were read from the code. Desktop was read and also photographed (50 pictures). The site was read and opened.

## Today's look in one paragraph

Warm black (`#0F0E0D`) with cream text (`#E8DCC8`) and one crimson accent (`#C83246`). Solid surfaces with thin brown lines, rounded rectangles, small controls (30 high). Titles in Space Grotesk, the rest in the system font.

## Shared pieces (Mac `CPKit.swift` and friends, Desktop `Controls.axaml`)

| Piece | Today | Phase |
|---|---|---|
| Buttons | 6 variants, 26 / 30 / 38 high, rounded rectangle, grows 2% on hover, 40% when disabled | 2 |
| Icon button | 28 square | 2 |
| Text field, search | Solid fill, thin line, accent border when typing on Desktop. Many native fields on Mac | 2 |
| Switch | 36 by 20, crimson. Checkbox rows in some cards | 2 |
| Slider, memory picker | 7 thick, crimson, drag only on Mac | 2 |
| Segmented control, tabs | Solid pill inside a box, underline tabs | 2 |
| Card (`SettingsCard`) | Solid, tinted icon tile, title, description | 2 |
| Badge, banner, empty / loading / error block | Tinted boxes, 4 radius badges | 2 |
| Toast | 280 wide, bottom right, several stacked | 2 |
| Status marker | 7 square block with a glow. Kept | 2 |
| Alerts | Native system alerts | 2 |
| Window strip | 52 high on Mac, window buttons inset | 3 |

## Mac app (`apps/mac/.../Views`) and its Desktop twin (`apps/desktop/.../Views`)

| Screen | Mac file | What is on it | Phase |
|---|---|---|---|
| Sidebar | `ServerListView` | Logo, New server + menu, Overview, Play Minecraft, server list, Help, Report, Settings. Folds to an icon rail | 3 |
| Overview | `OverviewView` | Title, crash banner, 4 numbers, bulk bar, server cards | 3 |
| Welcome, update and Java banners | `WelcomeCard`, `UpdateBanner`, `JavaFixBanner` | First-run card, banners | 3 |
| Create server | `CreateServerWizard`, `RamPicker` | Type, Version, Setup, progress. Loader cards, modpack search, Terraria and FiveM | 4 |
| Quick start | `QuickStartSheet` (since phase 4 a way through `CreateServerWizard`) | Ready-made game modes | 4 |
| Add existing, change version, duplicate, move to OMNIHost | `AddServerSheet`, `ChangeVersionSheet`, `DuplicateServerSheet`, `TransferToOmniHostSheet` | Sheets with a form | 6 (was 4: they are not part of creating a server) |
| Server page frame | `ServerDetailShell` | Name, badges, address, Play, launch steps, Start / Stop, menu, 176 section rail, 200 players rail | 5 |
| Console, log file | `ConsoleView`, `ConsoleLineStyle`, `LogFileView`, `HealthStripView` | Health strip, EULA / crash banners, filter, coloured lines, command field | 5 |
| Chat | `ChatView` | Messages, broadcast, input | 5 |
| Performance | `PerformanceView`, `AreaHistoryChart`, `ServerMetricsHistoryCard` | Tiles and charts | 6 |
| Network | `NetworkView`, `PlayitCard`, `ShareCard`, `PortRulesCard` | Addresses, tunnel, router port, Bedrock cross-play | 6 |
| Players | `PlayersView`, `PlayerActivityCard`, `PlayerHistoryCard`, `SecurityCard`, `BroadcastCard` | Online list, operators, whitelist, bans | 6 |
| Map | `MapView` | BlueMap install and view | 6 |
| Server settings | `SettingsView`, `AutomationCard`, `BrandingCard`, `JvmArgsCard`, `ManagementAPICard`, `OmniHostSettingsCard`, `PluginConfigCard` | Launch, rules, schedule, icon, raw properties, remove | 6 |
| Add-ons, mods, resource packs | `AddonsView`, `ModsView`, `BedrockResourcePacksView` | Search, installed lists | 6 |
| Worlds, backups | `WorldsView`, `BackupsView` | Lists, import / export, snapshots | 6 |
| Files, NBT editor | `FilesView`, `SyntaxTextView`, `NBTEditorSheet` | Browser, code editor, tree editor | 6 |
| App settings | `AppSettingsView` | General, Account / Lock / Remote, Updates, Java, Backups, Diagnostics, About | 6 |
| Help, report, command palette, lock, menu bar | `HelpView`, `CommandPalette`, `LockScreenView`, app file | | 6 |

Desktop has the same screens under the same names (`MainWindow`, `OverviewView`, `ConsoleView`, `CreateWizardWindow` and so on), plus separate report windows and a small toast window for when the app is in the background.

## Website (`site/`)

| Page | What is on it | Phase |
|---|---|---|
| `index.html` | Header, hero with a drawn app preview, 3 steps, features, comparison table, open source, questions, download call, footer | 7 |
| `downloads.html` | Newest versions read live from GitHub, launcher section | 7 |
| `privacy.html`, `tos.html` | Text pages | 7 |
| `404.html` | Not found | 7 |

One stylesheet, dark only, Instrument Sans and JetBrains Mono from Google Fonts, corners 10 to 16. The only surface with a designed focus outline (gold).

## Android (`apps/android`)

| Screen | What is on it | Phase |
|---|---|---|
| Connect | Address and code | 8 |
| Servers | Server cards, power button | 8 |
| Server | Overview, Console, Players tabs | 8 |
| Settings | Connection, about | 8 |

Own kit in `design/`: cards, 52 / 40 high pill buttons, status orb, segmented control, Lucide-style icons. Dark only.

## Where the products disagree today

| Topic | Differences |
|---|---|
| Fonts | Apps: Space Grotesk + system. Site: Instrument Sans + JetBrains Mono |
| Corners | Mac 4 / 9 / 13 / 17 / 22 / 28, Desktop 4 / 8 / 11 / 15 / 20, Android 8 / 12 / 18 / 24, site 10 to 16 |
| Sunset theme | Mac is warm black, Desktop is pink-black. Both have a gold accent |
| New server button | Top of the sidebar on Mac, bottom on Desktop. Top in both since phase 3 |
| Status | A square on Mac and Desktop, a round orb on Android |
| Automatic tunnel | Mac on by default, Desktop has none |
| `docs/DESIGN_TOKENS.md` (removed in phase 1) | Described the old orange palette, matched no app |
| Hero on the website | Shows a tab bar, the app has a side rail |
