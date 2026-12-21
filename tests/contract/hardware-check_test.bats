#!/usr/bin/env bats
# Contract tests for custom/ujust/hardware-check.just.
#
# Verifies that installed composefs systems report writable /var free space
# instead of / (which is always 0 on read-only composefs), and that the AMDGPU
# GTT dmesg probe is skipped on non-AMD GPUs.
#
# Run with: bats tests/contract/hardware-check_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
JUST_FILE="${REPO_ROOT}/custom/ujust/hardware-check.just"

@test "hardware-check: recipe runs and exits 0" {
	run just -f "${JUST_FILE}" hardware-check
	[ "$status" -eq 0 ]
	[[ "$output" == *"bluefin-wtg hardware-check summary:"* ]]
}

@test "hardware-check: installed system checks /var free space rather than read-only /" {
	run grep -q 'local storage_path="/var"' "${JUST_FILE}"
	[ "$status" -eq 0 ]

	run just -f "${JUST_FILE}" hardware-check
	[ "$status" -eq 0 ]
	if ! grep -q 'rd\.live\.image' /proc/cmdline 2>/dev/null; then
		[[ "$output" == *"installed system (/var free:"* ]]
	fi
}

@test "hardware-check: skips AMDGPU GTT dmesg check on non-AMD GPUs" {
	local stub_bin
	stub_bin="$(mktemp -d)"
	trap 'rm -rf -- "${stub_bin}"' RETURN

	cat >"${stub_bin}/lspci" <<'EOF'
#!/usr/bin/env bash
echo "00:02.0 VGA compatible controller: Intel Corporation Skylake-U GT2 [HD Graphics 520] (rev 07)"
EOF
	cat >"${stub_bin}/dmesg" <<'EOF'
#!/usr/bin/env bash
echo "dmesg: read kernel buffer failed: Operation not permitted" >&2
exit 1
EOF
	chmod +x "${stub_bin}/lspci" "${stub_bin}/dmesg"

	run env PATH="${stub_bin}:${PATH}" just -f "${JUST_FILE}" hardware-check
	[ "$status" -eq 0 ]
	[[ "$output" == *"Intel Corporation Skylake-U GT2"* ]]
	[[ "$output" != *"GTT: dmesg restricted"* ]]
}
