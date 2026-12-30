# General applications and supporting services

This module contains non-game applications and supporting services. The module Compose file and DEV/PROD environment examples define the current inventory, versions, routes, authentication, and persistent data paths.

Verify the actual application data and configuration directories before restoring; do not assume that empty legacy directories contain usable state. A fresh database or container is not a complete application setup. Configure authentication, database initialization or restoration, client access, CORS, and TLS as required before enabling users. Keep database and internal control ports private.

See the [service integration guide](../../docs/adding-a-service.md) for adding an application, selecting networks, Traefik routing, and backup requirements.
