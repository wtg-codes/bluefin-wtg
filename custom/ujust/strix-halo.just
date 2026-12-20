# vim: set ft=make :
###################
### strix-halo.just
###################
## Opt-in kernel and sysctl tuning for AMD Strix Halo (Ryzen AI Max / gfx1151)
## systems (issue #191). Never applied automatically at build time or on boot
## so other machines (such as Framework Laptop 13) stay unaffected.

# Apply opt-in Strix Halo kernel arguments and sysctl tuning (issue #191)
[group('Hardware')]
strix-halo-tune:
    #!/usr/bin/env bash
    set -euo pipefail

    KARGS=(
        "iommu=pt"
        "pcie_aspm.policy=performance"
        "amdgpu.runpm=0"
        "ttm.pages_limit=33554432"
        "ttm.page_pool_size=33554432"
        "transparent_hugepage=always"
        "numa_balancing=disable"
    )
    SYSCTL_FILE="/etc/sysctl.d/90-strix-halo.conf"

    APPEND_ARGS=()
    for karg in "${KARGS[@]}"; do
        APPEND_ARGS+=("--append-if-missing=${karg}")
    done

    echo "Applying Strix Halo kernel arguments via rpm-ostree..."
    sudo rpm-ostree kargs "${APPEND_ARGS[@]}"

    echo "Writing ${SYSCTL_FILE}..."
    sudo tee "${SYSCTL_FILE}" >/dev/null <<'EOF'
    # Opt-in Strix Halo memory compaction tuning (bluefin-wtg issue #191)
    vm.compaction_proactiveness = 20
    vm.compact_unevictable_allowed = 1
    EOF

    echo "Reloading sysctl settings..."
    sudo sysctl --system >/dev/null

    echo ""
    echo "Strix Halo tuning applied. Reboot for kernel arguments to take effect."
    echo ""
    echo "Important notes:"
    echo "  - BIOS requirement: set UMA frame buffer size to 1 GB so GTT can"
    echo "    dynamically scale across system RAM."
    echo "  - Power trade-off: amdgpu.runpm=0 disables GPU runtime power"
    echo "    management, which prevents idle sleep glitches at the cost of"
    echo "    higher idle power draw (recommended for plugged-in desktops only)."

# Show active Strix Halo kernel arguments, GTT memory, and sysctl values
[group('Hardware')]
strix-halo-status:
    #!/usr/bin/env bash
    set -euo pipefail

    echo "==> Kernel cmdline (/proc/cmdline)"
    cat /proc/cmdline

    echo ""
    echo "==> AMDGPU GTT memory ready (dmesg)"
    if dmesg >/dev/null 2>&1; then
        dmesg | grep "GTT memory ready" || echo "(no 'GTT memory ready' line in dmesg)"
    else
        sudo dmesg | grep "GTT memory ready" || echo "(no 'GTT memory ready' line in dmesg)"
    fi

    echo ""
    echo "==> Sysctl tuning"
    sysctl vm.compaction_proactiveness vm.compact_unevictable_allowed

# Remove Strix Halo kernel arguments and sysctl tuning
[group('Hardware')]
strix-halo-reset:
    #!/usr/bin/env bash
    set -euo pipefail

    KARGS=(
        "iommu=pt"
        "pcie_aspm.policy=performance"
        "amdgpu.runpm=0"
        "ttm.pages_limit=33554432"
        "ttm.page_pool_size=33554432"
        "transparent_hugepage=always"
        "numa_balancing=disable"
    )
    SYSCTL_FILE="/etc/sysctl.d/90-strix-halo.conf"

    DELETE_ARGS=()
    for karg in "${KARGS[@]}"; do
        DELETE_ARGS+=("--delete-if-present=${karg}")
    done

    echo "Removing Strix Halo kernel arguments via rpm-ostree..."
    sudo rpm-ostree kargs "${DELETE_ARGS[@]}"

    if [[ -e "${SYSCTL_FILE}" ]]; then
        echo "Removing ${SYSCTL_FILE}..."
        sudo rm -f "${SYSCTL_FILE}"
    fi

    echo "Reloading sysctl settings..."
    sudo sysctl --system >/dev/null

    echo ""
    echo "Strix Halo tuning removed. Reboot for kernel argument changes to take effect."
