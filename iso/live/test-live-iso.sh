#!/usr/bin/env bash

set -euo pipefail

# Download the latest verified Live ISO into output/live-usb/ (cleaning older
# ISOs), update the stable current-live.iso symlink, and boot it either via:
#   - podman (default): 100% automated KVM-in-Podman with auto-seeded LIVE_PERSIST
#   - boxes:            GNOME Boxes with full SPICE controls and PipeWire audio

REPO="wtg-codes/bluefin-wtg"
WORKFLOW="build-live-iso.yml"
TAG="stable-testing"
RUN_ID=""
MODE="podman"
OPEN_VM=1
FRESH_PERSIST=0
RAM_SIZE="6G"
CPU_CORES="4"
PERSIST_SIZE="20G"
VM_NAME="bluefin-live-vm"
QEMU_IMAGE="ghcr.io/qemus/qemu:7.50"

usage() {
	cat <<'EOF'
Usage: ./iso/live/test-live-iso.sh [options]

Options:
  --mode <podman|boxes>  VM runner mode (default: podman)
  --tag <tag>            Image tag artifact to download (default: stable-testing)
  --run-id <id>          Specific GitHub Actions run ID (default: latest green run)
  --fresh-persist        Recreate output/live-usb/persist.img from scratch (podman mode)
  --ram <size>           VM memory for podman mode (default: 6G)
  --cpus <n>             VM vCPUs for podman mode (default: 4)
  --no-open              Download and verify only; do not launch a VM
  -h, --help             Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
	case "$1" in
	--mode)
		[[ $# -ge 2 ]] || {
			echo "ERROR: --mode requires podman or boxes." >&2
			exit 1
		}
		MODE="$2"
		shift 2
		;;
	--tag)
		[[ $# -ge 2 ]] || {
			echo "ERROR: --tag requires a value." >&2
			exit 1
		}
		TAG="$2"
		shift 2
		;;
	--run-id)
		[[ $# -ge 2 ]] || {
			echo "ERROR: --run-id requires a value." >&2
			exit 1
		}
		RUN_ID="$2"
		shift 2
		;;
	--fresh-persist)
		FRESH_PERSIST=1
		shift
		;;
	--ram)
		[[ $# -ge 2 ]] || {
			echo "ERROR: --ram requires a value." >&2
			exit 1
		}
		RAM_SIZE="$2"
		shift 2
		;;
	--cpus)
		[[ $# -ge 2 ]] || {
			echo "ERROR: --cpus requires a value." >&2
			exit 1
		}
		CPU_CORES="$2"
		shift 2
		;;
	--no-open)
		OPEN_VM=0
		shift
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		echo "ERROR: unknown argument: $1" >&2
		usage >&2
		exit 1
		;;
	esac
done

case "${MODE}" in
podman | boxes) ;;
*)
	echo "ERROR: invalid --mode '${MODE}' (expected podman or boxes)." >&2
	exit 1
	;;
esac

for cmd in gh sha256sum find; do
	if ! command -v "${cmd}" >/dev/null 2>&1; then
		echo "ERROR: required command not found: ${cmd}" >&2
		exit 1
	fi
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(git -C "${SCRIPT_DIR}" rev-parse --show-toplevel 2>/dev/null || (cd "${SCRIPT_DIR}/../.." && pwd))"
OUT_DIR="${REPO_ROOT}/output/live-usb"
ARTIFACT="bluefin-wtg-${TAG}-live-usb"
ISO_NAME="bluefin-wtg-${TAG}-live.iso"
SHA_NAME="${ISO_NAME}.sha256"
PERSIST_IMG="${OUT_DIR}/persist.img"

if [[ -z "${RUN_ID}" ]]; then
	RUN_ID="$(gh run list -R "${REPO}" --workflow "${WORKFLOW}" --status success --limit 1 --json databaseId --jq '.[0].databaseId // empty')"
	if [[ -z "${RUN_ID}" ]]; then
		echo "ERROR: could not find a successful ${WORKFLOW} run in ${REPO}." >&2
		exit 1
	fi
fi

mkdir -p "${OUT_DIR}"

echo "Cleaning old Live ISO files in ${OUT_DIR}..."
find "${OUT_DIR}" -maxdepth 1 -type f \( -name '*.iso' -o -name '*.sha256' -o -name '*.zip' \) -delete

echo "Downloading artifact ${ARTIFACT} from run ${RUN_ID}..."
gh run download "${RUN_ID}" -R "${REPO}" -n "${ARTIFACT}" -D "${OUT_DIR}"

if [[ ! -f "${OUT_DIR}/${ISO_NAME}" || ! -f "${OUT_DIR}/${SHA_NAME}" ]]; then
	echo "ERROR: expected ${ISO_NAME} and ${SHA_NAME} in ${OUT_DIR}." >&2
	ls -lh "${OUT_DIR}" >&2
	exit 1
fi

echo "Verifying SHA-256 checksum..."
(cd "${OUT_DIR}" && sha256sum -c "${SHA_NAME}")

ln -sfn "${ISO_NAME}" "${OUT_DIR}/current-live.iso"

echo ""
echo "Ready: ${OUT_DIR}/current-live.iso -> ${ISO_NAME}"
ls -lh "${OUT_DIR}/${ISO_NAME}"

if ((OPEN_VM == 0)); then
	exit 0
fi

seed_persist_img() {
	local mkfs_bin
	mkfs_bin="$(command -v mkfs.ext4 || true)"
	if [[ -z "${mkfs_bin}" && -x /usr/sbin/mkfs.ext4 ]]; then
		mkfs_bin="/usr/sbin/mkfs.ext4"
	fi
	if [[ -z "${mkfs_bin}" ]]; then
		echo "ERROR: mkfs.ext4 not found; install e2fsprogs to create persist.img." >&2
		exit 1
	fi

	local seed_dir rc=0
	seed_dir="$(mktemp -d)"

	mkdir -p "${seed_dir}/LiveOS/overlayfs" "${seed_dir}/LiveOS/ovlwork"
	truncate -s "${PERSIST_SIZE}" "${PERSIST_IMG}"
	"${mkfs_bin}" -F -L LIVE_PERSIST -d "${seed_dir}" "${PERSIST_IMG}" >/dev/null || rc=$?
	find "${seed_dir}" -depth -delete 2>/dev/null || true
	return "${rc}"
}

if [[ "${MODE}" == "podman" ]]; then
	if ! command -v podman >/dev/null 2>&1; then
		echo "ERROR: podman not found. Use --mode boxes instead." >&2
		exit 1
	fi

	if ((FRESH_PERSIST == 1)) && [[ -f "${PERSIST_IMG}" ]]; then
		echo "Recreating ${PERSIST_IMG} (${PERSIST_SIZE} sparse ext4 LIVE_PERSIST)..."
		rm -f "${PERSIST_IMG}"
	fi
	if [[ ! -f "${PERSIST_IMG}" ]]; then
		echo "Seeding ${PERSIST_IMG} (${PERSIST_SIZE} sparse ext4 LIVE_PERSIST)..."
		seed_persist_img
	else
		echo "Reusing existing persistent disk: ${PERSIST_IMG}"
	fi

	podman rm -f "${VM_NAME}" >/dev/null 2>&1 || true

	echo "Starting ${VM_NAME} (KVM-in-Podman, ${RAM_SIZE} RAM, ${CPU_CORES} vCPUs)..."
	podman run -d --name "${VM_NAME}" \
		--device=/dev/kvm \
		--security-opt label=disable \
		-p 127.0.0.1:8006:8006 \
		-e "RAM_SIZE=${RAM_SIZE}" \
		-e "CPU_CORES=${CPU_CORES}" \
		-e "BOOT_MODE=uefi" \
		-v "${OUT_DIR}/${ISO_NAME}:/boot.iso:rw" \
		-v "${PERSIST_IMG}:/persist.img:rw" \
		-e "ARGUMENTS=-drive file=/persist.img,format=raw,if=virtio" \
		"${QEMU_IMAGE}" >/dev/null

	echo ""
	echo "VM running at: http://127.0.0.1:8006"
	echo "Select 'Bluefin-WTG Live (Persistent USB)' in GRUB to mount persist.img."
	echo "Stop when done: podman stop ${VM_NAME}"
	exit 0
fi

echo ""
echo "One-time GNOME Boxes persistence tip (inside the Boxes VM terminal):"
echo "  sudo mkfs.ext4 -L LIVE_PERSIST /dev/vda && sudo mount /dev/vda /mnt && sudo mkdir -p /mnt/LiveOS/overlayfs /mnt/LiveOS/ovlwork && sudo umount /mnt"
echo "Then reboot the VM and choose 'Bluefin-WTG Live (Persistent USB)' in GRUB."
echo "Re-running this script swaps current-live.iso in place so your Boxes disk keeps persisting."

if command -v flatpak >/dev/null 2>&1 && flatpak info org.gnome.Boxes >/dev/null 2>&1; then
	echo ""
	echo "Launching GNOME Boxes with ${OUT_DIR}/current-live.iso..."
	exec flatpak run org.gnome.Boxes "${OUT_DIR}/current-live.iso"
else
	echo ""
	echo "GNOME Boxes Flatpak not detected. Open this ISO manually:"
	echo "  ${OUT_DIR}/current-live.iso"
fi
