# Ansible – Neuaufbau des Linux-Hosts (Entwurf)

Ziel: Ein frischer Ubuntu-LTS-Host (22.04, 24.04 oder 26.04; für den Neuaufbau bevorzugt 26.04 nach bestandenem Kompatibilitätstest) soll reproduzierbar vorbereitet werden. Das Playbook ist ein kommentierter Entwurf. Beide Playbooks haben die Syntaxprüfung mit Ansible Core 2.19.15 bestanden; zusätzlich liefen Bootstrap und Hardening erfolgreich auf einer isolierten Ubuntu-24.04.5-VM sowie einer Ubuntu-26.04-LTS-VM. Bootstrap und Hardening wurden anschließend auch auf einem frisch installierten Ubuntu-26.04.1-LTS-Zielhost erfolgreich ausgeführt; der Compose-Stack und Daten-Restore bleiben getrennte Schritte. Es installiert keine Spielstände und startet keinen Compose-Stack.

## Aufbau

| Datei/Rolle | Zweck |
| --- | --- |
| bootstrap.yml | Benutzer, Public Key und sudo; bestehender SSH-Zugang bleibt erhalten |
| harden.yml | Nach getrennt getesteter Anmeldung: Updates, Firewall, SSH, Docker, Projektordner |
| roles/base | APT, Sicherheitstimer und Basiswerkzeuge |
| roles/firewall | UFW, zuerst SSH erlauben, danach default deny |
| roles/ssh_hardening | Schlüssel-Authentifizierung, Passwort- und Root-Login aus, sshd-Prüfung vor Reload |
| roles/docker_engine | Offizielle APT-Quelle, Docker Engine, Compose, nur Infra in Docker-Gruppe |
| roles/deployment | Projektwurzel und Modulverzeichnisse, keine Datenänderungen |
| inventory.example.yml | Beispielsserver, keine echten Adressen |
| vars.example.yml | Einstellungsbeispiele, keine privaten Schlüssel |

## Voraussetzungen

- Frisch installierter Ubuntu 22.04/24.04/26.04 Server mit SSH, Python 3 und initialem Root-Zugang. Host-Key über Providerkonsole prüfen. Alte Serverdaten vorher extern sichern und Restore-Test abschließen.
- Ansible auf einem Linux-Controller, z. B. einer Ubuntu-WSL-Distribution. Docker Desktop allein stellt keine allgemeine Linux-Arbeitsdistribution bereit. Alternativ ein separater Ansible-Container mit korrektem SSH-Agent/Key-Schutz.
- Ansible-Core ab Version 2.20 für Ubuntu 26.04 (Python 3.14; getestet mit 2.20.12), Collections ansible.posix und community.general. Das Playbook berührt niemals den privaten SSH-Schlüssel. Der öffentliche Schlüssel wird lokal gelesen.
- Provider-/Upstream-Firewall oder verifizierte Docker-Forwarding-Regeln für IPv4 und IPv6. UFW allein schützt veröffentlichte Docker-Ports nicht. Keine Container öffentlich starten, bevor das geprüft ist.

## Schritt 1: Controller vorbereiten

Beispiel mit Ubuntu-WSL: Installiere Python/pipx über APT und dann Ansible in einer isolierten Umgebung, falls es nicht bereits installiert ist.

    sudo apt update
    sudo apt install -y pipx
    pipx install ansible-core
    pipx ensurepath

Neue Shell öffnen und in diesem Ordner arbeiten:

    cp inventory.example.yml inventory.local.yml
    cp vars.example.yml vars.local.yml
    ansible-galaxy collection install -r requirements.yml

Alternativ das Ansible-Komplettpaket (pipx install ansible) verwenden, falls der Galaxy-Dienst gerade nicht erreichbar ist. Die Collections müssen verfügbar sein. Beide local.yml-Dateien sind Git-ignoriert. In inventory.local.yml die echte Adresse und als ansible_user den gewünschten Admin-Namen (z. B. jan) setzen. Den SSH-Privatschlüssel lokal im Agent lassen (ggf. ssh-add); nie in dieses Repository kopieren. In vars.local.yml admin_user, admin_pubkey_path und confirm_fresh_host nach realer Prüfung setzen. Standardmäßig verlangt sudo ein Passwort, SSH später trotzdem einen Schlüssel.

## Schritt 2: Bootstrap (vorerst Root-Login behalten)

Erste Root-Anmeldung und neuen Host-Key aus vertrauenswürdiger Quelle prüfen. Auf einem Minimalimage ohne Python ggf. zuerst python3 installieren. Danach:

    ansible-playbook -i inventory.local.yml bootstrap.yml -e ansible_user=root

Bei Passwort-sudo im vorhandenen Root-Terminal einmal passwd <admin> ausführen. Anschließend eine frische, zweite SSH-Verbindung als Admin aufbauen und sudo -v sowie sudo whoami ausführen. Erst wenn beide funktionieren, fortfahren. Provider-Rescue-Konsole und bisherigen Root-Login während des Wechsels verfügbar halten. Bei Passwortless-sudo nur bewusst admin_passwordless_sudo: true wählen; damit ist der Admin-Key praktisch ein Root-Key.

## Schritt 3: Firewall und Hardening

Vorher den Provider-/Upstream-Filter insbesondere für Docker-DNAT prüfen und nur erforderliche Ports zulassen. Standard ist SSH; Web und Spiele erst zur Inbetriebnahme freigeben. Erwartete öffentliche PROD-Ports des Compose-Modells: TCP 80/443, 25567, 25569; UDP 34197; 7DTD TCP 26900 und UDP 26900–26902. Nicht alle Ports müssen offen sein. DEV ist loopback-gebunden.

Setze confirm_new_admin_login und confirm_container_firewall erst nach den jeweiligen Prüfungen auf true. Dann aus dem Controller:

    ansible-playbook -i inventory.local.yml harden.yml -K

Bei ausdrücklich gewähltem Passwortless-sudo entfällt -K. Das Playbook validiert sshd vollständig vor Reload und testet den Admin-Zugang erneut. Der Direkt-Root-Login und die SSH-Passwortanmeldung werden abgeschaltet, lokale sudo-Passwörter bleiben möglich. Der SSH-Port 22 bleibt unverändert. Kein automatischer Neustart.

Docker installiert die eigenen Firewall-Ketten. Die hier konfigurierte UFW-Regel ist nur eine Host-Firewall. Provider-/Host-Portfilterung muss zusätzlich getestet werden; insbesondere keine Docker-Socket-Proxy-, Datenbank- oder RCON-Ports ungewollt exponieren. ufw-docker ist eine mögliche zusätzliche, separat zu testende Integration, nicht automatisch Teil des Entwurfs.

## Optional: SSH-Begrüßung

Die [Smithers-MOTD](motd/) zeigt Ressourcen, Container, Wartungsstatus und TLS-Laufzeiten. Sie kann nach dem Hardening separat installiert werden.

## Schritt 4: Deployment separat

Der persönliche Admin bleibt der einzige administrative SSH-Zugang. Infra besitzt das Projekt unter /home/infra/SmithersNetwork und ist Docker-Gruppenmitglied (damit faktisch root-äquivalent). Zugriff nur für vertrauenswürdige Administration. Der vorbereitete Runner hat keine Docker-Berechtigung, keinen Login und wird nicht registriert; öffentliche Repo-Workflows niemals auf einem privilegierten PROD-Runner ausführen.

Nach Prüfung und getrenntem Restore können gewünschte Compose-Dienste zielgerichtet verwaltet werden:

    sudo -u infra -H docker compose --project-directory /home/infra/SmithersNetwork/infra --env-file /home/infra/SmithersNetwork/infra/.env.prod up -d

Erst git-Checkout, lokale echte Env-Dateien, private DNS/Cloudflare-Token, per-Service Datenrechte/UIDs/GIDs und geprüfte Restore-Archive bereitstellen. Vorhandene Linux-Archive erhalten UID/GID; niemals pauschal rekursiv chown auf alle Daten anwenden. MariaDB bevorzugt logisch sichern und wiederherstellen. Traefik übernimmt Let's Encrypt / Cloudflare DNS-01 selbst. Ansible enthält weder echte Zertifikate noch Zugangsdaten.

## Prüfung und Grenzen

### Lokaler VM-Test (2026-12-29)

Auf einer frischen Ubuntu-24.04.5-LTS-VM wurden Bootstrap (11 Tasks, 0 Fehler), Hardening (34 Tasks, 0 Fehler) und ein zweiter Hardening-Lauf nach Neustart (33 Tasks, 0 Fehler) ausgeführt. Verifiziert: neuer Admin-Key-Login mit sudo, abgewiesener Root-SSH-Login, abgeschaltete SSH-Passwortanmeldung, aktive UFW mit SSH-Regel für IPv4/IPv6, APT-Sicherheitstimer, Docker Engine 29.10.2 und Compose 5.8.1, Infra-Docker-Zugriff, isolierter Runner ohne Docker-Gruppe und Projektordnerrechte 0750. Der zweite Lauf meldete noch einen Verzeichnis-Task als geändert; vollständige Null-Änderungs-Idempotenz ist damit nicht bestätigt.

Der Test verwendete passwortloses sudo ausschließlich in der Labor-VM und eine isolierte VM-Netzgrenze. Das ist keine Prüfung der echten Provider-Firewall, der produktiven SSH-Schlüssel, Passwort-sudo, DNS/TLS oder des Deployment-/Daten-Restores. Diese Prüfungen bleiben für den neu installierten Zielhost erforderlich.


### Ubuntu-26.04-LTS-Kompatibilitätstest (2026-12-29)

Isolierte Ubuntu-26.04-LTS-VM mit Python 3.14.4, Ansible Core 2.20.12. Bootstrap 11 Tasks, 5 Änderungen, 0 Fehler; Hardening 34 Tasks, 11 Änderungen, 0 Fehler; erneuter Hardening-Lauf 33 Tasks, 0 Änderungen, 0 Fehler. Der neue Admin-Key-Login mit sudo, der abgewiesene Root-SSH-Login, SSH ohne Passwort/KbdInteractive, UFW (SSH IPv4/IPv6), aktive Sicherheitsupdate-Timer, Docker 29.10.2/Compose 5.8.1, Infra-Docker-Zugang, Runner ohne Docker-Gruppe und 0750-Projektordner wurden verifiziert. Die VM wurde danach heruntergefahren. Nur die beiden Versionsfreigaben wurden aus der getesteten Kopie übernommen. Ansible-Core 2.19 unterstützt Python 3.14 nicht; für 26.04 mindestens 2.20 verwenden. Hinweise auf veraltete automatisch injizierte Facts in Ansible 2.20 sind Warnungen, keine Testfehler; vor Wechsel auf Ansible Core 2.24 überarbeiten.

Der Test ist kein Nachweis der realen STRATO-Firewall, produktiver Zugangsdaten, Passwort-sudo, DNS/TLS oder des tatsächlichen Daten-Restores.

Nur Syntaxprüfung zunächst:

    ansible-playbook -i inventory.example.yml bootstrap.yml --syntax-check
    ansible-playbook -i inventory.example.yml harden.yml --syntax-check

Bei reinem Syntaxcheck wird die Example-Vorlage verwendet, falls vars.local.yml fehlt. Alle Ausführungsbestätigungen sind in der Vorlage deaktiviert. Syntax ist kein End-to-End-Test; vor echter Ausführung Host-/OS-Version, SSH- und sudo-Verhalten, Docker-Firewall, Root-Rückfall und alle Dienst-UIDs auf isoliertem Linux-Host prüfen. Der Entwurf enthält bewusst keine automatischen Volumes- oder Datenlöschungen, keine DNS- oder Provider-API-Änderungen und keine automatische Registrierung eines Runners. Keine CIS-Zertifizierung.

Offizielle Referenzen:
- [Ansible-Playbooks](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_intro.html)
- [Docker Engine unter Ubuntu](https://docs.docker.com/engine/install/ubuntu/)
- [Docker-Firewall und Paketfilterung](https://docs.docker.com/engine/network/packet-filtering-firewalls/)
- [Ansible UFW](https://docs.ansible.com/projects/ansible/latest/collections/community/general/ufw_module.html)
