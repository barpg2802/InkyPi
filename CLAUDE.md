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
   - Bluetooth/USB never show the Pi: a Pi Zero's USB port is power-only here.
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

## Test a refresh from the Pi itself
```bash
curl -s -X POST -F plugin_id=clock http://localhost/update_now   # small frame (InkyPi)
```
