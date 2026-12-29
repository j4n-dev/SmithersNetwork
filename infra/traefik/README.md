# Traefik static configuration

Root Compose defines the proxy, local API-only socket proxy, isolated networks and entry points. This directory's environment-specific files contain only additional static Traefik/ACME configuration, not unrelated service secrets. DEV/TEST use a self-signed certificate; PROD uses Cloudflare DNS-01 once the required email and scoped token are set. No dashboard is exposed by default.
