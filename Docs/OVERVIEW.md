# Overview

Macyomi runs [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server), a manga server, on this Mac. The data stays in a normal folder, and a menu bar app starts, stops and opens Suwayomi, so you don't need the terminal.

## Status

**All four phases are done (2026-12-19), at version 0.7.3.** 0.7.2 was a code-review pass (backup errors, the Logs tile, tunnel-token checks); 0.7.3 makes sure the tunnel is really gone when Access from Away is off. Only the optional own-domain tunnel is untested, because it needs a domain on Cloudflare. The progress is in [CHECKLIST.md](CHECKLIST.md).

Suwayomi now runs from Docker Compose:

- It listens on `http://127.0.0.1:4567` (this Mac only). The Wi-Fi Access switch opens it to the network (`0.0.0.0`).
- Login is on (UI Login).
- FlareSolverr runs next to it for Cloudflare checks.

## Goals

- Run Suwayomi locally, on Docker Desktop.
- Keep the library, settings and downloads in a folder that is easy to find and back up.
- Control everything from the menu bar: status, start, stop, open, update and back up.
- Later, read on a phone over Wi-Fi or from away from home, safely.

## Decisions

- **Local only.** Cloudflare Containers were rejected: the disk is likely temporary, it costs about $13–60 a month to run all the time, and it needs a Worker. Router port forwarding was rejected as unsafe.
- **Swift, not Go or Rust.** The app is for this Mac only. Swift gives a native menu bar, launch at login (`SMAppService`) and notifications. Build it with `swift build` and a packaging script, signed locally. Xcode is optional.
- **Menu bar app**, not a plain Dock launcher.
- **Quitting the app doesn't stop Suwayomi.** The containers keep running; use Stop first if you want them off.
- **A dashboard panel, not a menu (2026-12-19).** An AppKit `NSStatusItem` opens a borderless `NSPanel` with SwiftUI content, in the style of Flock's panel. SwiftUI `MenuBarExtra` was dropped because its dividers didn't match macOS menus. `@Observable` drives the updates.
- **Code is split into `Sources/Macyomi/View` (UI) and `Sources/Macyomi/Core` (model, Docker, paths).**
- **No SwiftUI macros (`@State`, `#Preview`).** The Command Line Tools have no SwiftUI macro plugin.
- **Backups stop Suwayomi for the copy (2026-12-19).** The H2 database can't be copied safely while it's in use. Suwayomi's own backup was not used, because the app would need your login. FlareSolverr keeps running.
- **Backups go to `~/Library/Application Support/Macyomi/backups` (2026-12-19)**, as dated zips. The 10 newest are kept. Left out: `downloads`, `cache`, `logs`, `bin`, `webUI`, `android-compat`, `local`.
- **Updates: a button, plus a check once a day (2026-12-19).** The daily check runs only while Docker Desktop already runs and the app is idle, and says nothing when there is no update. If it fails, it tries again an hour later. A stopped Suwayomi isn't started by an update; the next Start uses the new image.
- **Settings go in `server.conf` or the WebUI**, not in environment variables. Suwayomi has no `AUTH_*` or `FLARESOLVERR_*` environment variables.
- **Phase 4 plan (2026-12-19).** The steps are in [CHECKLIST.md](CHECKLIST.md#phase-4-access-from-other-devices-planned-2026-12-19-starts-after-the-phase-3-click-through).
  - **Every way in is off by default.** Wi-Fi access, keep awake and access from away are each a switch in the panel.
  - **One `compose.yaml`.** The bind address comes from an env value in a `.env` file, and switching it recreates only Suwayomi.
  - **Remote access: Cloudflare Tunnel, not Tailscale.** You chose it.
  - **A quick tunnel by default, like Flock (2026-12-19).** You chose no setup over a fixed address: one switch gives a random `trycloudflare.com` address with HTTPS and no account or domain. The trade-offs: the address changes each time the tunnel starts, Suwayomi's login is the only lock, and Cloudflare gives no uptime promise and a cap of 200 requests in flight. WebSockets work, so live updates do; Server-Sent Events don't.
  - **Your own domain stays as an option**: a named tunnel with a fixed hostname and Cloudflare Access in front, set up once by hand in the dashboard. The mode follows the saved token: no token means a quick tunnel.
  - **`cloudflared` runs as a container in a Compose profile**, in its own `compose.tunnel.yaml` that the app owns and replaces. It reaches Suwayomi over the Docker network, so Suwayomi can stay on `127.0.0.1` while only the tunnel is on.
- **Each phase must work before the next one starts.**
