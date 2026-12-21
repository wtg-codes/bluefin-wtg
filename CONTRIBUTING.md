# CONTRIBUTING

Thanks for helping out!

Check the [Contributing Guide](https://docs.projectbluefin.io/contributing) for contribution information.

This repository is for building the images, you are probably looking for [@projectbluefin/common](https://github.com/projectbluefin/common) to change something in Bluefin. Make sure you check [the architecture diagram](https://docs.projectbluefin.io/contributing#understanding-bluefins-architecture).

Use the shared [label workflow](https://github.com/projectbluefin/common/blob/main/docs/skills/label-workflow.md):
humans triage and approve, and agents work only on assigned or
`3-clanker-queue` issues. Clankers only transports Hive assignments; keep
template-specific ownership local.

## Repository Rulesets

Branch protection is enforced via two GitHub Repository Rulesets:

- **`30023845` (`main-and-stable-protection`):** Targets `refs/heads/main` and `refs/heads/stable`. Requires pull requests (0 required approving reviews), blocks deletions, and blocks force-pushes. Repository Admin bypass is enabled for maintenance.
- **`30023846` (`main-required-status-checks`):** Targets `refs/heads/main` only (so `stable` promotion PRs are not blocked by `main`-only checks). Requires these exact 7 check-run contexts to pass before merge (non-strict up-to-date policy), with Repository Admin bypass enabled:
  - `BATS unit tests`
  - `PR image build`
  - `validate`
  - `Validate Brewfiles`
  - `Validate Flatpaks`
  - `Validate Justfiles`
  - `Validate Renovate config / Validate Renovate config`
