# Backup und Maintenance: Zielkonzept

**Entschieden:** Restic als Backup-Engine und Backrest als private Admin-Weboberfläche auf dem V-Server. Umsetzung nach Neuinstallation und erfolgreichem PROD-Restore. Noch keine Timer oder produktiven Backup-Jobs aktiviert. Die bestehenden Migrations-TARs bleiben unangetastet.

## Architektur

    Linux/PROD
      Anwendungskonsistente Daten + Configs
      systemd service + timer (alternativ Backrest-Zeitplanung: nur ein Scheduler)
             -> verschlüsseltes lokales Restic-Repository (kurze Historie)
             -> Backrest Weboberfläche, ausschließlich Admin-Bereich
                 ^
                 | SFTP über SSH, Verbindung wird von Windows aufgebaut
                 |
    Windows-Heimrechner (unregelmäßig eingeschaltet)
      Task Scheduler: nach Anmeldung/Start und regelmäßig
      restic copy -> separates verschlüsseltes Repository (längere Historie)
      optional Backrest -> lokale Weboberfläche für externe Kopie

Kein am Heimrechner veröffentlichter SSH-Port. Kein neues NAS oder Cloud-Speicher erforderlich. Linux-Dateinamen und Metadaten verbleiben im Restic-Repository; nicht auf NTFS als einzelne Weltdaten entpacken.

## Datenauswahl und Konsistenz

- Minecraft/GTNH/ATM10: Welten, Spielerstände, Dimensionen, Mods und Konfigurationen (die tatsächlich für den Restore erforderlich sind); laufende Welten mit Save-/Flush-Hook oder kurzem geplanten Stopp konsistent sichern. Keine Minecraft-Regionsdateien ausschließen.
- Factorio und 7 Days to Die: Spielstände und benötigte Konfigurationen; konsistenter Spiel-Save vor der Sicherung.
- CouchDB/Obsidian: konsistentes Backup des Daten- und Konfigurationsbestands, zunächst geplantes kurzes Stoppen oder getestete Replikations-/Exportstrategie.
- Panel/MariaDB: logischer Datenbank-Dump, Anwendungs-/Nutzerkonfiguration; Dump-Fehler bricht Backup ab.
- Traefik: persistente ACME-Datei (0600), Konfigurationen und die tatsächlich benötigten PROD-Env-Dateien/Secrets. Backup-Repository ist verschlüsselt, nicht Git.
- Beszel: persistente Hub-Daten und Konfiguration einschließlich Auth-Konfiguration, konsistentes Backup (nicht unkoordiniert eine aktive SQLite-Datei kopieren).
- Regenerierbare BlueMap-Webmaps, DistantHorizons-LOD-Daten, Logs, Download-/Build-Caches erst nach dienstbezogener Prüfung ausschließen. Keine pauschalen Löschmuster und keine rekursiven Docker-Volume-Prunes.

## Ablauf

1. Server: Restic aus vertrauenswuerdiger Quelle installieren, dediziertes verschluesseltes Repository verwenden. Private Dienste taeglich, Gameserver alle 3 Stunden ueber Backrest-Hooks nach erfolgreichem Integrationstest sichern. Timer Persistent=true, einzelne Ausführung durch Lock verhindern, Wiederherstellbarkeit und freie Kapazität überwachen.
2. Externe Kopie: eine Windows-Aufgabe startet nach Anmeldung bzw. beim eingeschalteten Rechner regelmäßig; bei fehlender Verbindung später wiederholen. Keine parallelen Kopierjobs. Nutzung eines eigenen SSH-Keys (strict host key checking) und eines auf das Restic-Repository eingeschränkten SFTP-Kontos, kein Shell-/Docker-/Root-Zugang. Restic benötigt je nach Kopiermodus Repository-Locks: Schreibrecht ausschließlich dort, wo technisch nötig, nicht für Backup-Payload oder Löschungen. Prune und Copy dürfen nicht gleichzeitig laufen.
3. Externes Repository getrennt initialisieren mit gleichen Chunker-Parametern (restic init --from-repo ... --copy-chunker-params). restic copy --from-repo ... --from-password-file ... kopiert Snapshots; die Passwörter werden in separaten, ACL-/Dateirechte-geschützten Dateien gehalten, nicht Git/Logs/Commandline. Nach einem erfolgreichen Copy Snapshots und Repository prüfen; Erfolg und Zeitpunkt lokal protokollieren.
4. Backrest wie besprochen dauerhaft auf dem Server, nur im privaten Admin-Bereich (VPN/SSH-Tunnel oder explizit abgesicherter Reverse-Proxy). Optional zusätzlich lokal auf dem Heimrechner an Loopback (9898) für externe Repositories. Importiert das Restic-Repository; Snapshots ansehen, Restore anstoßen, Status und Checks prüfen. Nur ein Scheduler je Backup, keine konkurrierende Prune-Automatik. Kein Freundeszugriff auf Backrest oder das Restic-Repository.
5. Regelmäßige Restore-Stichprobe auf separatem Ziel, einmal pro Monat oder nach größerem Modpack-/DB-Update. Restic-Passwörter separat offline sicher aufbewahren. Nicht die einzige Kopie auf ein dauerhaft verbundenes externes Dateisystem verlassen.

## Vorläufige Retention und Alarme

- Server: Gameserver alle 3 Stunden, maximal 4 erfolgreiche Snapshots je Service/Plan (ca. 9 Stunden Rueckblick bei durchgehendem Betrieb). Private Dienste weiterhin taeglich. Keine automatische Prune-Aktivierung bis Copy und Restore erfolgreich getestet wurden.
- Lokal: 7 tägliche, 4 wöchentliche, 3 monatliche Stände, sofern Kapazität reicht. Unabhängige Retention, nicht vom Löschen auf dem Server abhängig.
- Warnen bei fehlgeschlagenem Backup, zuletzt erfolgreicher externer Kopie >72h, Repository-Fehlern und knappem Speicher (>80% belegt). Warnung außerhalb des Server-Hosts zustellen oder beim nächsten Start auswerten. Während der Heimrechner aus ist, bleibt nur das lokale Server-Backup als temporärer Schutz; ein Serverausfall kann seit dem letzten externen Copy entstandene Daten vernichten.

## Betrieb und Wartung

- Täglich automatisch: Security-Updates (Ansible bereits vorbereitet), private Backups, Zertifikats-Renewal (Traefik), Beszel-Ressourcenüberwachung. Gameserver-Backups alle drei Stunden.
- Wöchentlich: Backup-Status, Speicher, Image-Updates und ausstehende Neustarts ansehen.
- Monatlich: DEV/Test vor PROD-Image-Updates, Restore-Stichprobe, gezielte Cache-/Image-Bereinigung.
- Vierteljährlich: SSH-Keys, Firewall und Dienstberechtigungen prüfen; überflüssige Dienste aus dem aktiven Stack nehmen.

## Referenzen

- [Restic: Kopieren zwischen Repositories](https://restic.readthedocs.io/en/stable/045_working_with_repos.html)
- [Backrest](https://github.com/garethgeorge/backrest)
- [Ubuntu: Sicherheitsupdates](https://documentation.ubuntu.com/security/security-updates/)

## Self-Service für Freunde (Architekturvorschlag)

Das bisherige Smithers-Panel ist nicht nur ein ZIP-Verwalter: Der geprüfte ursprüngliche Code besitzt Discord-OAuth, Freigabe neuer Benutzer, Rollen und dienstbezogene Zuordnung, Audit, Containersteuerung, Logs, RCON und einen ZIP-Welt-Restore mit Fortschrittsanzeige. Die vorhandene Restore-Funktion hält den Container an, benennt die Welt um, entpackt und startet erneut. Im Fehlerfall fehlt eine vollständige Rückrollgarantie. Download ist in der betrachteten Backup-API nicht implementiert; "Backup laden" bedeutet im Bestand vor allem den Spielstand auf dem Server wiederherstellen.

Vorschlag: Panel für explizit berechtigte Spieler behalten und die Backup-Engine auf Restic-Snapshots umstellen; Backrest bleibt für den Admin. Kein Zugriff für Freunde auf globale Repositories, Secrets, beliebige Dateipfade oder Backrest-Admin-API. Benutzerfreigabe nach stabiler Discord-ID, Berechtigung pro Gameserver; getrennte Rechte für Anzeigen, Download, Restore, Start/Stopp und Admin. Öffentliche HTTPS-Webseite nur für eingeschränkte Portaloperationen; kein allgemeiner VPN-/SSH-Zugang für Freunde nötig. Admin-Bereich separat privat absichern.

Restore nur serverseitig aus einer zugelassenen Snapshot-ID und genau dem erlaubten Dienst: Lock pro Gameserver; Wiederherstellung in Staging, Prüfung der Weltstruktur, freien Kapazität und benötigten Eigentümer; kontrolliertes Stoppen, aktuelles Welt-Backup, atomarer Austausch auf demselben Dateisystem und überprüfter Start. Bei Fehlern vor erfolgreichem Commit vorherige Welt wiederherstellen und Zustand prüfen. Fortschritt als persistenter Job, unabhängig vom Browser-Disconnect. Kein Shell-Zugang oder frei wählbare Pfade. Falls Downloads gewünscht sind: kurzlebige, autorisierte Exportdateien nur der zugeordneten Welten, Größen-/Concurrency-Limit und Audit; keine automatische Veröffentlichung von Konfigurationen oder Datenbanksicherungen.

## Integrationsvertrag mit dem Panel (Arbeitsstand 2026-12-29)

Der separate Feature-Branch des Panel-Projekts enthält bereits eine Restic-/Backrest-Integration. Die laufende Entwicklung ist nicht Teil dieses Repositories; vor Übernahme die finale Revision und Tests prüfen. Keine doppelte Backup-Engine bauen.

- Games: eigenes verschlüsseltes Repository, Ziel /srv/restic/games; private Dienste in einem technisch getrennten Repository, das das Panel niemals mountet. Eigenständige Passwörter sicher offline aufbewahren. Panel: Repository read-only, nur dessen locks-Verzeichnis gezielt schreibbar; keine allgemeinen Host-Mounts zusätzlich freigeben.
- Service-Zuordnung per stabiler Backrest-Plan-ID (Tag plan:<Plan-ID>) und geprüftem Snapshot-Pfad. Backrest und Panel müssen dieselben absoluten Gameserver-Datenpfade sehen. Für GTNH insbesondere tatsächliche Weltpfade und zusätzliche Weltmetadaten prüfen.
- Backrest ausschließlich über Loopback/SSH-Tunnel; kein öffentlicher Traefik-Router. Hooks über internes Netzwerk mit eigenem Token, keine Docker-Socket-Freigabe an Backrest. Hook-Ende/Fehlerpfad und Sperren vor Aktivierung real testen.
- Jan hat Gameserver-Backups alle 3 Stunden und maximal 4 Staende pro Plan auf dem VPS festgelegt. Externe Kopie mit eigener laengerer Retention. Private Dienste zunaechst taeglich. Keine automatische Loeschung, bevor der erste externe Copy und Restore verifiziert sind.
- Backrest ist der einzige Scheduler für Gameserver nach einsatzbereiter, getesteter Hook-Integration. Bis dahin keine automatischen Live-Gameserver-Backups ohne geprüfte konsistente Sicherung. Private DB-/Datei-Backups separat konsistent erstellen; keine parallelen Jobs gegen dasselbe Repository.
- Sync auf Papa Bär erst nach Einrichtung eigener eingeschränkter SFTP-Identität und getesteter Host-Key-Prüfung. Keine Secrets oder echte Repository-Konfiguration in Git.

## Compose module

The central infra/docker-compose.yml includes this module with its environment-specific .env files. Copy .env.dev.example and .env.prod.example to the matching local .env files if missing. PROD repository root is /srv/restic; DEV uses separate local data directories. Create and protect the root and service source directories on the target first; if a live source is missing, Backrest deliberately fails to start instead of creating an empty substitute. No passwords in examples or Git.

From infra, start the admin UI explicitly:

    docker compose --env-file .env.dev --profile backup up -d backrest

Default loopback ports: DEV 9898, PROD 29898. For PROD use an SSH tunnel to localhost:29898. Authentication must be configured at first login. The UI is not a public Traefik router. The Backrest image is pinned to the panel team's selected 1.15.1 digest and includes Restic. It has read-only mounts for exactly the selected game paths, a read-only private staging mount (populate with consistent DB/application exports, not a live database), writable repositories and a separate restore staging directory. Never restore directly into a live service path. No Docker socket or panel hook network yet.

Optional one-shot CLI, with no network or access to live game paths:

    docker compose --env-file .env.dev run --rm restic-cli version

For local repositories use /repos/games or /repos/private and separate password files in data/<environment>/secrets, mounted read-only at /run/secrets/restic. Set Linux directory/file permissions before initialising. Backrest must use the matching encrypted repository password; its local config contains secrets and is ignored by Git. No plans, timers, pruning or restore hooks are activated by this scaffold. When the panel branch is ready, add the dedicated internal hook network and tested per-service plans. Games: every 3 hours, keep last 4 per plan on VPS, first verify external copy and restore before enabling deletion. Private data stay in a separate repository. Do not copy the panel's example retention unchanged.

### Validation (2026-12-29)

Initial DEV/TEST/PROD central Compose config --quiet with both backup profiles passed; neither service starts without an explicit profile. Isolated smoke project under _archive: Restic 0.20.0 initialised two separate encrypted repositories; synthetic file backup and verified restore matched SHA-256, Backrest HTTP 200 on loopback; test containers stopped and test network removed. No production data was mounted, no schedule or retention enabled. Real Backrest plans, repository credentials, panel's hooks and Windows external-copy task remain to configure and test after server restore.

**Environment change (2026-12-29):** TEST retired at Jan's request. DEV and PROD remain. Existing TEST configuration privately archived; no TEST data removed.
