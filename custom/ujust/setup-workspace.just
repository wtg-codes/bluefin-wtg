# vim: set ft=make :
########################
### setup-workspace.just
########################
## Containerized workspace provisioning.
##
## Host stays lean with development tooling inside agy-box containers.

# Create or update the agy-box distrobox workspace container
[group('Workspace')]
setup-workspace:
    #!/usr/bin/env bash
    set -euo pipefail

    MANIFEST="/usr/share/bluefin-wtg/distrobox.ini"
    if [[ ! -f "${MANIFEST}" ]]; then
        echo "Error: ${MANIFEST} not found" >&2
        exit 1
    fi

    echo "Assembling agy-box container from ${MANIFEST}..."
    distrobox assemble create --file "${MANIFEST}"

    echo ""
    echo "Next steps:"
    echo "  Enter workspace:  distrobox enter agy-box"
    echo "  Manage container: agy-box-manager"
