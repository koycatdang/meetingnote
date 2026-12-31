#!/bin/bash
# Puts the website on the server. Usage: MN_CONTACT=<public contact address> SITE_HOST=user@host [SITE_KEY=~/.ssh/key] site/deploy.sh [--final]
# It listens on the server itself only (port 8086); the public name is set in the Cloudflare tunnel.
set -euo pipefail
cd "$(dirname "$0")"
: "${MN_CONTACT:?set MN_CONTACT, the contact address shown on the site}"
: "${SITE_HOST:?set SITE_HOST, for example user@host}"
ssh=(ssh -o BatchMode=yes ${SITE_KEY:+-i "$SITE_KEY"})
python3 build.py "$@"
"${ssh[@]}" "$SITE_HOST" 'mkdir -p ~/apps/meetingnote-site'
rsync -rtz --delete -e "${ssh[*]}" public nginx.conf docker-compose.yml "$SITE_HOST":apps/meetingnote-site/
"${ssh[@]}" "$SITE_HOST" 'cd ~/apps/meetingnote-site && sudo docker compose up -d --force-recreate && sleep 2 && sudo docker exec meetingnote-site nginx -t && curl -fsS -o /dev/null -w "answers: %{http_code}\n" http://127.0.0.1:8086/'
