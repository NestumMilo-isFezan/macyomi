# Architecture

## Parts

```
Macyomi.app (menu bar)
   │  runs /usr/local/bin/docker compose …
   ▼
Docker Desktop
   └─ Compose project "macyomi"
        ├─ macyomi-suwayomi      ghcr.io/suwayomi/tachidesk        ${MACYOMI_BIND}:4567 → 4567
        │     └─ ./data  →  /home/suwayomi/.local/share/Tachidesk
        ├─ macyomi-flaresolverr  ghcr.io/flaresolverr/flaresolverr  (internal only, :8191)
        ├─ macyomi-cloudflared-quick  cloudflare/cloudflared  (compose.tunnel.yaml, profile "quick-tunnel"; Access from Away, default)
        └─ macyomi-cloudflared        cloudflare/cloudflared  (compose.tunnel.yaml, profile "tunnel"; Access from Away on your own domain)
```

- **Suwayomi** serves the WebUI and the API on port 4567. It reaches FlareSolverr at `http://flaresolverr:8191` on the Compose network.
- **FlareSolverr** solves Cloudflare checks for sources that need it. It has no published port.
- **Both containers** use `restart: unless-stopped`, so they come back after a reboot once Docker Desktop starts.

## Files and folders

| What | Where |
|---|---|
| Project (source, build script) | `~/Coding/personal/macyomi` (`Sources/Macyomi`, `Scripts/package.sh`) |
| `compose.yaml` source | [`Resources/compose.yaml`](../Resources/compose.yaml) |
| App icon | [`Resources/AppIcon.png`](../Resources/AppIcon.png) (1024 px source) and `Resources/AppIcon.icns` (built from it with `sips` and `iconutil`) |
| Bind address (Wi-Fi switch) | `~/Library/Application Support/Macyomi/.env` (`MACYOMI_BIND=127.0.0.1` or `0.0.0.0`; no file means `127.0.0.1`) |
| Tunnel service | `~/Library/Application Support/Macyomi/compose.tunnel.yaml` (bundled copy in [`Resources/compose.tunnel.yaml`](../Resources/compose.tunnel.yaml); replaced by the app) |
| Tunnel token | `~/Library/Application Support/Macyomi/tunnel-token` (mode 600; not in backups) |
| `compose.yaml` in use | `~/Library/Application Support/Macyomi/compose.yaml` (the app ships it and writes it there on first run) |
| Data (library, settings, downloads) | `~/Library/Application Support/Macyomi/data` |
| Suwayomi settings | `~/Library/Application Support/Macyomi/data/server.conf` |
| Macyomi backups | `~/Library/Application Support/Macyomi/backups/Macyomi-<date>-<time>.zip` (10 newest kept) |
| Finished app | `/Applications/Macyomi.app` |
| Runtime | Docker Desktop (Docker context `desktop-linux`, starts at login, 8 GiB RAM limit) |

The data folder holds these:

- `database.mv.db`: the H2 database, with the library, categories and reading progress.
- `server.conf`: the server settings.
- `downloads/`: downloaded chapters.
- `extensions/`, `settings/`, `webUI/`, `cache/`, `logs/`, `backups/`, `bin/` (the built-in Chromium, KCEF).

## The app

| File | What it does |
|---|---|
| **View** | |
| [`View/MacyomiApp.swift`](../Sources/Macyomi/View/MacyomiApp.swift) | Entry point, the status item, and the icon (book + colored dot) |
| [`View/StatusPanel.swift`](../Sources/Macyomi/View/StatusPanel.swift) | Borderless panel under the icon. Closes on Escape, an outside click, or another app coming forward. Follows the content's height |
| [`View/PanelView.swift`](../Sources/Macyomi/View/PanelView.swift) | The panel's SwiftUI content: header with on/off switch, Services with RAM use, Open at Login, Check for Updates and Back Up Now rows, Open/Data/Logs tiles, Restart and Quit |
| **Core** | |
| [`Core/ServerModel.swift`](../Sources/Macyomi/Core/ServerModel.swift) | State, polling (every 5 s, 2 s while starting, and each time the panel opens), RAM use, actions, the daily update check, Open at Login |
| [`Core/Docker.swift`](../Sources/Macyomi/Core/Docker.swift) | `docker info`, `docker inspect`, `docker stats`, `docker compose up -d / stop / restart / pull / config --images`, HTTP check |
| [`Core/Updater.swift`](../Sources/Macyomi/Core/Updater.swift) | Compares image IDs before and after `pull`; runs `up -d` only if one changed and Suwayomi runs |
| [`Core/Backup.swift`](../Sources/Macyomi/Core/Backup.swift) | Stops the `suwayomi` service, zips `data/` (with exclusions) and `compose.yaml`, starts it again, deletes old backups |
| [`Core/Notifier.swift`](../Sources/Macyomi/Core/Notifier.swift) | macOS notifications (`UserNotifications`); asks for permission on first run |
| [`Core/Shell.swift`](../Sources/Macyomi/Core/Shell.swift) | Runs tools off the main thread with a fixed PATH |
| [`Core/Paths.swift`](../Sources/Macyomi/Core/Paths.swift) | Folders, and writes `compose.yaml` on first Start if it's missing |
| [`Scripts/package.sh`](../Scripts/package.sh) | Builds `build/Macyomi.app`, signs it ad hoc; `--install` copies it to `/Applications` |

Status comes from two checks:

| Docker engine | Container | HTTP on 4567 | Dot |
|---|---|---|---|
| not answering | – | – | gray, "Docker Desktop isn't running" |
| answering | missing or `exited` | – | gray, "stopped" |
| answering | `running` | no answer | amber, "starting" |
| answering | `running` | any answer | green, "running" |

The dot is also amber while the app runs a command. Bundle ID: `local.macyomi`.

## Rules for the app

- **Call Docker by its full path, `/usr/local/bin/docker`.** Mac apps don't get the shell's PATH.
- **Keep the data out of `~/Documents` and `~/Desktop`.** iCloud sync can corrupt the database.
- **Check status with Docker's container state and a plain HTTP check of port 4567.** The GraphQL API needs a login (UI Login), so it can't be used for status.
- **Use the Compose project name `macyomi`** for every command: `docker compose -p macyomi -f "<compose.yaml>" -f "<compose.tunnel.yaml>" …`. The tunnel's profile comes from `COMPOSE_PROFILES` in `.env`.
- **Tunnel status comes from the tunnel container's state and its log.** "Registered tunnel connection" means connected; a container that keeps restarting shows its last log line. A quick tunnel's address is the last `https://….trycloudflare.com` in the log.
- **The tunnel mode follows the token.** No `tunnel-token` means the `quick-tunnel` profile; a saved token means `tunnel`. Start points `COMPOSE_PROFILES` at the right one.

## Security

- Suwayomi listens on `127.0.0.1` unless the Wi-Fi Access switch is on (`0.0.0.0`). Switching recreates only the Suwayomi container; a stopped Suwayomi uses the new address at the next Start.
- The macOS firewall is on. Docker Desktop may need to be allowed in Firewall Options before a phone can connect.
- Keep Mac Awake holds a `PreventUserIdleSystemSleep` assertion named "Macyomi: Suwayomi is running" only while the option is on and Suwayomi runs. macOS drops it if the app quits. Check it with `pmset -g assertions`.
- The tunnel token is kept in Application Support (mode 600), outside the project folder and the backups. With your own domain, Cloudflare Access sits in front of the tunnel. A quick tunnel has only Suwayomi's login.
- UI Login sends the password over plain HTTP. That's fine on this Mac. On home Wi-Fi the risk is small. Away from home, the Cloudflare Tunnel uses HTTPS.
