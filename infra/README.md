# Betrieb – ein zentraler Compose-Einstieg

Arbeitsverzeichnis: der Ordner infra im Checkout. Docker Compose mit include-Unterstützung; kein Docker Swarm oder Kubernetes.

## Nach einem frischen Git-Clone

Windows: `.\Initialize-Env.ps1 -Environment dev`. Linux: `bash ./init-env.sh prod` (oder test/dev). Die Skripte kopieren nur fehlende Env-Dateien und generieren für DEV/TEST lokale Zufallswerte. Keine vorhandene Datei wird überschrieben. Die echten Hosts und Secrets gehören in die lokal ignorierten Dateien, nicht in die .example-Vorlagen. In PROD werden die Webrouten erst nach DNS-, TLS- und Authentifizierungs-Konfiguration aktiviert.

## Befehle

```powershell
cd infra
docker compose --env-file .env.dev --profile "*" config --quiet
docker compose --env-file .env.dev config --services
docker compose --env-file .env.dev up -d
docker compose --env-file .env.dev --profile atm10 up -d
docker compose --env-file .env.dev up -d gtnh
docker compose --env-file .env.dev stop gtnh
docker compose --env-file .env.dev --profile "*" ps -a
```

Entsprechend .env.test oder .env.prod verwenden (auf dem jeweiligen Host). Keine anderen COMPOSE_PROJECT_NAME oder ENVIRONMENT Shell-Variablen setzen, da diese Root-Env-Dateien übersteuern können. Test und Prod sollen nie denselben Namen oder dieselben Bind-Pfade haben. **Kein `down -v`** bei persistierten Daten. Compose-Profile behalten Definitionen im selben Projekt, starten optionale Spiele aber nicht automatisch.

Basis: app-proxy, traefik-socket-proxy, beszel, obsidian-livesync, Panel (DB/Socket/Backend/Frontend). Optional: factorio, 7dtd, gtnh, atm10 sowie beszel-agent (inkl. Metrik-Socket-Proxy). Der Runner ist nur reserviert, nicht als aktiver Service definiert.

## Umgebungen und Ports

| | DEV (lokal) | TEST (isoliert, loopback) | PROD |
|---|---:|---:|---:|
| HTTP / HTTPS | 8080 / 8443 | 18080 / 18443 | 80 / 443 |
| GTNH | 25569 | 35569 | 25569 |
| ATM10 | 25567 | 35567 | 25567 |
| Factorio UDP | 34197 | 44197 | 34197 |
| 7DTD TCP / UDP | 26900 / 26900–26902 | 36900 / 36900–36902 | 26900 / 26900–26902 |
| Beszel Hub lokaler Port | 8090 | 18090 | 28090 |

DEV-Webhosts: https://panel.dev.localhost:8443, https://obsidian.dev.localhost:8443, https://monitor.dev.localhost:8443. Traefik liefert zu DEV/TEST standardmäßig ein nicht öffentlich vertrauenswürdiges Zertifikat; später gegebenenfalls ein vertrauenswürdiges Local-CA-Zertifikat einrichten. TEST nur über einen autorisierten Zugang/Tunnel erreichbar (keine öffentlichen Testports).

## Vor dem ersten Start

- Nur DEV-Dateien bearbeiten. Lokale Datenbank-, CouchDB-, JWT- und RCON-Secrets sind zufällig generiert, keine realen Produktivwerte übernommen. .env.* sind ignoriert, .example-Dateien enthalten keine generierten Secrets.
- Panel: eigene Discord OAuth App mit exaktem `DISCORD_REDIRECT_URI` in .env.dev einrichten, Client-ID/Secret und eigene Discord-ID eintragen. Das Frontend kann vor dieser Konfiguration angezeigt werden, Login nicht. In PROD den ursprünglichen JWT_SECRET übernehmen, falls alte verschlüsselte RCON-Datenbankfelder erhalten bleiben sollen, oder die RCON-Passwörter neu erfassen. Nicht blind die alte DB mit neuem JWT_SECRET betreiben.
- Beszel: zuerst Hub über den DEV-Port öffnen, Admin-Konto anlegen. Add System, `/beszel_socket/beszel.sock` verwenden; KEY/TOKEN in Root-.env.dev setzen und `docker compose --env-file .env.dev --profile beszel-agent up -d`. Agent und Hub teilen ein projektbezogenes Socket-Volume; der Agent benutzt einen privaten Docker API Proxy. Unter Docker Desktop zeigen Hostwerte primär die Linux-VM, nicht alle physischen Windows-Ressourcen; Containerwerte sind der primäre DEV-Test.
- Factorio: eigene Anmeldedaten/Token nur falls benötigt, Save-Name abgleichen. ATM10 braucht den tatsächlichen CurseForge-API-Key; Spielerlisten/OPS pro Minecraft-Umgebung setzen, RCON nicht veröffentlichen. Keine Produktion-Welten in DEV.
- 7DTD und Minecraft installieren/aktualisieren möglicherweise Spieldateien und benötigen viel RAM/Platte. Erst gezielt Profile starten, nicht `--profile "*"` für up benutzen.
- In PROD sind die echten Secrets absichtlich noch leer und die Webrouten für Obsidian/Panel/Beszel/Dashboard aus. Vor einem ersten produktiven Start ACME-Mail und Cloudflare-DNS-Token in traefik/.env.prod, DB/JWT/Discord, CouchDB, RCON, Factorio/CurseForge je nach Service eintragen. ACL/DNS, Backup-/Restore, Firewall und Healthchecks prüfen; öffentliche Routen erst gezielt aktivieren. Docker-Firewall kann UFW-Regeln umgehen.

## Datenpfade und Wiederherstellung

| Dienst | Zielpfad relativ zu infra/ (PROD) |
|---|---|
| Traefik | data/prod/traefik |
| Beszel | data/prod/beszel |
| Factorio | games/data/prod/factorio |
| 7DTD | games/data/prod/7dtd/{serverfiles,saves,lgsm-config,log,backups} |
| GTNH | minecraft/data/prod/gtnh/data |
| ATM10 | minecraft/data/prod/atm10/{data,extramods} |
| Obsidian | services/data/prod/obsidian/{data,config} |
| MariaDB | benanntes, projektspezifisches mariadb-data-Volume; logischer Dump/Restore empfohlen |

Für DEV oder TEST jeweils prod durch dev bzw. test ersetzen. Die tatsächlich vorhandenen Quellen, Dateirechte und UID/GID vor der Wiederherstellung überprüfen. Linux-TAR-Archive unter Linux entpacken; Quellarchive getrennt erhalten und Prüfsummen abgleichen. Daten erst nach vollständiger Sicherung und Restore-Test löschen. Container während konsistenter Datensicherungen je nach Anwendung anhalten. Nicht direkt auf Produktivdaten testen.

Die Panel-Mounts behalten innerhalb des Backend-Containers die bestehenden absoluten Minecraft-Pfade (für die Service-Datenbank). Generierte Container-Namen müssen im Panel neu entdeckt/freigegeben werden. Backup/Restore im Panel ist noch nicht end-to-end für alle Spielstände geprüft.

## Validierung

Nach dem Initialisieren aller drei Umgebungen unter Windows:

    .\Validate-Compose.ps1

Unter Linux:

    for env in dev test prod; do
      bash ./init-env.sh "$env"
      docker compose --env-file ".env.$env" --profile "*" config --quiet || break
    done

Die Tests prüfen nur die Compose-Konfiguration, nicht den Produktionsbetrieb. Vor dem Deployment siehe [Sicherheits- und Deployment-Checkliste](../SECURITY.md).
