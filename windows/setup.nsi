Unicode true
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "WinVer.nsh"

!define PRODUCT "Cat Cursor Affinity"
!define APP "Cat Cursor 亲密版"
!define BIN "${APP}.exe"
!define UNKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\CatCursorAffinity"
!define RUNKEY "Software\Microsoft\Windows\CurrentVersion\Run"

Name "$(ProductLabel)"
Caption "安装 Cat Cursor 亲密版"
UninstallCaption "卸载 Cat Cursor 亲密版"
SetFont "Microsoft YaHei UI" 9
OutFile "out\Cat-Cursor-亲密版-1.5.1-Windows-安装版.exe"
InstallDir "$LOCALAPPDATA\Programs\Cat Cursor Affinity"
RequestExecutionLevel user
SetCompressor /SOLID lzma
ManifestDPIAware true
VIProductVersion "1.5.1.0"
VIAddVersionKey "ProductName" "${APP}"
VIAddVersionKey "FileDescription" "${APP} 安装程序"
VIAddVersionKey "FileVersion" "1.5.1.0"
VIAddVersionKey "ProductVersion" "1.5.1"
VIAddVersionKey "LegalCopyright" "Cat Cursor by brocketdesign, affinity edition by ericchan916"

!define MUI_ICON "cat.ico"
!define MUI_UNICON "cat.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "out\setup.bmp"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "安装 Cat Cursor 亲密版"
!define MUI_WELCOMEPAGE_TEXT "$(Welcome)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "小猫准备好啦"
!define MUI_FINISHPAGE_TEXT "安装完成。打开后，点击任务栏托盘里的小猫，就能查看亲密度、摸摸头或设置提醒。"
!define MUI_FINISHPAGE_RUN_TEXT "打开 Cat Cursor 亲密版"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${BIN}"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

LangString ProductLabel ${LANG_SIMPCHINESE} "Cat Cursor 亲密版"
LangString Welcome ${LANG_SIMPCHINESE} "让小猫跟着鼠标，慢慢和你熟起来。$\r$\n$\r$\n安装前，请先从任务栏托盘退出原版。$\r$\n完成后，你可以从开始菜单打开亲密版。$\r$\n$\r$\n仅为当前用户安装$\r$\n$INSTDIR"
LangString NeedWin ${LANG_SIMPCHINESE} "需要 Windows 10 或 11，且已安装 .NET Framework 4.8 或更高版本。"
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
  StrCpy $LANGUAGE ${LANG_SIMPCHINESE}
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
  CreateShortcut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\${BIN}"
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

Function un.onInit
  StrCpy $LANGUAGE ${LANG_SIMPCHINESE}
FunctionEnd

Section "Uninstall"
  !insertmacro CheckRunning
  SetShellVarContext current
  ReadRegStr $0 HKCU "${RUNKEY}" "${PRODUCT}"
  ${If} $0 == '"$INSTDIR\${BIN}" --background'
    DeleteRegValue HKCU "${RUNKEY}" "${PRODUCT}"
  ${EndIf}
  Delete "$SMPROGRAMS\${APP}.lnk"
  Delete "$INSTDIR\${BIN}"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${UNKEY}"
  ; Keep styles, user pictures and affinity data in AppData.
SectionEnd
