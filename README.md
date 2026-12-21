# bluefin-wtg

Custom Fedora Silverblue 44 `bootc` desktop image built on `projectbluefin/finpilot` with the Bluefin UI layer, Homebrew, and containerized `agy-box` workspaces.

[![Build and Push Image](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-image.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-image.yml)
[![Build Live ISO](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml)
[![Unit Tests](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/unit-tests.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/unit-tests.yml)
[![GHCR Package](https://img.shields.io/badge/ghcr.io-wtg--codes%2Fbluefin--wtg-blue?logo=github)](https://github.com/wtg-codes/bluefin-wtg/pkgs/container/bluefin-wtg)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-green)](LICENSE)

## Download ISOs and Quick Start

### Download the Live GNOME Desktop USB

Boot a full `bluefin-wtg` GNOME live session on any x86_64 PC. Login opens straight into the `bluefin-wtg` terminal welcome banner (showing `LIVE_PERSIST` status, free space, and quick `ujust` commands) instead of popping up a generic installer dialog. Run `ujust install-os` whenever you are ready to launch **Install to Hard Drive** (Anaconda Web UI configured to install `ghcr.io/wtg-codes/bluefin-wtg:<tag>`). Safe Graphics (`nomodeset`) is included in the GRUB menu.

1. Open the [**Build Live ISO** workflow](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml) and pick the latest green run.
2. Scroll to **Artifacts**.
3. Download **`bluefin-wtg-<tag>-live-usb`** (90-day retention, stored with `compression-level: 0`).
4. Extract the downloaded `.zip` archive to get `bluefin-wtg-<tag>-live.iso` and its `.sha256` checksum.

> [!NOTE]
> GitHub caps Release assets at 2 GB, so the ~3.5 GB Live ISO lives in GitHub Actions Artifacts instead. GitHub Actions wraps every uploaded artifact in a `.zip`, so extract the `.zip` before opening the `.iso` in Impression or Fedora Media Writer. `compression-level: 0` skips redundant zip compression because the squashfs payload is already zstd-compressed. The workflow runs manually for any tag (`workflow_dispatch`, defaults to `stable-testing`) and automatically builds `bluefin-wtg-stable-live.iso` whenever `:stable` is promoted or a GitHub Release is published.

Verify the checksum and write the extracted ISO to a USB drive:

```bash
unzip bluefin-wtg-stable-testing-live-usb.zip
sha256sum -c bluefin-wtg-stable-testing-live.iso.sha256
# Option 1: open the extracted .iso in Impression or Fedora Media Writer
# Option 2: copy the extracted .iso onto a Ventoy USB drive
# Option 3: write directly with dd (check the target device path with lsblk first)
sudo dd if=bluefin-wtg-stable-testing-live.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

#### Persistent Live USB (Use Full 63 GB+ Stick)

To keep files and Flatpaks across reboots on a 64 GB or larger USB drive, either run **`ujust persistence`** right from the first-boot Live USB session (auto-detects the USB device, formats `LIVE_PERSIST` with `LiveOS/overlayfs` and `LiveOS/ovlwork`, switches the UEFI GRUB default to **`Bluefin-WTG Live (Persistent USB)`**, and offers to reboot) or run:

```bash
sudo ./iso/live/setup-usb-persistence.sh /dev/sdX
```

Both scripts flip UEFI GRUB's default to **`Bluefin-WTG Live (Persistent USB)`** (`Bluefin-WTG Live` stays available for stateless boots, and `Bluefin-WTG Live (Safe Graphics)` boots with `nomodeset`). The **Install to Hard Drive** installer remains available in the persistent session. `bootc upgrade` still requires an installed system rather than a live USB overlay.

### Lightweight Anaconda Installer ISO

If you only need a small installer image without a live GNOME desktop session, open the [**Build Installer ISO** workflow](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-iso.yml), download **`bluefin-wtg-<tag>-installer-usb`** (90-day retention, `compression-level: 0`), and extract the `.zip` to get `install.iso`. You can also boot an official Fedora Silverblue 44 or Bluefin Live ISO, install it, and switch with `bootc` below.

### Switch an Existing `bootc` System

Framework Desktop (`:stable-testing`):

```bash
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable-testing
sudo systemctl reboot
```

Framework Laptop 13 (`:stable`):

```bash
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable
sudo systemctl reboot
```

Check status or roll back to the previous deployment:

```bash
sudo bootc status
sudo bootc rollback
sudo systemctl reboot
```

## Architecture and Release Pipeline

### OCI Layer Stack

Every image layers upstream OCI artifacts directly over Fedora Silverblue 44. `projectbluefin/common`'s `bluefin/` layer is never forked. Any override goes under `custom/files/`, and deleting an override restores the upstream Bluefin default.

```mermaid
flowchart TD
    Base["Fedora Silverblue 44 (digest-pinned)"] --> Shared["1. projectbluefin/common (shared/)"]
    Shared --> Bluefin["2. projectbluefin/common (bluefin/ UI layer)"]
    Bluefin --> Brew["3. ublue-os/brew (Homebrew + systemd units)"]
    Brew --> Custom["4. custom/files/ + custom/config/ + ujust + Flatpaks"]
    Custom --> Packages["5. RPMs: just, gum, fzf, jq, distrobox, uupd"]
    Packages --> Extensions["6. build/40-gnome-extensions.sh (8 pinned extensions)"]
    Extensions --> Host["Host OS (zero dev tools on host)"]
    Host -. "ujust setup-workspace" .-> AgyBox["agy-box container (distrobox)"]
```

### Two-Branch Release and CI Flow

`main` and `stable` are protected by GitHub Rulesets against deletion, force-pushes, and direct pushes. All 7 PR checks are required on `main`, while `stable` stays open to promotion PRs without being blocked by `main`-only checks. Repository Admin bypass is enabled for maintenance.

```mermaid
flowchart LR
    PR["Pull Request"] --> Checks["7 PR CI Checks"]
    Checks --> Main["main branch"]
    Main --> Build["Build and Push Image (:stable-testing)"]
    Build --> Desktop["Framework Desktop"]
    Build -. "on failure" .-> Alert["CI alert (self-closing issue)"]
    Build --> PromotePR["Promote main to stable PR (Tue 04:00 UTC or manual)"]
    PromotePR --> Merge["Manual merge in GitHub UI"]
    Merge --> Stable["stable branch (Execute Release -> :stable)"]
    Stable --> Laptop["Framework Laptop 13"]
    Stable --> LiveISO["Build Live ISO (auto, 90-day artifact)"]
```

`Execute Release` verifies the candidate's Cosign signature and promotes the exact signed digest to `:stable`. It does not rebuild the image.

## Target Hardware

| Spec | Framework Desktop (`:stable-testing`) | Framework Laptop 13 (`:stable`) |
| --- | --- | --- |
| Role | Primary test bed and local ISO builder | Secondary daily client |
| APU / GPU | AMD Ryzen AI Max+ 395 (Strix Halo), Radeon 8060S (`gfx1151`) | Laptop-class hardware (moves only after Desktop proves `:stable`) |
| Memory | 128 GB LPDDR5X-8000 unified memory | Standard system RAM |
| Networking | Wi-Fi 7, 5GbE Ethernet | Laptop wireless |
| I/O & Storage | 2x USB4, 2x DisplayPort 2.1, HDMI 2.1, 2x M.2 2280 | Built-in display and laptop I/O |
| Host tuning | Runs `ujust strix-halo-tune` once | Does **not** run `ujust strix-halo-tune` |

> [!IMPORTANT]
> **Framework Desktop BIOS setting:** Set **UMA frame buffer size to 1 GB** in BIOS. Do not maximize UMA. On Strix Halo (`gfx1151`), maximizing UMA locks static VRAM away from Linux. Setting UMA to 1 GB and running `ujust strix-halo-tune` lets dynamic GTT scale to the full 128 GB (`131072M`) for local inference and GPU workloads.

> [!WARNING]
> **Power trade-off:** `ujust strix-halo-tune` sets `amdgpu.runpm=0` to keep the GPU awake for consistent local compute behavior. That increases idle power draw and is meant only for the mains-powered Framework Desktop, never for battery-powered laptops.

## What's Included

### Custom `ujust` Recipes

Custom recipes in `custom/ujust/` are merged into `/usr/share/ublue-os/just/60-custom.just` during the image build.

| Recipe | Scope | Description |
| --- | --- | --- |
| `ujust setup-workspace` | All hosts | Installs `~/.local/bin/agy-box-manager`, adds a GNOME app launcher (`agy-box-manager.desktop`) with an optional dock pin, and provisions a box via `agy-box-manager install` (`sandbox` default or `workstation`, using a standard `agy-box-<adj>-<noun>` name or a custom name). |
| `ujust strix-halo-tune` | Framework Desktop only | Idempotently adds Strix Halo kernel arguments (`iommu=pt`, `pcie_aspm.policy=performance`, `amdgpu.runpm=0`, `ttm.pages_limit=33554432`, `ttm.page_pool_size=33554432`, `transparent_hugepage=always`, `numa_balancing=disable`), writes `/etc/sysctl.d/90-strix-halo.conf` (`vm.compaction_proactiveness = 20`, `vm.compact_unevictable_allowed = 1`), and reloads `sysctl`. |
| `ujust strix-halo-status` | Framework Desktop only | Prints `/proc/cmdline`, `dmesg` `GTT memory ready` sizing, and active compaction sysctl values. |
| `ujust strix-halo-reset` | Framework Desktop only | Removes the Strix Halo kernel arguments and `/etc/sysctl.d/90-strix-halo.conf`, then reloads `sysctl`. |
| `ujust hardware-check` | All hosts | Prints a read-only `PASS / WARN / FAIL` table (via `gum table` or plain-text fallback) covering Wi-Fi, Ethernet, Bluetooth, PipeWire audio/mic, GPU/GTT/Vulkan, NPU (`/dev/accel/accel0`), camera, power/sleep, and live persistence. |
| `ujust persistence` | Live USB only | Auto-detects the removable live USB device, claims remaining free space as `LIVE_PERSIST` (`ext4` with `LiveOS/overlayfs` and `LiveOS/ovlwork`), switches the UEFI GRUB default to `Bluefin-WTG Live (Persistent USB)`, and offers to reboot. |
| `ujust install-os` | Live USB only | Launches `liveinst` to install `bluefin-wtg` from the Live USB session (exits cleanly with a `bootc` hint on already-installed hosts). |
| `ujust live-export` | Live USB / installed host | Exports selected user folders (`Documents`, `Downloads`, `.config/git`, `.ssh` with safe permissions) and `/org/gnome/desktop/` `dconf` settings to `LIVE_PERSIST` (or a chosen directory) without cloning `liveuser` system state. |
| `ujust live-import` | Installed host | Restores the latest exported user data and optional `dconf` settings from `LIVE_PERSIST` (or a chosen directory), backing up conflicting files before restoring. |

After running `ujust strix-halo-tune` and rebooting on the Framework Desktop, confirm GTT sizing with `ujust strix-halo-status`. Expect `dmesg | grep "GTT memory ready"` to show `131072M`.

<details>
<summary><strong>8 Pinned GNOME 50 Extensions</strong> (<code>build/40-gnome-extensions.sh</code>)</summary>

Installed system-wide and verified by SHA-256 against immutable pins. Defaults apply via `zz1-custom-extensions.gschema.override`, and existing user `dconf` selections stay intact.

From `extensions.gnome.org`:
- `caffeine@patapon.info` (`version_tag=76057`)
- `blur-my-shell@aunetx` (`version_tag=75939`)
- `dash-to-dock@micxgx.gmail.com` (`version_tag=79422`)
- `appindicatorsupport@rgcjonas.gmail.com` (`version_tag=75340`)
- `gsconnect@andyholmes.github.io` (`version_tag=76737`)
- `logomenu@aryan_k` (`version_tag=75631`)

From `projectbluefin/bluefin-bling` (`69e10ef9f988513c20a5a3e185a3b879d3c79ed5`):
- `extensions/power-status-color`
- `extensions/syncthing-toggle`

</details>

<details>
<summary><strong>9 Flatpak Preinstalls</strong> (<code>custom/flatpaks/default.preinstall</code>)</summary>

Installed from Flathub (`Branch=stable`) on first boot alongside upstream `projectbluefin/common` preinstalls:

- `org.mozilla.Thunderbird` (mail, calendar, newsgroup client)
- `com.github.tchx84.Flatseal` (Flatpak permission manager)
- `com.mattjakeman.ExtensionManager` (GNOME Shell extension browser)
- `org.gnome.Loupe` (image viewer)
- `com.visualstudio.code` (Visual Studio Code)
- `com.google.Chrome` (web browser)
- `com.slack.Slack` (messaging)
- `com.discordapp.Discord` (chat)
- `de.haeckerfelix.Shortwave` (internet radio)

</details>

### `v0.9.0` Artwork

Three council-selected Space-Dino wallpapers are packaged under `custom/files/usr/share/backgrounds/bluefin-wtg/` (~1.45 MB total) and registered via `custom/files/usr/share/gnome-background-properties/bluefin-wtg.xml` so they appear in **GNOME Settings -> Appearance**. `custom/files/usr/share/glib-2.0/schemas/zz2-bluefin-wtg-wallpaper.gschema.override` sets **Strix Halo Observatory** as the out-of-the-box default (upstream `bluefin-dynamic-wallpaper` automatically respects any non-`*-bluefin.xml` default):

- **Strix Halo Observatory** (`strix-halo-observatory.jpg`, **default**)
- **Cockpit Horizon** (`cockpit-horizon.jpg`)
- **Orbital Deinonychus** (`orbital-deinonychus.jpg`)

Removing `custom/files/usr/share/backgrounds/bluefin-wtg/`, its background XML, and `zz2-bluefin-wtg-wallpaper.gschema.override` restores the upstream Bluefin defaults.

## Security and Signing

- **Keyless OIDC signing:** `build-image.yml` signs published images with Sigstore Cosign via GitHub Actions OIDC (`id-token: write`) and records build attestations. `promote-main-to-stable.yml` checks the candidate's Cosign identity regexp before promotion.
- **Host transport policy:** Signatures are **not verified on the device** because this image keeps `projectbluefin/common`'s `/etc/containers/policy.json` unmodified and ships no `registries.d` entry for this namespace. `00-image-info.sh` accordingly uses the `ostree-unverified-image:docker://` transport until a key-based policy scope is added.
- **Pinned inputs:** Base image, OCI layers, `bootc-image-builder`, QEMU fallback image, GitHub Actions workflows, GNOME extensions, and the Flathub GPG descriptor are all pinned by digest, commit SHA, or SHA-256.

See [SECURITY.md](SECURITY.md) for vulnerability reporting and supported streams, and [docs/OVERHAUL_PLAN.md](docs/OVERHAUL_PLAN.md) for the overhaul plan and issue disposition.

## Local Development and Upstream Credits

Run the local checks and test suite (`bats` required for `just test-unit`):

```bash
just check
shellcheck build/*.sh iso/live/build-live.sh
just validate-brewfiles
just validate-flatpaks
just test-unit
```

Build and smoke-test the Anaconda installer ISO locally (do not remove the kickstart table in `iso/iso.toml`, or `bootc-image-builder` will inject `clearpart --all` and erase the first disk):

```bash
just build-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
just run-vm-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
```

Licensed under [Apache-2.0](LICENSE). Built on the work of [Fedora Silverblue](https://fedoraproject.org/atomic-desktops/silverblue/), [Project Bluefin](https://projectbluefin.io/) (`finpilot` and `common`), [Universal Blue](https://universal-blue.org/) (`brew` and `uupd`), and [Titanoboa](https://github.com/ublue-os/titanoboa).
