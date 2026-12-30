# Non-Minecraft game servers

This module contains game servers other than Minecraft. Each game is independently opt-in through its own Compose profile. The module Compose file and its DEV/PROD environment templates define the current service inventory, image and game versions, protocols, ports, credentials, and persistent bind mounts under data/<environment>/<service>/.

Verify game and container versions separately before opening an existing save. Pin versions where supported, preserve required server files, saves, mods and settings, and review upstream update behavior. A container digest does not necessarily pin game files downloaded by an installer at runtime. Use fresh disposable data in DEV, and never replace existing configuration with an example.

See the [service integration guide](../../docs/adding-a-service.md) for adding a game, routing traffic, resource limits, maintenance, and backup requirements.
