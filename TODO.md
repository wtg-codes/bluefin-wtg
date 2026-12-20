# TODO

Tracking checklist for the `bluefin-wtg` overhaul on `projectbluefin/finpilot`. See [docs/OVERHAUL_PLAN.md](docs/OVERHAUL_PLAN.md) for full details and issue disposition.

## Phase 1 — Reset PR (`reset/finpilot-overhaul`)

- [x] Reset repository in place onto `projectbluefin/finpilot` (`#196`, `#197`)
- [x] Align image identity to `bluefin-wtg` / `wtg-codes` across `Containerfile`, `Justfile`, workflows, tests, and agent skills
- [x] Enable upstream `projectbluefin/common` `bluefin/` UI layer in `build/10-overlay.sh`
- [x] Install `distrobox` in `build/20-packages-and-services.sh`
- [x] Add `custom/files/usr/share/bluefin-wtg/distrobox.ini` and `custom/ujust/setup-workspace.just`
- [x] Add opt-in Framework Desktop recipes in `custom/ujust/strix-halo.just` (`#191`)
- [x] Rewrite `README.md` for Framework Desktop + Framework Laptop 13 (`#192`) and add `docs/OVERHAUL_PLAN.md`
- [ ] Review and merge Draft PR from `reset/finpilot-overhaul` to `main`

## Phase 2 — Hardware Rollout

- [ ] Confirm first `main` build publishes signed `ghcr.io/wtg-codes/bluefin-wtg:stable-testing`
- [ ] Framework Desktop: set BIOS UMA to **1 GB**, switch to `:stable-testing`, validate Bluefin UI, `ujust setup-workspace`, and `uupd`
- [ ] Framework Desktop: run `ujust strix-halo-tune`, reboot, confirm `ujust strix-halo-status` reports `131072M` GTT memory ready (`#191`)
- [ ] Framework Desktop: build and smoke-test local installer ISO (`just build-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing`, `just run-vm-iso`)
- [ ] Promote tested digest to `:stable` via `promote-main-to-stable.yml` and manual PR merge
- [ ] Framework Laptop 13: switch to `ghcr.io/wtg-codes/bluefin-wtg:stable` (do **not** run `ujust strix-halo-tune`)

## Post-Merge Housekeeping & Backlog

- [ ] Close superseded issues (`#176`, `#185`–`#190`, `#193`, `#194`)
- [ ] Delete obsolete pre-reset branches, disable legacy GitHub Pages, and remove legacy GHCR packages and unused signing secrets
- [x] Port pinned GNOME Shell extensions in `build/40-gnome-extensions.sh` (GNOME 50: `caffeine`, `blur-my-shell`, `dash-to-dock`, `appindicatorsupport`, `gsconnect`, `logomenu`, plus `bluefin-bling` `power-status-color` and `syncthing-toggle`)
- [x] Add personal Flatpak preinstalls (`org.gnome.Loupe`, `com.visualstudio.code`, `com.google.Chrome`, `com.slack.Slack`, `com.discordapp.Discord`, `de.haeckerfelix.Shortwave`) in `custom/flatpaks/default.preinstall`
- [x] Add on-demand `Build Installer ISO` workflow (`.github/workflows/build-iso.yml`, `workflow_dispatch`)
- [x] Add Titanoboa Live GNOME Desktop ISO builder (`iso/live/`) and on-demand `Build Live ISO` workflow (`.github/workflows/build-live-iso.yml`, `workflow_dispatch`)
- [x] Fix Live ISO Anaconda Web UI (`install_weak_deps=1` + `firefox`, `anaconda-webui`, `cockpit-ws`, `cockpit-bridge`), fix `var-tmp.mount` (`size=50%`), and add `LIVE_PERSIST` GRUB entry + `iso/live/setup-usb-persistence.sh` (`#211`)
- [ ] Audit remaining inherited `common/bluefin` Brewfiles before adding extras under `custom/`
