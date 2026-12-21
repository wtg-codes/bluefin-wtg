#!/usr/bin/env bash
set -euo pipefail

# Automatically enable GNOME's built-in `chromebook` XKB model (top-row media,
# brightness, navigation, and Right-Alt Delete/Home/End/PgUp/PgDn overlays) plus
# F5 Overview on detected Chromebooks. Leaves all non-Chromebook hardware
# (including Framework laptops, which also carry a ChromeOS EC) untouched.

LIBSETUP="${LIBSETUP:-/usr/lib/ublue/setup-services/libsetup.sh}"
DMI_DIR="${DMI_DIR:-/sys/devices/virtual/dmi/id}"

# shellcheck disable=SC1090
source "${LIBSETUP}"

version-script-check chromebook-keys user 1 || exit 0

read_dmi() {
	local file="${DMI_DIR}/$1"
	if [[ -r "${file}" ]]; then
		tr -d '\r\n' <"${file}" 2>/dev/null || true
	fi
}

is_chromebook() {
	local chassis_vendor sys_vendor chassis_type bios_vendor bios_version product_family
	chassis_vendor="$(read_dmi chassis_vendor)"
	sys_vendor="$(read_dmi sys_vendor)"
	chassis_type="$(read_dmi chassis_type)"
	bios_vendor="$(read_dmi bios_vendor)"
	bios_version="$(read_dmi bios_version)"
	product_family="$(read_dmi product_family)"

	# Explicitly exclude Framework hardware (which also uses cros_ec).
	case "${chassis_vendor}:${sys_vendor}" in
		*Framework*) return 1 ;;
		*) ;;
	esac

	# Require a portable/laptop/convertible/tablet chassis (8,9,10,11,14,30,31,32).
	case "${chassis_type}" in
		8 | 9 | 10 | 11 | 14 | 30 | 31 | 32) ;;
		*) return 1 ;;
	esac

	# Match unambiguous Chromebook firmware/DMI markers.
	case "${bios_version}" in
		*MrChromebox* | Google_*) return 0 ;;
		*) ;;
	esac
	case "${product_family}" in
		Google_*) return 0 ;;
		*) ;;
	esac
	if [[ "${bios_vendor}" == "coreboot" && "${sys_vendor}" == "Google" ]]; then
		return 0
	fi

	return 1
}

if is_chromebook && command -v gsettings >/dev/null 2>&1; then
	current_model="$(gsettings get org.gnome.desktop.input-sources xkb-model 2>/dev/null || true)"
	case "${current_model}" in
		"" | "''" | "'pc105'" | "'pc105+inet'")
			echo "Detected Chromebook hardware: enabling xkb-model 'chromebook'"
			gsettings set org.gnome.desktop.input-sources xkb-model 'chromebook'
			;;
		*)
			echo "Chromebook detected, keeping user xkb-model ${current_model}"
			;;
	esac

	current_overview="$(gsettings get org.gnome.shell.keybindings toggle-overview 2>/dev/null || true)"
	if [[ "${current_overview}" == "@as []" || -z "${current_overview}" ]]; then
		echo "Detected Chromebook hardware: binding F5 to GNOME Activities Overview"
		gsettings set org.gnome.shell.keybindings toggle-overview "['F5']"
	fi
fi

version-script-commit chromebook-keys user 1
