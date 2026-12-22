# qBittorrent + ProtonVPN + *arr stack in Docker

A modular Docker Compose stack:

- **Always on:** qBittorrent, with all of its traffic forced through [ProtonVPN](https://protonvpn.com/)
  (WireGuard) by [Gluetun](https://github.com/qdm12/gluetun). The VPN's
  forwarded port is synced into qBittorrent automatically.
- **Optional, turned on in `.env`:** Prowlarr, FlareSolverr, Sonarr, Radarr,
  Lidarr, Bazarr, Jellyfin, Seerr and Watchtower.

## Contents

- [qBittorrent + ProtonVPN + \*arr stack in Docker](#qbittorrent--protonvpn--arr-stack-in-docker)
  - [Contents](#contents)
  - [Quick start](#quick-start)
  - [Choosing services](#choosing-services)
  - [How it fits together](#how-it-fits-together)
  - [Wiring the apps together](#wiring-the-apps-together)
  - [Configuration reference](#configuration-reference)
  - [Everyday commands](#everyday-commands)
  - [Troubleshooting](#troubleshooting)
  - [Repository layout](#repository-layout)
  - [License](#license)

## Quick start

You need Docker with the Compose plugin, v2.24 or newer, and a **paid**
[ProtonVPN](https://protonvpn.com/) plan. Port forwarding isn't available on the free plan.

1. **Clone the repository**
   ```sh
   git clone https://github.com/arvitus/qbittorrent-protonvpn-docker.git
   cd qbittorrent-protonvpn-docker
   ```

2. **Run the setup script**
   ```sh
   ./scripts/setup.sh
   ```
    It creates a `.env` file, the `config/` and `data/` folders with the right owner
    and a default qBittorrent config. It never overwrites anything, so you can re-run it safely.

3. **Get a WireGuard key**  
   Open https://account.protonvpn.com/downloads, enable **NAT-PMP (Port Forwarding)**, and create a config for any server.  
   Copy its `PrivateKey` into `WIREGUARD_PRIVATE_KEY` in `.env`.

4. **Pick your services**  
   Set `COMPOSE_PROFILES` in `.env` (see [Choosing services](#choosing-services)).

5. **Start the stack**
   ```sh
   docker compose up -d
   ```

6. **First login to qBittorrent**  
   Open <http://localhost:8080>.

   The user is `admin`. Get the temporary password with `docker logs qbittorrent 2>&1 | grep -i password`.

   Then, under **Tools → Options -> Web UI**
    - Set a permanent password
    - Check `Bypass authentication for clients on localhost`. If it is enabled, the setup script successfully set some settings for you: *save location, incomplete location, bypass auth on localhost, network interface*

7. **Automatic configuration of the other apps**  
   Running `./scripts/configure.sh setup` (containers must be running) will setup
   some connections between the apps for you: 
    - add qBittorrent as a download client to Sonarr/Radarr/Lidarr
    - add the root folders for Sonarr/Radarr/Lidarr (e.g. `/data/media/tv`)
    - add Sonarr/Radarr/Lidarr as application to Prowlarr

## Choosing services

Each optional service is a [Compose profile](https://docs.docker.com/compose/how-tos/profiles/).
List the ones you want, comma-separated, in `.env`:

```ini
COMPOSE_PROFILES=prowlarr,flaresolverr,sonarr,radarr,jellyfin,seerr
```

`COMPOSE_PROFILES=all` turns on everything except Watchtower. After changing
the list, run `docker compose up -d --remove-orphans`.

| Profile        | What it does                                                                     | Web UI        |
| -------------- | -------------------------------------------------------------------------------- | ------------- |
| *(always on)*  | **qBittorrent** behind **Gluetun**                                               | `:8080`       |
| `prowlarr`     | Indexer manager. Feeds every *arr app.                                           | `:9696`       |
| `flaresolverr` | Gets past Cloudflare challenges for some indexers.                               | internal only |
| `sonarr`       | TV series                                                                        | `:8989`       |
| `radarr`       | Movies                                                                           | `:7878`       |
| `lidarr`       | Music                                                                            | `:8686`       |
| `bazarr`       | Subtitles for Sonarr and Radarr                                                  | `:6767`       |
| `jellyfin`     | Media server                                                                     | `:8096`       |
| `seerr`        | Request portal that sends requests to Sonarr and Radarr                          | `:5055`       |
| `watchtower`   | Nightly automatic image updates. Mounts the Docker socket, so it is opt-in only. | none          |

Readarr isn't included because the project has been retired.

## How it fits together

```text
             internet
                ▲
                │ WireGuard tunnel (kill switch)
          ┌─────┴─────┐
          │  gluetun  │◄── qbittorrent (shares gluetun's network)
          └─────┬─────┘
                │ docker network: reach qBittorrent at http://gluetun:8080
  ┌─────────┬───┴─────┬─────────┬─────────┬──────────┬────────┐
prowlarr  sonarr   radarr    lidarr    bazarr   jellyfin   seerr
```

- **Only torrent traffic goes through the VPN.** The other apps use your
  normal connection. To send another service through the VPN, give it
  `network_mode: service:gluetun` and move its `ports:` entry onto `gluetun`.
- **One data folder means instant imports.** Everything follows the
  [TRaSH Guides](https://trash-guides.info/File-and-Folder-Structure/) layout,
  so Sonarr and Radarr hardlink finished downloads into the library instead of
  copying them. Seeding keeps working and no extra disk space is used:

  ```text
  data/
  ├── torrents/{incomplete,tv,movies,music}   ← qBittorrent sees only this part
  └── media/{tv,movies,music}                 ← libraries (Jellyfin: read-only)
  ```

- **Web UIs are private by default.** They're published on `127.0.0.1`. Set
  `BIND_ADDRESS=0.0.0.0` to reach them from other devices on your network.

## Wiring the apps together

Containers reach each other by service name. The one exception is
qBittorrent, which you reach through **`gluetun`**.

| Service                  | Setting                                    | Details                                                                                                                                                                                                               |
| ------------------------ | ------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sonarr / Radarr / Lidarr | Download client → qBittorrent              | Host `gluetun`, Port `8080`, Category `tv` / `movies` / `music`, qBittorrent API key<br>**This can be automated by running `./scripts/configure.sh setup`!**                                                          |
| Sonarr / Radarr / Lidarr | Root folder                                | `/data/media/tv` / `/data/media/movies` / `/data/media/music`<br>**This can be automated by running `./scripts/configure.sh setup`!**                                                                                 |
| Prowlarr                 | Settings → Apps → Sonarr / Radarr / Lidarr | `http://sonarr:8989` / `http://radarr:7878` / `http://lidarr:8686`, Prowlarr Server: `http://prowlarr:9696`, Sonarr / Radarr / Lidarr API key<br>**This can be automated by running `./scripts/configure.sh setup`!** |
| Prowlarr                 | Settings → Indexers → FlareSolverr         | `http://flaresolverr:8191`, then tag the indexers that need it                                                                                                                                                        |
| Bazarr                   | Settings → Sonarr / Radarr                 | Host `sonarr` / `radarr`, Sonarr / Radarr API key                                                                                                                                                                     |
| Jellyfin                 | Libraries                                  | `/data/media/tv`, `/data/media/movies`, `/data/media/music`                                                                                                                                                           |
| Seerr                    | Jellyfin, Sonarr, Radarr                   | `http://jellyfin:8096`, `sonarr`, `radarr`                                                                                                                                                                            |

Each app's API key is under **Settings → General** in that app.

## Configuration reference

All settings live in `.env`. The full list with comments is in
[`.env.example`](.env.example).

| Variable                             | Default                 | Purpose                                                                                                                    |
| ------------------------------------ | ----------------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `COMPOSE_PROFILES`                   | *(empty)*               | Optional services to run.                                                                                                  |
| `WIREGUARD_PRIVATE_KEY`              | required                | ProtonVPN WireGuard key with NAT-PMP enabled.                                                                              |
| `SERVER_COUNTRIES` / `SERVER_CITIES` | any                     | Server filters, comma-separated.                                                                                           |
| `QBT_WEBUI_PORT`                     | `8080`                  | qBittorrent Web UI port.                                                                                                   |
| `PUID` / `PGID` / `UMASK`            | `1000` / `1000` / `002` | Owner and permissions of files the containers create.                                                                      |
| `TZ`                                 | `Etc/UTC`               | Timezone, for example `Europe/London`.                                                                                     |
| `BIND_ADDRESS`                       | `127.0.0.1`             | Host address the Web UIs are published on.                                                                                 |
| `EXTERNAL_NETWORK`                   | *(empty)*               | Name of a Docker network to use. Leave empty to use the default network.<br>This can be useful when using a reverse proxy. |
| `CONFIG_DIR`                         | `./config`              | Per-app settings and databases. Back this up.                                                                              |
| `DATA_DIR`                           | `./data`                | Torrents and media. Must be one filesystem for hardlinks to work.                                                          |
| `CACHE_DIR`                          | `./.cache`              | Cache files. May be cleared when apps are stopped.                                                                         |
| `WATCHTOWER_SCHEDULE`                | `0 0 4 * * *`           | When Watchtower checks for updates (6-field cron).                                                                         |

If you leave a required value empty, Compose stops with an error that names
the variable.

## Everyday commands

```sh
docker compose up -d --remove-orphans         # start or apply .env changes
docker compose ps                             # status and health
docker compose logs -f <service>              # follow one service's logs
docker compose pull && docker compose up -d   # update every image
docker compose down                           # stop (data and config are kept)
```

Check that the VPN is working:

```sh
ip -4 a | grep $(docker exec qbittorrent curl -s https://ipinfo.io/ip) # should have no ouput. If it does, qbittorrent is using your host IP
docker exec qbittorrent curl -s https://ipinfo.io/ip                   # should be a ProtonVPN IP, not yours
docker logs gluetun 2>&1 | grep -i "port forwarded"                    # the port ProtonVPN forwarded
```

## Troubleshooting

| Symptom                                     | Things to check                                                                                                                   |
| ------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `required variable ... is missing a value`  | That variable is empty in `.env`.                                                                                                 |
| Gluetun keeps restarting or stays unhealthy | Run `docker logs gluetun`. Usually the key is wrong, or no port-forwarding server matches your country or city filter.            |
| No forwarded port in Gluetun's logs         | The WireGuard config was made without **NAT-PMP**. Generate a new one and update the key.                                         |
| Sonarr or Radarr can't reach qBittorrent    | Use host `gluetun`, not `qbittorrent`.                                                                                            |
| Imports are copies, not hardlinks           | `DATA_DIR` spans more than one filesystem, or an app has a different mount. Use the paths in [Wiring](#wiring-the-apps-together). |
| `Permission denied` on config or data       | Run `sudo chown -R $PUID:$PGID config data`, using your values.                                                                   |
| A Web UI is unreachable from another device | Set `BIND_ADDRESS=0.0.0.0` and run `docker compose up -d`.                                                                        |

## Repository layout

```text
compose.yaml          entry point: includes every module
services/_base.yaml   shared defaults (restart, logging, TZ, PUID/PGID, labels)
services/<name>.yaml  one file per service
scripts/setup.sh      one-time setup (.env, folders, default qBittorrent config)
.env.example          every setting, documented
```

To add your own service, create `services/<name>.yaml` that
`extends: { file: services/_base.yaml, service: lsio }` (or `base`), give it a
profile, and add one line to `include:` in `compose.yaml`.

## License

MIT. See [LICENSE](LICENSE).
