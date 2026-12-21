#!/usr/bin/env bash

set -euo pipefail

IMAGE_REF="${IMAGE_REF:-ghcr.io/wtg-codes/bluefin-wtg:stable-testing}"

mkdir -p "$(realpath /root)"
mount -o remount,rw /proc/sys || true

# Containerfile sets install_weak_deps=0 globally in /etc/dnf/dnf.conf.
# Enable weak deps here so anaconda-live pulls in the Web UI stack it needs.
dnf5 install -y --setopt=install_weak_deps=1 \
	dracut-live \
	livesys-scripts \
	anaconda-live \
	firefox \
	anaconda-webui \
	cockpit-ws \
	cockpit-bridge \
	libblockdev-btrfs \
	libblockdev-lvm \
	libblockdev-dm \
	grub2-efi-x64-cdboot \
	xorriso \
	isomd5sum

kernel="$(kernel-install list --json pretty | jq -r '.[] | select(.has_kernel == true) | .version' | head -n 1)"
if [[ -z "${kernel}" || "${kernel}" == "null" ]]; then
	echo "ERROR: could not determine installed kernel version" >&2
	exit 1
fi

DRACUT_NO_XATTR=1 dracut -v --force --zstd --reproducible --no-hostonly \
	--add "dmsquash-live dmsquash-live-autooverlay" \
	"/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"

mkdir -p /etc/sysconfig
if [[ -f /etc/sysconfig/livesys ]]; then
	if grep -q '^livesys_session=' /etc/sysconfig/livesys; then
		sed -i 's/^livesys_session=.*/livesys_session=gnome/' /etc/sysconfig/livesys
	else
		printf '\nlivesys_session=gnome\n' >>/etc/sysconfig/livesys
	fi
else
	printf 'livesys_session=gnome\n' >/etc/sysconfig/livesys
fi
systemctl enable livesys.service livesys-late.service

mkdir -p /boot/efi
cp -av /usr/lib/efi/*/*/EFI /boot/efi/
cp -v /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi

mkdir -p /var/lib/rpm-state /usr/share/anaconda
cat >/usr/share/anaconda/interactive-defaults.ks <<EOF
ostreecontainer --url=${IMAGE_REF} --no-signature-verification
EOF

cat >/etc/systemd/system/var-tmp.mount <<'EOF'
[Unit]
Description=Temporary Directory (/var/tmp)
DefaultDependencies=no
Conflicts=umount.target
Before=local-fs.target umount.target

[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=50%,nr_inodes=1m,x-systemd.graceful-option=usrquota

[Install]
WantedBy=local-fs.target
EOF
systemctl enable var-tmp.mount

rm -f /etc/localtime
systemd-firstboot --timezone UTC

install -d -m 0755 /usr/lib/bootc-image-builder
cp -v /src/iso.yaml /usr/lib/bootc-image-builder/iso.yaml

cat >/usr/bin/bluefin-wtg-live-welcome <<'EOF'
#!/usr/bin/env bash

set -euo pipefail

root_avail="$(df -h --output=avail / | awk 'NR==2 { print $1 }')"
persist_src="$(findmnt -n -o SOURCE /run/initramfs/overlayfs 2>/dev/null || true)"
persist_src="${persist_src%%\[*}"
persist_label=""
if [[ -n "${persist_src}" ]]; then
	persist_label="$(blkid -s LABEL -o value "${persist_src}" 2>/dev/null || true)"
fi

persist_nudge=""
if [[ "${persist_label}" == "LIVE_PERSIST" ]]; then
	persist_status="ACTIVE (${persist_src}, label LIVE_PERSIST)"
elif [[ -e /dev/disk/by-label/LIVE_PERSIST ]]; then
	persist_status="INACTIVE (LIVE_PERSIST present, booted RAM-only)"
	persist_nudge="  Tip: Reboot and select 'Bluefin-WTG Live (Persistent USB)' in GRUB."
else
	persist_status="RAM-only fallback (no LIVE_PERSIST partition detected)"
	persist_nudge="  Tip: Run 'ujust persistence' (Claim free USB space for persistent storage, then reboot)."
fi

if command -v clear >/dev/null 2>&1 && [[ -t 1 ]]; then
	clear
fi

cat <<BANNER
================================================================
  bluefin-wtg Live USB
================================================================
  Persistence : ${persist_status}
  Free on /   : ${root_avail:-unknown}
BANNER
if [[ -n "${persist_nudge}" ]]; then
	printf '%s\n' "${persist_nudge}"
fi
cat <<BANNER

  Quick commands:
    ujust persistence        Claim free USB space for persistent storage, then reboot
    ujust hardware-check     Wi-Fi / BT / Audio / GPU / NPU / Camera / Sleep
    ujust setup-workspace    Install agy-box-manager and start an isolated lab
    ujust install-os         Launch liveinst clean installer when ready
    ujust strix-halo-status  Check Strix Halo GTT memory on Framework Desktop
================================================================
BANNER

exec "${SHELL:-/bin/bash}"
EOF
chmod 0755 /usr/bin/bluefin-wtg-live-welcome

install -d -m 0755 /etc/skel/.config/autostart
shopt -s nullglob
for f in /etc/xdg/autostart/*welcome*.desktop /etc/xdg/autostart/*liveinst*.desktop /etc/xdg/autostart/*anaconda*.desktop; do
	base="$(basename "${f}")"
	if [[ "${base}" == "bluefin-wtg-live-welcome.desktop" ]]; then
		continue
	fi
	cat >"/etc/skel/.config/autostart/${base}" <<'EOF'
[Desktop Entry]
Type=Application
Hidden=true
EOF
done
shopt -u nullglob

# Prevent livesys-gnome from copying org.fedoraproject.welcome-screen.desktop
# into /home/liveuser/.config/autostart/ at boot (keeps liveinst.desktop intact).
rm -f /usr/share/applications/org.fedoraproject.welcome-screen.desktop \
	/usr/share/anaconda/gnome/org.fedoraproject.welcome-screen.desktop \
	/etc/xdg/autostart/org.fedoraproject.welcome-screen.desktop
if [[ -f /usr/libexec/livesys/sessions.d/livesys-gnome ]]; then
	sed -i '/welcome-screen/d' /usr/libexec/livesys/sessions.d/livesys-gnome
fi

cat >/etc/skel/.config/autostart/bluefin-wtg-live-welcome.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=bluefin-wtg Live Welcome
Comment=Open the bluefin-wtg Live USB status banner and quick commands
Exec=/usr/bin/bluefin-wtg-live-welcome
Icon=utilities-terminal
Terminal=true
X-GNOME-Autostart-enabled=true
EOF
