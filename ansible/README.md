# Ansible – Linux host provisioning

Goal: reproducibly prepare a fresh Ubuntu LTS host (22.04, 24.04, or 26.04, with 26.04 preferred following successful compatibility testing). The playbooks are documented and reviewable. Both passed syntax checks with Ansible Core 2.19.15; bootstrap and hardening also completed successfully in isolated Ubuntu 24.04.5 and Ubuntu 26.04 LTS VMs. Bootstrap and hardening were subsequently executed successfully on a fresh Ubuntu 26.04.1 LTS target host. Compose deployment and data restoration remain separate steps. These playbooks neither install game saves nor start the Compose stack.

## Structure

| File/role | Purpose |
| --- | --- |
| bootstrap.yml | Users, public key, and sudo; retains existing SSH access |
| harden.yml | After independently testing login: updates, firewall, SSH, Docker, project directories |
| roles/base | APT, security timers, and essential tools |
| roles/firewall | UFW; allow SSH before default deny |
| roles/ssh_hardening | Key authentication; disable password and root login; validate sshd before reloading |
| roles/docker_engine | Official APT repository, Docker Engine, Compose; only infra joins the Docker group |
| roles/deployment | Project root and module directories; no data changes |
| inventory.example.yml | Example host, no real addresses |
| vars.example.yml | Example settings, no private keys |

## Prerequisites

- Fresh Ubuntu 22.04/24.04/26.04 server with SSH, Python 3, and initial root access. Verify the host key using the provider console. Back up existing server data externally and complete a restore test first.
- Ansible on a Linux controller, for example an Ubuntu WSL distribution. Docker Desktop by itself does not provide a general-purpose Linux working distribution. Alternatively, use a separate Ansible container with appropriate SSH agent and key protection.
- Ansible Core 2.20 or newer for Ubuntu 26.04 (Python 3.14; tested with 2.20.12), and the ansible.posix and community.general collections. The playbook never accesses the private SSH key. It reads the public key locally.
- Provider/upstream firewall or verified Docker forwarding rules for IPv4 and IPv6. UFW alone does not protect published Docker ports. Do not expose containers publicly before verifying this.

## Step 1: Prepare the controller

Example using Ubuntu WSL: install Python/pipx via APT, then install Ansible in an isolated environment if it is not already available.

    sudo apt update
    sudo apt install -y pipx
    pipx install ansible-core
    pipx ensurepath

Open a new shell and work in this directory:

    cp inventory.example.yml inventory.local.yml
    cp vars.example.yml vars.local.yml
    ansible-galaxy collection install -r requirements.yml

Alternatively, use the full Ansible package (pipx install ansible) if Galaxy is unavailable. The required collections must be installed. Both local.yml files are ignored by Git. Set the actual address and preferred admin username (for example, admin) as ansible_user in inventory.local.yml. Keep the private SSH key in the local agent (use ssh-add if necessary); never copy it into this repository. In vars.local.yml, set admin_user, admin_pubkey_path, and confirm_fresh_host after verifying the actual host. By default, sudo requires a password even though subsequent SSH access requires a key.

## Step 2: Bootstrap (retain root login for now)

Verify the initial root login and the new host key using a trusted source. On a minimal image without Python, install python3 first if necessary. Then run:

    ansible-playbook -i inventory.local.yml bootstrap.yml -e ansible_user=root

For password-based sudo, run passwd <admin> once in the existing root terminal. Then establish a fresh, second SSH session as the admin and run sudo -v and sudo whoami. Proceed only once both succeed. Keep the provider rescue console and the existing root login available during the transition. Choose admin_passwordless_sudo: true only deliberately; this effectively makes the admin SSH key a root key.

## Step 3: Firewall and hardening

First verify the provider/upstream filter, especially Docker DNAT, and allow only the required ports. The default is SSH; allow web and game ports only when commissioning the corresponding services. Derive the required public PROD ports and protocols from the current root and module Compose definitions, the corresponding environment values, and the commissioning plan. Not all configured ports need to be open. DEV binds to loopback. See the [service integration guide](../docs/adding-a-service.md) for the routing and firewall checklist.

Set confirm_new_admin_login and confirm_container_firewall to true only after completing the corresponding checks. Then run from the controller:

    ansible-playbook -i inventory.local.yml harden.yml -K

Omit -K only if passwordless sudo has been deliberately selected. The playbook fully validates sshd before reloading and tests admin access again. Direct root login and SSH password authentication are disabled, but local sudo passwords remain supported. SSH port 22 is unchanged. No automatic reboot is performed.

Docker installs its own firewall chains. The UFW rules configured here provide only a host firewall. Test provider/host port filtering separately; in particular, avoid unintentionally exposing Docker socket proxy, database, or RCON ports. ufw-docker is a possible additional integration requiring separate testing, not an automatic part of these playbooks.

## Optional: SSH login dashboard

The [Smithers MOTD](motd/) shows resources, containers, maintenance status, and TLS certificate lifetimes. Install it separately after hardening if desired.

## Step 4: Deploy separately

The personal admin remains the sole administrative SSH account. Infra owns the project at /home/infra/SmithersNetwork and belongs to the Docker group (effectively root-equivalent). Restrict access to trusted administrators. The prepared runner has no Docker permissions, no login, and is not registered. Never run public repository workflows on a privileged PROD runner.

After verifying and restoring data separately, manage the desired Compose services explicitly:

    sudo -u infra -H docker compose --project-directory /home/infra/SmithersNetwork/infra --env-file /home/infra/SmithersNetwork/infra/.env.prod up -d

First prepare the Git checkout, real local environment files, private DNS/Cloudflare tokens, per-service data permissions/UIDs/GIDs, and verified restore archives. Existing Linux archives preserve UID/GID; never apply a blanket recursive chown to all data. Prefer logical MariaDB backup and restoration. Traefik handles Let's Encrypt / Cloudflare DNS-01 itself. Ansible contains no real certificates or credentials.

## Validation and limitations

### Local VM test (2026-12-29)

On a fresh Ubuntu 24.04.5 LTS VM, bootstrap (11 tasks, 0 failures), hardening (34 tasks, 0 failures), and a second hardening run after reboot (33 tasks, 0 failures) completed successfully. Verified: new admin key login with sudo, rejected root SSH login, disabled SSH password authentication, active UFW with SSH rules for IPv4/IPv6, APT security timers, Docker Engine 29.10.2 and Compose 5.8.1, infra Docker access, isolated runner without Docker group membership, and project directory permissions of 0750. The second run still reported one directory task as changed; full zero-change idempotence was not established.

The test used passwordless sudo exclusively inside the lab VM and an isolated VM network boundary. This does not verify the actual provider firewall, production SSH keys, password-based sudo, DNS/TLS, or deployment/data restoration. These checks are required on the freshly installed target host.

### Ubuntu 26.04 LTS compatibility test (2026-12-29)

Isolated Ubuntu 26.04 LTS VM with Python 3.14.4 and Ansible Core 2.20.12. Bootstrap: 11 tasks, 5 changes, 0 failures; hardening: 34 tasks, 11 changes, 0 failures; repeat hardening run: 33 tasks, 0 changes, 0 failures. Verified the new admin key login with sudo, rejection of root SSH login, SSH without password/keyboard-interactive authentication, UFW (SSH IPv4/IPv6), active security update timers, Docker 29.10.2/Compose 5.8.1, infra Docker access, runner without Docker group membership, and project directories with mode 0750. The VM was subsequently shut down. Only the two operating-system version allowlists were taken from the tested copy. Ansible Core 2.19 does not support Python 3.14; use at least 2.20 for Ubuntu 26.04. Deprecation notices about automatically injected facts in Ansible 2.20 are warnings, not test failures; address them before moving to Ansible Core 2.24.

The lab test does not establish that the real STRATO firewall, production credentials, password-based sudo, DNS/TLS, or actual data restoration work.

Start with syntax checks only:

    ansible-playbook -i inventory.example.yml bootstrap.yml --syntax-check
    ansible-playbook -i inventory.example.yml harden.yml --syntax-check

For syntax checks, the example template is used if vars.local.yml is missing. All execution confirmations are disabled in the template. Syntax validation is not an end-to-end test; before running against a real host, verify the host and OS version, SSH and sudo behavior, Docker firewall, root recovery access, and all service UIDs in an isolated Linux environment. The playbooks intentionally do not automatically delete volumes or data, modify DNS or provider APIs, or register a runner. This is not a CIS certification.

Official references:
- [Ansible playbooks](https://docs.ansible.com/projects/ansible/latest/playbook_guide/playbooks_intro.html)
- [Docker Engine on Ubuntu](https://docs.docker.com/engine/install/ubuntu/)
- [Docker firewall and packet filtering](https://docs.docker.com/engine/network/packet-filtering-firewalls/)
- [Ansible UFW](https://docs.ansible.com/projects/ansible/latest/collections/community/general/ufw_module.html)
