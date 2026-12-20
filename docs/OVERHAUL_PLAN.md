# Overhaul Plan: `projectbluefin/finpilot` Reset

Status: **In progress** on branch `reset/finpilot-overhaul` (Draft PR targeting `main`).

Decision records: `#196` (Option B selected 2026-12-17) and `#197` (in-place reset strategy, no new repository).

## Locked Decisions

- **Base architecture (Option B):** Full in-place reset of `wtg-codes/bluefin-wtg` onto [`projectbluefin/finpilot`](https://github.com/projectbluefin/finpilot) — Fedora Silverblue 44 base, `projectbluefin/common` (`shared` + `bluefin` layers), `ublue-os/brew`, and template build scripts. No `bluefin-dx` port; development tools live inside `agy-box` (`distrobox`) containers rather than on the host.
- **Canonical naming:** `bluefin-wtg` and `wtg-codes` everywhere in the reset tree (`Containerfile`, `Justfile`, workflows, tests, documentation, and `custom/` payloads). All legacy image and repository names are removed from the working tree; historical commits remain untouched in git history.
- **Upstream-owned UI layer:** Overlay `projectbluefin/common`'s `bluefin/` product layer directly onto `/`. Overrides live solely in `custom/files/`; deleting an override restores the upstream Bluefin default.
- **Release model:** `main` builds and publishes `:stable-testing` (and `:testing`) with keyless OIDC Cosign signing. `promote-main-to-stable.yml` opens a squash promotion PR to `stable` (Tuesdays 04:00 UTC or manual dispatch); manually merging that PR promotes the exact signed digest to `:stable` via `execute-release.yml`.
- **Per-machine hardware tuning:** Keep Strix Halo kernel arguments out of the shared image. Ship opt-in `ujust strix-halo-*` recipes so the Framework Desktop can apply them while the Framework Laptop 13 stays untouched.
- **Local ISO builds:** Use `just build-iso` and `just run-vm-iso` with `bootc-image-builder` locally on the Framework Desktop. No ISO CI workflow is added in this reset.

## Issue Disposition (13 Open Issues)

| Issue | Disposition | Summary |
| --- | --- | --- |
| `#196` | Active (Refs) | RFC decision record — Option B (`finpilot` reset) selected and executed. |
| `#197` | Active (Refs) | In-place reset tracking issue for `reset/finpilot-overhaul`, Phase 1 deliverables, and Phase 2 rollout. |
| `#191` | Implemented (Closes) | Opt-in `ujust strix-halo-tune`, `strix-halo-status`, and `strix-halo-reset` recipes with BIOS UMA = 1 GB guidance and `amdgpu.runpm=0` power-cost note. |
| `#192` | Implemented (Closes) | `README.md` retargeted to Framework Desktop (Ryzen AI Max+ 395 / Strix Halo, Radeon 8060S `gfx1151`, 128 GB LPDDR5X-8000, Wi-Fi 7, 5GbE, 2× USB4, 2× DP 2.1, HDMI 2.1, 2× M.2 2280) with Framework Laptop 13 documented as secondary `:stable` client. |
| `#176` | Superseded (close post-merge) | Legacy naming alignment issue — moot once `bluefin-wtg` is published from the `finpilot` template. |
| `#185` | Superseded (close post-merge) | Legacy keepalive workflow timing bug — workflow removed by reset. |
| `#186` | Superseded (close post-merge) | Legacy README/recipe naming drift — replaced by unified `bluefin-wtg` identity and rewritten `README.md`. |
| `#187` | Superseded (close post-merge) | Legacy `build-container-installer` Fedora 45 lorax failure — old ISO workflows removed; replaced by local `just build-iso`. |
| `#188` | Superseded (close post-merge) | Legacy live ISO workflow missing `live` input — old workflow removed. |
| `#189` | Superseded (close post-merge) | Legacy `bats` apt-install failure on Ubuntu 26.04 — replaced by `finpilot` CI workflows. |
| `#190` | Superseded (close post-merge) | Legacy Framework 13 display kargs/gschema overrides — removed by reset. |
| `#193` | Superseded (close post-merge) | Legacy `installation.mdx` drift — Docusaurus site not ported; `README.md` is the single doc source. |
| `#194` | Superseded (close post-merge) | Legacy unsupported docs claims — Docusaurus site and stale docs removed by reset. |

> **Housekeeping rule:** Superseded issues (`#176`, `#185`–`#190`, `#193`, `#194`) stay open until the Draft PR is reviewed and merged.

## Phase 1 Deliverables (`reset/finpilot-overhaul`)

### Base Template & Identity

- Sync `projectbluefin/finpilot` in place (preserving `.git` history).
- Rename literal identity references from `finpilot` / `projectbluefin` to `bluefin-wtg` / `wtg-codes` in:
  - `Containerfile` (`# Name: bluefin-wtg`, `ARG IMAGE_NAME="bluefin-wtg"`, `ARG IMAGE_VENDOR="wtg-codes"`, updated `ARG IMAGE_DESC`)
  - `Justfile` (`IMAGE_NAME`, `REPO_ORG`, vendor fallback, examples)
  - `.github/workflows/{build-image,execute-release,promote-main-to-stable,release-from-build}.yml` (keeping `clean.yml` dynamic via `github.event.repository.name` and upstream `projectbluefin/actions` pins intact)
  - `tests/contract/00-image-info_test.bats` and `tests/template/justfile-*_test.bats`
  - `.agents/skills/{build,ci}/SKILL.md`
- Remove `artifacthub-repo.yml` (`identity_test.bats` skips when absent).

### Overlay & Packages

- `build/10-overlay.sh`: enable `rsync -rvK /ctx/oci/common/bluefin/ /` between `common/shared/` and `ublue-os/brew/` so the overlay order is:
  1. `common/shared`
  2. `common/bluefin`
  3. `ublue-os/brew`
  4. `custom/files`
  5. `custom/config`
- `build/20-packages-and-services.sh`: add `distrobox` to `dnf5 install -y just gum fzf jq distrobox`.
- Update `tests/template/10-overlay_test.bats` and `tests/template/20-packages-and-services_test.bats` to cover the new overlay layer and package list.

### Custom Payloads & `ujust` Recipes

- `custom/files/usr/share/bluefin-wtg/distrobox.ini`: declares `[agy-box]` using `ghcr.io/wtg-codes/agy-box:latest` (`init=false`, `pull=true`, `root=false`, `replace=true`).
- `custom/ujust/setup-workspace.just`: `ujust setup-workspace` runs `distrobox assemble create --file /usr/share/bluefin-wtg/distrobox.ini` and prints next-step hints.
- `custom/ujust/strix-halo.just`: implements `#191` as opt-in per-machine recipes:
  - `ujust strix-halo-tune`: idempotently applies `iommu=pt`, `pcie_aspm.policy=performance`, `amdgpu.runpm=0`, `ttm.pages_limit=33554432`, `ttm.page_pool_size=33554432`, `transparent_hugepage=always`, `numa_balancing=disable`, writes `/etc/sysctl.d/90-strix-halo.conf` (`vm.compaction_proactiveness = 20`, `vm.compact_unevictable_allowed = 1`), reloads `sysctl`, and prints the `amdgpu.runpm=0` power trade-off and BIOS UMA = 1 GB requirement.
  - `ujust strix-halo-status`: prints `/proc/cmdline`, `dmesg` `GTT memory ready` output, and active sysctl values.
  - `ujust strix-halo-reset`: removes the Strix Halo kargs and `/etc/sysctl.d/90-strix-halo.conf`, then reloads `sysctl`.

### Documentation

- `README.md`: rewritten cleanly for `wtg-codes/bluefin-wtg`, covering architecture, Framework Desktop / Laptop 13 specs and BIOS UMA = 1 GB guidance, switching/rollback, `ujust` recipes, local ISO builds, and release promotion.
- `docs/OVERHAUL_PLAN.md`: this document.

## Verification Checklist

- [ ] `just check` passes (including formatting for `custom/ujust/*.just`).
- [ ] `shellcheck build/*.sh` passes.
- [ ] `bash build/validate-brewfiles.sh` and `bash build/validate-flatpaks.sh` pass.
- [ ] Zero hits for legacy image/repository names across the working tree (`--exclude-dir=.git`).
- [ ] Strict repository compliance audit passes with 0 findings.
- [ ] Node 24 GitHub Actions pin check passes with 0 outdated pins.
- [ ] Draft PR opened from `reset/finpilot-overhaul` to `main` with `Refs #196`, `Refs #197`, `Closes #191`, `Closes #192`.
- [ ] All PR CI checks pass 100% green (`unit-tests.yml`, `pr-build.yml` with `bootc container lint --fatal-warnings`, `pr-validation.yml`, and validators) with zero `Node.js 20 is deprecated` annotations.

## Phase 2: Hardware Rollout

1. **Merge & first build:** After review and merge of the reset PR, verify the first `main` build publishes signed `ghcr.io/wtg-codes/bluefin-wtg:stable-testing` with `image-info.json` reporting `bluefin-wtg` / `wtg-codes`.
2. **Framework Desktop (`:stable-testing`):**
   - Set BIOS **UMA frame buffer size to 1 GB**.
   - Switch and reboot: `sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable-testing`.
   - Confirm Bluefin UI, `ujust setup-workspace` (`agy-box`), and `uupd` update loop.
   - Run `ujust strix-halo-tune`, reboot, and verify `ujust strix-halo-status` shows `131072M` GTT memory ready.
3. **Local ISO build & smoke test (Desktop):**
   - Build: `just build-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing`.
   - Smoke test in QEMU: `just run-vm-iso ghcr.io/wtg-codes/bluefin-wtg stable-testing`.
   - Optionally flash a USB installer and verify bare-metal boot and `bootc` origin.
4. **Promote `:stable` & roll out Framework Laptop 13:**
   - Run/wait for `promote-main-to-stable.yml` and manually merge the promotion PR to trigger `execute-release.yml` digest promotion to `:stable`.
   - Switch the Framework Laptop 13: `sudo bootc switch ghcr.io/wtg-codes/bluefin-wtg:stable`. Do **not** run `ujust strix-halo-tune` on the laptop.

## Deferred Post-Reset Queue

Items intentionally excluded from the initial reset PR:

- **GNOME Shell extensions port:** Port Bluefin's extension build script and pinned submodules (`dash-to-dock`, `blur-my-shell`, `appindicatorsupport`, `gsconnect`, `gradia-integration`, `logomenu`, `caffeine`, `bazaar-integration`) as a dedicated build phase.
- **Expanded Flatpak preinstalls:** Audit `common/bluefin`'s preinstalls first, then add missing desktop apps to `custom/flatpaks/default.preinstall`.
- **Brew extras:** Add only packages not already covered by Bluefin's inherited Brewfiles.
- **Optional CI ISO workflow:** If automated ISO artifacts are desired later, add a `workflow_dispatch` workflow running `just build-iso` on `ubuntu-24.04`.
- **Post-merge owner housekeeping:** Delete obsolete pre-reset branches, disable GitHub Pages, remove unused legacy signing secrets (if any), delete legacy GHCR packages, and close superseded issues (`#176`, `#185`–`#190`, `#193`, `#194`).
