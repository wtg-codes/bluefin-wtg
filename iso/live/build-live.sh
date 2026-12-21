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
