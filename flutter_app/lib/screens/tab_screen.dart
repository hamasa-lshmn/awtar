import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../analysis/platform_audio.dart';
import '../l10n/strings.dart';
import '../tab/score_container.dart';
import '../tab/score_parser.dart';
import '../tab/tab.dart' as tablib;
import 'song_screen.dart' show kPaper, kInk, kInkSoft, kRule, kAccent;

/// Tab from a score: pick a MusicXML or MIDI file, choose the instrument, read the tab.
///
/// The tab is set in the notebook's own type: a mono face on paper, bars as columns, numbers on
/// their lines, the same plain-text export the band reads.
class TabScreen extends StatefulWidget {
  const TabScreen({super.key, this.debugSample = false});

  /// Screenshot hook (AWTAR_START=tabsheet): open on a small score with chords in it, so a still
  /// shows the sheet-to-tab path without a file picker.
  final bool debugSample;
  @override
  State<TabScreen> createState() => _TabScreenState();
}

class _TabScreenState extends State<TabScreen> {
  String _tuningId = 'guitar';
  String? _fileName;
  ParseException? _error;
  ParsedScore? _score;
  tablib.Tab? _tab;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.debugSample) {
      final score = parseAnything(bytes: utf8.encode(_sampleScore), fileName: 'sample.musicxml');
      _fileName = 'sample.musicxml';
      _score = score;
      _tab = tablib.buildTab(score.notes, _tuningId, bpm: score.bpm);
    }
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await PlatformAudio.pickFile();
      if (picked == null) {
        setState(() => _busy = false);
        return;
      }
      final bytes = await File(picked.path).readAsBytes();
      final score = parseAnything(bytes: bytes, fileName: picked.name);
      if (!mounted) return;
      setState(() {
        _fileName = picked.name;
        _score = score;
        _tab = tablib.buildTab(score.notes, _tuningId, bpm: score.bpm);
        _busy = false;
      });
    } on ParseException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
          _score = null;
          _tab = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ParseException(ParseErrorKind.failed);
          _score = null;
          _tab = null;
        });
      }
    }
  }

  void _setTuning(String id) {
    setState(() {
      _tuningId = id;
      final score = _score;
      if (score != null) _tab = tablib.buildTab(score.notes, id, bpm: score.bpm);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final tablib.Tab? tab = _tab;
    final score = _score;
    final error = _error;
    final errorText = error == null
        ? null
        : s.tabParseError(
            ParseErrorKindForUi.values.firstWhere((k) => k.name == error.kind.name), error.value);
    return Scaffold(
      backgroundColor: kPaper,
      appBar: AppBar(
        backgroundColor: kPaper,
        elevation: 0,
        foregroundColor: kInk,
        title: Text(s.tabTitle, style: const TextStyle(fontFamily: 'Amiri', fontWeight: FontWeight.w700, fontSize: 22)),
      ),
      body: Directionality(
        textDirection: L10n.directionOf(context),
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
          children: [
            if (_fileName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(_fileName!, style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: kInk)),
              ),
            Text(
              errorText ?? (score == null ? s.tabAccepted : s.tabScoreLine(score.partName, score.notes.length)),
              style: TextStyle(fontFamily: 'PlexArabic', fontSize: 12, color: errorText == null ? kInkSoft : kAccent),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _pick,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: BorderSide(color: kInk, width: 1.2),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
              ),
              child: Text(_busy ? s.tabReading : s.tabPickFile,
                  style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 14)),
            ),
            const SizedBox(height: 14),
            // instrument / tuning
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in tablib.tunings.values)
                  GestureDetector(
                    onTap: () => _setTuning(t.id),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        border: Border.all(color: _tuningId == t.id ? kAccent : kRule, width: _tuningId == t.id ? 1.6 : 1),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        L10n.langOf(context) == AppLang.ar ? t.nameAr : t.nameEn,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 11,
                            color: _tuningId == t.id ? kAccent : kInk),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (tab != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tabSummary(tab.bars, tab.noteCount, tab.unplaced.length),
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInkSoft),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: tablib.renderTabText(tab)),
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(s.tabCopied)),
                      );
                    },
                    icon: Icon(Icons.copy_outlined, size: 14, color: kInk),
                    label: Text(
                      s.tabCopy,
                      style: TextStyle(fontFamily: 'PlexArabic', fontSize: 11, color: kInk),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(border: Border.all(color: kRule)),
                // time runs left to right: in an RTL page the block would open on its last bar
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SelectableText(
                      tablib.renderTabText(tab),
                      style: TextStyle(fontFamily: 'TabMono', fontSize: 10, height: 1.45, color: kInk),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(s.tabLegend,
                  style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}

/// Four bars of a small progression with the triads written as chords, not a melody: the case a
/// strummed score makes for the tab.
const String _sampleScore = '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <part-list><score-part id="P1"><part-name>Guitar</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>4</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>E</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>G</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>G</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
    </measure>
    <measure number="2">
      <note><pitch><step>G</step><octave>2</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>B</step><octave>2</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>D</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>G</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>B</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>D</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>D</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>G</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
    </measure>
    <measure number="3">
      <note><pitch><step>A</step><octave>2</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>E</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>A</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>E</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>A</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
    </measure>
    <measure number="4">
      <note><pitch><step>F</step><octave>2</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>A</step><octave>2</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>F</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>A</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><chord/><pitch><step>C</step><octave>4</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
      <note><pitch><step>F</step><octave>3</octave></pitch><duration>4</duration><type>quarter</type></note>
    </measure>
  </part>
</score-partwise>
''';
