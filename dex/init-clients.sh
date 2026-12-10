#!/bin/bash
# Run once after `docker compose up --build` to create the three OAuth clients in Dex.
# After this, use UpdateClient to add/remove redirect URIs freely without restarting.
#
# Client secrets come from the environment (see .env.example):
#   NOTES_CONFIDENTIAL_CLIENT_SECRET, NOTES_MACHINE_CLIENT_SECRET
# The repo-root .env is loaded automatically when present.
set -e

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$REPO_ROOT/.env" ]; then
  set -a
  . "$REPO_ROOT/.env"
  set +a
fi

: "${NOTES_CONFIDENTIAL_CLIENT_SECRET:?NOTES_CONFIDENTIAL_CLIENT_SECRET is not set}"
: "${NOTES_MACHINE_CLIENT_SECRET:?NOTES_MACHINE_CLIENT_SECRET is not set}"

PROTO=/tmp/dex_api.proto
HOST=localhost:5557

if [ ! -f "$PROTO" ]; then
  echo "Downloading Dex API proto..."
  curl -sSf -o "$PROTO" https://raw.githubusercontent.com/dexidp/dex/v2.41.1/api/v2/api.proto
fi

echo "Waiting for Dex gRPC on $HOST..."
for i in $(seq 1 30); do
  if grpcurl -plaintext -import-path /tmp -proto dex_api.proto \
    -d '{}' "$HOST" api.Dex/ListClients > /dev/null 2>&1; then
    break
  fi
  sleep 1
done

# Build a CreateClient payload with json.dumps, so a secret containing quotes or
# backslashes cannot break the JSON. Args: id, name, secret ("" for a public client).
# The CreateClient response echoes the secret, so only errors are shown.
client_json() {
  python3 -c '
import json, sys
client_id, name, secret = sys.argv[1:4]
client = {
    "id": client_id,
    "name": name,
    "redirect_uris": ["http://localhost:8765/callback", "http://127.0.0.1:8765/callback"],
}
if secret:
    client["secret"] = secret
else:
    client["public"] = True
print(json.dumps({"client": client}))
' "$1" "$2" "$3"
}

create_client() {
  local name="$1"
  local data="$2"
  echo "Creating $name..."
  grpcurl -plaintext -import-path /tmp -proto dex_api.proto \
    -d "$data" "$HOST" api.Dex/CreateClient 2>&1 > /dev/null | grep -v 'already_exists' || true
}

create_client "notes-public-pkce" "$(client_json notes-public-pkce 'Notes Public PKCE' '')"
create_client "notes-confidential" "$(client_json notes-confidential 'Notes Confidential' "$NOTES_CONFIDENTIAL_CLIENT_SECRET")"
create_client "notes-machine" "$(client_json notes-machine 'Notes Machine' "$NOTES_MACHINE_CLIENT_SECRET")"

echo ""
echo "Clients ready. To add a Scalekit redirect URI run:"
echo ""
echo "  ./dex/add-redirect-uri.sh <REDIRECT_URI>"
echo ""
