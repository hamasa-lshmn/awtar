import 'package:flutter/material.dart';

import '../app_info.dart';
import '../l10n/strings.dart';
import 'song_screen.dart' show kInk, kInkSoft, kPaper, kRule;

/// Which build he is holding: the one screen that answers "what am I running" without a round trip.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(s.aboutTitle,
            style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 20)),
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 30),
          children: [
            _Row(label: s.aboutVersion, value: AppInfo.version),
            _Row(label: s.aboutCommit, value: AppInfo.shortCommit, mono: true),
            _Row(
                label: s.aboutBuiltAt,
                value: AppInfo.isLocalBuild ? s.aboutLocalBuild : AppInfo.builtLabel,
                mono: true),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(border: Border.all(color: kRule)),
              child: Text(
                s.aboutBugLine(
                    AppInfo.isLocalBuild ? s.aboutLocalBuild : AppInfo.builtLabel),
                style: TextStyle(
                    fontFamily: 'PlexArabic', fontSize: 11, color: kInk, height: 1.6),
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () => showLicensePage(
                context: context,
                applicationName: s.appName,
                applicationVersion: AppInfo.version,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  s.aboutLicence,
                  style: TextStyle(
                    fontFamily: 'PlexArabic',
                    fontSize: 11,
                    color: kInk,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(s.homeOffline,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(label,
                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
          ),
          Expanded(
            child: Text(value,
                style: TextStyle(
                    fontFamily: mono ? 'TabMono' : 'PlexArabic', fontSize: 12.5, color: kInk)),
          ),
        ],
      ),
    );
  }
}
