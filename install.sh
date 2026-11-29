#!/usr/bin/env bash
# Postiz self-host bootstrap for Agiele (Ubuntu 24.04 / Debian 12, root)
# Usage:  sudo DOMAIN=social.agiele.com bash install.sh
set -euo pipefail

DOMAIN="${DOMAIN:-social.agiele.com}"
APP_DIR="${APP_DIR:-/opt/postiz}"
EMAIL="${EMAIL:-admin@agiele.com}"

echo "==> Postiz install for ${DOMAIN} in ${APP_DIR}"

# 1. Base packages
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git curl openssl ca-certificates >/dev/null

# 2. 2G swap (Elasticsearch + Postgres + Redis + Node on a 4GB box)
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile || dd if=/dev/zero of=/swapfile bs=1M count=2048
  chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  echo "==> swap enabled"
fi

# 3. Docker + compose plugin
if ! command -v docker >/dev/null 2>&1; then
  echo "==> installing docker"
  curl -fsSL https://get.docker.com | sh
fi
docker compose version >/dev/null

# 4. Postiz compose source (canonical repo)
mkdir -p "$APP_DIR"
cd "$APP_DIR"
if [ ! -d app/.git ]; then
  git clone --depth 1 https://github.com/gitroomhq/postiz-docker-compose app
else
  git -C app pull --ff-only || true
fi
cd app

# 5. Secrets generated on the server, never committed anywhere
if [ ! -f .secrets ]; then
  { echo "JWT=$(openssl rand -hex 32)"; echo "DBPASS=$(openssl rand -hex 16)"; } > .secrets
  chmod 600 .secrets
fi
# shellcheck disable=SC1091
source .secrets

# 6. Patch the compose file for this domain
sed -i \
  -e "s|MAIN_URL: 'http://localhost:4007'|MAIN_URL: 'https://${DOMAIN}'|" \
  -e "s|FRONTEND_URL: 'http://localhost:4007'|FRONTEND_URL: 'https://${DOMAIN}'|" \
  -e "s|NEXT_PUBLIC_BACKEND_URL: 'http://localhost:4007/api'|NEXT_PUBLIC_BACKEND_URL: 'https://${DOMAIN}/api'|" \
  -e "s|JWT_SECRET: '.*'|JWT_SECRET: '${JWT}'|" \
  -e "s|postiz-password@postiz-postgres|${DBPASS}@postiz-postgres|" \
  -e "s|POSTGRES_PASSWORD: postiz-password|POSTGRES_PASSWORD: ${DBPASS}|" \
  -e "s|      - \"4007:5000\"|      - \"127.0.0.1:4007:5000\"|" \
  docker-compose.yaml

# 7. Caddy (HTTPS + reverse proxy) as a host-network sidecar
cat > caddy-compose.yaml <<YAML
services:
  caddy:
    image: caddy:2
    container_name: caddy
    restart: always
    network_mode: host
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy-data:/data
      - caddy-config:/config
volumes:
  caddy-data:
  caddy-config:
YAML

cat > Caddyfile <<CADDY
{
	email ${EMAIL}
}

${DOMAIN} {
	encode zstd gzip
	reverse_proxy 127.0.0.1:4007
}
CADDY

# 8. Boot
docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d

# 9. Nightly database backup (kept 14 days)
cat > backup.sh <<'BAK'
#!/usr/bin/env bash
set -euo pipefail
cd /opt/postiz/app
mkdir -p /opt/postiz/backups
docker exec postiz-postgres pg_dump -U postiz-user postiz-db-local \
  | gzip > "/opt/postiz/backups/postiz-$(date +%F).sql.gz"
find /opt/postiz/backups -name 'postiz-*.sql.gz' -mtime +14 -delete
BAK
chmod +x backup.sh
( crontab -l 2>/dev/null | grep -v '/opt/postiz/app/backup.sh' ; echo "30 3 * * * /opt/postiz/app/backup.sh" ) | crontab -

echo
echo "==> Done. Point an A record for ${DOMAIN} at this server's public IP (DNS only, no proxy),"
echo "    then open https://${DOMAIN} and create the FIRST account (that becomes the admin)."
echo "    After that, lock signups:  sed -i \"s|DISABLE_REGISTRATION: 'false'|DISABLE_REGISTRATION: 'true'|\" docker-compose.yaml && docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d"
