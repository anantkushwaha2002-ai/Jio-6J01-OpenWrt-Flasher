# JioRouter AX6000 `6J01` Series - 1-Click OpenWrt Auto Flasher (Windows)

[![Platform](https://img.shields.io/badge/Platform-Windows%2010%2F11-0078D6?style=for-the-badge)](Start_6J01_Auto_Flash.bat)
[![Target](https://img.shields.io/badge/OpenWrt-25.12.6%20MT7986A-00B5E2?style=for-the-badge)](https://openwrt.org/)
[![Router Series](https://img.shields.io/badge/JioRouter-6J01%20%286201%2F6401%2F6601%2F6701%29-0F4C81?style=for-the-badge)](#-supported-routers)

Automated **1-click Windows flasher** to safely backup stock NAND partitions, unlock Root SSH, and flash **OpenWrt 25.12.6** onto **JioRouter AX6000 `6J01` series (`MediaTek Filogic MT7986A`)** routers without modifying the stock `ubi` slot.

---

## Supported Routers

| Series | Models | SoC / Target | Default IP | Default Post-Reset WebUI Password |
| :--- | :--- | :--- | :--- | :--- |
| **JioRouter `6J01`** | `JIDU6201`, `JIDU6401`, `JIDU6601`, `JIDU6701` | MediaTek `MT7986A` (`mediatek/filogic`) | `192.168.31.1` | `Admin@2002` *(or custom password)* |

> **Critical Hardware Warning:** Never use `6J11` Qualcomm (`ipq95xx`) images or `flash_6j11_firmware.sh` on a `6J01` router, or vice-versa. This flasher checks `/proc/mtd` and automatically aborts if `ubi2` is missing or `rootfs_1` (`6J11`) is detected.

---

## Included Files

| File | Purpose |
| :--- | :--- |
| [`Start_6J01_Auto_Flash.bat`](Start_6J01_Auto_Flash.bat) | Master 1-click Windows launcher (auto-checks Python 3 + `requests` + `pyreadline3` + `scp.exe`) |
| [`maxshell_daddy.py`](maxshell_daddy.py) | Stock Jio WCGI JSON-RPC (`setDosPreventions`) Root SSH unlocker |
| [`flash_6j01_firmware.sh`](flash_6j01_firmware.sh) | On-router pre-flight check, `ubiformat /dev/mtd6` (`ubi2`), `fdt rm /signature` U-Boot env setup |
| [`plink.exe`](plink.exe) | Bundled PuTTY CLI SSH client for automated backup & flash |
| `openwrt-25.12.6-mediatek-filogic-jiorouter_ax6000-jidu6j01-initramfs-factory.ubi` | Initial OpenWrt RAM boot image written to `ubi2` |
| `openwrt-25.12.6-mediatek-filogic-jiorouter_ax6000-jidu6j01-squashfs-sysupgrade.bin` | Permanent OpenWrt flash image uploaded via LuCI |

---

## How the 4-Step Auto Flow Works

```mermaid
flowchart LR
    S0["Step 0/4: Check Python 3, requests, scp, SHA-256"] --> S1["Step 1/4: Unlock Root SSH via maxshell_daddy.py"]
    S1 --> S2["Step 2/4: Verify ubi2 & Backup all MTDs + bootpass"]
    S2 --> S3["Step 3/4: Upload /tmp/jidu-factory.ubi & Flash ubi2 + Bootcmd"]
    S3 --> S4["Step 4/4: Boot OpenWrt 192.168.1.1 -> LuCI Sysupgrade"]
```

1. **Before running:** Reset or connect PC LAN cable to the Jio `6J01` router (`192.168.31.1`) and complete the initial router setup wizard setting the WebUI admin password to `Admin@2002` (or enter your current password when prompted).
2. Double-click **`Start_6J01_Auto_Flash.bat`**.
3. Wait for automatic backup (`backups\6J01_Backup_YYYYMMDD_HHMMSS\`), SHA-256 verified flash to `ubi2`, and reboot into OpenWrt (`192.168.1.1`).
4. When LuCI opens at `http://192.168.1.1/cgi-bin/luci/admin/system/flash`, log in (`root`, blank password) and flash:
   `openwrt-25.12.6-mediatek-filogic-jiorouter_ax6000-jidu6j01-squashfs-sysupgrade.bin`.

---

## If Stock Firmware Is `R3.2.3+` (SSH Exploit Patched)

Stock `6J01` builds **below `R3.2.3`** allow software SSH unlock via `maxshell_daddy.py`.
If your `JIDU6401` ships with **`R3.2.3` or newer**, Jio patched the `/WCGI` command injection bug. In that case:
- Connect a **3.3V USB-to-TTL UART** adapter (`TX` / `RX` / `GND` at `115200` baud) on the `JIDU6401` motherboard.
- Stop U-Boot using the router's `bootpass` (or stock U-Boot credentials) and TFTP-boot `openwrt-...-initramfs-kernel.bin` / flash `initramfs-factory.ubi` into `ubi2`.

---

## Credits

- OpenWrt & JioRouter `6J01` research: `the-diy-daddy/6j01_6j11` & `wpfyorg/idu-unlock`.
