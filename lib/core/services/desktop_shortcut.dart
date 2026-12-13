import 'desktop_shortcut_stub.dart'
    if (dart.library.io) 'desktop_shortcut_io.dart';

Future<void> ensureDesktopShortcut() => ensureDesktopShortcutImpl();
