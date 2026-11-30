import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/app_config.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(supabaseReadyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('Бэкенд'),
            subtitle: Text(
              ready
                  ? 'Supabase (подключено)'
                  : 'Оффлайн-режим: запустите с SUPABASE_URL и '
                      'SUPABASE_PUBLISHABLE_KEY',
            ),
          ),
        ],
      ),
    );
  }
}
