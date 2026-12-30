# sommerfeldio/devcontainer

The `sommerfeldio/devcontainer` Docker image serves as a foundational development environment for projects under the [sommerfeld.io](https://github.com/sommerfeld-io) organization. It includes essential tools required by all repositories. It can be used as either a ready-to-use development container for immediate coding, or as a base image that can be extended with additional tools as needed.

- [sommerfeldio/devcontainer](https://hub.docker.com/r/sommerfeldio/devcontainer) on Docker Hub
- [Dockerfile source code](https://github.com/sommerfeld-io/container-images/tree/main/components/devcontainer) on GitHub
- [How to Contribute](https://github.com/sommerfeld-io/.github/blob/main/CONTRIBUTING.md)
- [Vulnerability Report](https://sommerfeld-io.github.io/container-images/cve/) with the known vulnerabilities of this image (`edge` and `latest`)

## Software Tags and Versioning

Learn about our tagging policy and the difference between rolling tags and immutable tags [on our documentation page⁠](https://github.com/sommerfeld-io/.github/blob/main/docs/tags-and-versions.md).

## Usage

Three image variants are published from the same Dockerfile, one stage per variant:

- The `base` stage is published as `sommerfeldio/devcontainer:<version>`, `:edge`, and `:latest` and provides the default development environment.
- The `ansible` stage is published as `sommerfeldio/devcontainer:<version>-ansible`, `:edge-ansible`, and `:latest-ansible` and adds `ansible-dev-tools` on top of the `base` stage, including tools such as `ansible-playbook`, `ansible-lint`, `ansible-navigator`, and `molecule` on `PATH`.
- The `go` stage is published as `sommerfeldio/devcontainer:<version>-go`, `:edge-go`, and `:latest-go` and adds the Go toolchain, `gopls`, `dlv`, and `build-essential` on top of the `base` stage for Go development.

Both variants are based on Microsoft's [`mcr.microsoft.com/devcontainers/base:resolute`](https://mcr.microsoft.com/en-us/product/devcontainers/base/about) image, which tracks the current Ubuntu LTS base image published by Microsoft Dev Containers. They are configured to run as the non-root user `vscode` by default. File permissions and mounted volumes will be owned and accessed by the `vscode` user (uid = `1000`, gid = `1000`).

The easiest way to use either variant is by adding a Dockerfile to your repository's `.devcontainer` folder and extending the matching `sommerfeldio/devcontainer` tag. This approach provides several benefits:

- Ensures that pipelines can validate the Devcontainer setup.
- Allows Dependabot to track updates.
- Makes it easy to extend the image with additional tools as needed.

### Usage: Default Image (`base` stage)

Extend the plain `sommerfeldio/devcontainer` tag for the default development environment:

```Dockerfile
FROM sommerfeldio/devcontainer:latest
LABEL maintainer="sebastian@sommerfeld.io"
```

```json
{
    "name": "project-name",
    "build": {
        "dockerfile": "Dockerfile"
    },

    "customizations": {
        "vscode": {
            "settings": {},
            "extensions": [
                "ms-azuretools.vscode-docker",
                "github.vscode-github-actions",
                "redhat.vscode-yaml"
            ]
        }
    },

    "features": {
        "ghcr.io/devcontainers/features/docker-in-docker:4.0.0": {
            "moby": false
        }
    }
}
```

### Usage: Ansible Variant (`ansible` stage)

If you need the Ansible tooling, extend the published `-ansible` tag instead:

```Dockerfile
FROM sommerfeldio/devcontainer:latest-ansible
LABEL maintainer="sebastian@sommerfeld.io"
```

The `.devcontainer/devcontainer.json` shown above works unchanged for this variant. In addition to everything in the `base` stage, the `ansible` stage puts `ansible-dev-tools` (`ansible-playbook`, `ansible-lint`, `ansible-navigator`, `molecule`, and related tools) on `PATH`.

### Usage: Go Variant (`go` stage)

If you need Go tooling, extend the published `-go` tag instead:

```Dockerfile
FROM sommerfeldio/devcontainer:latest-go
LABEL maintainer="sebastian@sommerfeld.io"
```

The `.devcontainer/devcontainer.json` shown above works unchanged for this variant. In addition to everything in the `base` stage, the `go` stage provides the Go toolchain plus `gopls`, `dlv`, and `build-essential` on `PATH` for Go development, debugging, and CGO-based builds.

## Claude Code Skills

All variants ship the Claude Code skills from [sommerfeld-io/skills](https://github.com/sommerfeld-io/skills) in `~/.claude/skills`, for example `/create-or-update-pull-request` and `/github-actions-troubleshoot`. The repository is included as a git submodule in `components/devcontainer/claude/skills`. `.dockerignore` keeps the other files from its root (`README.md`, `CLAUDE.md`, linter definitions) out of the image.

## Grafana Cloud with gcx (Read-Only)

All variants ship [gcx](https://github.com/grafana/gcx), the Grafana Cloud CLI, so Claude Code can read Grafana Cloud data (alerts, logs, metrics, traces) and the results of existing Grafana Assistant investigations, and use them to propose changes in the repository. MCP is not used.

- `gcx` is installed from a pinned GitHub release (checksum verified) to `/usr/local/bin/gcx`.
- Bash completion is installed at build time and works in every new terminal.
- gcx telemetry and update checks are off by default (`GCX_TELEMETRY=disabled`, `GCX_NO_UPDATE_NOTIFIER=1`).
- `GCX_KEYCHAIN=off` is set, because the container has no OS keychain. `gcx login` stores the credentials in `~/.config/gcx/config.yaml` (mode `0600`) inside the container.
- The Claude Code skill `/grafana-cloud-read-only` explains the read commands and how to read an investigation.

### Login

The image contains no credentials. Log in manually in a terminal before using the skill, the same way as with `gh auth login`:

```bash
# Browser-based login, then choose the stack
gcx login

# Or with a service account token
gcx login --server https://<stack>.grafana.net --token <token>

# Check the login
gcx config check
```

The skill runs `gcx config check` first and tells you to log in if you are not. Claude never runs `gcx login` itself. The login lives in `~/.config/gcx/` inside the container, so you need to log in again after a rebuild.

gcx acts with the permissions of the account you log in with. To be sure that nothing is written to Grafana Cloud, log in with a **service account with read-only permissions**:

| Purpose                              | Permissions                                                                                                                                       |
|--------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| Logs, metrics, traces and dashboards | `Viewer` basic role (or `datasources:read` and `datasources:query`)                                                                               |
| Alert rules and groups               | `alert.rules:read`, `folders:read`, `datasources:query`                                                                                           |
| Assistant investigations             | `plugins.app:access` on `grafana-assistant-app`, `grafana-assistant-app.investigations:read` (and `...investigations.system:read` for alerts/IRM) |

The `Viewer` role alone cannot read Assistant investigations. If you log in with your personal account instead, only the Claude Code guardrails below prevent writes.

### Claude Code Guardrails

`~/.claude/settings.json` in the image makes Claude Code use gcx read-only:

- `permissions.allow` pre-approves the gcx read commands (`list`, `get`, `query`, `labels`, investigation results).
- `permissions.deny` blocks the known write commands, including `gcx assistant prompt`, `gcx assistant investigations create`, `gcx api` and `--force`.
- A `PreToolUse` hook (`~/.claude/hooks/gcx-read-only.sh`) blocks every gcx command line that contains a write verb (`create`, `update`, `delete`, `push`, `prompt`, ...), even for gcx commands the deny list does not know.
- `bypassPermissions` mode is disabled.

Projects can permit more read commands in their own `.claude/settings.json`. They cannot lift the deny rules, because a deny rule always wins over an allow rule from any other scope:

```json
{
    "permissions": {
        "allow": [
            "Bash(gcx slo definitions list *)",
            "Bash(gcx slo definitions get *)"
        ]
    }
}
```

These settings are a guardrail for Claude, not a security boundary. They live in the user-level settings file, which the user (and Claude, after a permission prompt) can change. A project can disable hooks with `disableAllHooks`, and an image that extends this one can replace `~/.claude/settings.json`. Commands such as `curl` with a token from the gcx configuration file are not covered. Read-only access is only guaranteed by logging in with a read-only account.

## Software Bill of Materials (SBOM)

Every image comes with a Software Bill of Materials (SBOM) in [SPDX](https://spdx.dev) JSON format, one per platform (`linux/amd64`, `linux/arm64`). The SBOM is created with [syft](https://github.com/anchore/syft) at build time and attached to the image on Docker Hub as an attestation. It is available for `edge`, `latest` and every version tag (starting with `0.25.2`) and always matches the image digest the tag points to.

All variants have their own SBOM. The variant is part of the tag:

| Variant | Tags | Example |
| --------- | ------ | --------- |
| base | `edge`, `latest`, `<version>` | `sommerfeldio/devcontainer:latest` |
| ansible | `edge-ansible`, `latest-ansible`, `<version>-ansible` | `sommerfeldio/devcontainer:latest-ansible` |
| go | `edge-go`, `latest-go`, `<version>-go` | `sommerfeldio/devcontainer:latest-go` |

The examples below use the `-go` variant (`sommerfeldio/devcontainer:latest-go`). Replace the tag to get the SBOM of another variant.

All you need is Docker with the [buildx plugin](https://github.com/docker/buildx). Pulling the image is not required.

```bash
# Show the SBOM of all platforms
docker buildx imagetools inspect sommerfeldio/devcontainer:latest-go --format '{{ json .SBOM }}'

# Save the SBOM of one platform as a file
docker buildx imagetools inspect sommerfeldio/devcontainer:latest-go --format '{{ json (index .SBOM "linux/amd64").SPDX }}' > devcontainer-go-amd64.spdx.json
```

For a specific version, replace `latest` with the version tag, e.g. `sommerfeldio/devcontainer:1.0.0-go`. As an alternative, `docker scout sbom sommerfeldio/devcontainer:latest-go` shows the SBOM as well.

### Vulnerability Report

The [Vulnerability Report](https://sommerfeld-io.github.io/container-images/cve/) shows the known vulnerabilities of the `edge` and `latest` tags of all images, based on these SBOMs. It is updated daily.

## How to Build Locally

Use the repository's canonical `task` workflow to build the published variants locally:

```bash
task build:devcontainer

task build:devcontainer-ansible

task build:devcontainer-go
```

These tasks run `task cleanup:update` first, so the image contains the latest skills. Without `task`, check out the submodules yourself before building (`git submodule update --init --recursive --remote`); otherwise the image contains outdated skills or none.

The underlying Dockerfile exposes explicit `base`, `ansible`, and `go` stages. Equivalent raw Docker commands are shown below using the repository's local tagging convention (`local/devcontainer:dev`, `local/devcontainer:dev-ansible`, and `local/devcontainer:dev-go`):

To build the default image from the explicit `base` stage locally, run:

```bash
docker build -f components/devcontainer/Dockerfile --target base -t local/devcontainer:dev components/devcontainer
```

To build the published Ansible variant from the explicit `ansible` stage locally, run:

```bash
docker build -f components/devcontainer/Dockerfile --target ansible -t local/devcontainer:dev-ansible components/devcontainer
```

To build the published Go variant from the explicit `go` stage locally, run:

```bash
docker build -f components/devcontainer/Dockerfile --target go -t local/devcontainer:dev-go components/devcontainer
```

## Support for the Packaged Software

We publish this image so you can conveniently use the tool or collection of tools inside it. We maintain the image itself, but we do not maintain the packaged tools and do not provide support for the software inside the container. Please report issues with a tool to its upstream project.

## License

This container image is inheriting the [MIT License from the GitHub repository](https://sommerfeld-io.github.io/container-images/license).

The license from this GitHub repository is compatible with the [license from the devcontainers project](https://github.com/devcontainers/images/blob/main/LICENSE) which is MIT as well.
