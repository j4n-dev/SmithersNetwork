# General applications and supporting services

This module contains non-game applications and supporting services. The module Compose file and DEV/PROD environment examples define the current inventory, versions, routes, authentication, and persistent data paths.

Verify the actual application data and configuration directories before restoring; do not assume that empty legacy directories contain usable state. A fresh database or container is not a complete application setup. Configure authentication, database initialization or restoration, client access, CORS, and TLS as required before enabling users. Keep database and internal control ports private.

An application's replica setting controls whether it starts with the base stack: 0 leaves it off, 1 starts it. New PROD environments default to 0, so set the credentials first and then enable the application. Changing a running application to 0 removes its container on the next up; its bind-mounted data stays.

The [status page](status-page/README.md) is an optional application with its own profile. It is built from pinned public sources and needs a local configuration file.

See the [service integration guide](../../docs/adding-a-service.md) for adding an application, selecting networks, Traefik routing, and backup requirements.
