# Live GNOME Desktop USB Guide

Boot a full `bluefin-wtg` GNOME desktop from a USB drive on any x86_64 PC — test hardware, run tools with persistent storage, or install cleanly to disk.

```mermaid
flowchart LR
    Zip["1. Download .zip (Actions Artifacts)"] --> Iso["2. Extract .iso + .sha256"]
    Iso --> Flash["3. Flash to USB drive"]
    Flash --> Boot["4. First Boot (Stateless Live)"]
    Boot --> Persist["5. Run ujust persistence"]
    Persist --> Reboot["6. Reboot (Auto-defaults to Persistent USB)"]
    Reboot --> Tools["Optional: ujust hardware-check / ujust live-export / ujust install-os"]
```

## Choose Your Image

| Image | Best For | Size | Where to Download |
| --- | --- | --- | --- |
| **Live USB (Stateless)** | Quick hardware check or clean one-off session | ~3.5 GB | [**Build Live ISO**](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml) (`*-live-usb`) |
| **Live USB (Persistent)** | Daily portable lab on a 64 GB+ USB stick (keeps apps & files) | ~3.5 GB + free space | Same ISO + run `ujust persistence` on first boot |
| **Lightweight Installer ISO** | Small headless install with no live GNOME desktop | Smaller | [**Build Installer ISO**](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-iso.yml) (`*-installer-usb`) |

> [!NOTE]
> GitHub caps Release assets at 2 GB, so the ~3.5 GB Live ISO lives in **GitHub Actions Artifacts** (90-day retention). Every Actions artifact is wrapped in a `.zip` stored with `compression-level: 0` (no redundant re-compression). **Extract the `.zip` first** before opening the `.iso` in Impression or Fedora Media Writer.

---

## Step 1: Download, Verify, and Flash

1. Open the [**Build Live ISO** workflow](https://github.com/wtg-codes/bluefin-wtg/actions/workflows/build-live-iso.yml) and pick the latest green run (`stable` builds automatically on promotion/release; `workflow_dispatch` builds any tag).
2. Scroll to **Artifacts** and download **`bluefin-wtg-<tag>-live-usb`**.

### Fastest Path — One Command (Unzip + Verify + Flash + Persistence)

Run this single script from the repo root (replace `/dev/sdX` after checking `lsblk`). It unzips the archive, verifies SHA-256, unmounts the USB stick, flashes it, creates `LIVE_PERSIST` across the remaining free space, and flips UEFI GRUB's default to **`Bluefin-WTG Live (Persistent USB)`**:

```bash
sudo ./iso/live/flash-live-usb.sh ~/Downloads/bluefin-wtg-stable-testing-live-usb.zip /dev/sdX
```

*(Pass `--no-persist` to flash only, or pass an already-extracted `.iso` path.)*

### Manual Path

1. Extract the `.zip` and verify the checksum:

```bash
unzip bluefin-wtg-stable-testing-live-usb.zip
sha256sum -c bluefin-wtg-stable-testing-live.iso.sha256
```

2. Write the **extracted `.iso`** to your USB stick using any of:
   - **Impression** or **Fedora Media Writer** (recommended GUI)
   - **Ventoy** (copy the extracted `.iso` onto the Ventoy partition)
   - **`dd`** (verify your USB device path with `lsblk` first):

```bash
sudo dd if=bluefin-wtg-stable-testing-live.iso of=/dev/sdX bs=4M status=progress oflag=sync
```

---

## Step 2: Enable Persistent Storage (64 GB+ USB Stick)

Without persistence, changes live in a small RAM overlay and disappear on reboot.

### Option A — One Command on First Boot (Recommended)

1. Boot from the USB drive (starts in **Bluefin-WTG Live**).
2. In the terminal welcome banner, run:

```bash
ujust persistence
```

3. Confirm when prompted. `ujust persistence`:
   - Auto-detects the removable USB drive backing the live session.
   - Claims the remaining unallocated space as an ext4 **`LIVE_PERSIST`** partition.
   - Creates `LiveOS/overlayfs` and `LiveOS/ovlwork` (required by `dracut` `dmsquash-live`).
   - Flips the USB's UEFI GRUB default from entry `0` to entry `1` (**`Bluefin-WTG Live (Persistent USB)`**).
   - Offers to reboot straight into your persistent session.

### Option B — Prepare Before Booting (From Another Linux Machine)

After flashing the ISO to `/dev/sdX`, run:

```bash
sudo ./iso/live/setup-usb-persistence.sh /dev/sdX
```

This performs the exact same safe `LIVE_PERSIST` partition + UEFI GRUB default switch from your host machine.

---

## GRUB Boot Menu Reference

| Entry | Label | Default | What It Does |
| --- | --- | --- | --- |
| `0` | **`Bluefin-WTG Live`** | Before persistence | Stateless RAM-only boot (zero delay on uninitialized USB/VMs). |
| `1` | **`Bluefin-WTG Live (Persistent USB)`** | **After `ujust persistence`** | Mounts `LIVE_PERSIST` as the OverlayFS root so apps, Flatpaks, and files survive reboots. |
| `2` | **`Bluefin-WTG Live (Safe Graphics)`** | Manual fallback | Stateless boot with `nomodeset` for tricky GPUs. |

---

## Live Session Tools & Installing to Disk

First login opens the **bluefin-wtg terminal welcome banner** (no auto-opened installer modal). The **Install to Hard Drive** app icon remains available in the launcher, and these `ujust` commands are built in:

| Command | Purpose |
| --- | --- |
| `ujust hardware-check` | Read-only `PASS / WARN / FAIL` report for Wi-Fi, Ethernet, Bluetooth, PipeWire audio/mic, GPU/GTT/Vulkan, NPU, camera, power/sleep, and persistence. |
| `ujust persistence` | One-command `LIVE_PERSIST` setup + automatic UEFI GRUB default switch. |
| `ujust live-export` | Exports safe user folders (`Documents`, `Downloads`, `.config/git`, `.ssh` permissions preserved) and `/org/gnome/desktop/` `dconf` settings to `LIVE_PERSIST` (never clones `liveuser` system state). |
| `ujust live-import` | Restores an exported bundle onto an installed machine, backing up conflicting files first. |
| `ujust install-os` | Launches Anaconda Web UI (`liveinst`) to install the clean base `ghcr.io/wtg-codes/bluefin-wtg:<tag>` image (zero live-only files land on the installed OS). |

> [!TIP]
> **`bootc upgrade`** only applies to an installed system, not a Live USB overlay. Use the Live USB to verify hardware and try tools, then run `ujust install-os` when you're ready to commit to a machine.
