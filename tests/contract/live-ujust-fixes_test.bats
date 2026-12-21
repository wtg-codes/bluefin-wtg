#!/usr/bin/env bats
# Contract tests for follow-up fixes across Live ISO and ujust helpers.
#
# Covers:
#   1. iso/live/build-live.sh strips [/subdir] from findmnt SOURCE before blkid.
#   2. custom/ujust/live-transfer.just derives default dir from LIVE_PERSIST mountpoint.
#   3. custom/ujust/hardware-check.just emits FAIL when LIVE_PERSIST is requested but unmounted.
#   4. custom/ujust/persistence.just uses --no-reread, partx -u, and -F -L LIVE_PERSIST.
#
# Run with: bats tests/contract/live-ujust-fixes_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

@test "build-live.sh: valid bash and strips [/subdir] suffix before blkid" {
	run bash -n "${REPO_ROOT}/iso/live/build-live.sh"
	[ "$status" -eq 0 ]

	run grep -Fq 'persist_src="${persist_src%%\[*}"' "${REPO_ROOT}/iso/live/build-live.sh"
	[ "$status" -eq 0 ]
}

@test "live-transfer.just: derives LIVE_PERSIST mountpoint via findmnt instead of hardcoding" {
	run grep -c 'findmnt -rn -f -S LABEL=LIVE_PERSIST -o TARGET' "${REPO_ROOT}/custom/ujust/live-transfer.just"
	[ "$status" -eq 0 ]
	[ "$output" -ge 2 ]

	run grep -Fq '/run/initramfs/overlayfs/bluefin-wtg-transfer' "${REPO_ROOT}/custom/ujust/live-transfer.just"
	[ "$status" -ne 0 ]
}

@test "hardware-check.just: emits FAIL when LIVE_PERSIST is requested in cmdline but unmounted" {
	run grep -Fq 'add_row "Live Persistence" "FAIL" "requested in cmdline but not mounted; / free: ${root_avail}"' "${REPO_ROOT}/custom/ujust/hardware-check.just"
	[ "$status" -eq 0 ]
}

@test "persistence.just: uses sfdisk --append --no-reread, partx -u, and -F -L LIVE_PERSIST" {
	run grep -Fq 'sfdisk --append --no-reread "${DEV}"' "${REPO_ROOT}/custom/ujust/persistence.just"
	[ "$status" -eq 0 ]

	run grep -Fq 'partx -u "${DEV}"' "${REPO_ROOT}/custom/ujust/persistence.just"
	[ "$status" -eq 0 ]

	run grep -Fq -- '-F -L LIVE_PERSIST "${new_part}"' "${REPO_ROOT}/custom/ujust/persistence.just"
	[ "$status" -eq 0 ]
}
