# vim: set ft=make :
#######################
### hardware-check.just
#######################
## Read-only hardware and Live USB diagnostics.
##
## Prints a PASS / WARN / FAIL table for common desktop, laptop, and Live USB
## subsystems. Always exits 0 so missing optional hardware (such as an NPU or
## camera on a desktop or VM) never breaks automation.

# Run read-only hardware diagnostics (Wi-Fi, Ethernet, BT, audio, GPU, NPU, camera, power, live persistence)
[group('Hardware')]
hardware-check:
    #!/usr/bin/env bash
    set -euo pipefail

    ROWS=()
    PASS_COUNT=0
    WARN_COUNT=0
    FAIL_COUNT=0

    add_row() {
        local check="$1"
        local status="$2"
        local details="$3"
        details="${details//$'\n'/; }"
        details="${details//$'\t'/ }"
        ROWS+=("${check}"$'\t'"${status}"$'\t'"${details}")
        case "${status}" in
            PASS) PASS_COUNT=$((PASS_COUNT + 1)) ;;
            WARN) WARN_COUNT=$((WARN_COUNT + 1)) ;;
            FAIL) FAIL_COUNT=$((FAIL_COUNT + 1)) ;;
            *) ;;
        esac
    }

    join_pipe() {
        local first=1
        local item out=""
        for item in "$@"; do
            if ((first == 1)); then
                out="${item}"
                first=0
            else
                out="${out} | ${item}"
            fi
        done
        printf '%s' "${out}"
    }

    # --- Wi-Fi ---
    wifi_check() {
        local out=""
        if command -v nmcli >/dev/null 2>&1; then
            out="$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null || true)"
            local wifi_lines=""
            wifi_lines="$(awk -F: '$2 == "wifi" {print $1 " (" $3 ")"}' <<<"${out}")"
            if [[ -n "${wifi_lines}" ]]; then
                if grep -q '(connected' <<<"${wifi_lines}"; then
                    add_row "Wi-Fi" "PASS" "${wifi_lines}"
                else
                    add_row "Wi-Fi" "WARN" "${wifi_lines}"
                fi
                return
            fi
        fi
        local wdevs=()
        local wpath
        for wpath in /sys/class/net/*/wireless; do
            if [[ -d "${wpath}" ]]; then
                wdevs+=("$(basename "$(dirname "${wpath}")")")
            fi
        done
        if ((${#wdevs[@]} > 0)); then
            add_row "Wi-Fi" "WARN" "detected: ${wdevs[*]} (nmcli unavailable or not connected)"
        else
            add_row "Wi-Fi" "WARN" "no wireless interface detected"
        fi
    }

    # --- Ethernet ---
    eth_check() {
        local out=""
        if command -v nmcli >/dev/null 2>&1; then
            out="$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null || true)"
            local eth_lines=""
            eth_lines="$(awk -F: '$2 == "ethernet" {print $1 " (" $3 ")"}' <<<"${out}")"
            if [[ -n "${eth_lines}" ]]; then
                if grep -q '(connected' <<<"${eth_lines}"; then
                    add_row "Ethernet" "PASS" "${eth_lines}"
                else
                    add_row "Ethernet" "WARN" "${eth_lines}"
                fi
                return
            fi
        fi
        local edevs=()
        local npath name state
        for npath in /sys/class/net/*; do
            [[ -d "${npath}" ]] || continue
            name="$(basename "${npath}")"
            case "${name}" in
                lo|veth*|podman*|docker*|br-*|virbr*|tailscale*|tun*|tap*) continue ;;
                *) ;;
            esac
            [[ -d "${npath}/wireless" ]] && continue
            state="$(cat "${npath}/operstate" 2>/dev/null || echo "unknown")"
            edevs+=("${name} (${state})")
        done
        if ((${#edevs[@]} > 0)); then
            if grep -q '(up)' <<<"${edevs[*]}"; then
                add_row "Ethernet" "PASS" "${edevs[*]}"
            else
                add_row "Ethernet" "WARN" "${edevs[*]}"
            fi
        else
            add_row "Ethernet" "WARN" "no wired interface detected"
        fi
    }

    # --- Bluetooth ---
    bt_check() {
        local rf=""
        if command -v rfkill >/dev/null 2>&1; then
            rf="$(rfkill list bluetooth 2>/dev/null || true)"
        fi
        if command -v bluetoothctl >/dev/null 2>&1; then
            local bt=""
            if command -v timeout >/dev/null 2>&1; then
                bt="$(timeout 3 bluetoothctl show 2>/dev/null || true)"
            else
                bt="$(bluetoothctl show 2>/dev/null || true)"
            fi
            if grep -q 'Powered: yes' <<<"${bt}"; then
                add_row "Bluetooth" "PASS" "controller powered on"
                return
            elif grep -q 'Controller ' <<<"${bt}"; then
                add_row "Bluetooth" "WARN" "controller present (powered off)"
                return
            fi
        fi
        if [[ -n "${rf}" ]]; then
            if grep -q 'Soft blocked: yes' <<<"${rf}" || grep -q 'Hard blocked: yes' <<<"${rf}"; then
                add_row "Bluetooth" "WARN" "adapter present (rfkill blocked)"
            else
                add_row "Bluetooth" "PASS" "adapter unblocked (bluetoothctl unavailable)"
            fi
        else
            add_row "Bluetooth" "WARN" "no Bluetooth adapter detected"
        fi
    }

    # --- Audio / Mic ---
    audio_check() {
        if command -v wpctl >/dev/null 2>&1; then
            local wp=""
            wp="$(wpctl status 2>/dev/null || true)"
            if [[ -n "${wp}" ]] && grep -q 'Sinks:' <<<"${wp}"; then
                local sinks sources
                sinks="$(awk '/Sinks:/{f=1;next} /Sources:|Filters:|Streams:|Settings:|Video/{f=0} f && /\./{c++} END{print c+0}' <<<"${wp}")"
                sources="$(awk '/Sources:/{f=1;next} /Filters:|Streams:|Settings:|Video|Sinks:/{f=0} f && /\./{c++} END{print c+0}' <<<"${wp}")"
                if ((sinks > 0)); then
                    add_row "Audio / Mic" "PASS" "PipeWire active (${sinks} sink(s), ${sources} source(s))"
                else
                    add_row "Audio / Mic" "WARN" "PipeWire running (0 sinks, ${sources} source(s))"
                fi
                return
            fi
        fi
        if command -v pactl >/dev/null 2>&1; then
            local pa=""
            pa="$(pactl info 2>/dev/null || true)"
            local server=""
            server="$(awk -F': ' '/^Server Name:/{print $2; exit}' <<<"${pa}")"
            if [[ -n "${server}" ]]; then
                add_row "Audio / Mic" "PASS" "${server}"
                return
            fi
        fi
        add_row "Audio / Mic" "WARN" "PipeWire/PulseAudio not reachable"
    }

    # --- GPU / GTT / Vulkan ---
    gpu_check() {
        local parts=()
        local gpu_status="WARN"
        local has_amd_gpu=0
        if command -v lspci >/dev/null 2>&1; then
            local gpus=""
            gpus="$(lspci 2>/dev/null | awk '/VGA compatible controller|Display controller|3D controller/{sub(/^[^ ]+ [^:]+: /, ""); print}' || true)"
            if [[ -n "${gpus}" ]]; then
                parts+=("${gpus}")
                gpu_status="PASS"
                if grep -qiE '(^|[^[:alnum:]])(AMD|ATI)([^[:alnum:]]|$)|Advanced Micro Devices|Radeon' <<<"${gpus}"; then
                    has_amd_gpu=1
                fi
            else
                parts+=("no PCI GPU found")
            fi
        else
            parts+=("lspci unavailable")
        fi

        if ((has_amd_gpu == 1)) && command -v dmesg >/dev/null 2>&1; then
            local dm=""
            if dm="$(dmesg 2>/dev/null)"; then
                local gtt=""
                gtt="$(grep 'GTT memory ready' <<<"${dm}" | tail -n 1 || true)"
                if [[ -n "${gtt}" ]]; then
                    parts+=("${gtt##*amdgpu: }")
                fi
            else
                parts+=("GTT: dmesg restricted")
            fi
        fi

        if command -v vulkaninfo >/dev/null 2>&1; then
            local vk=""
            vk="$(vulkaninfo --summary 2>/dev/null | awk -F'= ' '/deviceName/{print $2; exit}' || true)"
            if [[ -n "${vk}" ]]; then
                parts+=("Vulkan: ${vk}")
            else
                parts+=("Vulkan: no device reported")
            fi
        else
            parts+=("vulkaninfo not installed")
        fi

        local joined=""
        joined="$(join_pipe "${parts[@]}")"
        add_row "GPU / GTT / Vulkan" "${gpu_status}" "${joined}"
    }

    # --- NPU ---
    npu_check() {
        if [[ -e /dev/accel/accel0 ]]; then
            add_row "NPU" "PASS" "/dev/accel/accel0 present"
        else
            add_row "NPU" "WARN" "/dev/accel/accel0 not present (expected on non-NPU hosts/VMs)"
        fi
    }

    # --- Camera ---
    camera_check() {
        local cams=()
        local dev
        for dev in /dev/video*; do
            if [[ -e "${dev}" ]]; then
                cams+=("${dev}")
            fi
        done
        if ((${#cams[@]} > 0)); then
            add_row "Camera" "PASS" "${#cams[@]} device(s): ${cams[*]}"
        else
            add_row "Camera" "WARN" "no /dev/video* device detected"
        fi
    }

    # --- Power / Sleep ---
    power_check() {
        local parts=()
        local pstatus="PASS"
        if [[ -r /sys/power/mem_sleep ]]; then
            local ms=""
            ms="$(cat /sys/power/mem_sleep 2>/dev/null || true)"
            parts+=("mem_sleep: ${ms}")
        else
            parts+=("mem_sleep unreadable")
            pstatus="WARN"
        fi

        local bats=()
        local bpath bname cap bstat
        for bpath in /sys/class/power_supply/BAT*; do
            if [[ -d "${bpath}" ]]; then
                bname="$(basename "${bpath}")"
                cap="$(cat "${bpath}/capacity" 2>/dev/null || echo "?")"
                bstat="$(cat "${bpath}/status" 2>/dev/null || echo "unknown")"
                bats+=("${bname}: ${cap}% (${bstat})")
            fi
        done
        if ((${#bats[@]} > 0)); then
            parts+=("${bats[*]}")
        else
            parts+=("AC / no battery")
        fi

        local joined=""
        joined="$(join_pipe "${parts[@]}")"
        add_row "Power / Sleep" "${pstatus}" "${joined}"
    }

    # --- Live Persistence ---
    live_check() {
        local cmdline=""
        cmdline="$(cat /proc/cmdline 2>/dev/null || true)"
        local root_avail=""
        root_avail="$(df -h --output=avail / 2>/dev/null | awk 'NR==2 {gsub(/^[ \t]+|[ \t]+$/, ""); print}' || echo "?")"

        if grep -q 'rd\.live\.image' <<<"${cmdline}"; then
            local persist=""
            if command -v findmnt >/dev/null 2>&1; then
                persist="$(findmnt -rn -S LABEL=LIVE_PERSIST -o TARGET,AVAIL 2>/dev/null || true)"
            fi
            if [[ -n "${persist}" ]]; then
                add_row "Live Persistence" "PASS" "LIVE_PERSIST mounted (${persist}); / free: ${root_avail}"
            elif grep -q 'LABEL=LIVE_PERSIST' <<<"${cmdline}"; then
                add_row "Live Persistence" "FAIL" "requested in cmdline but not mounted; / free: ${root_avail}"
            else
                add_row "Live Persistence" "WARN" "live session without LIVE_PERSIST; / free: ${root_avail}"
            fi
        else
            # On installed Fedora 44 bootc/composefs systems, / is a read-only
            # overlay reporting 0 free space; report writable storage on /var.
            local storage_path="/var"
            local storage_avail=""
            storage_avail="$(df -h --output=avail "${storage_path}" 2>/dev/null | awk 'NR==2 {gsub(/^[ \t]+|[ \t]+$/, ""); print}' || true)"
            if [[ -z "${storage_avail}" ]]; then
                storage_path="/"
                storage_avail="${root_avail}"
            fi
            add_row "Live Persistence" "PASS" "installed system (${storage_path} free: ${storage_avail})"
        fi
    }

    wifi_check
    eth_check
    bt_check
    audio_check
    gpu_check
    npu_check
    camera_check
    power_check
    live_check

    echo "bluefin-wtg hardware-check summary: ${PASS_COUNT} PASS, ${WARN_COUNT} WARN, ${FAIL_COUNT} FAIL"
    echo ""

    if command -v gum >/dev/null 2>&1; then
        printf '%s\n' "${ROWS[@]}" | gum table -p -s $'\t' -c "Check,Status,Details" -b rounded
    else
        printf '%-20s %-6s %s\n' "CHECK" "STATUS" "DETAILS"
        printf '%-20s %-6s %s\n' "--------------------" "------" "-------"
        for row in "${ROWS[@]}"; do
            IFS=$'\t' read -r c s d <<<"${row}"
            printf '%-20s %-6s %s\n' "${c}" "${s}" "${d}"
        done
    fi

    exit 0
