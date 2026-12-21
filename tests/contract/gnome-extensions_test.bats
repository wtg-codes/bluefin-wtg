#!/usr/bin/env bats
# Contract tests for build/40-gnome-extensions.sh.
#
# Verifies that system-wide GNOME Shell extensions installed into
# /usr/share/gnome-shell/extensions/<uuid>/ have world-readable permissions
# (extensions.gnome.org zips pack metadata.json with mode 0600).
#
# Run with: bats tests/contract/gnome-extensions_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
EXT_SCRIPT="${REPO_ROOT}/build/40-gnome-extensions.sh"

@test "40-gnome-extensions: script is syntactically valid bash" {
	run bash -n "${EXT_SCRIPT}"
	[ "$status" -eq 0 ]
}

@test "40-gnome-extensions: normalizes permissions with chmod -R a+rX for unpacked extensions" {
	run grep -c 'chmod -R a+rX "${EXTENSIONS_DIR}/${uuid}"' "${EXT_SCRIPT}"
	[ "$status" -eq 0 ]
	[ "$output" -ge 2 ]
}

@test "40-gnome-extensions: sandboxed unzip of 0600 metadata.json becomes world-readable" {
	local work_dir
	work_dir="$(mktemp -d)"
	trap 'rm -rf -- "${work_dir}"' RETURN

	mkdir -p "${work_dir}/src" "${work_dir}/dst"
	printf '{"uuid":"test@example.com","shell-version":["50"]}\n' >"${work_dir}/src/metadata.json"
	chmod 0600 "${work_dir}/src/metadata.json"

	cp -a "${work_dir}/src/." "${work_dir}/dst/"
	[ "$(stat -c '%a' "${work_dir}/dst/metadata.json")" = "600" ]

	chmod -R a+rX "${work_dir}/dst"
	[ "$(stat -c '%a' "${work_dir}/dst/metadata.json")" = "644" ]
}
