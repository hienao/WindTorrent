# Google Play review downloader stack

This Compose project runs isolated Aria2, qBittorrent, and Transmission
instances for Google Play review. The downloader ports are exposed directly;
there is no reverse proxy or TLS termination in this stack.

[qBittorrent uses its upstream official image](https://github.com/qbittorrent/docker-qbittorrent-nox).
Transmission and aria2 do not publish official runtime images, so this stack
uses the maintained LinuxServer Transmission image and P3TERX Aria2 Pro image
respectively.

Do not connect this stack to personal downloads or storage. Keep it online and
globally reachable for as long as the credentials remain in Play Console.

## 1. Prepare the server and firewall

Use a dedicated public server IP or create one DNS A/AAAA record pointing to
the Docker server. Allow inbound TCP on the three service ports:

- `6800` for Aria2 RPC
- `8080` for qBittorrent Web API
- `9091` for Transmission RPC

Also allow the configured peer ports on both TCP and UDP: `6888`, `6881`, and
`51413` by default.

Because there is no TLS proxy, service credentials travel over plain HTTP.
Deploy this review stack on an isolated, quota-limited server and do not reuse
personal or production credentials.

## 2. Configure the deployment

```bash
cd deploy/play-review
cp .env.example .env
id -u
id -g
openssl rand -hex 24
openssl rand -hex 24
```

Edit `.env` and replace every UID/GID and secret. Credentials must contain
ASCII characters only for Play review. Change the public ports if their
defaults conflict with another service.

Prepare writable directories before the first start:

```bash
mkdir -p \
  runtime/aria2/config runtime/downloads/aria2 \
  runtime/qbittorrent/config runtime/downloads/qbittorrent \
  runtime/transmission/config runtime/transmission/watch \
  runtime/downloads/transmission
sudo chown -R "$(id -u):$(id -g)" runtime
```

If `DATA_ROOT` or `DOWNLOAD_ROOT` points elsewhere, create and assign ownership
to those paths instead.

Validate and start the stack:

```bash
docker compose --env-file .env config
docker compose pull
docker compose up -d
docker compose ps
```

## 3. Set a persistent qBittorrent review account

The official qBittorrent image generates a temporary password for the `admin`
user on first startup. Read it from the logs:

```bash
docker compose logs qbittorrent
```

Open `http://SERVER_HOST:QBIT_WEBUI_PORT`, sign in as `admin` with the temporary
password, then go to **Tools > Options > Web UI** and:

1. Set a permanent ASCII-only reviewer username and password.
2. Keep qBittorrent's HTTPS option disabled.
3. Keep CSRF and clickjacking protection enabled.
4. Enable host-header validation and add the public hostname or IP used by the
   reviewer to **Server domains**.
5. Save the settings and verify a new login through the public address.

The qBittorrent username/password persists under
`runtime/qbittorrent/config`. Back up that directory and never delete it while
the credentials are registered in Play Console.

## 4. Verify WindTorrent connections

Use these values in a Play-track WindTorrent build:

| Downloader | Server address | Port | HTTPS | Credential |
| --- | --- | ---: | --- | --- |
| Aria2 | public server IP or hostname | `ARIA2_RPC_PORT` | Off | `ARIA2_RPC_SECRET` |
| qBittorrent | public server IP or hostname | `QBIT_WEBUI_PORT` | Off | Permanent account from step 3 |
| Transmission | public server IP or hostname | `TRANSMISSION_WEBUI_PORT` | Off | `TRANSMISSION_USERNAME` / `TRANSMISSION_PASSWORD` |

Test from a mobile network, not only from the server LAN. All three services
must work without VPN, IP allowlisting, OTP, CAPTCHA, or location restrictions.

For reviewer-visible content, add only a legal public download such as an
Ubuntu or Debian ISO. Put this stack on a quota-limited volume and apply host
bandwidth limits so the public review account cannot affect other workloads.

## 5. Operations

```bash
# Follow logs
docker compose logs -f --tail=200

# Restart services without deleting state
docker compose restart

# Update images while preserving state
docker compose pull
docker compose up -d

# Stop containers while preserving state
docker compose down
```

Do not use `docker compose down -v` or delete `runtime/`; doing so can invalidate
the qBittorrent credentials supplied to Google Play.
