import os


def _required(name: str) -> str:
    """Return a required env var, failing at startup when it is missing or empty."""
    value = os.environ.get(name, "")
    if not value:
        raise RuntimeError(f"Required environment variable {name} is not set (see .env.example)")
    return value


ADMIN_API_KEY: str = _required("ADMIN_API_KEY")

OIDC_ISSUER_URL: str = os.environ.get("OIDC_ISSUER", "http://localhost:8000")
# Public URL of this MCP server itself (not the OIDC issuer).
# Used in /.well-known/oauth-protected-resource and WWW-Authenticate headers.
MCP_RESOURCE_URL: str = os.environ.get("MCP_RESOURCE_URL", "http://localhost:8000")
OIDC_BACKEND_URL: str = os.environ.get("OIDC_BACKEND_URL", OIDC_ISSUER_URL)
OIDC_ACCEPTED_AUDIENCES: list[str] = [
    a.strip()
    for a in os.environ.get("OIDC_ACCEPTED_AUDIENCES", "").split(",")
    if a.strip()
]
OIDC_JWKS_CACHE_TTL: int = int(os.environ.get("OIDC_JWKS_CACHE_TTL", "300"))
OIDC_LEEWAY_SECONDS: int = int(os.environ.get("OIDC_LEEWAY_SECONDS", "30"))
MACHINE_USER_PREFIX: str = "machine:"

# Static credentials for the Basic / Bearer / API-key auth schemes. Values come from env;
# the principal names they map to are not secret and stay here.
BASIC_USERS: dict[str, str] = {
    _required("BASIC_AUTH_USERNAME"): _required("BASIC_AUTH_PASSWORD"),
}

BEARER_TOKENS: dict[str, str] = {
    _required("BEARER_TOKEN"): "e2e-bearer-user",
}

API_KEYS: dict[str, str] = {
    # Standard key — used by regular API key tests
    _required("API_KEY"): "e2e-apikey-user",
    # Prefix mutation key — raw value intentionally absent; only the prefixed form is valid.
    # If Scalekit does not apply the "Token " prefix, the tool call returns 401.
    f"Token {_required('API_KEY_PREFIX_RAW')}": "e2e-apikey-user",
    # Suffix mutation key — raw value intentionally absent; only the suffixed form is valid.
    # If Scalekit does not apply the "/token" suffix, the tool call returns 401.
    f"{_required('API_KEY_SUFFIX_RAW')}/token": "e2e-apikey-user",
}
