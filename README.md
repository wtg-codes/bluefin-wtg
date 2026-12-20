# bluefin-wtg

Custom [Fedora Silverblue](https://fedoraproject.org/atomic-desktops/silverblue/) `bootc` image built on the [`projectbluefin/finpilot`](https://github.com/projectbluefin/finpilot) template for `wtg-codes`.

The host OS stays clean and upstream-aligned: it layers Bluefin's desktop configuration (`projectbluefin/common`), Homebrew (`ublue-os/brew`), and automatic updates (`uupd`), while development tooling lives inside [`agy-box`](https://github.com/wtg-codes/agy-box) containers via `distrobox` rather than on the host.

See [docs/OVERHAUL_PLAN.md](docs/OVERHAUL_PLAN.md) for the active `finpilot` overhaul plan, issue disposition, and Desktop-to-Laptop rollout roadmap.

## Architecture

| Layer | Source | Purpose |
| --- | --- | --- |
| Base OS | `quay.io/fedora-ostree-desktops/silverblue:44` (digest-pinned) | Official Fedora Silverblue GNOME atomic desktop |
| 1. Shared runtime | `ghcr.io/projectbluefin/common` (`/system_files/shared`) | `ujust` entry point, first-boot hooks, `uupd` config, container trust policy |
| 2. Bluefin UI layer | `ghcr.io/projectbluefin/common` (`/system_files/bluefin`) | GNOME styling, `dconf` defaults, wallpapers, branding, Flatpak overrides/preinstalls, Brewfiles, `ujust` recipes |
| 3. Homebrew | `ghcr.io/ublue-os/brew` | Homebrew archive, systemd units, shell integration |
| 4. System overrides | `custom/files/` | Repository-owned payloads mirrored onto `/` (e.g. `/usr/share/bluefin-wtg/distrobox.ini`) |
| 5. Per-user defaults | `custom/config/`, `custom/brew/`, `custom/ujust/`, `custom/flatpaks/` | `/etc/skel/.config` seeds, Brewfiles, merged `60-custom.just`, Flatpak preinstalls |
| Default RPMs | `build/20-packages-and-services.sh` | `just`, `gum`, `fzf`, `jq`, `distrobox`, and `uupd` (from `ublue-os/packages` COPR) |
| GNOME extensions | `build/40-gnome-extensions.sh` | Pinned, SHA-256-verified system-wide GNOME 50 extensions |

Key design properties:

- **Zero dev tools on the host:** Compilers, runtimes, and agent toolchains run inside `agy-box` (`distrobox`) containers created by `ujust setup-workspace`.
- **Keyless OIDC signing:** `build-image.yml` signs published images with Sigstore Cosign via GitHub Actions OIDC (`id-token: write` + build attestations), and `promote-main-to-stable.yml` verifies the candidate's Cosign identity regexp before promotion. Signatures are **not verified on the device** because this image leaves `projectbluefin/common`'s `/etc/containers/policy.json` unmodified and ships no `registries.d` entry for this namespace; `00-image-info.sh` accordingly uses the `ostree-unverified-image:docker://` transport until a key-based policy scope is added.
- **Upstream-owned Bluefin layer:** `common/bluefin` is never forked. Any override lives under `custom/files/`; deleting an override restores the upstream Bluefin default.
- **Automatic background updates:** `uupd.timer` and `uupd-resume.timer` handle updates on schedule for desktops and on AC power for laptops.

## Target Hardware

### Primary — Framework Desktop (`:stable-testing` test bed)

- **APU / GPU:** AMD Ryzen AI Max+ 395 (Strix Halo) with Radeon 8060S (`gfx1151`)
- **Memory:** 128 GB LPDDR5X-8000 unified memory
- **Networking:** Wi-Fi 7, 5GbE Ethernet
- **I/O & Storage:** 2× USB4, 2× DisplayPort 2.1, HDMI 2.1, 2× M.2 2280 (no internal display)
- **Channel:** Tracks `ghcr.io/wtg-codes/bluefin-wtg:stable-testing` first and builds/tests local ISOs.

**BIOS UMA setting (important):** Set **UMA frame buffer size to 1 GB** in BIOS — do **not** maximize UMA. On Strix Halo (`gfx1151`), maximizing UMA reserves static VRAM that reduces flexible system memory. Setting UMA to 1 GB and running `ujust strix-halo-tune` lets dynamic GTT scale to the full 128 GB (`131072M`) for local inference and GPU workloads while keeping memory available to Linux.

> **Power trade-off:** `ujust strix-halo-tune` sets `amdgpu.runpm=0` to keep the GPU awake for consistent local compute behavior. This increases idle power draw and is intended only for the mains-powered Framework Desktop — never for battery-powered laptops.

### Secondary — Framework Laptop 13 (`:stable` client)

- **Role:** Secondary daily client that switches only after `:stable` has been proven on the Framework Desktop.
- **Channel:** Tracks `ghcr.io/wtg-codes/bluefin-wtg:stable`.
- **Tuning:** Does **not** run `ujust strix-halo-tune`. Keep per-machine Strix Halo kernel arguments out of the shared image so laptop power management and defaults stay unaffected.

## Switching and Rollback

### Switch to the testing stream (Framework Desktop)

```bash
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable-testing
sudo systemctl reboot
```

### Switch to the stable stream (Framework Laptop 13 or post-promotion Desktop)

```bash
sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable
sudo systemctl reboot
```

### Check status or roll back

```bash
sudo bootc status
sudo bootc rollback
sudo systemctl reboot
```

## Custom `ujust` Recipes

Custom recipes in `custom/ujust/` are merged into `/usr/share/ublue-os/just/60-custom.just` at build time.

| Recipe | Scope | Description |
| --- | --- | --- |
| `ujust setup-workspace` | All hosts | Assembles the `agy-box` container (`ghcr.io/wtg-codes/agy-box:latest`) from `/usr/share/bluefin-wtg/distrobox.ini`. |
| `ujust strix-halo-tune` | Framework Desktop only | Idempotently applies Strix Halo kernel arguments (`iommu=pt`, `pcie_aspm.policy=performance`, `amdgpu.runpm=0`, `ttm.pages_limit=33554432`, `ttm.page_pool_size=33554432`, `transparent_hugepage=always`, `numa_balancing=disable`) via `rpm-ostree kargs --append-if-missing`, writes `/etc/sysctl.d/90-strix-halo.conf` (`vm.compaction_proactiveness = 20`, `vm.compact_unevictable_allowed = 1`), and reloads `sysctl`. Notes the `amdgpu.runpm=0` power cost and BIOS UMA = 1 GB requirement. |
| `ujust strix-halo-status` | Framework Desktop only | Displays `/proc/cmdline`, `dmesg` GTT memory sizing (`GTT memory ready`), and the active `vm.compaction_proactiveness` / `vm.compact_unevictable_allowed` sysctl values. |
| `ujust strix-halo-reset` | Framework Desktop only | Removes the Strix Halo kernel arguments with `rpm-ostree kargs --delete-if-present`, removes `/etc/sysctl.d/90-strix-halo.conf`, and reloads `sysctl`. |

After running `ujust strix-halo-tune` and rebooting on the Framework Desktop, verify GTT sizing:

```bash
ujust strix-halo-status
```

Expect `dmesg | grep "GTT memory ready"` to report `131072M`.

## GNOME Shell Extensions

`build/40-gnome-extensions.sh` installs and enables the following pinned, SHA-256-verified GNOME Shell extensions system-wide (defaults via `zz1-custom-extensions.gschema.override`; existing user `dconf` choices are preserved):

- **From `extensions.gnome.org`:**
  - `caffeine@patapon.info` (`version_tag=76057`)
  - `blur-my-shell@aunetx` (`version_tag=75939`)
  - `dash-to-dock@micxgx.gmail.com` (`version_tag=79422`)
  - `appindicatorsupport@rgcjonas.gmail.com` (`version_tag=75340`)
  - `gsconnect@andyholmes.github.io` (`version_tag=76737`)
  - `logomenu@aryan_k` (`version_tag=75631`)
- **From `projectbluefin/bluefin-bling` (`69e10ef9f988513c20a5a3e185a3b879d3c79ed5`):**
  - `extensions/power-status-color`
  - `extensions/syncthing-toggle`

## Flatpak Preinstalls

In addition to upstream `projectbluefin/common` preinstalls, `custom/flatpaks/default.preinstall` declares the following Flathub apps (`Branch=stable`):

- `org.gnome.Loupe`
- `com.visualstudio.code`
- `com.google.Chrome`
- `com.slack.Slack`
- `com.discordapp.Discord`
- `de.haeckerfelix.Shortwave`

## Live Desktop & Installer ISOs

Choose the boot media that fits your workflow:

- **Real Live GNOME Desktop ISO (recommended for trying or installing on any x86_64 PC):** Boots into a full `bluefin-wtg` GNOME live session with **"Install to Hard Drive"** (Anaconda Web UI configured to install `ghcr.io/wtg-codes/bluefin-wtg:<tag>`). Built by the **`Build Live ISO`** GitHub Actions workflow (`.github/workflows/build-live-iso.yml`) using [Titanoboa](https://github.com/ublue-os/titanoboa) and `iso/live/` (`Containerfile`, `build-live.sh`, `iso.yaml`, including Safe Graphics / `nomodeset`). It runs both manually (`workflow_dispatch`, optional `tag` input defaulting to `stable-testing`) **and automatically** whenever `:stable` is promoted (`Execute Release` succeeds) or a GitHub Release is published (building `bluefin-wtg-stable-live.iso`). Download the `bluefin-wtg-<tag>-live-iso` artifact (`bluefin-wtg-<tag>-live.iso` + `.sha256`, retained for 7 days).
- **Lightweight Interactive Anaconda Installer ISO:** Bootable installer generated by `bootc-image-builder` (not a live GNOME desktop session). Build it locally with `just build-iso` below, or dispatch the manual **`Build Installer ISO`** GitHub Actions workflow (`.github/workflows/build-iso.yml`, `workflow_dispatch`, optional `tag` input defaulting to `stable-testing`) and download the `bluefin-wtg-<tag>-install-iso` artifact (`output/bootiso/install.iso`, retained for 7 days).
- **Upstream Live Desktop path:** Alternatively, boot an official Fedora Silverblue 44 or Bluefin Live ISO, complete the install, then run `sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable-testing` (or `:stable`) and reboot.

### Build an installer ISO locally

Testing channel:

```bash
just build-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
```

Stable channel (after promotion):

```bash
just build-iso ghcr.io/wtg-codes/bluefin-wtg stable
```

The generated ISO is written to `output/bootiso/install.iso`.

> **Kickstart safety:** `iso/iso.toml` keeps an explicit interactive kickstart table. Do not remove it — without a kickstart table, `bootc-image-builder` injects `clearpart --all` and wipes the first disk without asking.

### Smoke test in QEMU

```bash
just run-vm-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing
```

`just run-vm-iso` boots `output/bootiso/install.iso` against a scratch disk (`output/iso/target.qcow2`). Disk images can also be built and tested with `just build-qcow2` and `just run-vm-qcow2`.

### Write to a USB drive

Verify the target block device path (e.g. `lsblk`) before running `dd`:

```bash
sudo dd if=output/bootiso/install.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

## Release Promotion

This repository uses the two-branch `finpilot` promotion model:

1. **`main` → `:stable-testing` (and `:testing`):** Every push to `main` triggers `.github/workflows/build-image.yml`, which builds, signs (keyless OIDC Cosign), and pushes `ghcr.io/wtg-codes/bluefin-wtg:stable-testing` and `:testing`.
2. **Promotion PR (`main` → `stable`):** `.github/workflows/promote-main-to-stable.yml` opens a squash promotion PR weekly on **Tuesdays at 04:00 UTC** (or via manual `workflow_dispatch`). While a promotion PR is open, subsequent green `main` builds refresh it automatically.
3. **Human merge → `:stable`:** Merge the promotion PR manually in the GitHub UI (manual merges are required so GitHub triggers downstream workflows). `.github/workflows/execute-release.yml` verifies the release gate and promotes the exact signed candidate digest to `:stable` — it does **not** rebuild the image. Once `Execute Release` succeeds (or when a GitHub Release is published), `.github/workflows/build-live-iso.yml` automatically builds `bluefin-wtg-stable-live.iso`.

**Branch protection (GitHub Rulesets):** `main` and `stable` are protected against deletion, force-pushes, and direct pushes (PR required), and `main` additionally requires all 7 PR CI checks to pass before merge (kept `main`-only so `stable` promotion PRs are not blocked by `main`-only checks; Repository Admin bypass is enabled for maintenance).

## Local Development Checks

```bash
just check
shellcheck build/*.sh
just validate-brewfiles
just validate-flatpaks
just test-unit
```

`just test-unit` runs both `tests/contract` (identity, `image-info.json`, and contract invariants) and `tests/template` (overlay ordering, package installation, and `Justfile` behavior). `bats` is required to run the test suite locally.
