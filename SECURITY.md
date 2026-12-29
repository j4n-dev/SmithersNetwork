# Sicherheit und produktiver Betrieb

## Lokale Konfiguration

Alle echten Domains und Zugangsdaten gehören ausschließlich in ignorierte .env-Dateien. Beispiele:
- Root: DASHBOARD_HOST, BESZEL_HOST, BESZEL_APP_URL.
- services: OBSIDIAN_HOST.
- smithers-panel: PANEL_HOST und DISCORD_REDIRECT_URI (muss exakt der OAuth-App entsprechen).
- traefik: ACME-E-Mail und ein minimal berechtigter DNS-API-Token.

Webrouten in PROD sind zunächst deaktiviert. Nur bewusst konfigurierte Routen aktivieren. Docker-API-Socket-Proxies, RCON und Datenbanken dürfen nicht öffentlich erreichbar sein. Eine öffentliche GitHub-Ablage ist keine Berechtigung, die produktiven Dienste zu veröffentlichen.

## Vor dem Deployment

- Host aktuell halten, SSH-Schlüssel und Firewall prüfen, root-Zugriff minimieren, Docker-Berechtigungen begrenzen.
- Firewall einschließlich Docker-Portpublishing prüfen; veröffentlichte Ports können Host-Firewall-Regeln umgehen.
- TLS, DNS und Authentication pro Umgebung konfigurieren und testen. Keine selbstsignierten DEV-Zertifikate als PROD-Konfiguration übernehmen.
- Eigene DB-, JWT-, RCON- und OAuth-Secrets verwenden. Bei einer Migration die Schlüsselverschlüsselung bestehender DB-Inhalte beachten.
- Dienst- und Image-Versionen kontrolliert aktualisieren, aktuell bestehende Dependency-Advisories prüfen, Images für Releases möglichst per Digest pinnen.
- Container-Scope-Filter und isolierte Netze reduzieren Risiken; sie ersetzen keine echte Mandantentrennung auf einem gemeinsamen Docker-Daemon. Unvertrauenswürdige Test-Workloads auf eigenem Host oder eigener VM betreiben.
- Alle Daten vor einer Migration extern sichern, Prüfsummen erstellen und einen Restore in einer isolierten Umgebung testen. Datenbank bevorzugt logisch sichern und wiederherstellen.
- Große Gameserver einzeln aktivieren, Version und Weltformat mit den bestehenden Daten abgleichen und Ressourcenlimits testen.
- Panel-OAuth, Beszel-Agent, in-game Verbindungen und Restore-Funktionen vor produktiver Nutzung tatsächlich testen.

## Git-Prüfung vor Push

    git status --short
    git diff --cached --stat
    git ls-files
    git check-ignore -v infra/.env.prod infra/games/data/prod/save.tar _archive/local-backup.tar

Die produktiven Dateien niemals mit git add -f in Git aufnehmen. Secrets dürfen auch in der Git-Historie nicht vorhanden sein. Bei versehentlich veröffentlichten Credentials diese unverzüglich widerrufen/rotieren; bloßes Löschen der Datei reicht nicht.

## Bekannte Grenzen

Der Panel-Backendzugriff auf Docker ist eingeschränkt, aber nicht mit einer vollständigen Sandbox gleichzusetzen. Backup/Restore des Panels ist noch nicht mit allen realen Spielständen end-to-end geprüft. DEV-Basis, statische Compose-Modelle und einfache lokale Smoke-Tests sind nicht der Nachweis eines produktionsreifen Systems. Eine gründliche Dependency- und Runtime-Sicherheitsprüfung vor öffentlichem Dienstbetrieb bleibt notwendig.
