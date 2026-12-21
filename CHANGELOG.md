# Changelog

All notable changes to `bluefin-wtg` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- Reset repository in place onto [`projectbluefin/finpilot`](https://github.com/projectbluefin/finpilot) (`#196`, `#197`) using Fedora Silverblue 44, `projectbluefin/common`, `ublue-os/brew`, and `uupd`.
- Standardized image and repository identity on `bluefin-wtg` / `wtg-codes` across `Containerfile`, `Justfile`, GitHub Actions workflows, tests, and documentation.
- Enabled the upstream `projectbluefin/common` `bluefin/` product layer in `build/10-overlay.sh` (`common/shared` -> `common/bluefin` -> `ublue-os/brew` -> `custom/files` -> `custom/config`).
- Rewrote `README.md` to target the **Framework Desktop** (Ryzen AI Max+ 395 / Strix Halo, Radeon 8060S `gfx1151`, 128 GB LPDDR5X-8000, Wi-Fi 7, 5GbE, BIOS **UMA = 1 GB**) as primary `:stable-testing` test bed and the **Framework Laptop 13** as secondary `:stable` client (`#192`).
- Replaced legacy CI ISO workflows with local `bootc-image-builder` recipes (`just build-iso`, `just run-vm-iso`).

### Added

- Installed `distrobox` in `build/20-packages-and-services.sh` so development toolchains live in containers instead of on the host.
- Updated `ujust setup-workspace` (`custom/ujust/setup-workspace.just`) to install `~/.local/bin/agy-box-manager`, add a GNOME desktop launcher (`agy-box-manager.desktop`) with optional dock pin, and run `agy-box-manager install` (`sandbox` default or `workstation`, standard `agy-box-<adj>-<noun>` name or custom name). Removed obsolete `custom/files/usr/share/bluefin-wtg/distrobox.ini`.
- Added opt-in Framework Desktop tuning recipes in `custom/ujust/strix-halo.just` (`strix-halo-tune`, `strix-halo-status`, `strix-halo-reset`) for `#191`.
- Added `docs/OVERHAUL_PLAN.md`, `SECURITY.md`, `TODO.md`, and `CHANGELOG.md`.
- Enabled `build/40-gnome-extensions.sh` in `Containerfile` with pinned, SHA-256-verified GNOME 50 extensions (`caffeine@patapon.info`, `blur-my-shell@aunetx`, `dash-to-dock@micxgx.gmail.com`, `appindicatorsupport@rgcjonas.gmail.com`, `gsconnect@andyholmes.github.io`, `logomenu@aryan_k`, plus `projectbluefin/bluefin-bling` `power-status-color` and `syncthing-toggle`).
- Added personal Flathub preinstalls (`org.gnome.Loupe`, `com.visualstudio.code`, `com.google.Chrome`, `com.slack.Slack`, `com.discordapp.Discord`, `de.haeckerfelix.Shortwave`) to `custom/flatpaks/default.preinstall`.
- Renamed ISO GitHub Actions artifacts to `bluefin-wtg-<tag>-live-usb` and `bluefin-wtg-<tag>-installer-usb` with `compression-level: 0` so browsers save `.zip` downloads cleanly and redundant compression is skipped on zstd-compressed squashfs payloads.
- Added manual `Build Installer ISO` GitHub Actions workflow (`.github/workflows/build-iso.yml`, `workflow_dispatch`, uploads `bluefin-wtg-<tag>-installer-usb` artifact retained for 90 days; extract `.zip` for `install.iso`).
- Added automatic triggers to `.github/workflows/build-live-iso.yml` (`workflow_run` on successful `Execute Release` and `release: published`) so `bluefin-wtg-stable-live.iso` builds automatically on `:stable` promotion or release while keeping manual `workflow_dispatch` for any tag.
- Documented GitHub Rulesets protecting `main` and `stable` (deletion, non-fast-forward, PR required) and requiring PR CI checks on `main`.
- Added Titanoboa Live GNOME Desktop ISO builder (`iso/live/Containerfile`, `iso/live/build-live.sh`, `iso/live/iso.yaml`) and manual `Build Live ISO` GitHub Actions workflow (`.github/workflows/build-live-iso.yml`, `workflow_dispatch`, uploads `bluefin-wtg-<tag>-live-usb` artifact retained for 90 days; extract `.zip` for `bluefin-wtg-<tag>-live.iso` and `.sha256`).
- Overhauled `README.md` with live status badges, top-level ISO download links (noting GitHub's 2 GB Release asset cap and 90-day artifact retention), Mermaid architecture and release-pipeline diagrams, side-by-side hardware table, and collapsible extension/Flatpak lists.
- Added `Bluefin-WTG Live (Persistent USB)` GRUB entry (`rd.live.overlay=LABEL=LIVE_PERSIST rd.live.overlay.overlayfs=1`) to `iso/live/iso.yaml` and safe helper script `iso/live/setup-usb-persistence.sh` (`#211`).

### Fixed

- Fixed Live ISO **Install to Hard Drive** stalling at the Anaconda splash screen by enabling weak dependencies (`--setopt=install_weak_deps=1`) and explicitly installing `firefox`, `anaconda-webui`, `cockpit-ws`, and `cockpit-bridge` in `iso/live/build-live.sh` (`#211`).
- Fixed `var-tmp.mount` syntax in `iso/live/build-live.sh` (`Options=size=50%` instead of `size=50%%`) (`#211`).

### Removed

- Removed `artifacthub-repo.yml` and legacy pre-reset build, website, and ISO workflow files superseded by the `finpilot` template.
