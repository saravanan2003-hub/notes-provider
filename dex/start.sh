#!/bin/sh

GRPC_HOST=localhost:15557
PROTO=/etc/dex/dex_api.proto

# 0. Secrets come from the environment (see .env.example); stop at once if one is missing.
#    NOTES_CONFIDENTIAL_CLIENT_SECRET, NOTES_MACHINE_CLIENT_SECRET - OAuth client secrets
#    ALICE_PASSWORD_HASH, BOB_PASSWORD_HASH, CAROL_PASSWORD_HASH  - bcrypt hashes, read by dex.yaml (hashFromEnv)
#    MANAGE_API_KEY                                                - gates the management API (manage.py)
: "${NOTES_CONFIDENTIAL_CLIENT_SECRET:?NOTES_CONFIDENTIAL_CLIENT_SECRET is not set}"
: "${NOTES_MACHINE_CLIENT_SECRET:?NOTES_MACHINE_CLIENT_SECRET is not set}"
: "${ALICE_PASSWORD_HASH:?ALICE_PASSWORD_HASH is not set}"
: "${BOB_PASSWORD_HASH:?BOB_PASSWORD_HASH is not set}"
: "${CAROL_PASSWORD_HASH:?CAROL_PASSWORD_HASH is not set}"
: "${MANAGE_API_KEY:?MANAGE_API_KEY is not set}"

# 1. Render $ISSUER into config
sed "s|\$ISSUER|${ISSUER}|g" /etc/dex/config.template.yaml > /etc/dex/config.docker.yaml

# 2. Start Dex in background
echo "Starting Dex..."
/usr/local/bin/dex serve /etc/dex/config.docker.yaml &

# 3. Wait for Dex gRPC to be ready (up to 30 seconds)
echo "Waiting for Dex gRPC on $GRPC_HOST..."
for i in $(seq 1 30); do
  if grpcurl -plaintext -import-path /etc/dex -proto dex_api.proto \
      -d '{}' "$GRPC_HOST" api.Dex/ListClients > /dev/null 2>&1; then
    echo "Dex gRPC is ready."
    break
  fi
  sleep 1
done

# 4. Create OAuth clients dynamically so they can be updated via gRPC later.
#    Static clients in dex.yaml are read-only via gRPC — dynamic ones are not.
#    The payload is built with json.dumps, so a secret containing quotes or backslashes
#    cannot break the JSON. client_json args: id, name, secret ("" for a public client).
#    The CreateClient response echoes the secret, so it is discarded rather than logged.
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
  echo "Creating client: $name"
  grpcurl -plaintext -import-path /etc/dex -proto dex_api.proto \
    -d "$data" "$GRPC_HOST" api.Dex/CreateClient > /dev/null || true
}

create_client "notes-public-pkce" "$(client_json notes-public-pkce 'Notes Public PKCE' '')"
create_client "notes-confidential" "$(client_json notes-confidential 'Notes Confidential' "$NOTES_CONFIDENTIAL_CLIENT_SECRET")"
create_client "notes-machine" "$(client_json notes-machine 'Notes Machine' "$NOTES_MACHINE_CLIENT_SECRET")"

LISTEN_PORT=${PORT:-5556}
echo "All clients ready. Starting management API on port ${LISTEN_PORT}..."

# 5. Start management API in foreground (proxies OIDC traffic to Dex + management endpoints)
exec /opt/manage-venv/bin/uvicorn manage:app --host 0.0.0.0 --port "${LISTEN_PORT}" --app-dir /etc/dex
