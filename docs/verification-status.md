# Verification status

State of 1 January 2027. This page separates what was tested from what is only configured. It is not a statement that your installation works: repeat the checks in your own environment.

## Panel revisions

The panel source is maintained separately. The following descriptions identify tested feature sets; operators pin their own authorized source revision according to the panel module instructions.

| Feature set | Meaning |
| --- | --- |
| **Production gate** | Independently validated baseline and deployed by the maintainer. Introduces the five backup hooks, snapshot trust and planned stop. |
| **UI update** | Project folders for contributors and the last backup for every service type. Validated in DEV and then deployed successfully by the maintainer. |
| **Consolidated source candidate** | The UI update plus a reproducibly built Restic and test fixes. Tested separately; this build has not been deployed. |

The hook endpoint, the socket proxy rules and the backup settings are the same in the gate and the canonical head. This module works with both. Pin the one you deploy with PANEL_SOURCE_REVISION; see the [panel module](../infra/smithers-panel/README.md#pin-the-source).

## What has been established

| Part | Tested | Not established |
| --- | --- | --- |
| panel-hook.sh, plan.example.json | The same files, byte for byte, belong to the production gate. Response handling tested with the tools of the pinned Backrest image. | A run of this repository's own checkout against a panel. |
| Factorio, daily 04:00 | Graceful stop, proof texts and restart with the pinned image version on disposable data. | **First scheduled production run: pending.** |
| 7 Days to Die, daily 04:30 | Graceful stop with the proof texts in an isolated test of the pinned image, with Telnet on loopback inside the container. | **First scheduled production run: pending.** The panel's own documentation still lists this stop as open and advises leaving it off. |
| Status page image | Rebuilt from public source with this Dockerfile; the amd64 binary has the recorded checksum. Scan on 1 January 2027: no known Critical, High, Medium or Low finding, one unrated (see its [README](../infra/services/status-page/README.md#known-remainder)). | Architectures other than amd64. |
| Health reports | Container and loopback checks sent to the built image in an isolated network; wrong tokens refused, no tokens or addresses in the public API. | The systemd units on a host, as they are in this repository. |
| Vanilla Plus and BlueMap | Compose model: ports, routes, mounts and defaults. | Startup of this definition with a mod set; the repository contains no mods. |

The deployment of the gate and the stop tests of Factorio and 7 Days to Die come from the maintainer's records. They were not repeated for this repository.

Compose validation and the offline tests start no services. They do not replace a smoke test in DEV.
