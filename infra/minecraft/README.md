# Minecraft servers

This module contains Minecraft servers and modpacks. Each server has its own optional Compose profile and environment-specific data path, typically data/<environment>/<service>/data. The module Compose and environment examples define the current server and modpack versions, Java/runtime settings, ports, and mod-related configuration.

Keep worlds separate between environments and between servers. Verify version and world-format compatibility before restoring or updating. Preserve required extra mods, configuration, dimension data, and player settings; configure installer/API keys, RCON credentials and approved player lists separately when required. Never publish RCON or import production credentials into DEV.

See the [service integration guide](../../docs/adding-a-service.md) for adding a server, network routing, resource budgeting, consistent backups and restores.
