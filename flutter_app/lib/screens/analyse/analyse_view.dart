part of '../analyse_screen.dart';

extension _AnalyseView on _AnalyseScreenState {
  Widget _buildAnalyseView(BuildContext context) {
    final s = L10n.of(context);
    final r = _result;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _busy) {
          _askBeforeLeaving();
        }
      },
      child: Scaffold(
        backgroundColor: kPaper,
        appBar: AppBar(
          backgroundColor: kPaper,
          elevation: 0,
          foregroundColor: kInk,
          title: Text(s.analyseTitle,
              style: const TextStyle(
                  fontFamily: 'Amiri',
                  fontWeight: FontWeight.w700,
                  fontSize: 22)),
        ),
        body: Directionality(
          textDirection: L10n.directionOf(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: ListView(
              children: [
                if (_fileName != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(_fileName!,
                        style: TextStyle(
                            fontFamily: 'PlexArabic',
                            fontSize: 12,
                            color: kInk)),
                  ),
                Text(_detailText(s),
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 12,
                        color: kInkSoft)),
                const SizedBox(height: 4),
                Text(s.analyseOnDeviceNote,
                    style: TextStyle(
                        fontFamily: 'PlexArabic',
                        fontSize: 10.5,
                        color: kInkSoft.withValues(alpha: 0.8))),
                const SizedBox(height: 10),
                if (_busy) ...[
                  LinearProgressIndicator(
                      value: _progress, color: kInk, backgroundColor: kRule),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(s.analyseElapsed(_elapsed),
                          style: TextStyle(
                              fontFamily: 'TabMono',
                              fontSize: 11,
                              color: kInkSoft)),
                      const Spacer(),
                      TextButton(
                        onPressed: _cancel,
                        child: Text(s.analyseCancel,
                            style: TextStyle(
                                fontFamily: 'PlexArabic', color: kAccent)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (!_busy && _stage != _Stage.failed)
                  OutlinedButton(
                    onPressed: _pick,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kInk,
                      side: BorderSide(color: kInk, width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(3)),
                    ),
                    child: Text(s.analysePickButton,
                        style: const TextStyle(
                            fontFamily: 'PlexArabic', fontSize: 14)),
                  ),
                if (_stage == _Stage.failed) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        border: Border.all(color: kAccent, width: 1.2)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text((_errorTitle ?? (s) => s.analyseGenericError)(s),
                            style: TextStyle(
                                fontFamily: 'Amiri',
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                                color: kAccent)),
                        const SizedBox(height: 6),
                        Text(_errorHint == null ? '' : _errorHint!(s),
                            style: TextStyle(
                                fontFamily: 'PlexArabic',
                                fontSize: 12,
                                color: kInk)),
                        if (_fileName != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(s.analyseFileLabel(_fileName!),
                                style: TextStyle(
                                    fontFamily: 'PlexArabic',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () {
                                final path = _pickedPath;
                                if (path != null) _analyse(path);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                    border:
                                        Border.all(color: kAccent, width: 1.3)),
                                child: Text(s.analyseRetry,
                                    style: TextStyle(
                                        fontFamily: 'PlexArabic',
                                        fontSize: 12,
                                        color: kAccent)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            GestureDetector(
                              onTap: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                } else {
                                  _update(() {
                                    _stage = _Stage.idle;
                                    _errorTitle = null;
                                    _errorHint = null;
                                  });
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                    border: Border.all(color: kRule)),
                                child: Text(s.analysePickAnother,
                                    style: TextStyle(
                                        fontFamily: 'PlexArabic',
                                        fontSize: 12,
                                        color: kInk)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (r != null) ...[
                  _Row(
                      label: s.analyseTempo,
                      value: s.analyseBpm(r.bpm)),
                  _Row(label: s.analyseKey, value: r.keyName),
                  _Row(label: s.analyseBarCount, value: '${r.bars.length}'),
                  Divider(color: kRule, height: 26),
                  for (final b in r.bars)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text('${b.index}',
                                style: TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(b.chord,
                                style: TextStyle(
                                    fontFamily: 'Amiri',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 20,
                                    color: kInk)),
                          ),
                          Expanded(
                            child: Container(
                              height: 3,
                              color: b.confidence > 0.6
                                  ? kInk
                                  : (b.confidence > 0.4 ? kInkSoft : kAccent),
                            ),
                          ),
                          SizedBox(
                            width: 44,
                            child: Text('${(b.confidence * 100).round()}%',
                                textAlign: TextAlign.left,
                                style: TextStyle(
                                    fontFamily: 'TabMono',
                                    fontSize: 10,
                                    color: kInkSoft)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text(
                      s.analyseChordsReadNote,
                      style: TextStyle(
                          fontFamily: 'PlexArabic',
                          fontSize: 10,
                          color: kInkSoft)),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label,
              style: TextStyle(
                  fontFamily: 'PlexArabic', fontSize: 12, color: kInkSoft)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontFamily: 'TabMono', fontSize: 13, color: kInk)),
        ],
      ),
    );
  }
}
