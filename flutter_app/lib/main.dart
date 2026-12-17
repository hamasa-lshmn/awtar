import 'package:flutter/material.dart';

import 'screens/song_screen.dart';

/// Placeholder screen.
///
/// This exists only to prove the toolchain end to end: a Flutter project that builds a
/// debug APK in GitHub Actions and installs on a phone. It is NOT the app's design and must be
/// replaced once the design direction is approved.
void main() => runApp(const AwtarPlaceholderApp());

class AwtarPlaceholderApp extends StatelessWidget {
  const AwtarPlaceholderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أوتار',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE0A54A)),
        useMaterial3: true,
      ),
      home: const SongScreen(),
    );
  }
}

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                Text('أوتار', style: theme.textTheme.displayMedium),
                const SizedBox(height: 8),
                Text(
                  'نسخة بناء للتأكد إن الأدوات شغالة',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  'الشاشة دي مش تصميم. وجودها معناه إن Flutter بيتبني على السيرفر '
                  'وطالع APK بيتسطب على الموبايل. الواجهة الحقيقية بتتبني بعد ما '
                  'اتجاه التصميم يتوافق عليه.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Toolchain check', style: theme.textTheme.labelLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Flutter · Android · debug APK · built in CI',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  'الأبلكيشن هيقول دايمًا هو مش متأكد فين.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
