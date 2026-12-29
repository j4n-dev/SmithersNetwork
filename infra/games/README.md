# Non-Minecraft games

Factorio and 7 Days to Die are independently opt-in. The original bind-mount layout is preserved under data/<environment>. Factorio 2.1.24: restore saves/config/mods. 7DTD: restore serverfiles, saves, LGSM config, log, backups. The pinned container digest is from Smithers; LinuxGSM stable does not guarantee a fixed game version. Do not start against old saves until the version is verified.

For a fresh non-public DEV test world, copy config/factorio-dev-server-settings.json to data/dev/factorio/config/server-settings.json before the first Factorio start; never replace an existing config. The test on 29.12 used exactly this template.
