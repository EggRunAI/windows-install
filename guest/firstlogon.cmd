@echo off
REM EggRun e2e install gate -- first logon on the fresh Windows egg.
REM Runs from the install media (egg\firstlogon.cmd) as the autologged-on
REM administrator `egg`, via autounattend.xml FirstLogonCommands. @DROPBOX@ is
REM the host drop box (install.sh fills it in when it stages the media).
setlocal
set DB=@DROPBOX@
set MEDIA=%~dp0
set P=%TEMP%\egg-proof1.txt
echo stage=firstlogon> "%P%"
echo media=%MEDIA%>> "%P%"
net session >nul 2>&1 && (echo elevated=yes>> "%P%") || (echo elevated=no>> "%P%")
ver>> "%P%"
echo SecureBoot:>> "%P%"
powershell -NoProfile -Command "Confirm-SecureBootUEFI" >> "%P%" 2>&1
tpmtool getdeviceinformation >> "%P%" 2>&1
curl.exe -s -T "%P%" %DB%/w11-proof1.txt

REM 200%% scaling: 1080p shown on a 3840x2160 framebuffer (DISPLAY ... scale=2).
reg add "HKCU\Control Panel\Desktop" /v LogPixels /t REG_DWORD /d 192 /f
reg add "HKCU\Control Panel\Desktop" /v Win8DpiScaling /t REG_DWORD /d 1 /f

REM Every later cold boot lands on the desktop (the gate's second run, Nash's use).
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v AutoAdminLogon /t REG_SZ /d 1 /f
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v DefaultUserName /t REG_SZ /d egg /f
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v DefaultPassword /t REG_SZ /d "" /f
reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v AutoLogonCount /f >nul 2>&1
reg delete "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v AutoLogonCount /f >nul 2>&1

REM The account's password never expires. Windows ages a local account's password out after 42
REM days by default, a blank one included: a golden older than that started every clone of it at
REM "Your password has expired and must be changed", with nobody able to log on unattended
REM (seen 2026-12-21 on goldens built 2026-11-01). The first line is the machine's policy and is
REM enough alone; the second marks the account itself. The proof says what the account has: an
REM empty value after password_expires= is "never".
net accounts /maxpwage:unlimited >nul 2>&1
powershell -NoProfile -Command "Set-LocalUser -Name egg -PasswordNeverExpires $true" >nul 2>&1
powershell -NoProfile -Command "'password_expires=' + [string](Get-LocalUser -Name egg).PasswordExpires" >> "%P%" 2>&1

REM Fast Startup off: a hibernate-resume boots blind against a host GPU that
REM has none of the saved state (egg-drivers/win-gpu/install.cmd has the story).
reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f
REM No screen blanking or sleep: a black screenshot must mean a dead guest, not a timer. The
REM power button shuts Windows down (that is what stops an egg from outside on a Mac).
powercfg -change monitor-timeout-ac 0
powercfg -change standby-timeout-ac 0
powercfg /setacvalueindex scheme_current sub_buttons pbuttonaction 3 >nul 2>&1
powercfg /setdcvalueindex scheme_current sub_buttons pbuttonaction 3 >nul 2>&1
powercfg /setactive scheme_current >nul 2>&1
REM The host keeps the machine's clock in UTC. Windows takes a PC's clock for local time unless
REM told otherwise, and shows the wrong hour until it has reached a time server.
reg add "HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f

REM The 3D display driver (signed; Secure Boot stays on). Two ways:
REM   - EggRun's own guest tools disc, which `egg build` attaches beside this media (0.8.1 on).
REM     It is found by what is at its root, because its letter moves with the number of discs.
REM     Its install.cmd puts in the driver package and EggRun's user-mode driver, asks nothing,
REM     and answers with a number: 0 done, 3 done on the signed driver alone, and 1, 2, 4 or 5
REM     for what went wrong. The app's Setup Windows does the same.
REM   - the package given to install.sh with --gpu-driver, which is on this media: it wins.
REM Parenthesised on purpose: `echo x=%ERRORLEVEL%>> f` expands to `x=0>> f`, and cmd
REM reads `0>>` as a redirection of handle 0 -- the line never reached the file.
set TOOLS=
for %%d in (D E F G H I J K L) do if exist %%d:\install.cmd if exist %%d:\VERSION.txt set TOOLS=%%d:
if exist "%MEDIA%drivers\viogpu3d\viogpu3d.inf" goto package
if not defined TOOLS goto driverdone
call %TOOLS%\install.cmd > "%TEMP%\egg-guest-tools.log" 2>&1
(echo guesttools=%ERRORLEVEL%)>> "%P%"
goto driverdone
:package
pnputil /add-driver "%MEDIA%drivers\viogpu3d\viogpu3d.inf" /install
(echo pnputil=%ERRORLEVEL%)>> "%P%"
:driverdone
REM What the network adapters were in first-time setup, and what they are now (autounattend.xml).
type C:\Windows\Panther\egg-net.txt >> "%P%" 2>nul
curl.exe -s -T "%P%" %DB%/w11-proof1.txt

REM The media may get another letter next boot: keep the second stage on C:.
mkdir C:\egg >nul 2>&1
copy /y "%MEDIA%postboot.cmd" C:\egg\postboot.cmd >nul
copy /y "%MEDIA%setmode.ps1" C:\egg\setmode.ps1 >nul
reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v EggPostboot /t REG_SZ /d "C:\egg\postboot.cmd" /f

shutdown /r /t 10 /c "EggRun e2e: reboot into the GPU driver and 200% scaling"
endlocal
