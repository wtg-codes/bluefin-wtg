# Security Policy

## Supported Versions

Only the current container image streams built from this repository receive updates and security fixes:

| Stream / Branch | Image Tag | Support Status |
| --- | --- | --- |
| `stable` | `ghcr.io/wtg-codes/bluefin-wtg:stable` | Supported |
| `main` | `ghcr.io/wtg-codes/bluefin-wtg:stable-testing` | Best-effort (pre-promotion testing) |
| Older digests / pre-reset builds | — | Not supported |

## Reporting a Vulnerability

Please **do not** report security vulnerabilities through public GitHub issues.

Instead, use GitHub's private security advisory form for this repository:

- <https://github.com/wtg-codes/bluefin-wtg/security/advisories/new>

Include a clear description of the issue, the affected image tag or digest, reproduction steps, and any suggested remediation. Expect an initial response as time permits on a best-effort basis.

## Supply-Chain & Verification Notes

- **Pinned inputs:** Base image (`quay.io/fedora-ostree-desktops/silverblue:44`), OCI context layers (`projectbluefin/common`, `ublue-os/brew`), `bootc-image-builder`, QEMU fallback image, and GitHub Actions workflows are pinned by digest or commit SHA.
- **Flathub trust root:** `build/10-overlay.sh` verifies the SHA-256 digest of `flathub.flatpakrepo` before installing it to `/etc/flatpak/remotes.d/`.
- **Image signing:** CI signs published images with Sigstore Cosign using keyless GitHub Actions OIDC (`id-token: write`) and emits build attestations. Promotion workflows (`promote-main-to-stable.yml`) verify the candidate's Cosign identity regexp before promoting a digest to `:stable`.
- **Host transport policy:** Upstream `projectbluefin/common`'s `/etc/containers/policy.json` is kept unmodified, so `00-image-info.sh` does not enforce a static-key sigstore scope for this namespace at `bootc switch` time. Local operators who want strict host-side signature enforcement can configure a scoped policy locally.
- **Container isolation:** Development toolchains run inside `agy-box` (`distrobox`) containers rather than being installed directly on the host OS.
