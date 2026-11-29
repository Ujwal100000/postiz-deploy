#!/usr/bin/env bash
# Wire the Meta (Facebook + Instagram) developer app into Postiz
# Usage: sudo bash configure-meta.sh FACEBOOK_APP_ID FACEBOOK_APP_SECRET
set -euo pipefail
APP_ID="${1:?app id required}"
APP_SECRET="${2:?app secret required}"
cd /opt/postiz/app
sed -i \
  -e "s|FACEBOOK_APP_ID: ''|FACEBOOK_APP_ID: '${APP_ID}'|" \
  -e "s|FACEBOOK_APP_SECRET: ''|FACEBOOK_APP_SECRET: '${APP_SECRET}'|" \
  docker-compose.yaml
docker compose -f docker-compose.yaml -f caddy-compose.yaml up -d
echo "==> Meta app wired. Now add channels in Postiz: Facebook and Instagram will use these credentials."
