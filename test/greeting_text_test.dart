import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/constants.dart';
import 'package:knue_mate/features/home/greeting_text.dart';

/// 홈 머리글 글씨(24, 굵게)의 어림 폭. 글꼴은 앱이 받아 쓰는 것이라 저장소에 없어서,
/// Noto Sans KR로 잰 글자별 값을 쓴다.
double roughWidth(String s) => s.runes.fold(
  0,
  (w, r) =>
      w +
      switch (r) {
        0x20 || 0xA0 => 4.8,
        0x21 || 0x2C || 0x2E => 7, // ! , .
        0xFE0F => 0,
        >= 0xAC00 && <= 0xD7A3 => 21.5,
        >= 0x2600 => 30,
        _ => 12,
      },
);

/// 360dp 휴대폰에서 머리글 한 줄의 폭(좌우 여백 18씩).
const double kLine = 324;

Future<void> pumpGreeting(WidgetTester tester, String text, double width) =>
    tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: GreetingText(text, style: const TextStyle(fontSize: 24)),
          ),
        ),
      ),
    );

/// 화면에 그려진 줄. 낱말 사이 이음 문자는 뺀다.
List<String> drawnLines(WidgetTester tester) {
  final lines = <String>[];
  double? y;
  for (final p in tester.renderObjectList<RenderParagraph>(
    find.descendant(of: find.byType(GreetingText), matching: find.byType(RichText)),
  )) {
    var at = 0;
    var first = true;
    for (final c in p.text.toPlainText().characters) {
      final box = p.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + c.length),
      );
      at += c.length;
      if (box.isEmpty) continue;
      final top = p.localToGlobal(Offset(0, box.first.top)).dy;
      if (y == null || (top - y).abs() > 12) {
        lines.add('');
      } else if (first) {
        lines.last += ' ';
      }
      y = top;
      first = false;
      lines.last += c.replaceAll('\u200D', '').replaceAll('\u00A0', ' ');
    }
  }
  return [for (final l in lines) l.trim()];
}

void main() {
  final all = [for (final pool in kGreetings.values) ...pool];

  group('greetingChunks', () {
    test('문장부호 뒤와 표시해 둔 자리에서 나눈다', () {
      expect(greetingChunks('시험 기간이에요. 밥은 꼭 챙겨 먹어요'), [
        '시험 기간이에요.',
        '밥은 꼭 챙겨 먹어요',
      ]);
      expect(greetingChunks('폭염 주의! 실내에서\n시원하게 보내요'), [
        '폭염 주의!',
        '실내에서',
        '시원하게 보내요',
      ]);
    });

    test('끝의 그림 글자는 앞말에서 떼지 않는다', () {
      expect(greetingChunks('우산 챙기세요! ☔'), ['우산 챙기세요!\u00A0☔']);
    });
  });

  test('긴 인사말에는 끊을 자리가 있고, 나눈 줄은 360dp 한 줄에 들어간다', () {
    for (final g in all) {
      final chunks = greetingChunks(g);
      if (roughWidth(g) > 245) {
        expect(chunks.length, greaterThan(1), reason: '끊을 자리가 없다: $g');
      }
      // 이 문구만 좁은 휴대폰에서 세 줄이 된다.
      if (g.startsWith('메리 크리스마스!')) continue;
      for (final c in chunks) {
        expect(roughWidth(c), lessThanOrEqualTo(kLine), reason: c);
      }
    }
  });

  testWidgets('어떤 인사말도 낱말 중간에서 줄이 바뀌지 않는다', (tester) async {
    for (final g in all) {
      await pumpGreeting(tester, g, kLine);
      expect(drawnLines(tester).join(' '), g.replaceAll('\n', ' '));
    }
  });

  testWidgets('좁으면 끊을 자리에서 다음 줄로 가고, 넓으면 한 줄로 둔다', (tester) async {
    const g = '비 오는 날엔\n따뜻한 국물이 딱이죠';
    await pumpGreeting(tester, g, kLine);
    expect(drawnLines(tester), ['비 오는 날엔', '따뜻한 국물이 딱이죠']);
    await pumpGreeting(tester, g, 700);
    expect(drawnLines(tester), ['비 오는 날엔 따뜻한 국물이 딱이죠']);
  });

  testWidgets('낱말 안 자간이 그냥 글자로 그릴 때와 같다', (tester) async {
    const style = TextStyle(fontSize: 24, letterSpacing: -6);
    Future<double> widthOf(Widget w) async {
      await tester.pumpWidget(MaterialApp(home: Center(child: w)));
      return tester.getSize(find.byType(RichText)).width;
    }

    final plain = await widthOf(const Text('오늘도 청람인을 응원해요', style: style));
    final drawn = await widthOf(const GreetingText('오늘도 청람인을 응원해요', style: style));
    expect(drawn, closeTo(plain, 3.1)); // 맨 끝 글자에서만 자간 반만큼 다르다
  });

  testWidgets('화면 읽기에는 이음 문자 없이 한 문장으로 들린다', (tester) async {
    await pumpGreeting(tester, '비 오는 날엔\n따뜻한 국물이 딱이죠', kLine);
    expect(find.bySemanticsLabel('비 오는 날엔 따뜻한 국물이 딱이죠'), findsOneWidget);
  });
}
