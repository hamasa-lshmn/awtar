import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../theory/keys.dart';
import '../theory/scales.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// What the player chose: a new key/maqam, or a reset back to what the analysis said.
class KeyChoice {
  const KeyChoice(this.override);
  final KeyOverride? override;
}

/// The key and maqam override: pick a tonic and a mode, see what it does to the chart, apply it.
///
/// The sheet shows the effect before it is applied — how many bars fall inside the mode and which
/// chords would be renamed — because an override that only changed a label in the header would be
/// a lie about the music.
Future<KeyChoice?> showKeySheet(
  BuildContext context, {
  required DetectedKey detected,
  required List<String> chords,
  KeyOverride? current,
}) {
  return showModalBottomSheet<KeyChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: kPaper,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
    ),
    builder: (_) => _KeySheet(detected: detected, chords: chords, current: current),
  );
}

class _KeySheet extends StatefulWidget {
  const _KeySheet({required this.detected, required this.chords, this.current});
  final DetectedKey detected;
  final List<String> chords;
  final KeyOverride? current;

  @override
  State<_KeySheet> createState() => _KeySheetState();
}

class _KeySheetState extends State<_KeySheet> {
  late int _root = widget.current?.root ?? widget.detected.root;
  late String _modeId = widget.current?.modeId ?? widget.detected.modeId;
  late bool _correct = widget.current?.correct ?? false;
  List<Map<String, dynamic>>? _maqamat;

  @override
  void initState() {
    super.initState();
    _loadMaqamat();
  }

  Future<void> _loadMaqamat() async {
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _maqamat = list);
    } catch (_) {
      // the scales still work without the maqam data; the sheet just shows no maqam row
      if (mounted) setState(() => _maqamat = const []);
    }
  }

  List<Mode> get _modes => [
        for (final s in scales) Mode.fromScale(s),
        for (final m in _maqamat ?? const <Map<String, dynamic>>[]) Mode.fromMaqam(m),
      ];

  Mode get _mode {
    final all = _modes;
    for (final m in all) {
      if (m.id == _modeId) return m;
    }
    return all.first;
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final canCorrect = mode.canCorrect;
    final correct = _correct && canCorrect;
    final keyed = applyKey(widget.chords, mode, _root, correct: correct);
    final changes = <String>[
      for (final b in keyed.bars)
        if (b.changed) '${b.detected}→${b.chord}',
    ];
    final detectedMode = widget.detected.modeId == 'minor' ? 'ماينور' : 'ماچور';
    final isDefault = _root == widget.detected.root &&
        _modeId == widget.detected.modeId &&
        correct == false;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  width: 36,
                  height: 3,
                  color: kRule,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('المفتاح والمقام',
                        style: TextStyle(
                            fontFamily: 'Amiri',
                            fontWeight: FontWeight.w700,
                            fontSize: 24,
                            color: kInk)),
                    const SizedBox(height: 2),
                    Text(
                      'التحليل قال ${_rootName(widget.detected.root)} $detectedMode · '
                      '${widget.chords.length} بار',
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // the preview: what the chart becomes, before anything is applied
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 22),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: BoxDecoration(
                  border: Border.all(color: kRule),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(keyed.label,
                        style: const TextStyle(
                            fontFamily: 'Amiri',
                            fontWeight: FontWeight.w700,
                            fontSize: 21,
                            color: kInk)),
                    const SizedBox(height: 3),
                    Text(
                      '${keyed.inModeCount} من ${keyed.bars.length} بار جوه المقام'
                      '${keyed.changedCount > 0 ? ' · ${keyed.changedCount} كورد هيتغيّر' : ' · الكوردات زي ما هي'}',
                      style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
                    ),
                    if (changes.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        changes.take(5).join('  '),
                        style: const TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kAccent),
                      ),
                    ],
                    if (keyed.keyChords.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      const Text('كوردات المفتاح ده',
                          style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final c in keyed.keyChords)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(c.chord,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        fontFamily: 'Amiri',
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: kInk)),
                                const SizedBox(width: 3),
                                Text(c.numeral,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        fontFamily: 'TabMono', fontSize: 9, color: kInkSoft)),
                              ],
                            ),
                        ],
                      ),
                    ],
                    if (mode.isMaqam) ...[
                      const SizedBox(height: 6),
                      const Text(
                        'المقام بيغيّر السكيل والدرجات اللي كل بار واقف عليها. أرباع النغمة مالهاش كوردات متساوية، فالأسماء بتفضل زي ما التحليل سمّعها.',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft, height: 1.5),
                      ),
                    ] else ...[
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => setState(() => _correct = !_correct),
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          children: [
                            Container(
                              width: 15,
                              height: 15,
                              decoration: BoxDecoration(
                                border: Border.all(color: _correct ? kAccent : kInkSoft, width: 1.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: _correct
                                  ? const Icon(Icons.check, size: 12, color: kAccent)
                                  : null,
                            ),
                            const SizedBox(width: 7),
                            const Expanded(
                              child: Text(
                                'صحّح كوردات مش من السكيل',
                                style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInk),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                  children: [
                    const Text('الأساس',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var pc = 0; pc < 12; pc++)
                          _Chip(
                            label: noteNamesAr[pc],
                            selected: _root == pc,
                            onTap: () => setState(() => _root = pc),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('السكيل',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in scales)
                          _Chip(
                            label: s.nameAr,
                            selected: _modeId == s.id,
                            onTap: () => setState(() => _modeId = s.id),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('المقامات',
                        style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft)),
                    const SizedBox(height: 6),
                    if (_maqamat == null)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: SizedBox(
                          height: 14,
                          width: 14,
                          child: CircularProgressIndicator(strokeWidth: 1.4, color: kInkSoft),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final m in _maqamat!)
                            _Chip(
                              label: m['ar'] as String,
                              selected: _modeId == m['id'],
                              onTap: () => setState(() => _modeId = m['id'] as String),
                            ),
                        ],
                      ),
                    const SizedBox(height: 16),
                    const Text(
                      'المفتاح بيفسّر اللي اتسمع: نفس الكوردات، بس سكيل ودرجات تانية. الترانسبوز شغل الكابو، تحت.',
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft, height: 1.6),
                    ),
                  ],
                ),
              ),
              // actions
              Container(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: kRule)),
                ),
                child: Row(
                  children: [
                    if (widget.current != null)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(const KeyChoice(null)),
                        child: const Text('رجّع زي التحليل',
                            style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kAccent)),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: isDefault
                          ? () => Navigator.of(context).pop(const KeyChoice(null))
                          : () => Navigator.of(context).pop(
                                KeyChoice(KeyOverride(
                                    root: _root, modeId: _modeId, correct: correct)),
                              ),
                      style: FilledButton.styleFrom(
                        backgroundColor: kInk,
                        foregroundColor: kPaper,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                      ),
                      child: Text(isDefault ? 'زي التحليل' : 'طبّق',
                          style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _rootName(int pc) => noteNamesAr[pc];
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: selected ? kAccent : kRule, width: selected ? 1.5 : 1),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(label,
            style: TextStyle(
                fontFamily: 'PlexArabic', fontSize: 12, color: selected ? kAccent : kInk)),
      ),
    );
  }
}
