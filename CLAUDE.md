# E-paper frames: read this first

There are two frames with **two separate Raspberry Pi Zero 2 W "brains"**. Keep them separate.

| | Small frame | Big frame |
|---|---|---|
| Panel | Waveshare 7.3" Spectra 6 (E6), 800×480 + Waveshare 7.3" HAT | Waveshare 13.3" (E), 1200×1600 + 13.3" HAT+ (dual CS) |
| Pi hostname | `inkypi` | `hogwartsBar` |
| IPv4 / IPv6 link-local | 192.168.0.168 / `fe80::8aa2:9eff:fe59:7168%en0` | 192.168.0.164 / `fe80::8aa2:9eff:fe52:9e4%en0` |
| Software | **upstream InkyPi** in `~/InkyPi` (port 80), `display_type: epd7in3e` | **magicFrameBar** (`../magicFrameBar`), service `magicframebar`, port 5000 |
| Login | `pi`, SSH key from this Mac | `pi`, SSH key from this Mac |

This repo's 13.3" commits (Feb 2026) came from when the small Pi was briefly used for the 13.3" panel. The big frame now runs magicFrameBar instead.

## Gotchas (each one cost hours)

1. **The "busy forever / refresh does nothing" loop on the small frame: SPI pins left in GPIO mode.**
   The 13.3" driver's C library (`DEV_Config_*.so`, bcm2835) switches GPIO10 (MOSI) and GPIO11 (SCLK) to plain outputs. The 7.3" driver uses kernel `spidev`, so after that, nothing reaches the panel: BUSY never changes, and the driver reports success in about 2 s.
   - Check: `pinctrl get 10,11` must show `a0` (SPI0_MOSI / SPI0_SCLK).
   - Fix: `sudo pinctrl set 10,11 a0`, or reboot. Never load `epd13in3E` on the small Pi.
2. **Fake success.** A real refresh takes about 45 s on the 7.3" panel and BUSY goes low (0 = busy) for most of it. A refresh reported as done in 2 s means the panel received nothing.
3. **Wrong driver.** The small Pi had `display_type: epd13in3E` at 1600×1200. Correct is `epd7in3e` at 800×480, with Waveshare's stock `epd7in3e.py` + `epdconfig.py` (copied from `~/e-Paper/RaspberryPi_JetsonNano/python/lib/waveshare_epd/`). The old 13.3" config is backed up on the small Pi in `~/inkypi-backup-13in3E/`.
4. **`src/config/device.json` on the Pi is owned by root.** Edit it with `sudo`.
5. **The Mac can't open `http://192.168.0.x`** because Cloudflare WARP routes 192.168.0.0/16 into its tunnel (company-managed, don't change it). Options:
   - Use a phone on the home Wi-Fi: http://192.168.0.168 (small) / http://192.168.0.164:5000 (big).
   - From the Mac, use SSH over IPv6 link-local, or a tunnel: `ssh -f -N -L 8080:localhost:80 "pi@fe80::8aa2:9eff:fe59:7168%en0"`, then http://localhost:8080.
   - Or plug in the USB cable (below): `http://inkypi.local` / `http://hogwartsbar.local:5000` then work over USB even with WARP on.
6. **`../*.expect` deploy scripts target 192.168.0.168 = the SMALL Pi.** Running them pushes the 13.3" setup onto it.
7. **Big frame:** its "busy" problem was different. Waveshare's 13.3" C library sends SPI too fast. See `../magicFrameBar/CLAUDE.md`.
8. **Diagnosing BUSY (GPIO24):** trace it with `pinctrl lev 24` while refreshing. To tell whether the panel drives it or it's floating, try `sudo pinctrl set 24 ip pu` / `pd` and see if the level follows.
9. **Pi boots (green LED flickers) but never joins Wi-Fi** (big Pi, 2026-12-15, after its power ran out). Steps that worked, in order:
   - **Confirm it's really absent.** On the Mac: `ping6 -c3 ff02::1%en0`, then `ndp -an | grep 88:a2:9e`. Both Pis' hardware IDs start with `88:a2:9e`: the small one ends `59:71:68`, the big one `52:09:e4`. Or sweep from the other Pi: `for i in $(seq 1 254); do ping -c1 -W1 192.168.0.$i >/dev/null & done; wait; ip neigh | grep -i 88:a2:9e`.
   - **Fix: re-run first-boot setup from the card.** Put the card in the Mac (only the FAT `bootfs` part mounts, and that's enough). In `bootfs/meta-data`, change `instance-id` (for example, add `-2` to the end), put the card back, and power the Pi from the **wall charger into PWR**. cloud-init then re-applies `network-config` (Wi-Fi "Pigi's home") and the user. The big Pi was back in 5 minutes.
     - Side effect: a new SSH host key, so run `ssh-keygen -R "fe80::…%en0"`.
     - Harmless error: `cloud-init status` shows an error, because re-installing `avahi-daemon` fails.
     - Unknown: whether the fresh Wi-Fi setup or the wall charger fixed it. Before that, the Pi had been on the Mac's USB or another power source.
   - **Doesn't help, so skip it:**
     - Moving it next to the router.
     - USB "gadget" login (`dtoverlay=dwc2` + `modules-load=dwc2,g_ether`). The Mac saw "Raspberry Pi USB Gadget", but the link stayed inactive, because the Pi's networking never started.
     - Reading the ext4 root partition on this Mac. That needs sudo plus e2fsprogs, and Homebrew here is too old to build it.
   - To get evidence from a Pi that never reaches the network: put `bootcmd: [[sh, /boot/firmware/diag.sh, x]]` in `bootfs/user-data`, with a script that writes `systemctl --failed`, `nmcli dev status` and `journalctl -b` into `/boot/firmware/`. Then read the file from the Mac. Remove it afterwards.
   - The big Pi keeps logs across reboots now (`journalctl -b -1`). The small Pi still keeps them in RAM only.

## USB backup link (works without Wi-Fi), set up 2026-12-20

Both Pis also act as a USB network adapter. To use it, plug a **data** cable from the Mac into the Pi's **middle "USB" port**, not "PWR IN". The cable powers the Pi too. Then:
- small frame: `http://inkypi.local`
- big frame: `http://hogwartsbar.local:5000`
- SSH: `ssh pi@inkypi.local`

Wi-Fi is untouched, and both links run side by side. When the Pi has Wi-Fi, Wi-Fi stays its main route. With no Wi-Fi (e.g. at the office) the Pi is still fully usable over the cable. Tested with the Pi's Wi-Fi turned off: a refresh over USB only worked, and Wi-Fi came back by itself afterwards.

Setup lives in `pi-setup/usb-backup/` (`sudo bash install.sh 01` small / `02` big, then reboot). Originals are in `~/usb-gadget-backup/` on each Pi.

| | small (`01`) | big (`02`) |
|---|---|---|
| Pi USB MAC / IPv6 link-local | 02:1e:44:00:01:02 / `fe80::1e:44ff:fe00:102` | 02:1e:44:00:02:02 / `fe80::1e:44ff:fe00:202` |
| Mac-side adapter MAC | 02:1e:44:00:01:01 | 02:1e:44:00:02:01 |

### USB gotchas
1. **Use NCM, not `g_ether`.** With `g_ether` (ECM/RNDIS) the Mac created an interface and received the Pi's packets, but nothing the Mac sent arrived (Pi RX 1 packet vs Mac TX 161). macOS handles CDC-NCM natively. This kernel has no `g_ncm` module, so `usb-ncm-gadget.sh` builds the gadget via configfs (`libcomposite` + `usb_f_ncm`), run at boot by `usb-ncm-gadget.service`.
2. **Charge-only cables look alive.** The green LED lights, but the Pi's `/sys/class/udc/*/state` stays `not attached` and the Mac shows no new USB device. Swap the cable. A working link shows `configured` on the Pi and a new `enNN` on the Mac with ether `02:1e:44:00:0N:01`.
3. **Force device mode:** use `dtoverlay=dwc2,dr_mode=peripheral`, not plain `dtoverlay=dwc2` (OTG auto-detect). The existing `dtoverlay=dwc2,dr_mode=host` line in config.txt is under `[cm5]` and doesn't apply to the Zero.
4. **The Mac sends from its Wi-Fi IP over the cable.** For `inkypi.local` → 169.254.x it uses source 192.168.0.x. With the Pi's Wi-Fi off, replies had nowhere to go and requests hung. Fix: `usb-gadget` has a fallback default route `0.0.0.0/0 metric 2000` on usb0 (Wi-Fi's is metric 600, so it wins when present).
5. **No DHCP or gateway on usb0** (`ipv4.method link-local`), so the Mac never routes its internet through the Pi.
6. **InkyPi listens on IPv4 only:** `http://[fe80::…]` fails, use the `.local` name or 169.254 address. SSH works on both.
7. **Plugging or unplugging the data cable can restart the Pi** (brief power dip). Give it about a minute.
8. **Test offline safely:** before `sudo nmcli radio wifi off`, run `sudo systemd-run --on-active=150 nmcli radio wifi on` so Wi-Fi comes back on its own.

## Test a refresh from the Pi itself
```bash
curl -s -X POST -F plugin_id=clock http://localhost/update_now   # small frame (InkyPi)
```
