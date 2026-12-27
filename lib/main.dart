import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/audio_handler.dart';

late final BruineAudioHandler audioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Filet de sécurité démarrage (écran noir du 27 décembre 2026) :
  // quoi qu'il arrive côté audio, l'accueil doit s'afficher.
  // Une erreur de widget donne un écran lisible, pas un écran noir.
  ErrorWidget.builder = (details) => Material(
    color: const Color(0xFF0E130F),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Bruine a rencontré un problème d\'affichage.\n\n'
          '${details.exception}',
          style: const TextStyle(color: Color(0xFFE8EDE9)),
        ),
      ),
    ),
  );

  try {
    audioHandler = await AudioService.init(
      builder: () => BruineAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'fr.bruine.reader.channel.audio',
        androidNotificationChannelName: 'Lecture Bruine',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    ).timeout(const Duration(seconds: 8));
  } catch (_) {
    // Repli : handler plain, lecture sans service d'arrière-plan,
    // mais l'app démarre.
    audioHandler = BruineAudioHandler();
  }

  // Restauration réglages/ambiance en arrière-plan : jamais bloquante
  // pour le premier frame.
  unawaited(audioHandler.init().catchError((_) {}));

  runApp(const BruineApp());
}

class BruineApp extends StatelessWidget {
  const BruineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Bruine',
      // Direction visuelle inspirée de Moodist (open source, MIT) :
      // fond sombre apaisé, cartes épurées, accent doux. Aucun asset repris.
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF7FB69E),
          brightness: Brightness.dark,
        ).copyWith(surface: const Color(0xFF121815)),
        scaffoldBackgroundColor: const Color(0xFF0E130F),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: const Color(0xFF182019),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF263129)),
          ),
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          ),
        ),
        sliderTheme: const SliderThemeData(
          trackHeight: 3,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
