# Smithers Panel infrastructure integration

The management portal is maintained in a **separate private Git repository**. This module contains only the Compose integration and environment templates; application code, Dockerfiles and tests belong to that repository.

The panel is opt-in via the panel profile. It is not part of the default stack and cannot be built without an approved source checkout. Do not copy the panel's application source into SmithersNetwork or commit a nested checkout.

## Prepare the external source

From infra/smithers-panel, clone the approved repository into the ignored source directory and check out an explicitly reviewed revision. Replace the sample values with the approved private repository address and commit:

    git clone <approved-private-repository-url> source
    git -C source checkout --detach <reviewed-commit>

For local development, PANEL_SOURCE_DIR in the module's ignored .env.dev can instead point to an existing local checkout. Use forward slashes for Windows paths, or a suitable absolute Linux path. Both backend/Dockerfile and frontend/Dockerfile must exist within that checkout. Do not blindly pull an unreviewed branch on PROD or build a working tree being actively edited by another agent.

For production, use a dedicated read-only GitHub deploy key or other explicitly authorized read-only access. Verify GitHub's SSH host key; never put tokens, private keys or real repository credentials into the public infrastructure repo. Keep the approved source revision in a private deployment record. Verify that the external source's API, configuration variables, database migrations, Dockerfile build arguments, routes, data paths, and backup integration match this module before building.

## Configure and run

Initialize the environment using the central scripts. Review only the local module .env.dev or .env.prod, including the source directory, Discord OAuth settings, database and JWT credentials. Authorization, restore hooks and per-service permissions must be tested before the panel is exposed. Maintain separate credentials for DEV and PROD.

From infra, validate and (only when the source and configuration have been reviewed) start in DEV:

    docker compose --env-file .env.dev --profile panel config --quiet
    docker compose --env-file .env.dev --profile panel up -d
    docker compose --env-file .env.dev --profile panel ps

Do not start the production panel while the data restore is in progress. Existing production database and game data remain separate from application source; use verified backups and a reviewed migration plan. Update and deploy the panel independently from its own repository. See the [service integration guide](../../docs/adding-a-service.md) and [backup module](../backup/README.md).
