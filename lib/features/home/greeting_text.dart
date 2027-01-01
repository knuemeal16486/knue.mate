import 'package:flutter/material.dart';

import '../../legal_tips.dart' show keepKoreanWords;

/// 줄이 바뀌어도 자연스러운 자리에서 나눈 토막. 문장부호 뒤 띄어쓰기와, 문구에
/// `\n`을 넣어 둔 자리다. 끝의 그림 글자는 혼자 다음 줄로 가지 않게 앞말에 붙인다.
List<String> greetingChunks(String text) => text
    .replaceAll(RegExp(r' (?=\p{So})', unicode: true), '\u00A0')
    .split(RegExp(r'\s*\n\s*|(?<=[.!?,]) +'));

/// 홈 인사말. 한 줄에 들어가면 한 줄로 두고, 아니면 [greetingChunks]의 자리에서
/// 줄을 바꾼다. 토막 하나가 줄보다 길면 띄어쓰기에서만 바뀐다.
class GreetingText extends StatelessWidget {
  const GreetingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final chunks = greetingChunks(text);
    // 이음 문자에도 자간이 한 번씩 먹으므로 반으로 나눠 준다. 안 그러면 글자가 붙는다.
    final gap = style.letterSpacing ?? 0;
    final joined = style.copyWith(letterSpacing: gap / 2, wordSpacing: gap);
    return Semantics(
      label: chunks.join(' '),
      excludeSemantics: true,
      child: Wrap(
        spacing: 5, // 띄어쓰기 한 칸
        children: [
          for (final c in chunks) Text(keepKoreanWords(c), style: joined),
        ],
      ),
    );
  }
}
