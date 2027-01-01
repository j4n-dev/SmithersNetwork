# Minecraft servers

This module contains Minecraft servers and modpacks. Each server has its own optional Compose profile and environment-specific data path, typically data/<environment>/<service>/data. The module Compose and environment examples define the current server and modpack versions, Java/runtime settings, ports, and mod-related configuration.

Keep worlds separate between environments and between servers. Verify version and world-format compatibility before restoring or updating. Preserve required extra mods, configuration, dimension data, and player settings; configure installer/API keys, RCON credentials and approved player lists separately when required. Never publish RCON or import production credentials into DEV.

Two choices are yours before the first start:

- **EULA:** read the [Minecraft EULA](https://aka.ms/MinecraftEULA) and set MINECRAFT_EULA=TRUE only if you accept it. The templates leave it blank, and servers do not start without it.
- **Whitelist:** new environments enable it for every server, so nobody can join until you list players. Disable it only for a server that is meant to be open.

Each server has its own UID/GID. For an existing world, set them to the actual owner of the data before starting.

## Vanilla Plus and BlueMap

The vanillaplus profile runs a Fabric server. This repository contains no mods, mod list or world:

1. Choose mods that match VANILLAPLUS_MC_VERSION and the Fabric loader, and check their licenses. Record the name, version, source and SHA-256 of every file.
2. Before the first start, place them in data/<environment>/vanillaplus/data/mods, owned by VANILLAPLUS_UID and VANILLAPLUS_GID.
3. Start the server, then check the whitelist, the operators and a restart.

Game traffic uses its own port, published directly with HOST_BIND. RCON stays inside the control network.

[BlueMap](https://bluemap.bluecolored.de/) is an optional mod that renders a web map:

- It needs accept-download: true in config/bluemap/core.conf. That accepts a download from Mojang, so the decision is yours.
- Its web server has no login. The local port is always bound to loopback, regardless of HOST_BIND.
- The public route is off by default and passes only GET and HEAD. Before you set VANILLAPLUS_MAP_ROUTE_ENABLED=true, decide whether everybody may see the whole world. The map can also show players: set live-player-markers: false and skin-download: false in config/bluemap/plugin.conf to prevent that.
- If you use server pages in the panel, add the map's host name to PAGES_RESERVED_HOSTS.
- Map tiles can be rendered again and are excluded from the [backup plan](../backup/README.md#schedules).

See the [service integration guide](../../docs/adding-a-service.md) for adding a server, network routing, resource budgeting, consistent backups and restores.
