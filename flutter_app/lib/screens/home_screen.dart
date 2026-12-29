import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../storage/song_library_store.dart';
import '../theme/palette.dart';
import 'about_screen.dart';
import 'analyse_screen.dart';
import 'audio_tab_screen.dart';
import 'band_screen.dart';
import 'ear_screen.dart';
import 'reference_screen.dart';
import 'song_screen.dart';
import 'tab_screen.dart';
import 'tuner_screen.dart';

/// The home screen: the things the app does, the recordings recently analysed, and a small way to
/// try the example. The demo is no longer the front door.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<SavedSongEntry> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final list = await SongLibraryStore.loadAll();
    if (mounted) setState(() => _recent = list);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await _loadRecent();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: L10n.directionOf(context),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
            children: [
              Row(
                children: [
                  Text(s.appName,
                      style: TextStyle(
                          fontFamily: 'PlexArabic', fontSize: 12, letterSpacing: 1.2, color: kInkSoft, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Container(width: 3, height: 3, decoration: BoxDecoration(color: kInkSoft, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(s.appTagline,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
                  ),
                  const SizedBox(width: 8),
                  // both switches sit in the masthead, where they are on the first screen
                  _LanguageRow(s: s),
                  const SizedBox(width: 4),
                  _ThemeButton(s: s),
                ],
              ),
              const SizedBox(height: 14),
              Text(s.homeQuestion,
                  style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 30, color: kInk, height: 1.15)),
              const SizedBox(height: 18),
              _Entry(
                title: s.homeAnalyseTitle,
                subtitle: s.homeAnalyseSubtitle,
                icon: Icons.graphic_eq,
                filled: true,
                onTap: () => _open(AnalyseScreen(onResult: (_, __) {
                  _loadRecent();
                })),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: s.homeAudioTabTitle,
                subtitle: s.homeAudioTabSubtitle,
                icon: Icons.queue_music_rounded,
                onTap: () => _open(const AudioTabScreen()),
              ),
              if (_recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  s.homeRecentSongs,
                  style: TextStyle(
                    fontFamily: 'PlexArabic',
                    fontSize: 11,
                    color: kInkSoft,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                for (final entry in _recent.take(4))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      onTap: () => _open(
                        SongScreen(
                          initialSong: entry.song,
                          initialEnvelope: entry.envelope,
                          audioPath: entry.audioPath,
                          initialTab: entry.tab,
                          initialTabOffered: entry.tab != null,
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: kRule),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.history, size: 16, color: kInkSoft),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                entry.song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'PlexArabic',
                                  fontSize: 13,
                                  color: kInk,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${entry.song.bpm.round()} BPM · ${entry.song.key}',
                              style: TextStyle(
                                fontFamily: 'TabMono',
                                fontSize: 10,
                                color: kInkSoft,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 10),
              _Entry(
                title: s.homeTunerTitle,
                subtitle: s.homeTunerSubtitle,
                icon: Icons.tune,
                onTap: () => _open(const TunerScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: s.homeTabTitle,
                subtitle: s.homeTabSubtitle,
                icon: Icons.music_note_outlined,
                onTap: () => _open(const TabScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: s.homeEarTitle,
                subtitle: s.homeEarSubtitle,
                icon: Icons.hearing_outlined,
                onTap: () => _open(const EarScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: s.homeBandTitle,
                subtitle: s.homeBandSubtitle,
                icon: Icons.groups_outlined,
                onTap: () => _open(const BandScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: s.homeReferenceTitle,
                subtitle: s.homeReferenceSubtitle,
                icon: Icons.library_music_outlined,
                onTap: () => _open(const ReferenceScreen()),
              ),
              const SizedBox(height: 26),
              Row(
                children: [
                  Expanded(child: Divider(color: kRule)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(s.homeOr,
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft.withValues(alpha: 0.8))),
                  ),
                  Expanded(child: Divider(color: kRule)),
                ],
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _open(const SongScreen()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(s.homeTryDemo,
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk, decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(height: 18),
              GestureDetector(
                onTap: () => _open(const AboutScreen()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(s.aboutTitle,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft,
                          decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(height: 18),
              Text(s.homeOffline,
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.filled = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final isRtl = L10n.directionOf(context) == TextDirection.rtl;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: filled ? kInk : Colors.transparent,
          border: Border.all(color: filled ? kInk : kRule, width: 1.2),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          children: [
            Icon(icon, size: 22, color: filled ? kPaper : kInk),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 21, color: filled ? kPaper : kInk)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: filled ? kPaper.withValues(alpha: 0.8) : kInkSoft)),
                ],
              ),
            ),
            Icon(
              isRtl ? Icons.arrow_back_ios_new : Icons.arrow_forward_ios,
              size: 12,
              color: filled ? kPaper : kInkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

/// The language switch, in the app and not only in a build flag. Each chip is the language's own
/// name in its own script, because that is the one label a person can read whichever language the
/// app is in right now.
class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.s});

  final Strings s;

  @override
  Widget build(BuildContext context) {
    final controller = L10n.maybeControllerOf(context);
    final current = L10n.langOf(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _chip(s.settingsArabic, current == AppLang.ar, () => controller?.set(AppLang.ar)),
        const SizedBox(width: 5),
        _chip(s.settingsEnglish, current == AppLang.en, () => controller?.set(AppLang.en)),
      ],
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(color: active ? kAccent : kRule, width: active ? 1.4 : 1),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(label,
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 10.5, color: active ? kAccent : kInkSoft)),
        ),
      );
}

/// One tap between paper and night. The icon shows the mode the app is in, not the one it would
/// switch to, because a control that names the other state is read as the state.
class _ThemeButton extends StatelessWidget {
  const _ThemeButton({required this.s});

  final Strings s;

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.maybeOf(context) ?? PaletteController.instance;
    final dark = Palette.isDark;
    return GestureDetector(
      // opaque: an icon inside a sized box is not hit-tested everywhere inside it, and a tap that
      // lands on the box but not the glyph would do nothing
      behavior: HitTestBehavior.opaque,
      onTap: () => controller?.set(dark ? AppBrightness.light : AppBrightness.dark),
      child: Semantics(
        label: dark ? s.settingsLight : s.settingsDark,
        button: true,
        // a 30-wide target: a 17 px icon is not something a thumb can be asked to hit
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 17, color: kInkSoft),
          ),
        ),
      ),
    );
  }
}
