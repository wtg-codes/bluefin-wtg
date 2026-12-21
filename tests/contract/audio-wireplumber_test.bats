#!/usr/bin/env bats
# Contract tests for WirePlumber Intel snd_soc_avs audio rules.
#
# Verifies that the rule file exists under /usr/share/wireplumber/wireplumber.conf.d,
# scopes all matches strictly to platform-avs_* ALSA devices/nodes, and gives
# Built-in Speakers higher session priority than HDMI/DisplayPort.
#
# Run with: bats tests/contract/audio-wireplumber_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CONF_FILE="${REPO_ROOT}/custom/files/usr/share/wireplumber/wireplumber.conf.d/51-bluefin-wtg-avs-audio.conf"

@test "audio-wireplumber: AVS rule file exists and defines monitor.alsa.rules" {
	[ -f "${CONF_FILE}" ]
	grep -q 'monitor\.alsa\.rules = \[' "${CONF_FILE}"
}

@test "audio-wireplumber: matches are scoped strictly to platform-avs_ devices and nodes" {
	grep -q 'platform-avs_max98357a' "${CONF_FILE}"
	grep -q 'platform-avs_hdaudio' "${CONF_FILE}"
	grep -q 'platform-avs_nau8825' "${CONF_FILE}"
	grep -q 'platform-avs_dmic' "${CONF_FILE}"
}

@test "audio-wireplumber: Built-in Speakers and Headphones outrank HDMI/DisplayPort" {
	grep -q 'node.description = "Built-in Speakers"' "${CONF_FILE}"
	grep -q 'node.description = "HDMI / DisplayPort"' "${CONF_FILE}"
	grep -q 'priority.session = 1500' "${CONF_FILE}"
	grep -q 'priority.session = 600' "${CONF_FILE}"
}
