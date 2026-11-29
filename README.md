# Postiz self-host — Agiele (13 brands, unlimited channels + posts)

Replaces Buffer. Postiz is open source (AGPL-3.0); self-hosting has **no channel limit and no post limit**.
Cost = the VPS only.

## What this installs

| Piece | What it is |
| --- | --- |
| `postiz-app` | Postiz web app (the scheduler you log into) |
| `postiz-postgres` | Postgres 17, the database |
| `postiz-redis` | Redis, queue/cache |
| temporal stack | Postiz's workflow engine (required since v2.12) |
| `caddy` | HTTPS + reverse proxy on your domain, auto Let's Encrypt |

Installed to `/opt/postiz/app`, data in Docker volumes, nightly DB backup to `/opt/postiz/backups` (14-day retention).

## 1. Server

Hostinger hPanel -> VPS -> choose **KVM 1 (1 vCPU / 4 GB RAM / 50 GB NVMe, Ubuntu 24.04 with Docker template)**.
2 GB is the documented minimum but the Temporal/Elasticsearch sidecar is happier with 4 GB.
Note the public IPv4.

## 2. DNS

In Cloudflare (agiele.com zone) add:

| Type | Name | Content | Proxy |
| --- | --- | --- | --- |
| A | `social` | `<VPS IPv4>` | **DNS only** (grey cloud) |

Grey cloud matters: Caddy needs to answer the ACME challenge directly on port 80.

Wait until `ping social.agiele.com` resolves to the VPS IP.

## 3. Install (one command, as root)

```bash
ssh root@<VPS IPv4>
apt-get update -y && apt-get install -y curl
curl -fsSL https://raw.githubusercontent.com/Ujwal100000/postiz-deploy/main/install.sh -o install.sh
sudo DOMAIN=social.agiele.com bash install.sh
```

Secrets (JWT + DB password) are generated **on the server** into `/opt/postiz/app/.secrets` and are never stored in this repo.

## 4. First login

Open `https://social.agiele.com` and register the first account — the first user becomes the admin.
Then lock public signups:

```bash
cd /opt/postiz/app
sed -i "s|DISABLE_REGISTRATION: 'false'|DISABLE_REGISTRATION: 'true'|" docker-compose.yaml
docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d
```

## 5. Meta developer app (Facebook Pages + Instagram)

Instagram and Facebook share one Meta app. In <https://developers.facebook.com/apps/creation/>:

1. Use case: "Other" (bottom of the list), type Business.
2. Add product **Facebook Login for Business**.
3. Valid OAuth redirect URIs:
   - `https://social.agiele.com/integrations/social/facebook`
   - `https://social.agiele.com/integrations/social/instagram`
4. Copy the App ID and App Secret into the server:

```bash
sudo bash /opt/postiz/app/configure-meta.sh <APP_ID> <APP_SECRET>
```

5. In Postiz -> Channels -> Add channel -> Facebook / Instagram, and authorise the pages.
   Every Instagram account must be a **Business or Creator** account linked to a Facebook Page.

For 13 brands you will eventually want App Review + business verification on the Meta app.
Until then the app works for accounts held by app admins/developers — enough to run your own brands.

## 6. Optional: connect LinkedIn, X, Threads, YouTube, TikTok

Each network needs its own developer app; drop the IDs into `docker-compose.yaml` (the
`Social Media API Settings` block already has the variable names) and restart:

```bash
cd /opt/postiz/app
docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d
```

## 7. Automation (Juno driving Postiz)

In Postiz -> Settings -> Public API, create an API key.
Juno uses it to create and schedule posts per brand, so no manual queue-building.
The API key lives in the credential store, not in this repo.

## 8. Brand separation

Create one Postiz **Customer/Brand** per company and keep each brand's channels inside it.
Never cross-post between Agiele Finance / AI / Marketing / Funding / Law / the other companies.
The API calls are per-integration-id, so isolation is structural, not just a habit.

## 9. Upgrades

```bash
cd /opt/postiz/app
git pull
docker compose -f docker-compose.yaml -f caddy-compose.yaml pull
docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d
```

Read <https://docs.postiz.com/installation/migration> before crossing major versions.
