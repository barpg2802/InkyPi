#!/bin/bash
# USB-Ethernet gadget (CDC-NCM) for macOS: macOS drops host->device traffic with g_ether's ECM.
# Installed as /usr/local/sbin/usb-ncm-gadget, run at boot by usb-ncm-gadget.service.
# MAC suffix (01 small frame, 02 big frame) comes from /etc/usb-ncm-gadget.conf.
set -e
. /etc/usb-ncm-gadget.conf   # N=01|02
G=/sys/kernel/config/usb_gadget/frame
modprobe libcomposite
[ -d $G ] && exit 0
mkdir -p $G && cd $G
echo 0x1d6b > idVendor          # Linux Foundation
echo 0x0104 > idProduct         # Multifunction Composite Gadget
echo 0x0100 > bcdDevice
mkdir -p strings/0x409
echo "frame$N"        > strings/0x409/serialnumber
echo "Pi"             > strings/0x409/manufacturer
echo "$(hostname) USB" > strings/0x409/product
mkdir -p configs/c.1/strings/0x409
echo "NCM" > configs/c.1/strings/0x409/configuration
echo 250 > configs/c.1/MaxPower
mkdir -p functions/ncm.usb0
echo "02:1e:44:00:$N:01" > functions/ncm.usb0/host_addr
echo "02:1e:44:00:$N:02" > functions/ncm.usb0/dev_addr
ln -s functions/ncm.usb0 configs/c.1/
ls /sys/class/udc | head -1 > UDC
