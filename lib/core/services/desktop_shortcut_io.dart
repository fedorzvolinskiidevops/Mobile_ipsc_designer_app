import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

const String _prefsKey = 'desktop_shortcut_exe';
const String _shortcutName = 'Дизайнер стейджей IPSC.lnk';
const String _shortcutDescription = 'Дизайнер стейджей IPSC';

Future<void> ensureDesktopShortcutImpl() async {
  if (!Platform.isWindows) {
    return;
  }
  final exePath = Platform.resolvedExecutable;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(_prefsKey) == exePath) {
    return;
  }
  final created = await _createShortcut(exePath);
  if (created) {
    await prefs.setString(_prefsKey, exePath);
  }
}

String _psQuote(String value) => "'${value.replaceAll("'", "''")}'";

Future<bool> _createShortcut(String exePath) async {
  const marker = 'IPSC_SHORTCUT_OK';
  final script = <String>[
    "\$ErrorActionPreference = 'Stop'",
    "\$ws = New-Object -ComObject WScript.Shell",
    "\$desktop = [Environment]::GetFolderPath('Desktop')",
    "\$lnkPath = Join-Path \$desktop ${_psQuote(_shortcutName)}",
    "\$lnk = \$ws.CreateShortcut(\$lnkPath)",
    "\$lnk.TargetPath = ${_psQuote(exePath)}",
    "\$lnk.WorkingDirectory = Split-Path -Parent \$lnk.TargetPath",
    "\$lnk.Description = ${_psQuote(_shortcutDescription)}",
    "\$lnk.Save()",
    "Write-Output ${_psQuote(marker)}",
  ].join('\n');
  try {
    final result = await Process.run('powershell.exe', <String>[
      '-NoProfile',
      '-NonInteractive',
      '-WindowStyle',
      'Hidden',
      '-Command',
      script,
    ]);
    return result.exitCode == 0 &&
        result.stdout.toString().contains(marker);
  } on ProcessException {
    return false;
  }
}
