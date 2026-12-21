#!/usr/bin/env bash

set -euo pipefail

# All-in-one Live USB flasher:
#   1. Accepts a downloaded GitHub Actions .zip OR extracted .iso
#   2. Unzips (if needed) and verifies the matching .sha256 checksum
#   3. Safely checks that the target is a removable/USB whole disk (never /, /boot, /boot/efi)
#   4. Unmounts partitions on the target disk and flashes with dd
#   5. Runs setup-usb-persistence.sh --yes (relocates GPT, creates LIVE_PERSIST, sets GRUB default)

usage() {
	cat <<'EOF'
Usage: sudo ./iso/live/flash-live-usb.sh <live-usb.zip|live.iso> /dev/sdX [options]

Options:
  --no-persist   Flash the ISO only; skip LIVE_PERSIST setup
  --yes          Skip interactive confirmation prompt
  -h, --help     Show this help message

Example:
  sudo ./iso/live/flash-live-usb.sh ~/Downloads/bluefin-wtg-stable-testing-live-usb.zip /dev/sda
EOF
}

SRC=""
DEV=""
DO_PERSIST=1
ASSUME_YES=0

for arg in "$@"; do
	case "${arg}" in
	--no-persist) DO_PERSIST=0 ;;
	--yes) ASSUME_YES=1 ;;
	-h | --help)
		usage
		exit 0
		;;
	-*)
		echo "ERROR: unknown option: ${arg}" >&2
		usage >&2
		exit 1
		;;
	*)
		if [[ -z "${SRC}" ]]; then
			SRC="${arg}"
		elif [[ -z "${DEV}" ]]; then
			DEV="${arg}"
		else
			echo "ERROR: unexpected extra argument: ${arg}" >&2
			usage >&2
			exit 1
		fi
		;;
	esac
done

if [[ -z "${SRC}" || -z "${DEV}" ]]; then
	usage >&2
	exit 1
fi

if [[ "${EUID}" -ne 0 ]]; then
	echo "ERROR: run this script as root (sudo)." >&2
	exit 1
fi

if [[ ! -f "${SRC}" ]]; then
	echo "ERROR: source file not found: ${SRC}" >&2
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

for mnt in / /boot /boot/efi; do
	mnt_src="$(findmnt -n -o SOURCE "${mnt}" 2>/dev/null || true)"
	if [[ -z "${mnt_src}" ]]; then
		continue
	fi
	while IFS= read -r child; do
		if [[ "${mnt_src}" == "${child}" || "${mnt_src}" == "${child}["* ]]; then
			echo "ERROR: refusing ${DEV}; ${child} backs mounted system path ${mnt}." >&2
			exit 1
		fi
	done < <(lsblk -nro PATH "${DEV}")
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERSIST_SCRIPT="${SCRIPT_DIR}/setup-usb-persistence.sh"
if ((DO_PERSIST == 1)) && [[ ! -x "${PERSIST_SCRIPT}" ]]; then
	echo "ERROR: persistence helper not found or not executable: ${PERSIST_SCRIPT}" >&2
	exit 1
fi

TMP_DIR=""
cleanup_tmp() {
	if [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]]; then
		find "${TMP_DIR}" -depth -delete 2>/dev/null || true
	fi
}
trap cleanup_tmp EXIT

ISO_PATH="${SRC}"
if [[ "${SRC,,}" == *.zip ]]; then
	if ! command -v unzip >/dev/null 2>&1; then
		echo "ERROR: unzip is required to extract ${SRC}." >&2
		exit 1
	fi
	TMP_DIR="$(mktemp -d)"
	echo "Extracting ${SRC}..."
	unzip -q "${SRC}" -d "${TMP_DIR}"
	ISO_PATH="$(find "${TMP_DIR}" -maxdepth 2 -type f -name '*.iso' | head -n 1 || true)"
	if [[ -z "${ISO_PATH}" || ! -f "${ISO_PATH}" ]]; then
		echo "ERROR: no .iso file found inside ${SRC}." >&2
		exit 1
	fi
fi

ISO_DIR="$(cd "$(dirname "${ISO_PATH}")" && pwd)"
ISO_FILE="$(basename "${ISO_PATH}")"
if [[ -f "${ISO_DIR}/${ISO_FILE}.sha256" ]]; then
	echo "Verifying SHA-256 checksum (${ISO_FILE}.sha256)..."
	(cd "${ISO_DIR}" && sha256sum -c "${ISO_FILE}.sha256")
else
	echo "Warning: ${ISO_FILE}.sha256 not found; skipping checksum verification."
fi

echo ""
echo "Source ISO: ${ISO_PATH}"
ls -lh "${ISO_PATH}"
echo ""
echo "Target USB device: ${DEV} (ALL DATA ON ${DEV} WILL BE ERASED)"
lsblk "${DEV}"
echo ""

if ((ASSUME_YES != 1)); then
	read -r -p "Type 'yes' to ERASE ${DEV} and flash ${ISO_FILE}: " confirm
	if [[ "${confirm}" != "yes" ]]; then
		echo "Aborted."
		exit 1
	fi
fi

echo "Unmounting any mounted partitions and whole disk on ${DEV}..."
while IFS= read -r target; do
	if [[ -n "${target}" ]]; then
		umount "${target}" 2>/dev/null || true
	fi
done < <(lsblk -nro PATH "${DEV}" | tac)

echo "Wiping old partition and filesystem signatures on ${DEV}..."
while IFS= read -r part; do
	if [[ -n "${part}" ]]; then
		wipefs -a "${part}" >/dev/null 2>&1 || true
	fi
done < <(lsblk -nro PATH,TYPE "${DEV}" | awk '$2=="part" { print $1 }')
wipefs -a "${DEV}" >/dev/null 2>&1 || true

echo "Flashing ${ISO_FILE} to ${DEV}..."
dd if="${ISO_PATH}" of="${DEV}" bs=4M status=progress oflag=sync
sync
blockdev --rereadpt "${DEV}" 2>/dev/null || partprobe "${DEV}" 2>/dev/null || partx -u "${DEV}" 2>/dev/null || true
udevadm trigger --subsystem-match=block --sysname-match="$(basename "${DEV}")*" 2>/dev/null || true
udevadm settle
if ((DO_PERSIST == 1)); then
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		if grep -Fxq "Bluefin-WTG-Live" <<<"$(lsblk -nro LABEL "${DEV}" 2>/dev/null || true)"; then
			break
		fi
		sleep 0.5
		udevadm trigger --subsystem-match=block --sysname-match="$(basename "${DEV}")*" 2>/dev/null || true
		udevadm settle
	done
fi

if ((DO_PERSIST == 1)); then
	while IFS= read -r target; do
		if [[ -n "${target}" ]]; then
			umount "${target}" 2>/dev/null || true
		fi
	done < <(lsblk -nro PATH "${DEV}" | tac)
	echo ""
	echo "Setting up LIVE_PERSIST and UEFI GRUB default..."
	"${PERSIST_SCRIPT}" "${DEV}" --yes
fi

echo ""
echo "Done! Safely unplug ${DEV} and boot from it."
if ((DO_PERSIST == 1)); then
	echo "UEFI GRUB is configured to default straight to 'Bluefin-WTG Live (Persistent USB)'."
fi
