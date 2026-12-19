# Checklist

Each phase must work before the next one starts.

## Phase 1: Docker Compose and moving the data (done 2026-12-19)

- [x] Write `compose.yaml` with Suwayomi (`ghcr.io/suwayomi/tachidesk`) and FlareSolverr (`ghcr.io/flaresolverr/flaresolverr:latest`), both `restart: unless-stopped`.
- [x] Copy the data from the old `suwayomi-data` volume into the data folder.
- [x] Replace the old container with `docker compose up -d`. Check that the library and settings are still there.
- [x] In Suwayomi, set the FlareSolverr URL to `http://flaresolverr:8191` and enable it.
- [x] Turn on Suwayomi's login (UI Login).
- [x] Delete the old `suwayomi` container and `suwayomi-data` volume after the new setup is confirmed.

## Phase 2: Menu bar app, basic version (done 2026-12-19)

- [x] Status dot: green when running, gray when stopped, amber while starting.
- [x] Panel (instead of a menu): on/off switch for Start and Stop, Open Suwayomi, Restart, Show data in Finder, Logs, Quit.
- [x] If Docker Desktop isn't running, start it and wait for it (up to 3 minutes).
- [x] Open the app at login (turned on at first run; "Open at Login" in the menu).
- [x] Click-through by hand: each menu item, the dot colors, Start with Docker Desktop quit, and a log out and back in.

## Phase 3: Extras (done 2026-12-19)

- [x] Check for updates: pull new images, and restart only if something changed. A button, and an automatic check once a day while Docker Desktop runs.
- [x] Back up now: save a dated backup of the library and settings, without the downloads folder. Suwayomi stops for the copy; the 10 newest are kept.
- [x] Show RAM use in the menu.
- [x] Notify when an update or backup finishes, or when something fails.
- [x] Click-through by hand: Check for Updates, Back Up Now (Suwayomi comes back afterwards), the backups folder button, the RAM figures, and allowing notifications.

## Phase 4: Access from other devices (done 2026-12-19, version 0.7.0)

Build in this order. Each step is tested on its own.

### 4a. Wi-Fi access (done 2026-12-19, version 0.4.0)

- [x] Put the bind address in `compose.yaml` as an env value (`MACYOMI_BIND`, default `127.0.0.1`). The app writes it to a `.env` file next to `compose.yaml`, and changes the old fixed port line in an existing `compose.yaml` the first time it's needed.
- [x] "Wi-Fi access" switch in the panel, off by default. Turning it on or off sets `0.0.0.0` or `127.0.0.1` and recreates only the Suwayomi container.
- [x] While it is on, show the Wi-Fi address (`http://<ip>:4567`) and a QR code (made with Core Image). Read the address again each time the panel opens.
- [x] While it is on and the macOS firewall is on, show a one-line hint with a link to Firewall Settings and a close button that hides it for good.

### 4b. Keep awake (done 2026-12-19, version 0.5.0)

- [x] "Keep Mac awake" option, off by default. While on, the app holds a power assertion against idle sleep only while Suwayomi runs, and releases it when Suwayomi stops or the app quits. Closing the lid still puts the Mac to sleep.

### 4c. Access from away (Cloudflare Tunnel) (done 2026-12-19, version 0.7.0)

- [x] Quick tunnel by default, like Flock: `cloudflared-quick` runs `tunnel --url http://suwayomi:4567` and gets a random `https://<words>.trycloudflare.com` address. No account, domain or dialog. The panel reads the address from the container's log and shows it with a QR code, copy and open buttons.
- [x] Optional own domain: a named tunnel (`cloudflared`) with a fixed hostname and Cloudflare Access, set up once in the dashboard (steps in the README). "Use My Own Domain…" in the ⋯ menu asks for the hostname and the install command or token; "Stop Using Own Domain…" deletes the token and goes back to a quick tunnel.
- [x] Both services are in an app-owned `compose.tunnel.yaml`, under the profiles `quick-tunnel` and `tunnel`. The switch sets `COMPOSE_PROFILES` in `.env` to the one for the current mode, so the tunnel follows Start, Stop and Restart. The token is in `tunnel-token` (mode 600) in Application Support, never in the project or the backups.
- [x] "Cloudflare Tunnel" row under Services while it's on: green when connected, with the last error if it keeps failing.
- [x] Wi-Fi Access and Access from Away share one section and one card with one QR code; with both on, a Wi-Fi / Anywhere picker chooses (0.7.1).
- [ ] Own domain: not tested with a real token (needs a domain on Cloudflare). Test it if you add one.

### 4d. Click-through by hand

- [x] Wi-Fi switch on and off, opening Suwayomi from the phone with the QR code, and the address after a Wi-Fi change.
- [x] Keep awake: the Mac doesn't idle-sleep while Suwayomi runs, and sleeps normally once it stops (`pmset -g assertions`).
- [x] Quick tunnel: turn it on, open the address on the phone over mobile data with Wi-Fi off, sign in, and check that the reader and live download progress work. Turn it off: the address stops working.
