<div align="center">

<img src="Resources/AppIcon.png" alt="Macyomi icon" width="128" height="128">

# Macyomi

**Your manga library on your Mac, run from the menu bar.**

Macyomi runs [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server), a self-hosted manga server, in Docker,<br>
and gives you one switch to start it, back it up and read on your phone.

[![Release](https://img.shields.io/github/v/release/NestumMilo-isFezan/macyomi)](https://github.com/NestumMilo-isFezan/macyomi/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-lightgrey)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[**Download**](https://github.com/NestumMilo-isFezan/macyomi/releases/latest) · [Quick start](#quick-start) · [Read on your phone](#read-on-other-devices) · [Docs](#docs)

</div>

---

## Features

- **One switch** to start and stop Suwayomi. Docker Desktop opens by itself if needed.
- **Ready to use:** Suwayomi and FlareSolverr (for sites behind Cloudflare checks), with login on.
- **Your data in a normal folder** that's easy to find and back up.
- **Backups and updates** with one click, plus a daily update check.
- **Read on your phone** over Wi-Fi, or from anywhere through a Cloudflare Tunnel. No port forwarding.
- **Keep Mac Awake** while Suwayomi runs, and **Open at Login**.

## Quick start

1. Install [Docker Desktop](https://www.docker.com/products/docker-desktop/).
2. Download the DMG from [Releases](https://github.com/NestumMilo-isFezan/macyomi/releases/latest), open it and drag **Macyomi** onto **Applications**.
3. Open Macyomi. The first time, macOS stops it because it isn't signed by a registered Apple developer. Go to **System Settings → Privacy & Security** and click **Open Anyway**. You do this once.
4. Click the book icon in the menu bar and turn the switch on. When the dot is green, click **Open** and sign in.

> Requires macOS 14 or later on an Apple Silicon Mac, and Docker Desktop with `docker` at `/usr/local/bin/docker`.

## Why I made this

My phone broke, and my whole manga library went with it: the series I followed, my reading progress and my downloads. I wanted the library on a machine I control.

Suwayomi does that well, but it's a server: you run it with Docker and change it from the terminal. Macyomi is the wrapper I wanted: the setup ready to go, and a menu bar app so I never need the terminal.

## Using the app

The book icon's dot shows the state:

| Dot | Meaning |
|---|---|
| 🟢 Green | Suwayomi is running |
| 🟠 Amber | Suwayomi is starting, or the app is busy (backup, update…) |
| ⚪ Gray | Suwayomi or Docker Desktop is stopped |

Click it to open the panel:

| Control | What it does |
|---|---|
| **On/off switch** | Starts or stops Suwayomi and FlareSolverr |
| **Services** | Status and memory use of each container and of Docker Desktop |
| **Wi-Fi Access** | Opens Suwayomi to your network ([more](#on-your-wi-fi)) |
| **Access from Away** | Reaches Suwayomi from anywhere ([more](#from-anywhere)) |
| **Keep Mac Awake** | No idle sleep while Suwayomi runs. Closing the lid still sleeps the Mac. |
| **Open at Login** | On by default |
| **Check for Updates** | Pulls new images and restarts only what changed. Also runs once a day. |
| **Back Up Now** | Stops Suwayomi for a few seconds and saves a zip. The 10 newest are kept. |
| **Open · Data · Logs** | Suwayomi in the browser, its data folder, its log |
| **Restart · Quit** | Quitting Macyomi leaves Suwayomi running |

You get a notification when an update or backup finishes or fails.

## Read on other devices

### On your Wi-Fi

Turn on **Wi-Fi Access**. The panel shows the Mac's address, such as `192.168.1.20:4567`, and a QR code. Scan it with your phone. Turn it off and Suwayomi is on this Mac only again.

If the macOS firewall is on, it can block your phone. The panel then shows a link to Firewall Settings, where you allow Docker.

### From anywhere

Turn on **Access from Away**. After a few seconds the panel shows an address such as `https://<four-words>.trycloudflare.com`, with a QR code. No account or domain needed.

- **The address is temporary.** It changes each time the tunnel starts. The panel always shows the current one.
- **Suwayomi's login is the lock.** Anyone with the address reaches the login page, so don't post it.
- **It's Cloudflare's free test service**, with no uptime promise. Fine for reading.
- **It works only while the Mac is awake** and Suwayomi runs. Keep Mac Awake helps.
- **Off means off.** The app removes the tunnel before the switch shows Off.

With Wi-Fi Access on too, a **Wi-Fi / Anywhere** picker chooses which address to show.

<details>
<summary><b>Optional: a fixed address on your own domain</b></summary>

<br>

If your domain's DNS is on Cloudflare, you can use a fixed address such as `https://manga.example.com`, with Cloudflare Access asking for a one-time email code before Suwayomi's login. Set it up once in the Cloudflare dashboard:

1. **Zero Trust → Networks → Tunnels**: create a **Cloudflared** tunnel named `macyomi`.
2. On the install page, copy the command with the token (`cloudflared service install eyJ…`). Don't run it: Macyomi runs the connector in Docker.
3. Add a **public hostname**: a subdomain such as `manga`, service type **HTTP**, URL `suwayomi:4567`.
4. **Zero Trust → Access → Applications**: add a **Self-hosted** app for that hostname, with a policy that allows only your email. One-time PIN is the simplest login.
5. In Macyomi, click **⋯** next to Access from Away → **Use My Own Domain…**, and paste the hostname and the command.

The token is saved in `tunnel-token`, readable by you only and never backed up. **Stop Using Own Domain…** in the same menu deletes it and goes back to a temporary address. Apps that call Suwayomi's API directly can't get past Cloudflare Access, which needs a browser sign-in.

> This mode hasn't been tested yet.

</details>

## Where things are

Everything lives in `~/Library/Application Support/Macyomi`:

| What | Path |
|---|---|
| Library, settings, downloads | `data/` |
| Suwayomi settings | `data/server.conf` |
| Suwayomi log | `data/logs/application.log` |
| Backups | `backups/` |
| Compose file (yours to edit) | `compose.yaml` |
| Tunnel Compose file (the app's, replaced at launch) | `compose.tunnel.yaml` |
| Switch settings | `.env` |
| Own-domain token (mode 600) | `tunnel-token` |

The WebUI is at <http://127.0.0.1:4567> on this Mac.

## For developers

<details>
<summary><b>Build from source</b></summary>

<br>

Needs Swift 6. The Command Line Tools are enough, because the app doesn't use SwiftUI macros such as `@State`.

```bash
git clone git@github.com:NestumMilo-isFezan/macyomi.git
cd macyomi
Scripts/package.sh --install
```

This builds `build/Macyomi.app`, signs it ad hoc, replaces `/Applications/Macyomi.app` and opens it. Without `--install` it only builds.

Releases are built by GitHub Actions: raise `VERSION` in `Scripts/package.sh`, commit, then push a tag such as `v0.7.4`.

</details>

<details>
<summary><b>Run Suwayomi without the app</b></summary>

<br>

```bash
mkdir -p ~/Library/Application\ Support/Macyomi/data
cp Resources/compose.yaml ~/Library/Application\ Support/Macyomi/compose.yaml
cd ~/Library/Application\ Support/Macyomi
docker compose up -d
```

Then open <http://127.0.0.1:4567> and sign in. Other commands, from the same folder:

```bash
docker compose ps
docker compose restart
docker compose pull && docker compose up -d   # update
docker compose down
```

Compose also reads `.env`, which the app writes: `MACYOMI_BIND` (`127.0.0.1`, or `0.0.0.0` for Wi-Fi access) and `COMPOSE_PROFILES` (the tunnel). Without it, Suwayomi is on this Mac only, with no tunnel.

</details>

## Support the projects behind Macyomi

Macyomi is only a wrapper. The real work is done by these projects, so please support them:

| Project | Its job in Macyomi | How to help |
|---|---|---|
| [Suwayomi-Server](https://github.com/Suwayomi/Suwayomi-Server) | The manga server | Star, report bugs, join the [Discord](https://discord.gg/DDZdqZWaHA) |
| [Suwayomi-WebUI](https://github.com/Suwayomi/Suwayomi-WebUI) | The reader in the browser | Star, report bugs |
| [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr) | Gets past Cloudflare checks | Star, report bugs, [Ko-fi](https://ko-fi.com/ngosang) |
| [cloudflared](https://github.com/cloudflare/cloudflared) | The tunnel for Access from Away | Star, report bugs |

Report problems with those projects to their repos. Problems with the menu bar app or the Compose setup belong [here](https://github.com/NestumMilo-isFezan/macyomi/issues).

## Docs

- [Overview](Docs/OVERVIEW.md): goals and decisions
- [Architecture](Docs/ARCHITECTURE.md): containers, files and the rules for the app
- [Checklist](Docs/CHECKLIST.md): progress by phase

## License

[MIT](LICENSE). Suwayomi and Suwayomi-WebUI (MPL-2.0), FlareSolverr (MIT) and cloudflared (Apache-2.0) keep their own licenses. Macyomi only runs their Docker images and includes none of their code.
