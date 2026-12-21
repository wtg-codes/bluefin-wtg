#!/usr/bin/env bats
# Contract tests for the automatic Chromebook keyboard user-setup hook.
#
# Verifies that Chromebook hardware gets xkb-model='chromebook' + F5 Overview,
# while Framework laptops/desktops and generic PCs/VMs stay untouched, and
# existing user xkb-model customizations are preserved.
#
# Run with: bats tests/contract/chromebook-keys_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
HOOK_SRC="${REPO_ROOT}/custom/files/usr/share/ublue-os/user-setup.hooks.d/50-bluefin-wtg-chromebook-keys.sh"

setup() {
	TEST_ROOT="${BATS_TEST_TMPDIR:-${BATS_TMPDIR}}/chromebook-keys.${BATS_TEST_NUMBER:-0}.$$"
	STUB_BIN="${TEST_ROOT}/stub-bin"
	DMI_DIR="${TEST_ROOT}/dmi"
	LIBSETUP="${TEST_ROOT}/libsetup.sh"
	GSETTINGS_LOG="${TEST_ROOT}/gsettings.log"
	COMMIT_LOG="${TEST_ROOT}/commit.log"

	mkdir -p "${STUB_BIN}" "${DMI_DIR}"

	cat >"${LIBSETUP}" <<'EOF'
version-script-check() { return 0; }
version-script-commit() { printf '%s\n' "$*" >> "${COMMIT_LOG}"; }
EOF

	cat >"${STUB_BIN}/gsettings" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "get" ]]; then
	case "$2 $3" in
		"org.gnome.desktop.input-sources xkb-model")
			printf '%s\n' "${MOCK_XKB_MODEL:-'pc105+inet'}"
			;;
		"org.gnome.shell.keybindings toggle-overview")
			printf '%s\n' "${MOCK_OVERVIEW:-@as []}"
			;;
	esac
	exit 0
fi
printf '%s\n' "$*" >> "${GSETTINGS_LOG}"
exit 0
EOF
	chmod +x "${STUB_BIN}/gsettings"

	export PATH="${STUB_BIN}:${PATH}"
	export DMI_DIR LIBSETUP GSETTINGS_LOG COMMIT_LOG
}

teardown() {
	rm -rf "${TEST_ROOT}"
}

@test "chromebook-keys: hook is executable and valid bash" {
	[ -x "${HOOK_SRC}" ]
	run bash -n "${HOOK_SRC}"
	[ "$status" -eq 0 ]
}

@test "chromebook-keys: configures chromebook XKB model and F5 overview on Google Sentry" {
	printf 'coreboot\n' >"${DMI_DIR}/bios_vendor"
	printf 'MrChromebox-4.14\n' >"${DMI_DIR}/bios_version"
	printf 'Google\n' >"${DMI_DIR}/sys_vendor"
	printf 'Google\n' >"${DMI_DIR}/chassis_vendor"
	printf 'Google_Glados\n' >"${DMI_DIR}/product_family"
	printf '9\n' >"${DMI_DIR}/chassis_type"

	run bash "${HOOK_SRC}"
	[ "$status" -eq 0 ]
	grep -qx "set org.gnome.desktop.input-sources xkb-model chromebook" "${GSETTINGS_LOG}"
	grep -qx "set org.gnome.shell.keybindings toggle-overview \['F5'\]" "${GSETTINGS_LOG}"
	grep -qx "chromebook-keys user 1" "${COMMIT_LOG}"
}

@test "chromebook-keys: leaves Framework Laptop 13 untouched" {
	printf 'INSYDE Corp.\n' >"${DMI_DIR}/bios_vendor"
	printf '03.05\n' >"${DMI_DIR}/bios_version"
	printf 'Framework\n' >"${DMI_DIR}/sys_vendor"
	printf 'Framework\n' >"${DMI_DIR}/chassis_vendor"
	printf 'Laptop 13\n' >"${DMI_DIR}/product_family"
	printf '10\n' >"${DMI_DIR}/chassis_type"

	run bash "${HOOK_SRC}"
	[ "$status" -eq 0 ]
	[ ! -e "${GSETTINGS_LOG}" ]
	grep -qx "chromebook-keys user 1" "${COMMIT_LOG}"
}

@test "chromebook-keys: leaves generic PC / VM untouched" {
	printf 'SeaBIOS\n' >"${DMI_DIR}/bios_vendor"
	printf '1.16.0\n' >"${DMI_DIR}/bios_version"
	printf 'QEMU\n' >"${DMI_DIR}/sys_vendor"
	printf 'QEMU\n' >"${DMI_DIR}/chassis_vendor"
	printf '1\n' >"${DMI_DIR}/chassis_type"

	run bash "${HOOK_SRC}"
	[ "$status" -eq 0 ]
	[ ! -e "${GSETTINGS_LOG}" ]
}

@test "chromebook-keys: preserves user-customized xkb-model on a Chromebook" {
	printf 'MrChromebox-4.14\n' >"${DMI_DIR}/bios_version"
	printf 'Google\n' >"${DMI_DIR}/sys_vendor"
	printf '9\n' >"${DMI_DIR}/chassis_type"

	MOCK_XKB_MODEL="'apple'" MOCK_OVERVIEW="['<Super>s']" run bash "${HOOK_SRC}"
	[ "$status" -eq 0 ]
	[ ! -e "${GSETTINGS_LOG}" ]
}
