#!/usr/bin/env bats
# Contract tests for iso/live/flash-live-usb.sh and iso/live/setup-usb-persistence.sh.
#
# Verifies:
#   1. Both scripts pass bash -n syntax checks.
#   2. Both scripts define unmount_dev() using lsblk -nro PATH "${DEV}" | tac
#      so GNOME udisks2 whole-disk mounts are unmounted alongside partitions.
#   3. setup-usb-persistence.sh uses sfdisk --append --no-reread and passes
#      -F -L LIVE_PERSIST when formatting the new partition.
#
# Run with: bats tests/contract/usb-flash-scripts_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
FLASH_SCRIPT="${REPO_ROOT}/iso/live/flash-live-usb.sh"
PERSIST_SCRIPT="${REPO_ROOT}/iso/live/setup-usb-persistence.sh"

@test "usb-flash-scripts: both scripts are syntactically valid bash" {
	run bash -n "${FLASH_SCRIPT}"
	[ "$status" -eq 0 ]

	run bash -n "${PERSIST_SCRIPT}"
	[ "$status" -eq 0 ]
}

@test "usb-flash-scripts: both scripts unmount whole-disk and partition mounts via tac" {
	run grep -Fq 'lsblk -nro PATH "${DEV}" | tac' "${FLASH_SCRIPT}"
	[ "$status" -eq 0 ]

	run grep -Fq 'lsblk -nro PATH "${DEV}" | tac' "${PERSIST_SCRIPT}"
	[ "$status" -eq 0 ]
}

@test "usb-flash-scripts: setup-usb-persistence.sh uses --no-reread and -F -L LIVE_PERSIST" {
	run grep -Fq 'sfdisk --append --no-reread "${DEV}"' "${PERSIST_SCRIPT}"
	[ "$status" -eq 0 ]

	run grep -Fq -- '-F -L LIVE_PERSIST "${new_part}"' "${PERSIST_SCRIPT}"
	[ "$status" -eq 0 ]
}
