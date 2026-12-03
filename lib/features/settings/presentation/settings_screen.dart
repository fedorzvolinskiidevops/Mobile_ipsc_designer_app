import 'package:material_ui/material_ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        children: const <Widget>[
          ListTile(
            leading: Icon(Icons.phone_iphone),
            title: Text('Хранение данных'),
            subtitle: Text('Стейджи хранятся локально на этом устройстве'),
          ),
        ],
      ),
    );
  }
}
