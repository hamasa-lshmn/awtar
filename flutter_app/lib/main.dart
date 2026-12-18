import 'package:flutter/material.dart';

import 'screens/launch_screen.dart';
import 'screens/song_screen.dart';

// Awtar: the musician notebook. Paper, ink, one pencil red.
void main() => runApp(const AwtarApp());

class AwtarApp extends StatelessWidget {
  const AwtarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أوتار',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFC0412B)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF7F2E7),
      ),
      home: const _Root(),
    );
  }
}

/// Launch draws the six strings and writes the title, then the sheet opens in place of a
/// standard route push: the sheet's staff lines continue from the strings that were just drawn.
class _Root extends StatefulWidget {
  const _Root();
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  bool _launched = false;

  @override
  Widget build(BuildContext context) {
    if (!_launched) {
      return LaunchScreen(onDone: () => setState(() => _launched = true));
    }
    return const SongScreen();
  }
}
