# TODO

Tracking checklist for the `bluefin-wtg` overhaul on `projectbluefin/finpilot`. See [docs/OVERHAUL_PLAN.md](docs/OVERHAUL_PLAN.md) for full details and issue disposition.

## Phase 1 — Reset, Extensions, Flatpaks & Live ISO (Complete)

- [x] Reset repository in place onto `projectbluefin/finpilot` (`#196`, `#197`)
- [x] Align image identity to `bluefin-wtg` / `wtg-codes` across `Containerfile`, `Justfile`, workflows, tests, and agent skills
- [x] Enable upstream `projectbluefin/common` `bluefin/` UI layer in `build/10-overlay.sh`
- [x] Install `distrobox` in `build/20-packages-and-services.sh`
- [x] Update `ujust setup-workspace` (`custom/ujust/setup-workspace.just`) to install `agy-box-manager`, add `agy-box-manager.desktop` with optional dock pin, and provision a box
- [x] Add opt-in Framework Desktop recipes in `custom/ujust/strix-halo.just` (`#191`)
- [x] Rewrite `README.md` for Framework Desktop + Framework Laptop 13 (`#192`) and add `docs/OVERHAUL_PLAN.md`
- [x] PR #201 merged (`reset/finpilot-overhaul` -> `main`, `e4d1a18`)
- [x] Activate pinned GNOME 50 extensions in `build/40-gnome-extensions.sh` (6 `extensions.gnome.org` + 2 `projectbluefin/bluefin-bling`) and update its active-script header (`#206`)
- [x] Validate Flatpak preinstalls in `custom/flatpaks/default.preinstall`: 3 template defaults (`org.mozilla.Thunderbird`, `com.github.tchx84.Flatseal`, `com.mattjakeman.ExtensionManager`) + 6 added personal apps (`org.gnome.Loupe`, `com.visualstudio.code`, `com.google.Chrome`, `com.slack.Slack`, `com.discordapp.Discord`, `de.haeckerfelix.Shortwave`) = 9/9 validated
- [x] Add on-demand `Build Installer ISO` workflow (`.github/workflows/build-iso.yml`, `workflow_dispatch`)
- [x] Add Titanoboa Live GNOME Desktop ISO builder (`iso/live/`) and `Build Live ISO` workflow (`.github/workflows/build-live-iso.yml`, manual + auto on `:stable` promotion/release)

## Post-Merge Housekeeping & Verification (Complete)

- [x] 13 stale remote branches deleted (`main` remains once open Draft PRs merge)
- [x] GitHub Pages disabled (Docusaurus retired)
- [x] Legacy GHCR packages deleted (retired pre-reset packages removed; only `bluefin-wtg` remains)
- [x] 9 superseded issues closed (`#176`, `#185`–`#190`, `#193`, `#194`)
- [x] First `:stable-testing` build published and signed
- [x] Live GNOME Desktop ISO built via Titanoboa (`Build Live ISO` run `50588262161`, `3.11 GiB`, 90-day retention) and booted on hardware
- [x] GitHub Rulesets `30023845` (`main-and-stable-protection`) and `30023846` (`main-required-status-checks`) created and documented in `CONTRIBUTING.md` (`#205`)

## Owner Hardware Steps (Waiting on Human)

- [ ] Framework Desktop: install from Live ISO (or switch to `:stable-testing`), set BIOS **UMA = 1 GB**, run `ujust strix-halo-tune`, reboot, and confirm `ujust strix-halo-status` reports `131072M` GTT memory ready (`#191`)
- [ ] Framework Desktop: smoke-test `ujust setup-workspace` (`agy-box-manager` install + launcher + dock pin + box creation) and `uupd` update loop
- [ ] Merge the `Promote main to stable` PR manually in the GitHub UI to promote `:stable` (and trigger automatic `bluefin-wtg-stable-live.iso` build)
- [ ] Framework Laptop 13: switch to `ghcr.io/wtg-codes/bluefin-wtg:stable` (do **not** run `ujust strix-halo-tune`)

## Backlog

- [x] Fix Live ISO Anaconda Web UI (`install_weak_deps=1` + `firefox`, `anaconda-webui`, `cockpit-ws`, `cockpit-bridge`), fix `var-tmp.mount` (`size=50%`), and add `LIVE_PERSIST` GRUB entry + `iso/live/setup-usb-persistence.sh` (`#211`)
- [x] Add read-only `ujust hardware-check` diagnostic recipe (`custom/ujust/hardware-check.just`, `#213`)
- [x] Add terminal Live USB welcome banner (`bluefin-wtg-live-welcome`, suppresses installer/welcome autostart) and `ujust install-os` (`custom/ujust/install-os.just`, `#215`)
- [x] Add `ujust live-export` and `ujust live-import` user data/`dconf` carryover recipes (`custom/ujust/live-transfer.just`, `#214`)
- [x] Add 3 `v0.9.0` Space-Dino wallpapers (`Strix Halo Observatory` default, `Cockpit Horizon`, `Orbital Deinonychus`), GNOME background XML, and `zz2-bluefin-wtg-wallpaper.gschema.override` (`#216`)
- [x] Add 1-command first-boot `ujust persistence` recipe with automatic UEFI GRUB default switch (`custom/ujust/persistence.just`, `#221`)
- [x] Customize `/etc/uwelcome/config.toml` for `bluefin-wtg` greeting, commands, and links (`#223`)
- [ ] Audit remaining inherited `common/bluefin` Brewfiles before adding extras under `custom/`
