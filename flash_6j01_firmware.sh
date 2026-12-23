#!/bin/sh
set -eu

EXPECTED_SHA="$(printf '%s' "${1:-}" | tr 'A-Z' 'a-z')"
IMG="/tmp/jidu-factory.ubi"

echo "=== JioRouter 6J01 (MediaTek MT7986A) OpenWrt Flasher ==="

if [ ! -f "$IMG" ]; then
    echo "[-] ERROR: Firmware image $IMG not found on router!"
    exit 1
fi

for cmd in sed head wc sha256sum ubidetach ubiformat ubiattach fw_setenv fw_printenv reboot; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[-] ERROR: Required router utility '$cmd' not found!"
        exit 1
    fi
done

# Pre-flight hardware/partition guard: allow ONLY Jio 6J01 series (MediaTek MT7986A)
if grep -q '"rootfs_1"' /proc/mtd 2>/dev/null; then
    echo "[-] ERROR: Detected 'rootfs_1' in /proc/mtd (this looks like a 6J11 Qualcomm router, NOT 6J01)!"
    echo "    Aborting safely before touching flash."
    exit 1
fi

if [ -r /tmp/deviceModel ]; then
    DEV_MODEL="$(tr -d ' \r\n\t' < /tmp/deviceModel 2>/dev/null | tr 'a-z' 'A-Z' || true)"
    case "$DEV_MODEL" in
        ""|JIDU6J01|JIDU6201|JIDU6401|JIDU6601|JIDU6701) ;;
        *)
            echo "[-] ERROR: Connected router model '$DEV_MODEL' is NOT supported by the 6J01 flasher!"
            echo "    Supported 6J01 models: JIDU6J01, JIDU6201, JIDU6401, JIDU6601, JIDU6701 (NOT 6101 or 6J11)."
            exit 1
            ;;
    esac
    if [ -n "$DEV_MODEL" ]; then
        echo "[+] Router hardware model verified: $DEV_MODEL"
    fi
fi

DEV="$(sed -n 's/^\(mtd[0-9]*\):.*"ubi2".*/\1/p' /proc/mtd | head -n 1)"
if [ -z "$DEV" ] || [ ! -e "/dev/$DEV" ]; then
    echo "[-] ERROR: Target partition 'ubi2' not found in /proc/mtd!"
    cat /proc/mtd || true
    exit 1
fi
NUM="${DEV#mtd}"
echo "[+] Target partition verified: /dev/$DEV (ubi2, mtd index $NUM)"

# Verify UBI# magic bytes
MAGIC="$(head -c 4 "$IMG" 2>/dev/null || true)"
if [ "$MAGIC" != "UBI#" ]; then
    echo "[-] ERROR: $IMG does not start with valid 'UBI#' header magic!"
    exit 1
fi

# Verify SHA-256 checksum
ACTUAL_SHA="$(sha256sum "$IMG" | awk '{print tolower($1)}')"
if [ -n "$EXPECTED_SHA" ] && [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then
    echo "[-] ERROR: SHA-256 mismatch!"
    echo "    Expected: $EXPECTED_SHA"
    echo "    Actual  : $ACTUAL_SHA"
    exit 1
fi
echo "[+] Firmware SHA-256 verified: $ACTUAL_SHA"

# Verify image fits target MTD partition
IMG_SIZE="$(wc -c < "$IMG" | tr -d ' \r\n\t')"
MTD_SIZE_RAW="$(cat "/sys/class/mtd/$DEV/size" 2>/dev/null || echo 0)"
MTD_SIZE="$(printf '%s' "$MTD_SIZE_RAW" | tr -d ' \r\n\t')"
if [ "$MTD_SIZE" -le 0 ] || [ "$IMG_SIZE" -gt "$MTD_SIZE" ]; then
    echo "[-] ERROR: Image size ($IMG_SIZE bytes) exceeds /dev/$DEV size ($MTD_SIZE bytes)!"
    exit 1
fi
echo "[+] Size check passed: $IMG_SIZE / $MTD_SIZE bytes"

echo "[*] Detaching mtd$NUM (if currently attached)..."
ubidetach -m "$NUM" 2>/dev/null || true

echo "[*] Formatting /dev/$DEV with $IMG..."
UF_LOG="/tmp/diy_6j01_ubiformat.log"
rm -f "$UF_LOG"
set +e
ubiformat "/dev/$DEV" -y -f "$IMG" > "$UF_LOG" 2>&1
UF_RC=$?
set -e
tr '\r' '\n' < "$UF_LOG" | tail -n 8 || true
if [ "$UF_RC" -ne 0 ]; then
    if tr '\r' '\n' < "$UF_LOG" 2>/dev/null | grep -q 'error!'; then
        echo "[-] ERROR: ubiformat failed (exit $UF_RC)! U-Boot env NOT modified."
        exit 1
    fi
    echo "[*] Note: ubiformat exited with code $UF_RC without printing 'error!' (mtd-utils 2.1.x quirk); verifying with ubiattach..."
fi

echo "[*] Verifying written UBI volume via ubiattach..."
if ! ubiattach -m "$NUM"; then
    echo "[-] ERROR: ubiattach verification failed on /dev/$DEV! U-Boot env NOT modified."
    exit 1
fi
ubidetach -m "$NUM" 2>/dev/null || true
echo "[+] UBI volume attached and verified cleanly."

echo "[*] Updating U-Boot environment variables for OpenWrt (fdt rm /signature)..."
fw_setenv bootcmd 'ubi detach; ubi part ubi2; ubi read 46000000 kernel; fdt addr $(fdtcontroladdr); fdt rm /signature; bootm 0x46000000'
fw_setenv dual_boot.current_slot 1
fw_setenv dual_boot.slot_0_invalid 1
fw_setenv dual_boot.slot_1_invalid 1
fw_setenv ipaddr

ENV_OUT="$(fw_printenv 2>/dev/null || true)"
printf '%s\n' "$ENV_OUT" | grep -q 'bootcmd=.*ubi part ubi2.*fdt rm /signature' || {
    echo "[-] ERROR: U-Boot bootcmd readback verification failed!"
    exit 1
}
printf '%s\n' "$ENV_OUT" | grep -q '^dual_boot.current_slot=1$' || {
    echo "[-] ERROR: dual_boot.current_slot readback verification failed!"
    exit 1
}
printf '%s\n' "$ENV_OUT" | grep -q '^dual_boot.slot_0_invalid=1$' || {
    echo "[-] ERROR: dual_boot.slot_0_invalid readback verification failed!"
    exit 1
}
printf '%s\n' "$ENV_OUT" | grep -q '^dual_boot.slot_1_invalid=1$' || {
    echo "[-] ERROR: dual_boot.slot_1_invalid readback verification failed!"
    exit 1
}
echo "[+] U-Boot environment readback verified!"

sync
echo "[+] Triggering clean reboot in 3 seconds..."
( sleep 3; reboot ) </dev/null >/dev/null 2>&1 &
exit 0
