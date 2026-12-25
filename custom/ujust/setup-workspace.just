# vim: set ft=make :
########################
### setup-workspace.just
########################
## Containerized workspace provisioning via agy-box-manager.
##
## Host stays lean with development tooling inside isolated agy-box containers.

# Install agy-box-manager, desktop launcher, optional dock pin, and provision a workspace box
[group('Workspace')]
setup-workspace:
    #!/usr/bin/env bash
    set -euo pipefail

    MANAGER_URL="https://raw.githubusercontent.com/wtg-codes/agy-box/main/agy-box-manager"
    ICON_URL="https://raw.githubusercontent.com/wtg-codes/agy-box/main/rootfs/usr/share/icons/hicolor/scalable/apps/agy-box-manager.svg"
    BIN_DIR="${HOME}/.local/bin"
    MANAGER_BIN="${BIN_DIR}/agy-box-manager"
    APPS_DIR="${HOME}/.local/share/applications"
    ICONS_DIR="${HOME}/.local/share/icons/hicolor/scalable/apps"
    ICON_FILE="${ICONS_DIR}/agy-box-manager.svg"
    DESKTOP_ID="agy-box-manager.desktop"
    DESKTOP_FILE="${APPS_DIR}/${DESKTOP_ID}"

    mkdir -p "${BIN_DIR}" "${APPS_DIR}" "${ICONS_DIR}"

    echo "Downloading agy-box-manager to ${MANAGER_BIN}..."
    curl -fsSL "${MANAGER_URL}" -o "${MANAGER_BIN}"
    chmod 0755 "${MANAGER_BIN}"

    ICON_VALUE="utilities-terminal"
    if curl -fsSL "${ICON_URL}" -o "${ICON_FILE}"; then
        ICON_VALUE="agy-box-manager"
        gtk-update-icon-cache -f -t "${HOME}/.local/share/icons/hicolor" 2>/dev/null || true
    else
        echo "Warning: could not download custom icon; falling back to ${ICON_VALUE}."
        rm -f "${ICON_FILE}"
    fi

    case ":${PATH}:" in
        *":${BIN_DIR}:"*) ;;
        *)
            echo ""
            echo "Note: ${BIN_DIR} is not currently in your PATH."
            echo "Add it with: export PATH=\"${BIN_DIR}:\$PATH\""
            ;;
    esac

    echo "Creating desktop launcher at ${DESKTOP_FILE}..."
    cat >"${DESKTOP_FILE}" <<EOF
    [Desktop Entry]
    Type=Application
    Name=agy-box Manager
    Comment=Manage isolated Antigravity dev boxes
    Exec=${MANAGER_BIN}
    Icon=${ICON_VALUE}
    Terminal=true
    Categories=Development;System;
    EOF
    update-desktop-database "${APPS_DIR}" 2>/dev/null || true

    pin_dock=0
    if command -v gum >/dev/null 2>&1; then
        if gum confirm "Pin agy-box Manager to your dock?"; then
            pin_dock=1
        fi
    else
        read -r -p "Pin agy-box Manager to your dock? [y/N]: " reply
        case "${reply}" in
            [Yy]|[Yy][Ee][Ss]) pin_dock=1 ;;
            *) pin_dock=0 ;;
        esac
    fi

    if ((pin_dock == 1)); then
        if command -v gsettings >/dev/null 2>&1 && grep -qx "org.gnome.shell" < <(gsettings list-schemas 2>/dev/null); then
            current_favs="$(gsettings get org.gnome.shell favorite-apps)"
            updated_favs="$(python3 - "${current_favs}" "${DESKTOP_ID}" <<'PYEOF'
    import ast
    import sys

    raw = sys.argv[1].strip()
    desktop_id = sys.argv[2]
    if raw.startswith("@as "):
        raw = raw[4:].strip()
    apps = ast.literal_eval(raw) if raw else []
    if not isinstance(apps, list) or not all(isinstance(item, str) for item in apps):
        raise SystemExit(f"Unexpected favorite-apps format: {sys.argv[1]!r}")
    if desktop_id not in apps:
        apps.append(desktop_id)
    print(repr(apps))
    PYEOF
            )"
            gsettings set org.gnome.shell favorite-apps "${updated_favs}"
            echo "Pinned ${DESKTOP_ID} to GNOME dock."
        else
            echo "Skipping dock pin: GNOME shell gsettings schema not available."
        fi
    fi

    echo ""
    if command -v gum >/dev/null 2>&1; then
        if ! box_name="$(gum input --placeholder "Leave blank for agy-box-<adj>-<noun>" --prompt "Custom box name (optional): ")"; then
            echo "Cancelled."
            exit 0
        fi
        if ! mode="$(gum choose --header "Select box mode:" "sandbox" "workstation")"; then
            echo "Cancelled."
            exit 0
        fi
    else
        read -r -p "Custom box name (optional, blank for agy-box-<adj>-<noun>): " box_name
        read -r -p "Box mode [sandbox/workstation] (default: sandbox): " mode
    fi

    mode="${mode:-sandbox}"
    case "${mode}" in
        sandbox|workstation) ;;
        *)
            echo "Error: invalid mode '${mode}' (expected 'sandbox' or 'workstation')" >&2
            exit 1
            ;;
    esac

    INSTALL_ARGS=(install -m "${mode}")
    if [[ -n "${box_name}" ]]; then
        INSTALL_ARGS+=(-n "${box_name}")
    fi

    echo ""
    echo "Running: ${MANAGER_BIN} ${INSTALL_ARGS[*]}"
    "${MANAGER_BIN}" "${INSTALL_ARGS[@]}"
