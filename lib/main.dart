import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'core/router/app_router.dart';
import 'core/services/desktop_shortcut.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(ensureDesktopShortcut());
  runApp(const ProviderScope(child: IpscDesignerApp()));
}

class IpscDesignerApp extends StatelessWidget {
  const IpscDesignerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Дизайнер стейджей IPSC',
      theme: AppTheme.light,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      initialRoute: AppRoutes.stageLibrary,
      routes: AppRouter.routes,
    );
  }
}
