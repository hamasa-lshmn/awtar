import 'package:flutter/material.dart';

import 'about_screen.dart';
import 'analyse_screen.dart';
import 'band_screen.dart';
import 'ear_screen.dart';
import 'reference_screen.dart';
import 'song_screen.dart';
import 'tab_screen.dart';
import 'tuner_screen.dart';

/// The home screen: the four things the app does, the last song analysed, and a small way to try
/// the example. The demo is no longer the front door.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _lastFile;

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
            children: [
              Row(
                children: [
                  Text('أوتار',
                      style: const TextStyle(
                          fontFamily: 'PlexArabic', fontSize: 12, letterSpacing: 1.2, color: kInkSoft, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 8),
                  Container(width: 3, height: 3, decoration: const BoxDecoration(color: kInkSoft, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  const Text('دفتر العزف', style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
                ],
              ),
              const SizedBox(height: 14),
              const Text('إيه اللي هتعمله النهاردة؟',
                  style: TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 30, color: kInk, height: 1.15)),
              const SizedBox(height: 18),
              _Entry(
                title: 'حلّل أغنية',
                subtitle: 'اختار ملف من الموبايل وشوف النبض والأكوردات',
                icon: Icons.graphic_eq,
                filled: true,
                onTap: () => _open(AnalyseScreen(onResult: (r, name) {
                  if (mounted) setState(() => _lastFile = name);
                })),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'الموالف',
                subtitle: 'دَوِّر أوتارك بالميكروفون',
                icon: Icons.tune,
                onTap: () => _open(const TunerScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'تاب من نوتة',
                subtitle: 'MusicXML أو MIDI، بستاندرد أو دروب D أو باص أو عود',
                icon: Icons.music_note_outlined,
                onTap: () => _open(const TabScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'تدريب الأذن',
                subtitle: 'خمسة مستويات، من نغمة على المدرج لحد المقام',
                icon: Icons.hearing_outlined,
                onTap: () => _open(const EarScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'الفرقة',
                subtitle: 'مين ياخد إيه من الشارت: اقتراح جزء لكل عازف',
                icon: Icons.groups_outlined,
                onTap: () => _open(const BandScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'المرجع',
                subtitle: 'المقامات والسكيلز، مع الفريتبورد',
                icon: Icons.library_music_outlined,
                onTap: () => _open(const ReferenceScreen()),
              ),
              const SizedBox(height: 10),
              _Entry(
                title: 'مكتبتي',
                subtitle: _lastFile == null ? 'لسه مفيش أغاني محللة' : 'آخر أغنية: $_lastFile',
                icon: Icons.folder_outlined,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: kInk,
                      content: Text('حفظ الأغاني على الجهاز جاي في التحديث اللي بعده — دلوقتي كل تحليل بيتعرض على طول.',
                          style: TextStyle(fontFamily: 'PlexArabic')),
                    ),
                  );
                },
              ),
              const SizedBox(height: 26),
              Row(
                children: [
                  const Expanded(child: Divider(color: kRule)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text('أو',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft.withValues(alpha: 0.8))),
                  ),
                  const Expanded(child: Divider(color: kRule)),
                ],
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => _open(const SongScreen()),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('جرّب مثال جاهز (كليب ديمو)',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk, decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(height: 18),
              GestureDetector(
                onTap: () => _open(const AboutScreen()),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Text('عن التطبيق والإصدار',
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 11,
                          color: kInkSoft,
                          decoration: TextDecoration.underline)),
                ),
              ),
              const SizedBox(height: 18),
              const Text('كل حاجة بتتحسب على الموبايل. مفيش حساب ولا إنترنت.',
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
            Icon(Icons.arrow_back_ios_new, size: 12, color: filled ? kPaper : kInkSoft),
          ],
        ),
      ),
    );
  }
}
