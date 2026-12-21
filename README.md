# bluefin-wtg

Custom Fedora Silverblue 44 `bootc` desktop image built on `projectbluefin/finpilot` with the Bluefin UI layer, Homebrew, and containerized `agy-box` workspaces.

[![Build and Push Image](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-image.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-image.yml)
[![Build Live ISO](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml)
[![Unit Tests](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/unit-tests.yml/badge.svg)](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/unit-tests.yml)
[![GHCR Package](https://img.shields.io/badge/ghcr.io-wtg--codes%2Fbluefin--wtg-blue?logo=github)](https://github.com/wtg-codes/bluefin-wtg/pkgs/container/bluefin-wtg)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-green)](LICENSE)

## Quick Start

| Goal | What to Do |
| --- | --- |
| **Try or install from a Live USB** (with optional 64 GB+ persistence) | Follow the step-by-step [**Live USB Guide**](docs/LIVE_USB.md) (download `.zip` from [**Build Live ISO**](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml), flash, optionally run `ujust persistence`). |
| **Switch an existing `bootc` host** | Run `sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:<tag> && sudo systemctl reboot` (`stable-testing` for Desktop, `stable` for Laptop). |
| **Small headless installer ISO** | Download **`bluefin-wtg-<tag>-installer-usb`** from [**Build Installer ISO**](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-iso.yml) and extract `.zip` for `install.iso`. |

### Switch an Existing `bootc` System

```bash
# Framework Desktop (testing stream)
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable-testing
sudo systemctl reboot

# Framework Laptop 13 (stable stream)
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable
sudo systemctl reboot
```

Check status or roll back anytime:

```bash
sudo bootc status
sudo bootc rollback && sudo systemctl reboot
```

## How Releases and Branches Work

`bluefin-wtg` uses a two-branch promotion model: `main` builds and signs testing images; `stable` **never rebuilds** — it promotes the exact signed digest you already tested.

```mermaid
flowchart LR
    PR["Pull Request"] --> Checks["7 Required CI Checks"]
    Checks --> Main["main branch (:stable-testing)"]
    Main --> Desktop["Test on Framework Desktop / Live USB"]
    Desktop --> Promote["Promote main to stable PR (Tue 04:00 UTC or manual)"]
    Promote --> Merge["Merge PR in GitHub UI"]
    Merge --> Stable["stable branch (Execute Release -> :stable)"]
    Stable --> Tag["Tag Release (e.g. v0.9.0)"]
    Stable --> LiveISO["Build Live ISO (auto, 90-day artifact)"]
```

| Stream / Milestone | Trigger | What It Produces |
| --- | --- | --- |
| **`main` (`:stable-testing` / `:testing`)** | Every PR merge into `main` | Rebuilds, signs (Cosign OIDC), and pushes the testing image. |
| **`stable` (`:stable`)** | Run **Promote main to stable** → merge generated PR | Verifies signature and copies the tested digest to `:stable` (triggers **Build Live ISO** automatically). |
| **GitHub Release (e.g. `v0.9.0`)** | Tag release on `stable` | Milestone snapshot with `CHANGELOG.md` notes (also triggers **Build Live ISO**). |

> [!TIP]
> GitHub Rulesets protect both `main` and `stable` against deletion, force-pushes, and direct pushes. All 7 PR checks are required on `main`. See [CONTRIBUTING.md](CONTRIBUTING.md) for ruleset details.

## Architecture

Every image layers upstream OCI artifacts over Fedora Silverblue 44. `projectbluefin/common`'s `bluefin/` layer is never forked — overrides live in `custom/files/`, and deleting an override restores the upstream Bluefin default.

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

## Target Hardware

| Spec | Framework Desktop (`:stable-testing`) | Framework Laptop 13 (`:stable`) |
| --- | --- | --- |
| Role | Primary test bed and local ISO builder | Secondary daily client |
| APU / GPU | AMD Ryzen AI Max+ 395 (Strix Halo), Radeon 8060S (`gfx1151`) | Laptop-class hardware (moves only after Desktop proves `:stable`) |
| Memory | 128 GB LPDDR5X-8000 unified memory | Standard system RAM |
| Networking | Wi-Fi 7, 5GbE Ethernet | Laptop wireless |
| Host tuning | Runs `ujust strix-halo-tune` once | Does **not** run `ujust strix-halo-tune` |

> [!IMPORTANT]
> **Framework Desktop BIOS:** Set **UMA frame buffer size to 1 GB** (do not maximize UMA). Running `ujust strix-halo-tune` then lets dynamic GTT scale to the full 128 GB (`131072M`).
>
> **Power trade-off:** `ujust strix-halo-tune` sets `amdgpu.runpm=0`, which increases idle power draw. Use it only on the mains-powered Framework Desktop.

## What's Included

### Custom `ujust` Recipes

| Recipe | Scope | Description |
| --- | --- | --- |
| `ujust setup-workspace` | All hosts | Installs `~/.local/bin/agy-box-manager`, adds a GNOME launcher (optional dock pin), and provisions an `agy-box` container. |
| `ujust hardware-check` | All hosts | Read-only `PASS / WARN / FAIL` table for Wi-Fi, Ethernet, Bluetooth, PipeWire audio/mic, GPU/GTT/Vulkan, NPU, camera, power/sleep, and persistence. |
| `ujust persistence` | Live USB only | Claims free USB space as ext4 `LIVE_PERSIST`, switches UEFI GRUB default to Persistent USB, and offers to reboot. |
| `ujust install-os` | Live USB only | Launches Anaconda Web UI (`liveinst`) to install the clean base `bluefin-wtg` image. |
| `ujust live-export` / `live-import` | Live / Installed | Transfers user folders (`Documents`, `Downloads`, `.config/git`, `.ssh` perms) and `/org/gnome/desktop/` `dconf` via `LIVE_PERSIST` without cloning `liveuser`. |
| `ujust strix-halo-tune` / `status` / `reset` | Framework Desktop only | Adds, inspects (`131072M` GTT check), or removes Strix Halo kargs and compaction sysctls. |

<details>
<summary><strong>8 Pinned GNOME 50 Extensions</strong> (<code>build/40-gnome-extensions.sh</code>)</summary>

Installed system-wide and verified by SHA-256 against immutable pins. Defaults apply via `zz1-custom-extensions.gschema.override`.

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

- `org.mozilla.Thunderbird` · `com.github.tchx84.Flatseal` · `com.mattjakeman.ExtensionManager`
- `org.gnome.Loupe` · `com.visualstudio.code` · `com.google.Chrome`
- `com.slack.Slack` · `com.discordapp.Discord` · `de.haeckerfelix.Shortwave`

</details>

### `v0.9.0` Artwork

Three council-selected Space-Dino wallpapers live under `custom/files/usr/share/backgrounds/bluefin-wtg/` (~1.45 MB total), registered in `bluefin-wtg.xml`, with **Strix Halo Observatory** set as the out-of-the-box default via `zz2-bluefin-wtg-wallpaper.gschema.override` (upstream `bluefin-dynamic-wallpaper` respects non-`*-bluefin.xml` defaults):

- **Strix Halo Observatory** (`strix-halo-observatory.jpg`, **default**)
- **Cockpit Horizon** (`cockpit-horizon.jpg`)
- **Orbital Deinonychus** (`orbital-deinonychus.jpg`)

## Security and Signing

- **Keyless OIDC signing:** `build-image.yml` signs published images with Sigstore Cosign via GitHub Actions OIDC (`id-token: write`). `promote-main-to-stable.yml` checks the candidate's Cosign identity regexp before promotion.
- **Host transport policy:** Signatures are **not verified on the device** because this image keeps `projectbluefin/common`'s `/etc/containers/policy.json` unmodified and ships no `registries.d` entry for this namespace. `00-image-info.sh` accordingly uses `ostree-unverified-image:docker://` until a key-based policy scope is added.
- **Pinned inputs:** Base image, OCI layers, `bootc-image-builder`, QEMU fallback image, GitHub Actions workflows, GNOME extensions, and the Flathub GPG descriptor are pinned by digest, commit SHA, or SHA-256.

## Documentation and Local Development

| Guide | Contents |
| --- | --- |
| [**docs/LIVE_USB.md**](docs/LIVE_USB.md) | Full Live USB download, flashing, persistence, GRUB menu, and live tools guide. |
| [**docs/OVERHAUL_PLAN.md**](docs/OVERHAUL_PLAN.md) | `projectbluefin/finpilot` overhaul plan and issue disposition. |
| [**CONTRIBUTING.md**](CONTRIBUTING.md) | Rulesets, PR checks, and local workflow notes. |
| [**SECURITY.md**](SECURITY.md) | Vulnerability reporting and supported streams. |
| [**CHANGELOG.md**](CHANGELOG.md) · [**TODO.md**](TODO.md) | Release history and open checklist. |

```bash
just check
shellcheck build/*.sh iso/live/*.sh
just validate-brewfiles
just validate-flatpaks
just test-unit
```

Build and smoke-test the Anaconda installer ISO locally (keep the kickstart table in `iso/iso.toml` so `bootc-image-builder` doesn't inject `clearpart --all`):

```bash
just build-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
just run-vm-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
```

Licensed under [Apache-2.0](LICENSE). Built on [Fedora Silverblue](https://fedoraproject.org/atomic-desktops/silverblue/), [Project Bluefin](https://projectbluefin.io/) (`finpilot` and `common`), [Universal Blue](https://universal-blue.org/) (`brew` and `uupd`), and [Titanoboa](https://github.com/ublue-os/titanoboa).
