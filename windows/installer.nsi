; NSIS installer for Rusa SQL (Windows).
;
; Invoked by .github/workflows/build-windows.yml:
;   makensis /DAPP_VERSION=<ver> /DAPP_VERSION_QUAD=<a.b.c.d> /DAPP_ARCH=<x64|arm64> \
;            "/DSRCDIR=<abs path to runner\Release>" "/DOUTFILE=<abs path to setup.exe>" \
;            windows\installer.nsi
;
; Every /D value is optional with a fallback below, so the script can also be
; run by hand with plain `makensis windows\installer.nsi`.
;
; The binary is `rusasql.exe` (BINARY_NAME in windows/CMakeLists.txt), while the
; OS-visible name is "Rusa SQL" (see Runner.rc / AGENTS.md). Keep those distinct.

Unicode true
ManifestDPIAware true

!ifndef APP_VERSION
  !define APP_VERSION "0.0.0-dev"
!endif
!ifndef APP_VERSION_QUAD
  !define APP_VERSION_QUAD "0.0.0.0"
!endif
!ifndef APP_ARCH
  !define APP_ARCH "x64"
!endif
!ifndef SRCDIR
  !define SRCDIR "build\windows\x64\runner\Release"
!endif
!ifndef OUTFILE
  !define OUTFILE "dist\rusasql_${APP_VERSION}_windows_${APP_ARCH}_setup.exe"
!endif

!define APP_NAME "Rusa SQL"
!define APP_EXE "rusasql.exe"
!define APP_PUBLISHER "kodebineri"
!define APP_URL "https://github.com/kodebineri/rusa-sql-community"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\RusaSQL"

Name "${APP_NAME} ${APP_VERSION}"
OutFile "${OUTFILE}"
InstallDir "$LOCALAPPDATA\Programs\RusaSQL"
InstallDirRegKey HKCU "Software\RusaSQL" "InstallDir"

; Per-user install: no UAC prompt, and no admin rights needed. Rusa SQL is a
; portable desktop app, so a machine-wide install buys nothing.
RequestExecutionLevel user
SetCompressor /SOLID lzma

VIProductVersion "${APP_VERSION_QUAD}"
VIAddVersionKey "ProductName" "${APP_NAME}"
VIAddVersionKey "FileDescription" "${APP_NAME}"
VIAddVersionKey "FileVersion" "${APP_VERSION}"
VIAddVersionKey "ProductVersion" "${APP_VERSION}"
VIAddVersionKey "CompanyName" "${APP_PUBLISHER}"
VIAddVersionKey "LegalCopyright" "Copyright (C) 2026 ${APP_PUBLISHER}"

!include "MUI2.nsh"
!include "FileFunc.nsh"

!define MUI_ABORTWARNING
!define MUI_ICON "${NSISDIR}\Contrib\Graphics\Icons\modern-install.ico"
!define MUI_UNICON "${NSISDIR}\Contrib\Graphics\Icons\modern-uninstall.ico"
; MUI_FINISHPAGE_RUN is expanded at run time relative to $INSTDIR, so set the
; working directory explicitly: the app resolves data\ and its DLLs from there.
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${APP_NAME}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_NOTCHECKED

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Section "Install"
  SetOutPath "$INSTDIR"

  ; The whole Flutter release bundle: rusasql.exe, data\, and every plugin DLL.
  File /r "${SRCDIR}\*.*"

  ; Start Menu shortcut. NSIS 3 accepts `CreateShortcut /NoWorkingDir`, but the
  ; default already leaves the working directory unset; the app resolves data\
  ; and its DLLs relative to the executable, so no explicit dir is needed.
  ; Parameters: lnk, target, args, icon, icon index, show mode, hotkey, comment.
  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortcut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" \
    "$INSTDIR\${APP_EXE}" "" "$INSTDIR\${APP_EXE}" 0 SW_SHOWNORMAL \
    "" "Launch ${APP_NAME}"

  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKCU "${UNINST_KEY}" "URLInfoAbout" "${APP_URL}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\${APP_EXE}"
  WriteRegStr HKCU "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" "$INSTDIR\uninstall.exe"
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1

  WriteRegStr HKCU "Software\RusaSQL" "InstallDir" "$INSTDIR"

  WriteUninstaller "$INSTDIR\uninstall.exe"

  ; Total install size, so Add/Remove Programs shows a real number.
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0
  WriteRegDWORD HKCU "${UNINST_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "Uninstall"
  ; Remove the shortcuts first: they point into $INSTDIR and would dangle.
  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  RMDir "$SMPROGRAMS\${APP_NAME}"
  Delete "$DESKTOP\${APP_NAME}.lnk"

  ; The user's saved connection profiles live in platform secure storage
  ; (DPAPI/AppData), not in $INSTDIR, so uninstalling deliberately leaves them.
  RMDir /r "$INSTDIR"

  DeleteRegKey HKCU "${UNINST_KEY}"
  DeleteRegKey HKCU "Software\RusaSQL"
SectionEnd
