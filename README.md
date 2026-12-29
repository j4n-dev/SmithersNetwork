# SmithersNetwork

Modulare Infrastruktur für private Gameserver und kleine Webdienste mit Docker Compose. Ein zentraler Einstiegspunkt übernimmt die Orchestrierung; einzelne Dienste bleiben unabhängig konfigurierbar und optional startbar.

## Architektur

| Modul | Aufgaben |
| --- | --- |
| [infra](infra/docker-compose.yml) | Traefik (Reverse Proxy), Beszel (Monitoring), interne Docker-API-Proxies |
| [games](infra/games/) | Factorio und 7 Days to Die |
| [minecraft](infra/minecraft/) | GregTech: New Horizons (GTNH) und All the Mods 10 (ATM10) |
| [services](infra/services/) | Obsidian LiveSync / CouchDB |
| [smithers-panel](infra/smithers-panel/) | Verwaltungsoberfläche, Backend, MariaDB; eigene Dockerfiles |
| [runner](infra/runner/) | Reservierter Platz für einen optionalen CI-Runner, nicht aktiv |

    infra/
      docker-compose.yml            # zentraler Compose-Einstieg
      .env.dev.example
      .env.test.example
      .env.prod.example
      traefik/                     # zusätzliche Proxy-Konfiguration
      games/
        docker-compose.yml
        .env.*.example
      minecraft/
        docker-compose.yml
        .env.*.example
      services/
        docker-compose.yml
        .env.*.example
      smithers-panel/
        docker-compose.yml
        .env.*.example
        backend/
        frontend/
        tests/
      runner/
      data/                        # lokal, nie in Git

Compose-Includes, getrennte Projekt- und Netzwerknamen und umgebungsspezifische Datenpfade bilden eine gemeinsame Struktur. Gameserver starten nur auf Anforderung über ein Profil.

## Schnellstart (DEV)

Voraussetzungen: Docker Engine oder Docker Desktop im Linux-Container-Modus, Docker Compose mit include-Unterstützung, Git, PowerShell 7 unter Windows bzw. Bash und OpenSSL unter Linux.

Nach dem Clonen im Projektordner:

Windows (PowerShell):

    cd infra
    .\Initialize-Env.ps1 -Environment dev
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev up -d

Linux:

    cd infra
    bash ./init-env.sh dev
    docker compose --env-file .env.dev --profile "*" config --quiet
    docker compose --env-file .env.dev up -d

Öffne lokal https://panel.dev.localhost:8443, https://obsidian.dev.localhost:8443 oder https://monitor.dev.localhost:8443. DEV nutzt ein selbstsigniertes Zertifikat. Discord OAuth und Beszel-Agent benötigen eine separate Einrichtung; die Basis läuft ohne Gameserver.

## Umgebungen

- **DEV:** lokaler Rechner, Loopback-Ports, frische Testdaten.
- **TEST:** bei Bedarf auf einem separaten oder entsprechend isolierten Docker-Host, eigene Ports und Daten.
- **PROD:** produktiver Linux-Host; echte Domains, DNS, Zugangsdaten und Daten werden lokal konfiguriert.

Jede Umgebung hat eine eigene Root-Env-Datei und modulbezogene Env-Dateien. Die Initialisierung kopiert nur fehlende Dateien aus den bereitgestellten Vorlagen. PROD-Platzhalter wie panel.example.com müssen vor dem Aktivieren der jeweiligen Route ersetzt werden.

## Host-Neuaufbau mit Ansible

[Ansible-Entwurf](ansible/README.md): Benutzer, SSH, Firewall und Docker als reproduzierbarer Bauplan. Nicht automatisch ausführen; noch kein produktiver Deployment-Test.

## Betrieb und Dokumentation

- [Betriebsanleitung](infra/README.md): Profile, Ports, Konfiguration, Datenpfade und Restore.
- [Sicherheits- und Deployment-Checkliste](SECURITY.md): Voraussetzungen vor einem öffentlichen Produktivbetrieb.
- Modul-READMEs für [Traefik](infra/traefik/README.md), [Games](infra/games/README.md), [Minecraft](infra/minecraft/README.md) und [Runner](infra/runner/README.md).

Beispiel: einen optionalen Gameserver starten und später stoppen:

    docker compose --env-file .env.dev up -d gtnh
    docker compose --env-file .env.dev stop gtnh

Nicht alle großen Gameserver gleichzeitig starten, solange Ressourcen und Versionen nicht geprüft sind.

## Was gehört ausdrücklich nicht ins Repository?

Reale .env-Dateien, Domains der eigenen Installation, Zugangsdaten, Spielstände, persistente Daten, Datenbanken, Zertifikate, Backups, private Inventuren und historische Serverdaten. Nur Scaffolding, eigener Quellcode, Vorlagen und allgemeine Dokumentation werden getrackt. Die .gitignore schützt die üblichen Pfade; vor jedem Commit auch die tatsächlich gestagten Dateien prüfen. Keine echten Geheimnisse in Commit-Nachrichten, Issues oder Screenshots.

Der Stand ist ein Entwicklungs- und Migrationsgerüst, kein ungeprüft produktionsreifer Deployment-Release. Vor dem Produktivstart die Checkliste abarbeiten.
