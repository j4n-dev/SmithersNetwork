# Traefik static configuration

Root Compose defines the proxy, local API-only socket proxy, isolated networks and entry points. This directory's environment-specific files contain only additional static Traefik/ACME configuration, not unrelated service secrets. DEV uses a self-signed certificate; PROD uses Cloudflare DNS-01 once the required email and scoped token are set. No dashboard is exposed by default.

## Production wildcard TLS

The `le` resolver uses DNS-01 and the default TLS domain list of the `websecure` entry point. Set the apex and its wildcard together (main plus SAN), and list nested wildcard zones separately in the ignored production environment file. Keep router-level TLS settings unset so routers inherit these defaults. A wildcard covers only one DNS label. The Cloudflare token must be restricted to the applicable zone, with Zone / DNS / Edit and Zone / Zone / Read (or a separate zone-read token). DEV does not request ACME certificates.

Verify certificate issuance and renewal with your own scoped token and ACME storage before relying on them.

## Server pages (optional)

A compatible panel revision can provide routes for server pages through Traefik's HTTP provider. **This repository does not configure that provider.** Until you add and test it, no feed is polled and no page routes exist. A local integration must meet these requirements:

- Traefik reads the feed from the panel frontend on port 8083, at the path documented by the panel revision, every five seconds.
- Use a dedicated internal network that only Traefik and the panel frontend join. Never publish port 8083 or add a router for it.
- Send an independent random token in the X-Routes-Token header. The panel reads the same value from TRAEFIK_ROUTES_TOKEN.
- Pages themselves are served on port 8082 through the websecure entry point.
- Restrict the allowed domains, and reserve the hostnames of all other services in the panel configuration. The feed can create routes, so treat the panel as trusted proxy configuration.

Root Compose configures Traefik through environment variables. The provider's header option would need a variable name containing hyphens, and a shell-based image entrypoint can drop such names. Confirm that the feed request actually carries the token, and that a request without it is rejected, before enabling pages.
