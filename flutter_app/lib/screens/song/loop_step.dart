part of '../song_screen.dart';

class _LoopStep extends StatelessWidget {
  const _LoopStep({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final int value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    Widget step(String sign, VoidCallback? onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            width: 22,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                border: Border.all(
                    color: onTap == null ? kRule.withValues(alpha: 0.4) : kRule)),
            child: Text(sign,
                style: TextStyle(
                    fontFamily: 'TabMono',
                    fontSize: 11,
                    color: onTap == null ? kInkSoft.withValues(alpha: 0.4) : kInk)),
          ),
        );

    return Row(
      children: [
        Text(label,
            style: TextStyle(fontFamily: 'PlexArabic', fontSize: 10, color: kInkSoft)),
        const SizedBox(width: 6),
        step('−', onMinus),
        Container(
          width: 30,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(border: Border.all(color: kRule)),
          child: Text('$value',
              style: TextStyle(fontFamily: 'TabMono', fontSize: 11, color: kInk)),
        ),
        step('+', onPlus),
      ],
    );
  }
}
