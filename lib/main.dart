import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/audio_handler.dart';

late final BruineAudioHandler audioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  audioHandler = await AudioService.init(
    builder: () => BruineAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'fr.bruine.reader.channel.audio',
      androidNotificationChannelName: 'Lecture Bruine',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  await audioHandler.init();
  runApp(const BruineApp());
}

class BruineApp extends StatelessWidget {
  const BruineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bruine',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3E5C50),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
