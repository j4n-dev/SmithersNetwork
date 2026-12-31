# Minecraft servers

This module contains Minecraft servers and modpacks. Each server has its own optional Compose profile and environment-specific data path, typically data/<environment>/<service>/data. The module Compose and environment examples define the current server and modpack versions, Java/runtime settings, ports, and mod-related configuration.

Keep worlds separate between environments and between servers. Verify version and world-format compatibility before restoring or updating. Preserve required extra mods, configuration, dimension data, and player settings; configure installer/API keys, RCON credentials and approved player lists separately when required. Never publish RCON or import production credentials into DEV.

Two choices are yours before the first start:

- **EULA:** read the [Minecraft EULA](https://aka.ms/MinecraftEULA) and set MINECRAFT_EULA=TRUE only if you accept it. The templates leave it blank, and servers do not start without it.
- **Whitelist:** new environments enable it for every server, so nobody can join until you list players. Disable it only for a server that is meant to be open.

Each server has its own UID/GID. For an existing world, set them to the actual owner of the data before starting.

See the [service integration guide](../../docs/adding-a-service.md) for adding a server, network routing, resource budgeting, consistent backups and restores.
