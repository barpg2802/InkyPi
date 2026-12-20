#!/bin/bash
# USB backup link for a frame Pi (Pi Zero 2 W): adds a USB-Ethernet (NCM) link next to Wi-Fi.
# Usage (on the Pi, from this folder): sudo bash install.sh 01   # 01 = small frame, 02 = big frame
# Idempotent. Originals are kept in ~pi/usb-gadget-backup/. Needs a reboot afterwards.
set -e
N=${1:?usage: install.sh 01|02}
cd "$(dirname "$0")"
B=/home/pi/usb-gadget-backup
mkdir -p $B
cp -n /boot/firmware/config.txt /boot/firmware/cmdline.txt $B/

# 1. USB controller always in device mode (config.txt ends in an [all] section)
sed -i '/^dtoverlay=dwc2$/d' /boot/firmware/config.txt
grep -qx "dtoverlay=dwc2,dr_mode=peripheral" /boot/firmware/config.txt || echo "dtoverlay=dwc2,dr_mode=peripheral" >> /boot/firmware/config.txt

# 2. Load dwc2 at boot (cmdline.txt must stay one line); g_ether is not used: macOS drops Mac->Pi traffic with it
sed -i 's/ modules-load=dwc2,g_ether//; s/ modules-load=dwc2//' /boot/firmware/cmdline.txt
sed -i '1 s/$/ modules-load=dwc2/' /boot/firmware/cmdline.txt
rm -f /etc/modprobe.d/g_ether.conf

# 3. NCM gadget built at boot; per-frame MAC so the Mac can tell both frames apart
echo "N=$N" > /etc/usb-ncm-gadget.conf
install -m755 usb-ncm-gadget.sh /usr/local/sbin/usb-ncm-gadget
install -m644 usb-ncm-gadget.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable usb-ncm-gadget.service

# 4. usb0: link-local only (no DHCP/gateway for the Mac), plus a fallback default route
#    (metric 2000, Wi-Fi is 600) so replies reach the Mac's Wi-Fi source address when the Pi has no Wi-Fi
nmcli -t -f NAME con show | grep -qx usb-gadget || nmcli con add type ethernet ifname usb0 con-name usb-gadget \
  ipv4.method link-local ipv6.method link-local ipv6.addr-gen-mode eui64 connection.autoconnect yes
nmcli con mod usb-gadget ipv4.routes "0.0.0.0/0 0.0.0.0 2000"

echo "--- config.txt tail:"; tail -2 /boot/firmware/config.txt
echo "--- cmdline.txt:"; cat /boot/firmware/cmdline.txt; echo
echo "Done. Reboot to apply."
