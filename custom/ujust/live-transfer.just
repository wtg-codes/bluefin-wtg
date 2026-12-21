# vim: set ft=make :
######################
### live-transfer.just
######################
## Opt-in user data and GNOME desktop settings transfer between a Live USB
## session and an installed bluefin-wtg system.
##
## Intentionally transfers only selected user items (Documents, Downloads,
## .config/git, .ssh) and /org/gnome/desktop/ dconf settings. Never clones
## liveuser system state, /etc, machine-id, or autologin configuration.

# Export selected user data and GNOME desktop dconf settings to LIVE_PERSIST or a chosen directory
[group('System')]
[positional-arguments]
live-export dir="":
    #!/usr/bin/env bash
    set -euo pipefail

    TARGET_DIR="${1:-}"
    ITEMS=("Documents" "Downloads" ".config/git" ".ssh")
    TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

    if [[ -z "${TARGET_DIR}" ]]; then
        persist_mnt=""
        if command -v findmnt >/dev/null 2>&1; then
            persist_mnt="$(findmnt -rn -f -S LABEL=LIVE_PERSIST -o TARGET 2>/dev/null || true)"
        fi
        if [[ -n "${persist_mnt}" ]]; then
            TARGET_DIR="${persist_mnt}/bluefin-wtg-transfer"
        elif [[ "${LIVE_TRANSFER_YES:-0}" != "1" ]]; then
            if command -v gum >/dev/null 2>&1; then
                TARGET_DIR="$(gum input --placeholder "/run/media/${USER}/USB/bluefin-wtg-transfer" --prompt "Export destination directory: ")" || {
                    echo "Cancelled."
                    exit 0
                }
            else
                read -r -p "Export destination directory: " TARGET_DIR
            fi
        fi
    fi

    if [[ -z "${TARGET_DIR}" ]]; then
        echo "Error: no export destination specified (LIVE_PERSIST is not mounted)." >&2
        exit 1
    fi

    FOUND_ITEMS=()
    for rel in "${ITEMS[@]}"; do
        if [[ -e "${HOME}/${rel}" ]]; then
            FOUND_ITEMS+=("${rel}")
        fi
    done

    HAS_DCONF=0
    if command -v dconf >/dev/null 2>&1; then
        HAS_DCONF=1
    fi

    EXPORT_DIR="${TARGET_DIR}/export-${TIMESTAMP}"

    echo "bluefin-wtg live-export plan:"
    echo "  Source home: ${HOME}"
    echo "  Destination: ${EXPORT_DIR}"
    if ((${#FOUND_ITEMS[@]} > 0)); then
        echo "  User items:  ${FOUND_ITEMS[*]}"
    else
        echo "  User items:  (none found)"
    fi
    if ((HAS_DCONF == 1)); then
        echo "  dconf dump:  /org/gnome/desktop/ -> gnome-desktop.dconf"
    else
        echo "  dconf dump:  skipped (dconf not installed)"
    fi
    echo "  Excluded:    liveuser system state, /etc, machine-id, autologin files"

    if [[ "${LIVE_TRANSFER_YES:-0}" != "1" ]]; then
        if command -v gum >/dev/null 2>&1; then
            if ! gum confirm "Proceed with export to ${EXPORT_DIR}?"; then
                echo "Cancelled."
                exit 0
            fi
        else
            read -r -p "Proceed with export to ${EXPORT_DIR}? [y/N]: " reply
            case "${reply}" in
                [Yy]|[Yy][Ee][Ss]) ;;
                *)
                    echo "Cancelled."
                    exit 0
                    ;;
            esac
        fi
    fi

    mkdir -p "${EXPORT_DIR}"

    EXPORTED_ITEMS=()
    for rel in "${FOUND_ITEMS[@]}"; do
        src="${HOME}/${rel}"
        dst="${EXPORT_DIR}/${rel}"
        mkdir -p "$(dirname "${dst}")"
        cp -a "${src}" "${dst}"
        if [[ "${rel}" == ".ssh" && -d "${dst}" ]]; then
            chmod 0700 "${dst}"
            find "${dst}" -type d -exec chmod 0700 {} +
            find "${dst}" -type f -exec chmod 0600 {} +
            find "${dst}" -type f -name '*.pub' -exec chmod 0644 {} +
        fi
        EXPORTED_ITEMS+=("${rel}")
    done

    DCONF_LINE="dconf: skipped (dconf not installed)"
    if ((HAS_DCONF == 1)); then
        if dconf dump /org/gnome/desktop/ >"${EXPORT_DIR}/gnome-desktop.dconf" 2>/dev/null; then
            DCONF_LINE="dconf: gnome-desktop.dconf (/org/gnome/desktop/)"
        else
            rm -f "${EXPORT_DIR}/gnome-desktop.dconf"
            DCONF_LINE="dconf: skipped (unable to dump /org/gnome/desktop/)"
        fi
    fi

    {
        echo "bluefin-wtg live-export manifest"
        echo "timestamp: ${TIMESTAMP}"
        echo "excluded: liveuser system state, /etc, machine-id, autologin"
        echo "${DCONF_LINE}"
        echo "items:"
        if ((${#EXPORTED_ITEMS[@]} > 0)); then
            printf '  - %s\n' "${EXPORTED_ITEMS[@]}"
        else
            echo "  (none)"
        fi
    } >"${EXPORT_DIR}/manifest.txt"

    echo ""
    echo "Export complete: ${EXPORT_DIR}"
    echo "Manifest: ${EXPORT_DIR}/manifest.txt"

# Import selected user data and optional GNOME desktop dconf settings from a live-export backup
[group('System')]
[positional-arguments]
live-import dir="":
    #!/usr/bin/env bash
    set -euo pipefail

    INPUT_DIR="${1:-}"
    ITEMS=("Documents" "Downloads" ".config/git" ".ssh")
    TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

    if [[ -z "${INPUT_DIR}" ]]; then
        persist_mnt=""
        if command -v findmnt >/dev/null 2>&1; then
            persist_mnt="$(findmnt -rn -f -S LABEL=LIVE_PERSIST -o TARGET 2>/dev/null || true)"
        fi
        if [[ -n "${persist_mnt}" ]]; then
            INPUT_DIR="${persist_mnt}/bluefin-wtg-transfer"
        elif [[ "${LIVE_TRANSFER_YES:-0}" != "1" ]]; then
            if command -v gum >/dev/null 2>&1; then
                INPUT_DIR="$(gum input --placeholder "/run/media/${USER}/USB/bluefin-wtg-transfer" --prompt "Import source directory (backup root or export-* folder): ")" || {
                    echo "Cancelled."
                    exit 0
                }
            else
                read -r -p "Import source directory (backup root or export-* folder): " INPUT_DIR
            fi
        fi
    fi

    if [[ -z "${INPUT_DIR}" ]]; then
        echo "Error: no import source specified (LIVE_PERSIST is not mounted)." >&2
        exit 1
    fi

    if [[ ! -d "${INPUT_DIR}" ]]; then
        echo "Error: directory not found: ${INPUT_DIR}" >&2
        exit 1
    fi

    EXPORT_DIR=""
    if [[ -f "${INPUT_DIR}/manifest.txt" ]]; then
        EXPORT_DIR="${INPUT_DIR}"
    else
        candidates=()
        while IFS= read -r -d '' candidate; do
            candidates+=("${candidate}")
        done < <(find "${INPUT_DIR}" -mindepth 1 -maxdepth 1 -type d -name 'export-*' -print0 | LC_ALL=C sort -z)
        if ((${#candidates[@]} == 0)); then
            echo "Error: no export-* backup directory found in ${INPUT_DIR}" >&2
            exit 1
        fi
        last_idx=$((${#candidates[@]} - 1))
        EXPORT_DIR="${candidates[${last_idx}]}"
    fi

    echo "bluefin-wtg live-import source: ${EXPORT_DIR}"
    echo "Target home: ${HOME}"
    echo ""
    if [[ -f "${EXPORT_DIR}/manifest.txt" ]]; then
        echo "--- manifest.txt ---"
        cat "${EXPORT_DIR}/manifest.txt"
        echo "--------------------"
    else
        echo "(manifest.txt not found; only recognized user items will be checked)"
    fi
    echo ""
    echo "Existing conflicting files will be backed up as *.bak.${TIMESTAMP} before restore."

    if [[ "${LIVE_TRANSFER_YES:-0}" != "1" ]]; then
        if command -v gum >/dev/null 2>&1; then
            if ! gum confirm "Proceed with import into ${HOME}?"; then
                echo "Cancelled."
                exit 0
            fi
        else
            read -r -p "Proceed with import into ${HOME}? [y/N]: " reply
            case "${reply}" in
                [Yy]|[Yy][Ee][Ss]) ;;
                *)
                    echo "Cancelled."
                    exit 0
                    ;;
            esac
        fi
    fi

    RESTORED_COUNT=0
    BACKUP_COUNT=0

    for rel in "${ITEMS[@]}"; do
        src_root="${EXPORT_DIR}/${rel}"
        [[ -e "${src_root}" ]] || continue
        if [[ -d "${src_root}" ]]; then
            while IFS= read -r -d '' src_entry; do
                subrel="${src_entry#"${src_root}"/}"
                if [[ "${src_entry}" == "${src_root}" ]]; then
                    mkdir -p "${HOME}/${rel}"
                    continue
                fi
                dst_entry="${HOME}/${rel}/${subrel}"
                mkdir -p "$(dirname "${dst_entry}")"
                if [[ -e "${dst_entry}" || -L "${dst_entry}" ]]; then
                    mv "${dst_entry}" "${dst_entry}.bak.${TIMESTAMP}"
                    BACKUP_COUNT=$((BACKUP_COUNT + 1))
                fi
                cp -a "${src_entry}" "${dst_entry}"
                RESTORED_COUNT=$((RESTORED_COUNT + 1))
            done < <(find "${src_root}" \( -type f -o -type l \) -print0)
            mkdir -p "${HOME}/${rel}"
        else
            dst_entry="${HOME}/${rel}"
            mkdir -p "$(dirname "${dst_entry}")"
            if [[ -e "${dst_entry}" || -L "${dst_entry}" ]]; then
                mv "${dst_entry}" "${dst_entry}.bak.${TIMESTAMP}"
                BACKUP_COUNT=$((BACKUP_COUNT + 1))
            fi
            cp -a "${src_root}" "${dst_entry}"
            RESTORED_COUNT=$((RESTORED_COUNT + 1))
        fi

        if [[ "${rel}" == ".ssh" && -d "${HOME}/.ssh" ]]; then
            chmod 0700 "${HOME}/.ssh"
            find "${HOME}/.ssh" -type d -exec chmod 0700 {} +
            find "${HOME}/.ssh" -type f -exec chmod 0600 {} +
            find "${HOME}/.ssh" -type f -name '*.pub' -exec chmod 0644 {} +
        fi
    done

    echo "Restored ${RESTORED_COUNT} file(s); backed up ${BACKUP_COUNT} conflict(s)."

    DCONF_FILE="${EXPORT_DIR}/gnome-desktop.dconf"
    if [[ -f "${DCONF_FILE}" ]] && command -v dconf >/dev/null 2>&1; then
        load_dconf=0
        if [[ "${LIVE_TRANSFER_YES:-0}" == "1" ]]; then
            load_dconf=1
        elif command -v gum >/dev/null 2>&1; then
            if gum confirm "Load GNOME desktop settings from gnome-desktop.dconf?"; then
                load_dconf=1
            fi
        else
            read -r -p "Load GNOME desktop settings from gnome-desktop.dconf? [y/N]: " reply
            case "${reply}" in
                [Yy]|[Yy][Ee][Ss]) load_dconf=1 ;;
                *) load_dconf=0 ;;
            esac
        fi

        if ((load_dconf == 1)); then
            dconf load /org/gnome/desktop/ <"${DCONF_FILE}"
            echo "Loaded GNOME desktop dconf settings."
        else
            echo "Skipped GNOME desktop dconf load."
        fi
    fi

    echo "Import complete."
