# vim: set ft=make :
###################
### install-os.just
###################
## Launch the Anaconda Live USB installer when booted from a Live session.

# Launch the OS installer (liveinst) on Live USB sessions
[group('System')]
install-os:
    #!/usr/bin/env bash
    set -euo pipefail

    if ! command -v liveinst >/dev/null 2>&1; then
        echo "ujust install-os is intended for Live USB sessions."
        echo "This system does not provide liveinst; use 'sudo bootc upgrade' or 'sudo bootc switch' for installed upgrades."
        exit 0
    fi

    echo "Starting the OS installer (liveinst)..."
    exec liveinst
