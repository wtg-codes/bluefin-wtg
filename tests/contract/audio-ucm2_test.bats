#!/usr/bin/env bats
# Contract tests for Skylake AVS ALSA UCM2 symlinks under custom/files/.
#
# Verifies that the Google-Sentry-1.0 UCM2 conf.d symlinks exist and point to
# the expected relative Intel AVS UCM2 targets shipped by alsa-ucm.
#
# Run with: bats tests/contract/audio-ucm2_test.bats

SCRIPT_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
UCM_CONF_DIR="${REPO_ROOT}/custom/files/usr/share/alsa/ucm2/conf.d"

@test "audio-ucm2: Google-Sentry-1.0 symlinks exist and point to expected Intel AVS targets" {
	[ -L "${UCM_CONF_DIR}/avs_dmic/Google-Sentry-1.0.conf" ]
	[ "$(readlink "${UCM_CONF_DIR}/avs_dmic/Google-Sentry-1.0.conf")" = "../../Intel/avs/avs_dmic/DMIC-2ch.conf" ]

	[ -L "${UCM_CONF_DIR}/avs_max98357a/Google-Sentry-1.0.conf" ]
	[ "$(readlink "${UCM_CONF_DIR}/avs_max98357a/Google-Sentry-1.0.conf")" = "../../Intel/avs/avs_max98357a/avs_max98357a.conf" ]

	[ -L "${UCM_CONF_DIR}/avs_nau8825/Google-Sentry-1.0.conf" ]
	[ "$(readlink "${UCM_CONF_DIR}/avs_nau8825/Google-Sentry-1.0.conf")" = "../../Intel/avs/avs_nau8825/Google-Cave-1.0.conf" ]
}
