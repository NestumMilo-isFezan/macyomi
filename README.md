# Macyomi

Run [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server), a manga server, on your Mac, and control it from the menu bar.

> **Status:** Phase 1 is done: Suwayomi and FlareSolverr run in Docker Compose. Phase 2, the menu bar app, is done. Phase 3 adds updates, backups, RAM use and notifications. See [Docs/CHECKLIST.md](Docs/CHECKLIST.md).

## Background

This project started when my phone broke. My whole manga library was on it, and it was wiped out all at once: the series I followed, my reading progress and my downloads.

I wanted the library somewhere I control, on my own machine, local only. [Suwayomi](https://github.com/Suwayomi/Suwayomi-Server) helped a lot with that: it's a self-hosted manga server, so the library lives on a computer instead of a phone. But Suwayomi is a server. You run it yourself, usually with Docker, and you reach it from other devices with port forwarding. That means setup, configuration and terminal commands every time something needs to change.

Macyomi is a wrapper around Suwayomi for the Mac. It has:

- **The configuration I need, ready to go:** a Docker Compose setup with Suwayomi and FlareSolverr (for sites behind Cloudflare checks), login turned on, and the data in a normal folder that's easy to find and back up.
- **A menu bar app** to start, stop, open, update and back up Suwayomi, without the terminal.
- **Local only:** Suwayomi listens on this Mac only, with no port forwarding.

For now it's for reading manga on the Mac. Reading on other devices over Wi-Fi is planned for later (Phase 4).

## What you need

- macOS
- Docker Desktop, with `docker` at `/usr/local/bin/docker`
- For the menu bar app (Phase 2 and later): Swift 6 (comes with Xcode or the Command Line Tools)

## Build and install the menu bar app

```bash
Scripts/package.sh --install
```

This builds `build/Macyomi.app`, signs it ad hoc, replaces `/Applications/Macyomi.app` and opens it. The book icon in the menu bar has a dot: green when Suwayomi is running, amber while it starts, gray when it or Docker Desktop is stopped. Click it for a panel with an on/off switch, the status of Suwayomi, FlareSolverr and Docker Desktop, memory use, and buttons to open Suwayomi, its data folder and its log. **Check for Updates** pulls new images and restarts only if something changed; it also checks once a day. **Back Up Now** stops Suwayomi for a few seconds and saves a dated zip of the library and settings (the 10 newest are kept). You get a notification when either finishes or fails. The app turns on Open at Login the first time it runs.

## Run Suwayomi without the app

The Compose file in this repo is [Resources/compose.yaml](Resources/compose.yaml). The copy in use lives next to the data:

```bash
mkdir -p ~/Library/Application\ Support/Macyomi/data
cp Resources/compose.yaml ~/Library/Application\ Support/Macyomi/compose.yaml
docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml up -d
```

Then open <http://127.0.0.1:4567> and sign in.

Common commands:

```bash
docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml ps
docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml restart
docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml down
```

The app's **Check for Updates** does this. By hand, pull the new images and recreate the containers:

```bash
docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml pull && docker compose -f ~/Library/Application\ Support/Macyomi/compose.yaml up -d
```

## Access from away (Cloudflare Tunnel)

Turn on **Access from Away** in the panel. After a few seconds the panel shows an address such as `https://<four-words>.trycloudflare.com` and a QR code. Open it on your phone from anywhere. There's nothing to set up: no account and no domain. Wi-Fi Access can stay off: the tunnel reaches Suwayomi inside Docker. With both on, the card's Wi-Fi / Anywhere picker chooses which address and QR code to show.

- **The address is temporary.** It changes each time the tunnel starts: when you turn the switch on, restart Suwayomi, update, or restart the Mac. The panel always shows the current one.
- **Suwayomi's login is the lock.** The connection is HTTPS, but anyone who has the address reaches the login page. Don't post the address anywhere.
- **It's Cloudflare's free test service**, with no uptime promise and at most 200 requests in flight. That's fine for reading.
- **It works only while the Mac is awake and Suwayomi runs.** Keep Mac Awake helps.

### Optional: a fixed address on your own domain

If you have a domain whose DNS is on Cloudflare, you can use a fixed address, such as `https://manga.example.com`, with Cloudflare Access asking for a one-time code sent to your email before Suwayomi's login. Set it up once, in the Cloudflare dashboard:

1. Go to **Zero Trust → Networks → Tunnels** and create a tunnel of type **Cloudflared**, named `macyomi`.
2. On the install page, copy the command that contains the token (`cloudflared service install eyJ…`). Don't run it: Macyomi runs the connector in Docker.
3. Add a **public hostname**: a subdomain such as `manga` on your domain, service type **HTTP**, URL `suwayomi:4567`.
4. Go to **Zero Trust → Access → Applications**, add a **Self-hosted** application for the same hostname, and add a policy that allows only your email address. One-time PIN is the simplest login method.
5. In Macyomi, open the **⋯** menu next to Access from Away and choose **Use My Own Domain…**. Paste the hostname and the copied command.

The token is kept in `~/Library/Application Support/Macyomi/tunnel-token`, readable by you only, and isn't included in backups. **Stop Using Own Domain…** (same menu) deletes it from this Mac and goes back to a temporary address; the tunnel itself stays in the dashboard. Cloudflare Access needs a browser sign-in, so apps that talk to Suwayomi's API directly can't get past it.

## Where things are

| What | Where |
|---|---|
| Data (library, settings, downloads) | `~/Library/Application Support/Macyomi/data` |
| Suwayomi settings | `~/Library/Application Support/Macyomi/data/server.conf` |
| Backups | `~/Library/Application Support/Macyomi/backups` |
| WebUI | <http://127.0.0.1:4567> (this Mac). With Wi-Fi Access on, the panel shows the address and a QR code for other devices. |

## Support the projects behind Macyomi

Macyomi is only a wrapper. The real work is done by these open-source projects, so please support them:

| Project | What it does in Macyomi | How to support it |
|---|---|---|
| [Suwayomi-Server](https://github.com/Suwayomi/Suwayomi-Server) (MPL-2.0) | The manga server: library, sources, extensions, downloads | Star the repo, report bugs, and join the [Suwayomi Discord](https://discord.gg/DDZdqZWaHA) |
| [Suwayomi-WebUI](https://github.com/Suwayomi/Suwayomi-WebUI) (MPL-2.0) | The reader and library in the browser at `127.0.0.1:4567` | Star the repo and report bugs |
| [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr) (MIT) | Gets past Cloudflare checks on some manga sites | Star the repo, report bugs, and donate on the maintainer's [Ko-fi](https://ko-fi.com/ngosang) |

Report problems with Suwayomi or FlareSolverr themselves to their repos. Problems with the menu bar app or the Compose setup belong here.

## Docs

- [Overview](Docs/OVERVIEW.md): goals and decisions
- [Architecture](Docs/ARCHITECTURE.md): containers, files and the rules for the app
- [Checklist](Docs/CHECKLIST.md): progress by phase

## License

MIT: see [LICENSE](LICENSE). Suwayomi (MPL-2.0), FlareSolverr (MIT) and cloudflared (Apache-2.0) are separate projects under their own licenses. Macyomi only runs their Docker images and doesn't include their code.
