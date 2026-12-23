#!/usr/bin/env bash

set -euo pipefail

usage() {
	echo "Usage: sudo $0 /dev/sdX [--yes]" >&2
	exit 1
}

ASSUME_YES=0
DEV=""
for arg in "$@"; do
	case "${arg}" in
	--yes) ASSUME_YES=1 ;;
	-h | --help) usage ;;
	*)
		if [[ -n "${DEV}" ]]; then
			usage
		fi
		DEV="${arg}"
		;;
	esac
done

if [[ -z "${DEV}" ]]; then
	usage
fi

if [[ "${EUID}" -ne 0 ]]; then
	echo "ERROR: run this script as root (sudo)." >&2
	exit 1
fi

if [[ ! -b "${DEV}" ]]; then
	echo "ERROR: ${DEV} is not a block device." >&2
	exit 1
fi

dev_type="$(lsblk -ndo TYPE "${DEV}" | head -n 1)"
if [[ "${dev_type}" != "disk" ]]; then
	echo "ERROR: ${DEV} is type '${dev_type}', expected a whole disk (e.g. /dev/sda)." >&2
	exit 1
fi

rm_flag="$(lsblk -ndo RM "${DEV}" | tr -d '[:space:]')"
tran_flag="$(lsblk -ndo TRAN "${DEV}" | tr -d '[:space:]')"
if [[ "${rm_flag}" != "1" && "${tran_flag}" != "usb" ]]; then
	echo "ERROR: refusing non-removable, non-USB device ${DEV} (RM=${rm_flag:-unknown}, TRAN=${tran_flag:-unknown})." >&2
	exit 1
fi

# Refuse if any partition on DEV is mounted as /, /boot, or /boot/efi.
for mnt in / /boot /boot/efi; do
	src="$(findmnt -n -o SOURCE "${mnt}" 2>/dev/null || true)"
	if [[ -z "${src}" ]]; then
		continue
	fi
	while IFS= read -r child; do
		if [[ "${src}" == "${child}" || "${src}" == "${child}["* ]]; then
			echo "ERROR: refusing ${DEV}; ${child} backs mounted system path ${mnt}." >&2
			exit 1
		fi
	done < <(lsblk -nro PATH "${DEV}")
done

labels="$(lsblk -nro LABEL "${DEV}")"
if ! grep -Fxq "Bluefin-WTG-Live" <<<"${labels}"; then
	echo "ERROR: ${DEV} does not contain a Bluefin-WTG-Live filesystem label." >&2
	exit 1
fi

if grep -Fxq "LIVE_PERSIST" <<<"${labels}"; then
	echo "ERROR: ${DEV} already has a LIVE_PERSIST partition." >&2
	exit 1
fi

disk_bytes="$(lsblk -bdno SIZE "${DEV}" 2>/dev/null | tr -d '[:space:]' || echo 0)"
disk_sectors="$((disk_bytes / 512))"
last_end="$(sfdisk -d "${DEV}" 2>/dev/null | awk -F'[,= ]+' '/start=/{ s=0; sz=0; for(i=1;i<NF;i++){ if($i=="start") s=$(i+1); if($i=="size") sz=$(i+1) } if(s+sz>m) m=s+sz } END{ print m+0 }')"
free_sectors="$((disk_sectors - last_end - 34))"
if [[ "${last_end}" -eq 0 || "${free_sectors}" -lt 524288 ]]; then
	echo "ERROR: insufficient unallocated free space on ${DEV} (found ${free_sectors} sectors; need at least 256 MiB)." >&2
	exit 1
fi
free_mib="$((free_sectors / 2048))"

echo "Target device: ${DEV} (~${free_mib} MiB unallocated space available)"
lsblk "${DEV}"

if [[ "${ASSUME_YES}" -ne 1 ]]; then
	read -r -p "Create an ext4 LIVE_PERSIST partition in the free space on ${DEV}? Type 'yes' to continue: " confirm
	if [[ "${confirm}" != "yes" ]]; then
		echo "Aborted."
		exit 1
	fi
fi

unmount_dev() {
	while IFS= read -r path; do
		if [[ -n "${path}" ]]; then
			umount "${path}" 2>/dev/null || true
		fi
	done < <(lsblk -nro PATH "${DEV}" | tac)
}

unmount_dev
before_parts="$(lsblk -nro PATH,TYPE "${DEV}" | awk '$2=="part" { print $1 }' | sort)"
sfdisk --relocate gpt-bak-std "${DEV}"
printf 'type=linux\n' | sfdisk --append --no-reread "${DEV}"
partx -u "${DEV}" || partprobe "${DEV}" || true
udevadm settle
unmount_dev
after_parts="$(lsblk -nro PATH,TYPE "${DEV}" | awk '$2=="part" { print $1 }' | sort)"

new_part="$(comm -13 <(printf '%s\n' "${before_parts}") <(printf '%s\n' "${after_parts}") | tail -n 1)"
if [[ -z "${new_part}" || ! -b "${new_part}" ]]; then
	echo "ERROR: could not detect the newly created partition on ${DEV}." >&2
	exit 1
fi

mkfs.ext4 -F -L LIVE_PERSIST "${new_part}"

tmpmnt="$(mktemp -d)"
cleanup() {
	if mountpoint -q "${tmpmnt}"; then
		umount "${tmpmnt}" || true
	fi
	rmdir "${tmpmnt}" || true
}
trap cleanup EXIT

mount "${new_part}" "${tmpmnt}"
mkdir -p "${tmpmnt}/LiveOS/overlayfs" "${tmpmnt}/LiveOS/ovlwork"
sync
umount "${tmpmnt}"

grub_updated=0
efi_part="$(lsblk -nro PATH,FSTYPE "${DEV}" | awk '$2=="vfat" && !found { found=$1 } END { if (found) print found }')"
if [[ -n "${efi_part}" && -b "${efi_part}" ]]; then
	if mount "${efi_part}" "${tmpmnt}" 2>/dev/null; then
		shopt -s nullglob
		for cfg in "${tmpmnt}"/EFI/*/grub.cfg; do
			if grep -q '^set default="0"$' "${cfg}"; then
				sed -i 's/^set default="0"$/set default="1"/' "${cfg}"
				grub_updated=1
			fi
		done
		shopt -u nullglob
		sync
		umount "${tmpmnt}"
	fi
fi

echo ""
echo "Created ext4 LIVE_PERSIST partition on ${new_part} with /LiveOS/overlayfs and /LiveOS/ovlwork."
if ((grub_updated == 1)); then
	echo "Updated UEFI GRUB default to 'Bluefin-WTG Live (Persistent USB)'."
	echo "Next steps:"
	echo "  1. Boot from this USB stick (defaults straight to Persistent USB)."
else
	echo "Next steps:"
	echo "  1. Boot from this USB stick."
	echo "  2. Select 'Bluefin-WTG Live (Persistent USB)' in GRUB."
fi
echo "  Note: 'Install to Hard Drive' remains available; 'bootc upgrade' still requires an installed system."
