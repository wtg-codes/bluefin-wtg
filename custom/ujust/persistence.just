# vim: set ft=make :
####################
### persistence.just
####################
## First-boot Live USB persistence setup (issue #221).
##
## Claims unallocated free space on the removable USB drive backing the Live
## session, creates an ext4 LIVE_PERSIST partition with the OverlayFS directory
## layout expected by dracut dmsquash-live, sets the UEFI GRUB default to
## "Bluefin-WTG Live (Persistent USB)" when present, and offers to reboot.

# Claim free space on the Live USB drive for persistent LIVE_PERSIST storage
[group('System')]
persistence:
    #!/usr/bin/env bash
    set -euo pipefail

    if ! grep -qw 'rd\.live\.image' /proc/cmdline; then
        echo "ujust persistence is intended for Live USB sessions only."
        echo "This system does not appear to be booted from a Live ISO."
        exit 0
    fi

    overlay_label="$(findmnt -no LABEL /run/initramfs/overlayfs 2>/dev/null || true)"
    persist_dev="$(blkid -L LIVE_PERSIST 2>/dev/null || true)"
    if [[ "${overlay_label}" == "LIVE_PERSIST" ]]; then
        root_avail="$(df -h --output=avail / 2>/dev/null | awk 'NR==2 {gsub(/^[ \t]+|[ \t]+$/, ""); print}' || echo "?")"
        echo "LIVE_PERSIST is already active on /run/initramfs/overlayfs (free space on /: ${root_avail})."
        exit 0
    fi

    if [[ -n "${persist_dev}" ]]; then
        echo "A LIVE_PERSIST partition already exists at ${persist_dev}, but it is not active in this session."
        echo "Reboot and select 'Bluefin-WTG Live (Persistent USB)' in GRUB."
        exit 0
    fi

    live_src="$(findmnt -no SOURCE /run/initramfs/live 2>/dev/null || true)"
    live_src="${live_src%%\[*}"
    if [[ -z "${live_src}" || ! -b "${live_src}" ]]; then
        echo "Error: could not determine the block device backing /run/initramfs/live (found: '${live_src}')." >&2
        exit 1
    fi

    pkname="$(lsblk -ndo PKNAME "${live_src}" 2>/dev/null | head -n 1 || true)"
    if [[ -n "${pkname}" ]]; then
        DEV="/dev/${pkname}"
    else
        src_type="$(lsblk -ndo TYPE "${live_src}" 2>/dev/null | head -n 1 || true)"
        if [[ "${src_type}" == "disk" ]]; then
            DEV="${live_src}"
        else
            echo "Error: could not resolve parent whole disk for ${live_src} (type: '${src_type}')." >&2
            exit 1
        fi
    fi

    if [[ ! -b "${DEV}" ]]; then
        echo "Error: ${DEV} is not a block device." >&2
        exit 1
    fi

    rm_flag="$(lsblk -ndo RM "${DEV}" 2>/dev/null | tr -d '[:space:]' || true)"
    tran_flag="$(lsblk -ndo TRAN "${DEV}" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ "${rm_flag}" != "1" && "${tran_flag}" != "usb" ]]; then
        echo "Error: refusing non-removable, non-USB device ${DEV} (RM=${rm_flag:-unknown}, TRAN=${tran_flag:-unknown})." >&2
        exit 1
    fi

    for mnt in / /boot /boot/efi; do
        src="$(findmnt -n -o SOURCE "${mnt}" 2>/dev/null || true)"
        [[ -z "${src}" ]] && continue
        while IFS= read -r child; do
            if [[ "${src}" == "${child}" || "${src}" == "${child}["* ]]; then
                echo "Error: refusing ${DEV}; ${child} backs mounted system path ${mnt}." >&2
                exit 1
            fi
        done < <(lsblk -nro PATH "${DEV}")
    done

    labels="$(lsblk -nro LABEL "${DEV}" 2>/dev/null || true)"
    if grep -Fxq "LIVE_PERSIST" <<<"${labels}"; then
        echo "Error: ${DEV} already contains a LIVE_PERSIST partition." >&2
        exit 1
    fi

    disk_bytes="$(lsblk -bdno SIZE "${DEV}" 2>/dev/null | tr -d '[:space:]' || echo 0)"
    disk_sectors="$((disk_bytes / 512))"
    last_end="$(sudo sfdisk -d "${DEV}" 2>/dev/null | awk -F'[,= ]+' '/start=/{ s=0; sz=0; for(i=1;i<NF;i++){ if($i=="start") s=$(i+1); if($i=="size") sz=$(i+1) } if(s+sz>m) m=s+sz } END{ print m+0 }')"
    free_sectors="$((disk_sectors - last_end - 34))"
    if [[ "${last_end}" -eq 0 || "${free_sectors}" -lt 524288 ]]; then
        echo "Error: insufficient unallocated free space on ${DEV} (found ${free_sectors} sectors; need at least 256 MiB)." >&2
        exit 1
    fi
    free_mib="$((free_sectors / 2048))"

    echo "Detected Live USB device: ${DEV} (~${free_mib} MiB unallocated space available)"
    lsblk "${DEV}"
    echo ""

    proceed=0
    if command -v gum >/dev/null 2>&1; then
        if gum confirm "Create an ext4 LIVE_PERSIST partition in the free space on ${DEV}?"; then
            proceed=1
        fi
    else
        read -r -p "Create an ext4 LIVE_PERSIST partition in the free space on ${DEV}? [y/N]: " reply
        case "${reply}" in
            [Yy]|[Yy][Ee][Ss]) proceed=1 ;;
            *) proceed=0 ;;
        esac
    fi

    if ((proceed != 1)); then
        echo "Cancelled."
        exit 0
    fi

    # Only the trailing unallocated gap after the last partition is claimed
    # (after relocating the backup GPT header to the end of the disk). Use
    # --no-reread so live-booted in-use USBs do not fail with EBUSY before
    # partx -u updates the kernel view. The GRUB default flip below updates
    # the writable UEFI ESP copy only (BIOS/CSM remains default 0).
    before_parts="$(lsblk -nro PATH,TYPE "${DEV}" | awk '$2=="part" { print $1 }' | sort)"
    sudo sfdisk --relocate gpt-bak-std "${DEV}"
    printf 'type=linux\n' | sudo sfdisk --append --no-reread "${DEV}"
    sudo partx -u "${DEV}" || sudo partprobe "${DEV}" || true
    sudo udevadm settle
    after_parts="$(lsblk -nro PATH,TYPE "${DEV}" | awk '$2=="part" { print $1 }' | sort)"

    new_part="$(comm -13 <(printf '%s\n' "${before_parts}") <(printf '%s\n' "${after_parts}") | tail -n 1)"
    if [[ -z "${new_part}" || ! -b "${new_part}" ]]; then
        echo "Error: could not detect the newly created partition on ${DEV}." >&2
        exit 1
    fi

    sudo umount "${new_part}" 2>/dev/null || true
    sudo mkfs.ext4 -F -L LIVE_PERSIST "${new_part}"

    tmpmnt="$(mktemp -d)"
    cleanup() {
        if mountpoint -q "${tmpmnt}"; then
            sudo umount "${tmpmnt}" || true
        fi
        rmdir "${tmpmnt}" || true
    }
    trap cleanup EXIT

    sudo mount "${new_part}" "${tmpmnt}"
    sudo mkdir -p "${tmpmnt}/LiveOS/overlayfs" "${tmpmnt}/LiveOS/ovlwork"
    sync
    sudo umount "${tmpmnt}"

    grub_updated=0
    efi_part="$(lsblk -nro PATH,FSTYPE "${DEV}" | awk '$2=="vfat" && !found { found=$1 } END { if (found) print found }')"
    if [[ -n "${efi_part}" && -b "${efi_part}" ]]; then
        if sudo mount "${efi_part}" "${tmpmnt}" 2>/dev/null; then
            shopt -s nullglob
            for cfg in "${tmpmnt}"/EFI/*/grub.cfg; do
                if sudo grep -q '^set default="0"$' "${cfg}"; then
                    sudo sed -i 's/^set default="0"$/set default="1"/' "${cfg}"
                    grub_updated=1
                fi
            done
            shopt -u nullglob
            sync
            sudo umount "${tmpmnt}"
        fi
    fi

    echo ""
    echo "Created ext4 LIVE_PERSIST partition on ${new_part} with /LiveOS/overlayfs and /LiveOS/ovlwork."
    if ((grub_updated == 1)); then
        echo "Updated UEFI GRUB default to 'Bluefin-WTG Live (Persistent USB)'."
    else
        echo "Could not update UEFI GRUB default automatically; select 'Bluefin-WTG Live (Persistent USB)' in GRUB on reboot."
    fi
    echo ""

    do_reboot=0
    if command -v gum >/dev/null 2>&1; then
        if gum confirm "Reboot now into Bluefin-WTG Live (Persistent USB)?"; then
            do_reboot=1
        fi
    else
        read -r -p "Reboot now into Bluefin-WTG Live (Persistent USB)? [y/N]: " reply
        case "${reply}" in
            [Yy]|[Yy][Ee][Ss]) do_reboot=1 ;;
            *) do_reboot=0 ;;
        esac
    fi

    if ((do_reboot == 1)); then
        sudo systemctl reboot
    else
        if ((grub_updated == 1)); then
            echo "When ready, reboot to boot straight into 'Bluefin-WTG Live (Persistent USB)'."
        else
            echo "When ready, reboot and select 'Bluefin-WTG Live (Persistent USB)' in GRUB."
        fi
    fi
