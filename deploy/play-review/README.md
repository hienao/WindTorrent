# Google Play review downloader stack

This Compose project runs isolated Aria2, qBittorrent, and Transmission
instances for Google Play review. Caddy terminates HTTPS for three dedicated
hostnames. Downloader administration ports bind only to server loopback;
BitTorrent peer ports remain public.

Do not connect this stack to personal downloads or storage. Keep it online and
globally reachable for as long as the credentials remain in Play Console.

## 1. Prepare DNS and firewall

Create three DNS A/AAAA records pointing to the Docker server:

- `aria2-review.example.com`
- `qbit-review.example.com`
- `transmission-review.example.com`

Allow inbound TCP `80` and TCP/UDP `443`. Also allow the configured peer ports
on both TCP and UDP: `6888`, `6881`, and `51413` by default. Do not expose host
ports `6800`, `8080`, or `9091`; Compose binds them to `127.0.0.1` for local
administration only.

## 2. Configure the deployment

```bash
cd deploy/play-review
cp .env.example .env
id -u
id -g
openssl rand -hex 24
openssl rand -hex 24
```

Edit `.env` and replace every example domain, email address, UID/GID, and
secret. Credentials must contain ASCII characters only for Play review.

Prepare writable directories before the first start:

```bash
mkdir -p \
  runtime/caddy/data runtime/caddy/config \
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

Caddy obtains public TLS certificates automatically. DNS must already resolve
to the server, and ports 80/443 must be reachable for certificate issuance.

## 3. Set a persistent qBittorrent review account

The LinuxServer qBittorrent image intentionally generates a temporary password
for the `admin` user on first startup. Read it from the logs:

```bash
docker compose logs qbittorrent
```

From an administrator workstation, create an SSH tunnel to the loopback-only
Web UI:

```bash
ssh -L 18080:127.0.0.1:8080 SERVER_USER@SERVER_HOST
```

Open `http://127.0.0.1:18080`, sign in as `admin` with the temporary password,
then go to **Tools > Options > Web UI** and:

1. Set a permanent ASCII-only reviewer username and password.
2. Keep qBittorrent's own HTTPS option disabled; Caddy provides HTTPS.
3. Keep CSRF and clickjacking protection enabled.
4. Enable host-header validation and add `*; qbit-review.example.com` to
   **Server domains**, replacing the example with `QBIT_DOMAIN` from `.env`.
5. Save the settings and verify a new login through
   `https://qbit-review.example.com`.

The qBittorrent username/password persists under
`runtime/qbittorrent/config`. Back up that directory and never delete it while
the credentials are registered in Play Console.

## 4. Verify WindTorrent connections

Use these values in a Play-track WindTorrent build:

| Downloader | Server address | Port | HTTPS | Credential |
| --- | --- | ---: | --- | --- |
| Aria2 | value of `ARIA2_DOMAIN` | 443 | On | `ARIA2_RPC_SECRET` |
| qBittorrent | value of `QBIT_DOMAIN` | 443 | On | Permanent account from step 3 |
| Transmission | value of `TRANSMISSION_DOMAIN` | 443 | On | `TRANSMISSION_USERNAME` / `TRANSMISSION_PASSWORD` |

Test from a mobile network, not only from the server LAN. The three hostnames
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
