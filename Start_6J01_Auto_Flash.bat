@echo off
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"
title JioRouter 6J01 Series (JIDU6201 / 6401 / 6601 / 6701) - 1-Click OpenWrt Auto Flasher

set "PY_CMD="
call :FIND_PYTHON
if defined PY_CMD call :ENABLE_COLORS

echo.
echo !C_CY!=====================================================================!C_RS!
echo   !C_WH!JioRouter 6J01 Series - 1-Click OpenWrt Auto Flasher ^(Windows^)!C_RS!
echo   !C_YL!Supported Models: JIDU6201 / JIDU6401 / JIDU6601 / JIDU6701 ^(MT7986A^)!C_RS!
echo !C_CY!=====================================================================!C_RS!
echo   Smart Auto Flow ^(Supports Old R2.0.19.0 + Medium Stock Versions^):
echo     !C_GR![0/4]!C_RS! Auto-Check ^& Install Dependencies ^(Python 3, pip pkgs, OpenSSH^)
echo     !C_GR![1/4]!C_RS! Smart 3-Route SSH Unlock ^(DoS API / Guest API / Breeze^)
echo     !C_GR![2/4]!C_RS! Verify '6J01' + 'ubi2' ^& Backup all MTD partitions
echo     !C_GR![3/4]!C_RS! Verify SHA-256 ^& Flash Factory UBI to ubi2 + Reboot
echo     !C_GR![4/4]!C_RS! Wait for OpenWrt RAM boot ^(192.168.1.1^) ^& open Flash page
echo !C_CY!=====================================================================!C_RS!
echo.

:: -------------------------------------------------------------
:: Step 0/4: Pre-flight Files, Tools & Python Dependency Setup
:: -------------------------------------------------------------
echo !C_CY![Step 0/4] Checking required files and Windows dependencies...!C_RS!
if not exist "plink.exe" ( echo [-] Error: plink.exe missing! & pause & exit /b 1 )
if not exist "maxshell_daddy.py" ( echo [-] Error: maxshell_daddy.py missing! & pause & exit /b 1 )
if not exist "flash_6j01_firmware.sh" ( echo [-] Error: flash_6j01_firmware.sh missing! & pause & exit /b 1 )

where scp.exe >nul 2>&1
if errorlevel 1 (
    echo [-] Error: Windows OpenSSH Client ^(scp.exe^) not found!
    echo     Enable "OpenSSH Client" in Windows Settings -^> Apps -^> Optional Features.
    pause
    exit /b 1
)
where certutil.exe >nul 2>&1
if errorlevel 1 ( echo [-] Error: certutil.exe missing in Windows! & pause & exit /b 1 )

set "DIY_FW="
set /a UBI_COUNT=0
for %%f in (*factory.ubi) do (
    set "DIY_FW=%%f"
    set /a UBI_COUNT+=1
)
if !UBI_COUNT! EQU 0 ( echo [-] Error: *factory.ubi image not found in this folder! & pause & exit /b 1 )
if !UBI_COUNT! GTR 1 ( echo [-] Error: Multiple *factory.ubi files found ^(!UBI_COUNT!^). Keep ONLY ONE 6J01 factory.ubi! & pause & exit /b 1 )

echo "!DIY_FW!" | findstr /i "6j01" >nul 2>&1
if errorlevel 1 (
    echo [-] ERROR: !DIY_FW! does not look like a JioRouter 6J01 ^(*jidu6j01*factory.ubi^) image!
    echo     Never flash 6J11 ^(Qualcomm^) firmware onto 6J01 ^(MediaTek MT7986A^).
    pause
    exit /b 1
)

set "SYSUP_BIN="
set /a SYSUP_COUNT=0
for %%f in (*sysupgrade.bin) do (
    set "SYSUP_BIN=%%~ff"
    set /a SYSUP_COUNT+=1
)
if !SYSUP_COUNT! EQU 0 (
    echo [!] Warning: *sysupgrade.bin not found in this folder yet.
    echo     You will need *jidu6j01-squashfs-sysupgrade.bin for the final LuCI flash step.
)

if not defined PY_CMD (
    where winget >nul 2>&1
    if errorlevel 1 (
        echo [-] ERROR: Python 3 is not installed and winget is unavailable.
        echo     Install Python 3 from https://www.python.org/downloads/ ^(check Add to PATH^) and retry.
        pause
        exit /b 1
    )
    echo [*] Python 3 not found. Installing Python 3.12 via winget...
    winget install -e --id Python.Python.3.12 --accept-package-agreements --accept-source-agreements
    if errorlevel 1 (
        echo [-] ERROR: Python 3 auto-install failed. Install Python 3 manually and retry.
        pause
        exit /b 1
    )
    for /f "delims=" %%P in ('where python 2^>nul') do set "PATH=%%~dpP;%PATH%"
    call :FIND_PYTHON
    if defined PY_CMD call :ENABLE_COLORS
)
if not defined PY_CMD (
    echo [-] ERROR: Python 3 installed but python.exe not found yet. Close and re-run this script.
    pause
    exit /b 1
)
for /f "delims=" %%V in ('"!PY_CMD!" -B --version 2^>^&1') do echo !C_GR![+]!C_RS! Python Ready     : %%V ^(!PY_CMD!^)

"!PY_CMD!" -B -c "import requests, readline, cryptography" >nul 2>&1
if errorlevel 1 (
    echo !C_YL![*] Installing required Python packages ^(requests, pyreadline3, cryptography^)...!C_RS!
    "!PY_CMD!" -B -m pip --version >nul 2>&1
    if errorlevel 1 "!PY_CMD!" -B -m ensurepip --upgrade >nul 2>&1
    "!PY_CMD!" -B -m pip install --default-timeout=60 requests pyreadline3 cryptography
    if errorlevel 1 (
        echo !C_RD![-] ERROR: Could not install Python packages. Ensure internet connection and retry.!C_RS!
        pause
        exit /b 1
    )
    "!PY_CMD!" -B -c "import requests, readline, cryptography" >nul 2>&1
    if errorlevel 1 (
        echo !C_RD![-] ERROR: Python packages still failing to import after install.!C_RS!
        pause
        exit /b 1
    )
)
echo !C_GR![+]!C_RS! Dependencies Ready: Python ^(requests, pyreadline3, cryptography^), scp.exe, plink.exe
echo !C_GR![+]!C_RS! Factory RAM Image : !C_WH!!DIY_FW!!C_RS!
if defined SYSUP_BIN echo !C_GR![+]!C_RS! Permanent Image   : !SYSUP_BIN!
echo.

:: -------------------------------------------------------------
:: Step 1/4: Check Jio router reachability & Unlock Root SSH
:: -------------------------------------------------------------
echo !C_CY![Step 1/4] Checking Jio 6J01 Router reachability ^(192.168.31.1^)...!C_RS!
set "SSH_ALREADY_OK=0"
set "SSH_PORT_OPEN=0"
set "WEB_PORT_OPEN=0"
set "SSH_AUTH="

"!PY_CMD!" -B -c "import socket; s=socket.create_connection(('192.168.31.1',22),1.5); s.close()" >nul 2>&1
if not errorlevel 1 (
    set "SSH_PORT_OPEN=1"
    echo y | plink.exe -ssh root@192.168.31.1 "exit" >nul 2>&1
    for /f "delims=" %%T in ('plink.exe -ssh -batch root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do (
        if "%%T"=="DIY_SSH_OK" (
            set "SSH_ALREADY_OK=1"
            echo !C_GR![+] Root SSH is ALREADY unlocked on 192.168.31.1!!C_RS!
            goto :CONFIRM_START
        )
    )
    echo y | plink.exe -ssh -pw "Admin@2002" root@192.168.31.1 "exit" >nul 2>&1
    for /f "delims=" %%T in ('plink.exe -ssh -batch -pw "Admin@2002" root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do (
        if "%%T"=="DIY_SSH_OK" (
            set "SSH_ALREADY_OK=1"
            set "DIY_PASS=Admin@2002"
            set "SSH_AUTH=-pw "Admin@2002""
            echo !C_GR![+] Root SSH is ALREADY unlocked on 192.168.31.1 ^(Admin@2002^)!C_RS!
            goto :CONFIRM_START
        )
    )
)

"!PY_CMD!" -B -c "import socket; s=socket.create_connection(('192.168.31.1',443),3.0); s.close()" >nul 2>&1
if not errorlevel 1 set "WEB_PORT_OPEN=1"

if "!WEB_PORT_OPEN!"=="0" if "!SSH_PORT_OPEN!"=="0" (
    echo [-] ERROR: Stock Jio router not reachable at 192.168.31.1 ^(ports 22 and 443 closed^).
    echo     Plug Ethernet LAN cable into Jio 6J01 router and verify PC IP is 192.168.31.x.
    pause
    exit /b 1
)
if "!WEB_PORT_OPEN!"=="1" echo [+] Jio Web UI detected on 192.168.31.1:443.
if "!SSH_PORT_OPEN!"=="1" if "!WEB_PORT_OPEN!"=="0" echo [+] SSH port 22 is open on 192.168.31.1.

:CONFIRM_START
echo.
set "ADMIN_PASS="
if "!SSH_ALREADY_OK!"=="0" if "!WEB_PORT_OPEN!"=="1" (
    set /p ADMIN_PASS="[*] Enter Jio admin password [Press ENTER for Admin@2002]: "
    if not defined ADMIN_PASS set "ADMIN_PASS=Admin@2002"
)

echo.
echo   Plan (JioRouter 6J01 / MediaTek MT7986A):
echo     - Stock slot 'ubi' stays untouched; only 'ubi2' receives !DIY_FW!
echo     - Full MTD partition backup + MFG/bootpass will be saved BEFORE any write
echo     - UBI# header + SHA-256 + U-Boot env ^(fdt rm /signature^) verified before reboot
echo.
set "START_ANS="
set /p START_ANS="[?] Start FULL AUTO Unlock + Backup + OpenWrt RAM Flash now? (Y/N): "
if /i not "!START_ANS!"=="Y" (
    echo [*] Cancelled by user. Nothing changed on router.
    pause
    exit /b 0
)

if "!SSH_ALREADY_OK!"=="1" goto :START_BACKUP

echo.
echo !C_CY![Step 1/4] Unlocking ^& verifying Root SSH on 192.168.31.1...!C_RS!
if "!WEB_PORT_OPEN!"=="1" (
    "!PY_CMD!" -B maxshell_daddy.py "admin:!ADMIN_PASS!@192.168.31.1" -auto --series 6J01
    if errorlevel 2 (
        echo !C_RD![-] ERROR: Wrong router series connected! Aborted safely.!C_RS!
        pause
        exit /b 1
    )
    if errorlevel 1 (
        echo !C_RD![-] ERROR: Auto SSH unlock failed! Verify password ^(Admin@2002^) or firmware R3.2.3+ UART.!C_RS!
        pause
        exit /b 1
    )
    echo !C_CY![*] Waiting for Dropbear SSH server on port 22...!C_RS!
    set "SSH_PORT_READY=0"
    for /L %%S in (1,1,6) do (
        if "!SSH_PORT_READY!"=="0" (
            "!PY_CMD!" -B -c "import socket; s=socket.create_connection(('192.168.31.1',22),1.5); s.close()" >nul 2>&1
            if not errorlevel 1 ( set "SSH_PORT_READY=1" ) else ( timeout /t 2 /nobreak >nul )
        )
    )
)
ssh-keygen -R 192.168.31.1 >nul 2>&1
echo y | plink.exe -ssh root@192.168.31.1 "exit" >nul 2>&1

set "SSH_OK="
for /f "delims=" %%T in ('plink.exe -ssh -batch root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do if "%%T"=="DIY_SSH_OK" set "SSH_OK=1"
if not defined SSH_OK (
    echo y | plink.exe -ssh -pw "Admin@2002" root@192.168.31.1 "exit" >nul 2>&1
    for /f "delims=" %%T in ('plink.exe -ssh -batch -pw "Admin@2002" root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do if "%%T"=="DIY_SSH_OK" (
        set "SSH_OK=1"
        set "DIY_PASS=Admin@2002"
        set "SSH_AUTH=-pw "Admin@2002""
    )
)
if not defined SSH_OK (
    echo.
    set "DIY_PASS="
    set /p DIY_PASS="!C_YL![!] Enter root SSH password if custom (else press ENTER to abort): !C_RS!"
    if defined DIY_PASS (
        set "SSH_AUTH=-pw "!DIY_PASS!""
        echo y | plink.exe -ssh !SSH_AUTH! root@192.168.31.1 "exit" >nul 2>&1
        for /f "delims=" %%T in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "echo DIY_SSH_OK" 2^>nul') do if "%%T"=="DIY_SSH_OK" set "SSH_OK=1"
    )
)
if not defined SSH_OK (
    echo !C_RD![-] ERROR: Root SSH verification failed! Check password or R3.2.3+ UART fallback.!C_RS!
    pause
    exit /b 1
)
echo !C_GR![+] Root SSH unlocked and verified!!C_RS!

:START_BACKUP
:: -------------------------------------------------------------
:: Step 2/4: Hardware Guard & Full MTD Backup into backups\6J01_Backup_...
:: -------------------------------------------------------------
echo.
echo [Step 2/4] Verifying 6J01 partition table and setting up backup directory...
for /f "delims=" %%I in ('"!PY_CMD!" -B -c "from datetime import datetime; print(datetime.now().strftime('%%Y%%m%%d_%%H%%M%%S'))"') do set "BAK_STAMP=%%I"
if not defined BAK_STAMP set "BAK_STAMP=latest"
set "BAK_DIR=backups\6J01_Backup_!BAK_STAMP!"
echo     Backup path: !BAK_DIR!
if not exist "!BAK_DIR!\mtd_backups" mkdir "!BAK_DIR!\mtd_backups"

plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /proc/mtd" > "!BAK_DIR!\6J01_proc_mtd.txt"
if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Failed to read /proc/mtd from router! & pause & exit /b 1 )

findstr /c:"\"rootfs_1\"" "!BAK_DIR!\6J01_proc_mtd.txt" >nul 2>&1
if not errorlevel 1 (
    echo [-] ERROR: Detected Qualcomm 6J11 partition 'rootfs_1' on 192.168.31.1!
    echo     Use Jio_6J11_OpenWrt_Flasher for 6J11 routers. Aborting safely.
    pause
    exit /b 1
)
findstr /c:"\"ubi2\"" "!BAK_DIR!\6J01_proc_mtd.txt" >nul 2>&1
if errorlevel 1 (
    echo [-] ERROR: Target partition 'ubi2' not found in /proc/mtd!
    type "!BAK_DIR!\6J01_proc_mtd.txt"
    pause
    exit /b 1
)

set "ROUTER_MODEL="
for /f "delims=" %%M in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /tmp/deviceModel 2>/dev/null" 2^>nul') do set "ROUTER_MODEL=%%M"
if defined ROUTER_MODEL (
    echo !ROUTER_MODEL!> "!BAK_DIR!\6J01_device_model.txt"
    set "MODEL_OK=0"
    for %%A in (JIDU6J01 JIDU6201 JIDU6401 JIDU6601 JIDU6701) do (
        if /i "!ROUTER_MODEL!"=="%%A" set "MODEL_OK=1"
    )
    if "!MODEL_OK!"=="0" (
        echo [-] ERROR: Connected router is '!ROUTER_MODEL!', NOT a supported Jio 6J01 series model!
        echo     Supported 6J01 models: JIDU6J01, JIDU6201, JIDU6401, JIDU6601, JIDU6701 ^(NOT 6101 or 6J11^).
        pause
        exit /b 1
    )
    echo [+] Confirmed Router Model: !ROUTER_MODEL! ^(6J01 series^)
) else (
    echo [+] Confirmed JioRouter 6J01 partition layout ^('ubi2' present^).
)

echo [*] Extracting MFG strings and U-Boot recovery bootpass...
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "strings /dev/mtd7 2>/dev/null; echo; echo === UBOOT BOOTPASS ===; /usr/bin/mfg_data get bootpass 2>/dev/null || true; echo; echo === MFG DATA ALL ===; /usr/bin/mfg_data get all 2>/dev/null || true" > "!BAK_DIR!\6J01_strings.txt"
if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Connection failed while reading MFG strings! & pause & exit /b 1 )
echo [+] !BAK_DIR!\6J01_strings.txt saved.

echo [*] Backing up all MTD partitions listed in /proc/mtd into !BAK_DIR!\mtd_backups...
for /f "tokens=1 delims=:" %%M in ('findstr /r "^mtd[0-9]" "!BAK_DIR!\6J01_proc_mtd.txt"') do (
    echo    - Backing up %%M...
    plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "cat /dev/%%M" > "!BAK_DIR!\mtd_backups\%%M.bin"
    if !ERRORLEVEL! NEQ 0 ( echo [-] ERROR: Backup of %%M failed - connection lost? & pause & exit /b 1 )
)
echo [+] All MTD partitions backed up cleanly!

echo [*] Saving current U-Boot environment...
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "fw_printenv" > "!BAK_DIR!\6J01_uboot_env_before.txt" 2>&1
if errorlevel 1 (
    echo [*] Warning: fw_printenv failed - environment copy is still inside mtd_backups.
) else (
    echo [+] !BAK_DIR!\6J01_uboot_env_before.txt saved.
)

:: -------------------------------------------------------------
:: Step 3/4: Verify SHA-256, Upload & Flash 'ubi2' Slot
:: -------------------------------------------------------------
echo.
echo [Step 3/4] Preparing verified firmware transfer...

set "LOCAL_SHA="
for /f "skip=1 delims=" %%H in ('certutil -hashfile "!DIY_FW!" SHA256') do if not defined LOCAL_SHA set "LOCAL_SHA=%%H"
if not defined LOCAL_SHA ( echo [-] ERROR: Could not calculate firmware SHA-256. & pause & exit /b 1 )
set "LOCAL_SHA=!LOCAL_SHA: =!"
if "!LOCAL_SHA:~63,1!"=="" ( echo [-] ERROR: Unexpected SHA-256 result. & pause & exit /b 1 )
if not "!LOCAL_SHA:~64,1!"=="" ( echo [-] ERROR: Unexpected SHA-256 result. & pause & exit /b 1 )
for %%F in ("!DIY_FW!") do set "LOCAL_SIZE=%%~zF"
echo [+] SHA-256 : !LOCAL_SHA!
echo [+] Size    : !LOCAL_SIZE! bytes

plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "rm -f /tmp/jidu-factory.ubi /tmp/flash_6j01_firmware.sh"
if errorlevel 1 ( echo [-] ERROR: Could not prepare /tmp on the router. & pause & exit /b 1 )

set "SCP_FLAG="
scp -O 2>&1 | findstr /c:"unknown option -- O" >nul
if errorlevel 1 set "SCP_FLAG=-O "

echo [*] Uploading !DIY_FW! as /tmp/jidu-factory.ubi and flash_6j01_firmware.sh...
if defined DIY_PASS (
    echo     !C_YL!(If SCP prompts for root password, type: !DIY_PASS!)!C_RS!
) else (
    echo     (If SCP prompts for root password, just press ENTER)
)

scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o HostKeyAlgorithms=+ssh-rsa "!DIY_FW!" root@192.168.31.1:/tmp/jidu-factory.ubi
if errorlevel 1 (
    echo [*] Retrying firmware upload via standard scp...
    scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL "!DIY_FW!" root@192.168.31.1:/tmp/jidu-factory.ubi
)
if errorlevel 1 (
    echo [-] ERROR: Firmware transfer to the router failed! Nothing was flashed.
    pause
    exit /b 1
)

scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL -o HostKeyAlgorithms=+ssh-rsa flash_6j01_firmware.sh root@192.168.31.1:/tmp/flash_6j01_firmware.sh
if errorlevel 1 (
    scp !SCP_FLAG!-o StrictHostKeyChecking=no -o UserKnownHostsFile=NUL flash_6j01_firmware.sh root@192.168.31.1:/tmp/flash_6j01_firmware.sh
)
if errorlevel 1 (
    echo [-] ERROR: Flash script transfer failed! Nothing was flashed.
    pause
    exit /b 1
)

set "REMOTE_SIZE="
for /f "delims=" %%R in ('plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "wc -c < /tmp/jidu-factory.ubi 2>/dev/null" 2^>nul') do set "REMOTE_SIZE=%%R"
set "REMOTE_SIZE=!REMOTE_SIZE: =!"
if not "!REMOTE_SIZE!"=="!LOCAL_SIZE!" (
    echo [-] ERROR: Upload size mismatch! Local=!LOCAL_SIZE! bytes, Router=!REMOTE_SIZE! bytes.
    echo     Nothing was flashed on router. Please retry!
    pause
    exit /b 1
)
echo [+] Upload verified cleanly (!REMOTE_SIZE! bytes on router).

echo.
echo =====================================================================
echo   FLASHING 'ubi2' SLOT -> DO NOT UNPLUG POWER!
echo   Backup safely saved at: !BAK_DIR!
echo =====================================================================
plink.exe -ssh -batch !SSH_AUTH! root@192.168.31.1 "sed -i 's/\r$//' /tmp/flash_6j01_firmware.sh 2>/dev/null; chmod +x /tmp/flash_6j01_firmware.sh; sh /tmp/flash_6j01_firmware.sh !LOCAL_SHA!"
if errorlevel 1 (
    echo.
    echo [-] ERROR: Flash script reported an error! Read messages above before rebooting.
    pause
    exit /b 1
)

:: -------------------------------------------------------------
:: Step 4/4: Wait for OpenWrt RAM Boot (192.168.1.1) & Launch LuCI
:: -------------------------------------------------------------
echo.
echo [Step 4/4] Flash complete! Router is rebooting into OpenWrt RAM (192.168.1.1)...
echo            Initial boot wait (~35 sec) so router finishes U-Boot & kernel...
timeout /t 35 /nobreak >nul
echo            Polling for OpenWrt Web UI at http://192.168.1.1/ (max ~120 sec)...
set "OWRT_UP="
for /L %%W in (1,1,40) do (
    if not defined OWRT_UP (
        set /a "mod=%%W %% 6"
        if !mod! equ 1 (
            ipconfig | findstr /c:"192.168.1." >nul 2>&1
            if errorlevel 1 (
                ipconfig /renew >nul 2>&1
            )
        )
        ping -n 1 -w 1000 192.168.1.1 >nul 2>&1
        if !errorlevel! equ 0 (
            "!PY_CMD!" -B -c "import socket; s=socket.create_connection(('192.168.1.1',80),1.5); s.close()" >nul 2>&1
            if !errorlevel! equ 0 set "OWRT_UP=1"
        )
        if not defined OWRT_UP timeout /t 2 /nobreak >nul
    )
)

echo.
echo !C_GR!=====================================================================!C_RS!
if defined OWRT_UP (
    echo   !C_GR![OK] OpenWrt RAM Boot is LIVE at http://192.168.1.1/!C_RS!
) else (
    echo   !C_YL![!] Router is still booting - wait ~30 sec then open http://192.168.1.1/!C_RS!
)
echo !C_GR!=====================================================================!C_RS!
echo   !C_WH!FINAL MANUAL STEP ^(Permanent Flash^):!C_RS!
echo     1. Browser opening: !C_CY!http://192.168.1.1/cgi-bin/luci/admin/system/flash!C_RS!
echo        ^(Username: root, blank password - just click Log in^)
echo     2. Click "Flash image..." and pick:
if defined SYSUP_BIN (
    echo        !C_YL!!SYSUP_BIN!!C_RS!
) else (
    echo        !C_YL!openwrt-25.12.6-mediatek-filogic-jiorouter_ax6000-jidu6j01-squashfs-sysupgrade.bin!C_RS!
)
echo     3. Flash it! Wait for permanent boot, then run RadMon_Setup.bat from the main folder!
echo   Router Backup saved at: !C_CY!!BAK_DIR!!C_RS!
echo !C_GR!=====================================================================!C_RS!
if defined OWRT_UP (
    start "" "http://192.168.1.1/cgi-bin/luci/admin/system/flash"
)
pause
exit /b 0

:: -------------------------------------------------------------
:: Subroutines
:: -------------------------------------------------------------
:ENABLE_COLORS
"!PY_CMD!" -B -c "import ctypes,sys; k=ctypes.windll.kernel32; h=k.GetStdHandle(-11); m=ctypes.c_uint32(); ok=k.GetConsoleMode(h,ctypes.byref(m)); sys.exit(0 if (ok and k.SetConsoleMode(h,m.value^|7)) else 1)" >nul 2>&1
if errorlevel 1 goto :eof
for /f %%E in ('echo prompt $E ^| cmd') do set "E=%%E"
if not defined E goto :eof
set "C_RS=%E%[0m"
set "C_WH=%E%[97m"
set "C_CY=%E%[96m"
set "C_GR=%E%[92m"
set "C_YL=%E%[93m"
set "C_RD=%E%[91m"
goto :eof

:FIND_PYTHON
for %%P in (python python3) do (
    if not defined PY_CMD (
        for /f "delims=" %%E in ('where %%P 2^>nul') do (
            echo "%%E" | findstr /i "WindowsApps" >nul
            if errorlevel 1 (
                "%%E" -B -c "import sys; assert sys.version_info[0]==3" >nul 2>&1
                if not errorlevel 1 set "PY_CMD=%%E"
            )
        )
    )
)
if not defined PY_CMD (
    for /f "delims=" %%E in ('py -3 -c "import sys; print(sys.executable)" 2^>nul') do (
        if exist "%%E" set "PY_CMD=%%E"
    )
)
if not defined PY_CMD (
    for /d %%D in ("%LocalAppData%\Programs\Python\Python3*" "C:\Python3*" "C:\Program Files\Python3*" "C:\Program Files (x86)\Python3*") do (
        if not defined PY_CMD if exist "%%D\python.exe" (
            "%%D\python.exe" -B -c "import sys; assert sys.version_info[0]==3" >nul 2>&1
            if not errorlevel 1 set "PY_CMD=%%D\python.exe"
        )
    )
)
goto :eof
