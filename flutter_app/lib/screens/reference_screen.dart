import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/note_sequence.dart';
import '../l10n/strings.dart';
import '../tab/tab.dart' show tunings;
import '../theory/scales.dart';
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

part 'reference/maqam_tab.dart';
part 'reference/scales_tab.dart';
part 'reference/scale_fretboard_painter.dart';


/// The reference screen: two tabs, المقامات and السكيلز, sharing one layout and one fretboard.
class ReferenceScreen extends StatefulWidget {
  const ReferenceScreen({super.key, this.debugLit = -1, this.debugMaqam});

  /// Screenshot hook: open on the scales tab with this step of the scale lit, as if it were
  /// playing. Only the AWTAR_START builds set it.
  final int debugLit;

  /// Screenshot hook: open on the maqam tab with this maqam chosen, so a still shows the quarter
  /// tones in place. Only the AWTAR_START builds set it.
  final String? debugMaqam;
  @override
  State<ReferenceScreen> createState() => _ReferenceScreenState();
}

class _ReferenceScreenState extends State<ReferenceScreen>
    with SingleTickerProviderStateMixin {
  void _update(VoidCallback fn) => setState(fn);

  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>>? _maqamat;
  String? _error;
  int _root = 0; // C
  int _litIndex = -1;
  late final NoteSequencePlayer _seq = NoteSequencePlayer(onIndex: (i) {
    if (mounted) setState(() => _litIndex = i);
  });
  String _scaleId = 'major';
  String _tuningId = 'guitar';
  String? _maqamId;
  final ScrollController _maqScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _maqScroll.dispose();
    _seq.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString('assets/data/maqamat.json');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      if (mounted) {
        setState(() {
          _maqamat = list;
          if (widget.debugLit >= 0) {
            _litIndex = widget.debugLit;
            _tabs.index = 1;
          }
          if (widget.debugMaqam != null) {
            _maqamId = widget.debugMaqam;
            _tabs.index = 0;
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Scale get _scale =>
      scales.firstWhere((s) => s.id == _scaleId, orElse: () => scales.first);

  /// The sounding frequency of a pitch class, in the octave that reads best on the neck.
  double _hz(int pc, {int octave = 4}) {
    final midi = (octave + 1) * 12 + pc;
    return 440.0 * _pow2((midi - 69) / 12);
  }

  double _pow2(double x) => math.pow(2, x).toDouble();

  void _playScale() {
    final pcs = _scale.pitchClassesFrom(_root);
    // up an octave, then back down, ending on the root
    final freqs = <double>[
      for (final pc in pcs) _hz(pc),
      _hz(_root, octave: 5),
      for (final pc in pcs.reversed.skip(1)) _hz(pc),
    ];
    setState(() {});
    _seq.play(freqs);
  }

  void _stopSequence() {
    _seq.stop();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(s.referenceTitle,
            style: const TextStyle(
                fontFamily: 'Amiri',
                fontWeight: FontWeight.w700,
                fontSize: 22)),
        bottom: TabBar(
          controller: _tabs,
          labelColor: kInk,
          unselectedLabelColor: kInkSoft,
          indicatorColor: kAccent,
          labelStyle: const TextStyle(
              fontFamily: 'PlexArabic',
              fontSize: 13,
              fontWeight: FontWeight.w500),
          tabs: [Tab(text: s.referenceMaqamat), Tab(text: s.referenceScales)],
        ),
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: TabBarView(
          controller: _tabs,
          children: [
            _maqamatTab(context),
            _scalesTab(context),
          ],
        ),
      ),
    );
  }

}
