Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WinVer.nsh"

!define PRODUCT "Cat Cursor Affinity"
!define BIN "${PRODUCT}.exe"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CatCursorAffinity"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"

Name "$(ProductLabel)"
OutFile "out\Cat-Cursor-Affinity-1.5.1-Windows-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\Cat Cursor Affinity"
RequestExecutionLevel user
SetCompressor /SOLID lzma
ManifestDPIAware true
VIProductVersion "1.5.1.0"
VIAddVersionKey "ProductName" "${PRODUCT}"
VIAddVersionKey "FileDescription" "${PRODUCT} Setup"
VIAddVersionKey "FileVersion" "1.5.1.0"
VIAddVersionKey "ProductVersion" "1.5.1"
VIAddVersionKey "LegalCopyright" "Cat Cursor by brocketdesign, affinity edition by ericchan916"

!define MUI_ICON "cat.ico"
!define MUI_UNICON "cat.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TEXT "$(Welcome)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\${BIN}"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "SimpChinese"

LangString ProductLabel ${LANG_ENGLISH} "Cat Cursor Affinity"
LangString ProductLabel ${LANG_SIMPCHINESE} "Cat Cursor 亲密版"
LangString Welcome ${LANG_ENGLISH} "A little cat for your cursor, with a bond that grows as you work.$\r$\n$\r$\nSetup will install the app for you and add it to the Start menu. Please quit any running copy of Cat Cursor before continuing.$\r$\n$\r$\n$INSTDIR"
LangString Welcome ${LANG_SIMPCHINESE} "让小猫跟着鼠标，慢慢和你熟起来。$\r$\n$\r$\n将为当前用户安装亲密版，并在开始菜单添加快捷方式。安装前，请先从任务栏托盘退出正在运行的 Cat Cursor。$\r$\n$\r$\n安装位置$\r$\n$INSTDIR"
LangString NeedWin ${LANG_ENGLISH} "Windows 10 or 11 with .NET Framework 4.8 or newer is required."
LangString NeedWin ${LANG_SIMPCHINESE} "需要 Windows 10 或 11，且已安装 .NET Framework 4.8 或更高版本。"
LangString Busy ${LANG_ENGLISH} "Quit Cat Cursor from the notification area before continuing."
LangString Busy ${LANG_SIMPCHINESE} "请先从任务栏托盘退出正在运行的 Cat Cursor，再继续。"

!macro CheckRunning
  System::Call 'kernel32::OpenMutexW(i 0x100000, i 0, w "Local\CatCursor.App") p.r0'
  ${If} $0 != 0
    System::Call 'kernel32::CloseHandle(p r0)'
    MessageBox MB_ICONEXCLAMATION|MB_OK "$(Busy)" /SD IDOK
    SetErrorLevel 2
    Abort
  ${EndIf}
!macroend

Function .onInit
  ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
  ${IfNot} ${AtLeastWin10}
  ${OrIf} $0 < 528040
    MessageBox MB_ICONEXCLAMATION|MB_OK "$(NeedWin)" /SD IDOK
    SetErrorLevel 3
    Abort
  ${EndIf}
FunctionEnd

Section
  !insertmacro CheckRunning
  SetShellVarContext current
  SetOutPath "$INSTDIR"
  File "out\${BIN}"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${PRODUCT}.lnk" "$INSTDIR\${BIN}"
  WriteRegStr HKCU "${UNKEY}" "DisplayName" "$(ProductLabel)"
  WriteRegStr HKCU "${UNKEY}" "Publisher" "ericchan916"
  WriteRegStr HKCU "${UNKEY}" "URLInfoAbout" "https://github.com/ericchan916/cat-cursor"
  WriteRegStr HKCU "${UNKEY}" "DisplayVersion" "1.5.1"
  WriteRegStr HKCU "${UNKEY}" "DisplayIcon" "$INSTDIR\${BIN}"
  WriteRegStr HKCU "${UNKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNKEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNKEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  !insertmacro CheckRunning
  SetShellVarContext current
  ReadRegStr $0 HKCU "${RUNKEY}" "${PRODUCT}"
  ${If} $0 == '"$INSTDIR\${BIN}" --background'
    DeleteRegValue HKCU "${RUNKEY}" "${PRODUCT}"
  ${EndIf}
  Delete "$SMPROGRAMS\${PRODUCT}.lnk"
  Delete "$INSTDIR\${BIN}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNKEY}"
  ; Keep styles, user pictures and affinity data in AppData.
SectionEnd
