import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/timetable/capture_reader.dart';
import 'package:knue_mate/features/timetable/capture_text.dart';

// 교수 이름은 지어낸 것이다(실제 캡처는 개인 자료라 쓰지 않는다).
void main() {
  group('parseBlockText', () {
    test('이름·교수·포털 강의실', () {
      final t = parseBlockText(['수리물리학I', '홍길동', '자연과학관-441-0']);
      expect((t.name, t.professor, t.room), ('수리물리학I', '홍길동', '자연과학관-441-0'));
    });

    test('두 줄 이름, 별표는 뺀다', () {
      final t = parseBlockText(['초등과학교육론', '★', '김가나', '교양학관-208-0']);
      expect((t.name, t.professor, t.room), ('초등과학교육론', '김가나', '교양학관-208-0'));
      final u = parseBlockText(['초등영어교육방', '법론★', '이다라', '종합교육관-203-', '0']);
      expect((u.name, u.professor, u.room), ('초등영어교육방법론', '이다라', '종합교육관-203-0'));
    });

    test('강의실이 줄에서 끊겨도 잇는다', () {
      expect(parseBlockText(['일반물리학I', '최가나', '자연과학관-4', '41-0']).room, '자연과학관-441-0');
      expect(parseBlockText(['공동체 인성', '의 함양', '박가나', '도서관(호연관)', '-408-0']).room, '도서관(호연관)-408-0');
      expect(parseBlockText(['공동체 인성', '의 함양', '박가나', '도서관(호연관)', '-408-0']).name, '공동체 인성의 함양');
    });

    test('칸이 작아 잘린 강의실 끝의 하이픈은 지운다', () {
      expect(parseBlockText(['역학I', '정가나', '자연과학관-440-']).room, '자연과학관-440');
    });

    test('교수·강의실 없는 두 줄 이름의 끝을 교수로 잘못 읽지 않는다', () {
      final t = parseBlockText(['일반물리학', '연습']);
      expect((t.name, t.professor, t.room), ('일반물리학연습', '', ''));
    });

    test('강의실이 잘린 세 줄 칸은 마지막 한글 이름을 교수로', () {
      final t = parseBlockText(['기본화학및', '실험I', '이가나']);
      expect((t.name, t.professor, t.room), ('기본화학및실험I', '이가나', ''));
    });

    test('아는 과목 이름이면 그 이름(띄어쓰기·로마 숫자 흔들림을 맞춘다)', () {
      const known = ['웹과 모바일 홈페이지의 이해와 제작', '체육실기III', '일반물리학 연습'];
      expect(parseBlockText(['웹과 모바일', '홈페이지의', '이해와 제작', '이가나'], known: known).name, '웹과 모바일 홈페이지의 이해와 제작');
      expect(parseBlockText(['체육실기Ill', '안가나', '체육관-100-0'], known: known).name, '체육실기III');
      expect(parseBlockText(['일반물리학', '연습'], known: known).name, '일반물리학 연습');
    });

    test('빈 칸', () {
      final t = parseBlockText(const []);
      expect((t.name, t.professor, t.room), ('', '', ''));
    });
  });

  group('줄바꿈된 강의실', () {
    test('하이픈으로 끝난 줄 + 숫자 줄', () {
      final t = parseBlockText(['수리물리학I', '홍길동', '자연과학관-', '441-0']);
      expect((t.name, t.professor, t.room), ('수리물리학I', '홍길동', '자연과학관-441-0'));
    });

    test('건물 이름 가운데서 끊긴 줄', () {
      final t = parseBlockText(['역학I', '홍길동', '자연과', '학관-441-0']);
      expect((t.name, t.professor, t.room), ('역학I', '홍길동', '자연과학관-441-0'));
      final u = parseBlockText(['교육학개론', '김가나', '교양', '학관-208-0']); // '학관'만으로도 건물 약칭이지만 더 긴 이름이 맞다
      expect((u.name, u.professor, u.room), ('교육학개론', '김가나', '교양학관-208-0'));
      final v = parseBlockText(['공동체 인성의 함양', '박가나', '도서관(호연', '관)-408-0']);
      expect((v.name, v.professor, v.room), ('공동체 인성의 함양', '박가나', '도서관(호연관)-408-0'));
    });

    test('교수 이름과 같은 줄에 건물 앞부분이 붙어도 가른다', () {
      final t = parseBlockText(['역학I', '홍길동 자연과', '학관-441-0']);
      expect((t.name, t.room), ('역학I', '자연과학관-441-0'));
    });

    test('하이픈을 다른 글자로 읽었거나 빠뜨린 강의실', () {
      expect(parseBlockText(['역학I', '홍길동', '자연과학관ㅡ441ㅡ0']).room, '자연과학관-441-0');
      expect(parseBlockText(['역학I', '홍길동', '자연과학관—441–0']).room, '자연과학관-441-0');
      expect(parseBlockText(['역학I', '홍길동', '자연과학관 441 0']).room, '자연과학관-441-0');
      expect(parseBlockText(['역학I', '홍길동', '자연과학관-44l-O']).room, '자연과학관-441-0');
    });

    test('하이픈 비슷한 글자가 이름 가운데 있으면 그대로', () {
      expect(parseBlockText(['국어~문학', '홍길동', '교양학관-208-0']).name, '국어~문학');
    });
  });

  group('글자 조각 나누기', () {
    OcrPiece word(String t, double l, double top, double r, double b, {bool glyphs = false}) {
      if (!glyphs) return OcrPiece(t, l, top, r, b);
      final w = (r - l) / t.length;
      return OcrPiece(t, l, top, r, b, [
        for (var i = 0; i < t.length; i++) OcrPiece(t[i], l + w * i, top, l + w * (i + 1), b),
      ]);
    }

    const mon = CaptureRect(62, 332, 170, 600), tue = CaptureRect(172, 332, 280, 600);

    test('상자 안 단어를 줄로 다시 짠다', () {
      final rows = rowsByRect([
        word('홍길동', 70, 400, 150, 425),
        word('공동체', 70, 345, 120, 375),
        word('인성', 125, 346, 160, 374),
        word('자연과학관-441-0', 70, 440, 168, 465),
        word('다른칸', 180, 345, 260, 375),
      ], [mon, tue]);
      expect([for (final r in rows[0]) r.text], ['공동체 인성', '홍길동', '자연과학관-441-0']);
      expect([for (final r in rows[1]) r.text], ['다른칸']);
    });

    test('두 요일 칸에 걸쳐 한 단어로 읽힌 글자는 글자째로 가른다', () {
      // '역학I일반화학' — 월요일 칸 끝의 '역학I'와 화요일 칸 '일반화학'이 붙어서 읽혔다.
      final rows = rowsByRect([word('역학I일반화학', 120, 345, 240, 375, glyphs: true)], [mon, tue]);
      expect([for (final r in rows[0]) r.text], ['역학I']);
      expect([for (final r in rows[1]) r.text], ['일반화학']);
    });

    test('격자 선을 읽은 | 는 버린다', () {
      final rows = rowsByRect([word('역학I', 70, 345, 120, 375), word('|', 168, 345, 172, 375)], [mon, tue]);
      expect([for (final r in rows[0]) r.text], ['역학I']);
      expect(rows[1], isEmpty);
    });

    test('사진을 줄여 읽었으면 배율을 곱한다', () {
      final rows = rowsByRect([word('수리물리학I', 140, 690, 320, 750)], [mon], scale: 0.5);
      expect([for (final r in rows[0]) r.text], ['수리물리학I']);
    });
  });

  group('첫 줄 시각', () {
    test('줄마다 숫자를 맞춰 본다(오후는 1, 2… 또는 13, 14…)', () {
      expect(firstHourFromLabels([['9'], ['10'], ['11'], ['12'], ['1'], ['2']]), 9);
      expect(firstHourFromLabels([['8'], ['9'], ['10']]), 8);
      expect(firstHourFromLabels([['9'], ['10'], ['11'], ['12'], ['13'], ['14']]), 9);
    });

    test('첫 칸을 못 읽거나 잘못 읽어도 나머지가 맞춘다', () {
      expect(firstHourFromLabels([[], ['10'], ['11'], ['12']]), 9);
      expect(firstHourFromLabels([['g'], ['9'], ['10'], ['11'], ['12'], ['1']]), 8);
      expect(firstHourFromLabels([['6'], ['10'], ['11'], ['12'], ['1']]), 9); // 첫 칸 '9'를 '6'으로
      expect(firstHourFromLabels([['1O'], ['11']]), 10);
    });

    test('숫자가 없으면 null', () {
      expect(firstHourFromLabels(const []), isNull);
      expect(firstHourFromLabels([['월'], []]), isNull);
    });
  });

  group('비슷한 이름 맞추기', () {
    test('자모 거리 — 받침·모음 하나는 1', () {
      expect(hangulJamo('각'), [0x1100, 0x1161, 0x11A8]);
      expect(hangulJamo('가A'), [0x1100, 0x1161, 0x41]);
      expect(jamoDistance('하', '학'), 1);
      expect(jamoDistance('곤', '관'), 1);
      expect(jamoDistance('육', '욱'), 1);
      expect(jamoDistance('과학', '수학'), 2);
      expect(jamoDistance('체육실기 III', '체육실기Ⅲ'), 0);
      expect(jamoDistance('확률·통계학I', '확률․통계학Ⅰ'), 0);
      expect(jamoDistance('', '가'), 2);
    });

    const known = [
      '초등과학교육론', '초등수학교육론', '자연과학개론', '수리물리학I', '수리물리학II', '기술교육론', '미술교육론',
      '교육학개론', '화학', '초등영어교육방법론', '초등국어교육방법론', '교육과정', '교육과정및평가',
    ];
    String name(List<String> lines) => parseBlockText(lines, known: known).name;

    test('한두 자모 틀린 과목 이름은 가장 가까운 아는 이름으로', () {
      expect(name(['초등과학교육롤', '홍길동', '교양학관-208-0']), '초등과학교육론');
      expect(name(['자연과하개론', '홍길동', '교양학관-208-0']), '자연과학개론');
      expect(name(['초등과학', '교욱론', '홍길동', '교양학관-208-0']), '초등과학교육론');
      expect(name(['기슬교육론', '홍길동', '교양학관-208-0']), '기술교육론'); // 미술교육론은 2
      expect(name(['수리물리하I', '홍길동', '자연과학관-441-0']), '수리물리학I'); // Ⅱ로 가지 않는다
    });

    test('가장 가까운 이름이 둘이거나 멀거나 짧으면 그대로', () {
      expect(name(['비술교육론', '홍길동', '교양학관-208-0']), '비술교육론'); // 기술·미술 둘 다 1
      expect(name(['초등국어교육론', '홍길동', '교양학관-208-0']), '초등국어교육론');
      expect(name(['화하', '홍길동', '자연과학관-441-0']), '화하');
      expect(name(['수리물리하III', '홍길동', '자연과학관-441-0']), '수리물리하III'); // 로마 숫자가 다르면 안 맞춘다
    });

    test('교수 가르기: 끝줄까지 아는 이름에 가까우면 이름, 끝줄을 뺀 쪽이 맞으면 교수', () {
      final t = parseBlockText(['초등영어교육방', '법롤', '종합교육관-203-0'], known: known);
      expect((t.name, t.professor), ('초등영어교육방법론', ''));
      final u = parseBlockText(['교육학개론', '이오', '교양학관-208-0'], known: known);
      expect((u.name, u.professor), ('교육학개론', '이오'));
      final v = parseBlockText(['교육과정', '박평가', '교양학관-208-0'], known: known);
      expect((v.name, v.professor), ('교육과정', '박평가'));
      final w = parseBlockText(['교육과정', '및평가', '교양학관-208-0'], known: known);
      expect((w.name, w.professor), ('교육과정및평가', ''));
      final x = parseBlockText(['초등과학교육롤', '김가나', '교양학관-208-0'], known: known);
      expect((x.name, x.professor), ('초등과학교육론', '김가나'));
    });

    test('칸이 작아 잘린 이름은 그것으로 시작하는 이름이 하나일 때만 잇는다', () {
      expect(name(['초등영어교육방']), '초등영어교육방법론');
      expect(name(['초등영어교육방', '홍길동', '교양학관-208-0']), '초등영어교육방'); // 교수가 보이면 안 잘렸다
      expect(name(['초등영어']), '초등영어'); // 짧으면 안 잇는다
      expect(parseBlockText(['문법과문장구조의이해'], known: const ['문법과문장구조의이해와습득', '문법과문장구조의이해와습득계']).name,
          '문법과문장구조의이해');
    });

    test('건물 이름 오타는 가장 가까운 건물로', () {
      expect(parseBlockText(['역학I', '홍길동', '자연과학곤-441-0']).room, '자연과학관-441-0');
      expect(parseBlockText(['역학I', '홍길동', '교양하관-2O8-0']).room, '교양학관-208-0');
      expect(parseBlockText(['역학I', '홍길동', '자연과학곤 441 0']).room, '자연과학관-441-0');
      expect(parseBlockText(['역학I', '홍길동', '자연학곤-441-0']).room, '자연학곤-441-0'); // 너무 멀다
      const twins = ['가나관', '가다관'];
      expect(parseBlockText(['역학I', '홍길동', '가라관-101-0'], buildings: twins).room, '가라관-101-0'); // 둘 다 1
      expect(parseBlockText(['역학I', '홍길동', '제3학생회곤-101-0'], buildings: const ['제1학생회관', '제2학생회관']).room,
          '제3학생회곤-101-0');
    });

    test('같은 과목 이름인지', () {
      expect(sameCourseName('초등과학교육론', '초등과학 교육론'), isTrue);
      expect(sameCourseName('초등과학교육론', '초등과학교육롤'), isTrue);
      expect(sameCourseName('체육실기Ⅲ', '체육실기Ill'), isTrue);
      expect(sameCourseName('초등과학교육론', '초등수학교육론'), isFalse);
      expect(sameCourseName('기술교육론', '미술교육론', known: known), isFalse);
      expect(sameCourseName('기슬교육론', '기술교육론', known: known), isTrue);
      expect(sameCourseName('수리물리학I', '수리물리학II'), isFalse);
      expect(sameCourseName('화학', '화하'), isFalse);
      expect(sameCourseName('', ''), isFalse);
    });

    test('실제 교육과정 이름 목록에서도 맞춘다', () {
      final names = <String>{};
      void walk(Object? v) {
        if (v is Map) {
          if (v['name'] is String && v.containsKey('credits')) names.add(v['name'] as String);
          v.values.forEach(walk);
        } else if (v is List) {
          v.forEach(walk);
        }
      }

      walk(jsonDecode(File('assets/academic/courses.json').readAsStringSync()));
      final all = names.toList();
      expect(all.length, greaterThan(1000));
      String snap(String n) => parseBlockText([n, '홍길동', '교양학관-208-0'], known: all).name;
      expect(snap('초등과학교육롤'), '초등과학교육론');
      expect(snap('교육학개룬'), '교육학개론');
      final dotted = snap('확률통계학I'); // 가운뎃점 표기가 여러 가지라 그중 하나
      expect((dotted.contains('통계학'), dotted != '확률통계학I', jamoDistance(dotted, '확률·통계학I')), (true, true, 0));
      expect(snap('음악전공실기Ⅸ'), '음악전공실기Ⅸ'); // 없는 번호는 그대로
    });
  });

  group('붙은 두 수업 가르기', () {
    // 시간 줄 100픽셀 간격(첫 줄 0).
    final reading = CaptureReading(
      dayCount: 5,
      firstLabel: const CaptureRect(0, 0, 40, 100),
      rows: 6,
      hourLines: const [0, 100, 200, 300, 400, 500, 600],
      blocks: const [
        CaptureBlock(weekday: 1, startOffsetMin: 0, endOffsetMin: 240, rect: CaptureRect(42, 0, 150, 400), color: 0xFFF2E7E7),
      ],
    );

    test('위 수업 글자가 끝나고 한참 뒤 새 글자가 시작하면 거기서 가른다', () {
      final (r, rows) = splitBlocksByText(reading, [
        const [
          OcrRow('수리물리학I', 6, 22),
          OcrRow('홍길동', 26, 40),
          OcrRow('자연과학관-441-0', 44, 58),
          OcrRow('역학I', 206, 222),
          OcrRow('김가나', 226, 240),
        ],
      ]);
      expect([for (final b in r.blocks) '${b.startOffsetMin}-${b.endOffsetMin}'], ['0-120', '120-240']);
      expect([for (final x in rows[1]) x.text], ['역학I', '김가나']);
    });

    test('글자가 위에 모여 있으면 그대로(긴 수업)', () {
      final (r, _) = splitBlocksByText(reading, [
        const [OcrRow('수리물리학I', 6, 22), OcrRow('홍길동', 26, 40), OcrRow('자연과학관-441-0', 44, 58)],
      ]);
      expect([for (final b in r.blocks) '${b.startOffsetMin}-${b.endOffsetMin}'], ['0-240']);
    });

    test('아래에 한 글자짜리 잡음은 가르지 않는다', () {
      final (r, _) = splitBlocksByText(reading, [
        const [OcrRow('수리물리학I', 6, 22), OcrRow('|', 300, 316)],
      ]);
      expect(r.blocks.length, 1);
    });
  });
  // 2026-12-19 사용자 캡처(진한 상자·흰 글자, 교수 없음)에서 실제로 나온 인식 결과로 만든 경우들.
  group('사용자 캡처에서 본 것', () {
    final known = <String>[];
    void walk(Object? v) {
      if (v is Map) {
        final n = v['name'];
        if (n is String && v.containsKey('credits')) known.add(n);
        v.values.forEach(walk);
      } else if (v is List) {
        v.forEach(walk);
      }
    }

    walk(jsonDecode(File('assets/academic/courses.json').readAsStringSync()));

    test('건물 이름 끝 글자를 틀리고 번호의 4를 A로 읽은 강의실', () {
      final t = parseBlockText(['조능수학!', '육방법론★', '교양학', '과A16-0'], known: known);
      expect((t.name, t.professor, t.room), ('초등수학교육방법론', '', '교양학관-416-0'));
    });

    test('줄바꿈으로 끊긴 건물 이름 + 한 자모 틀린 끝 글자', () {
      final t = parseBlockText(['육방법론', '교양학', '과-410-0'], known: known);
      expect((t.professor, t.room), ('', '교양학관-410-0'));
      final u = parseBlockText(['초등수학교육방법론', '교양학', '과416-0'], known: known);
      expect((u.name, u.professor, u.room), ('초등수학교육방법론', '', '교양학관-416-0'));
    });

    test('건물 이름이 온전하면 윗줄을 끌어오지 않는다', () {
      final t = parseBlockText(['일반물리학', '홍길동', '교양학관-416-0'], known: known);
      expect((t.name, t.professor, t.room), ('일반물리학', '홍길동', '교양학관-416-0'));
    });

    test('가르는 글자를 못 읽은 긴 이름은 아무 데도 맞추지 않는다', () {
      // 초등○○교육방법론이 여럿이라 '수'를 '!'로 읽으면 어느 과목인지 모른다.
      final t = parseBlockText(['초등!학교육방법론', '교양학관-416-0'], known: known);
      expect(t.name, '초등!학교육방법론');
    });
  });
}
