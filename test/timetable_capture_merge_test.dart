import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/timetable/capture_merge.dart';
import 'package:knue_mate/features/timetable/capture_reader.dart';
import 'package:knue_mate/features/timetable/capture_text.dart';

// 교수 이름은 지어낸 것이다(실제 캡처는 개인 자료라 쓰지 않는다).
// 색은 timetable_capture_test.dart의 시험 그림 색과 같다.
const _pink = 0xFFF2E8E7;
const _blue = 0xFFDEE8F6;
const _mint = 0xFFDBF1E9;

CaptureBlock _b(int day, int color) =>
    CaptureBlock(weekday: day, startOffsetMin: 0, endOffsetMin: 60, rect: const CaptureRect(0, 0, 1, 1), color: color);

// 시험용 철자 비교: 띄어쓰기를 빼고 한 글자까지 다르면 같은 이름.
bool _oneOff(String a, String b) {
  final x = a.replaceAll(' ', ''), y = b.replaceAll(' ', '');
  if ((x.length - y.length).abs() > 1 || x.length < 3) return false;
  var i = 0, j = 0, diff = 0;
  while (i < x.length && j < y.length) {
    if (x[i] == y[j]) {
      i++;
      j++;
      continue;
    }
    if (++diff > 1) return false;
    if (x.length > y.length) {
      i++;
    } else if (y.length > x.length) {
      j++;
    } else {
      i++;
      j++;
    }
  }
  return diff + (x.length - i) + (y.length - j) <= 1;
}

List<(String, String, String)> _rows(List<BlockText> ts) => [for (final t in ts) (t.name, t.professor, t.room)];

void main() {
  group('shareByColor', () {
    test('못 읽은 형제 상자를 채운다(강의실은 그대로)', () {
      final out = shareByColor(
        [_b(1, _pink), _b(3, _pink)],
        const [BlockText('수리물리학I', '홍길동', '자연과학관-441-0'), BlockText('', '', '자연과학관-440-0')],
      );
      expect(_rows(out), [
        ('수리물리학I', '홍길동', '자연과학관-441-0'),
        ('수리물리학I', '홍길동', '자연과학관-440-0'),
      ]);
    });

    test('강의실은 비어 있어도 나눠 쓰지 않는다', () {
      final out = shareByColor(
        [_b(1, _pink), _b(3, _pink)],
        const [BlockText('역학I', '정가나', '자연과학관-441-0'), BlockText('역학I', '정가나', '')],
      );
      expect(out[1].room, '');
    });

    test('철자가 틀린 형제는 같은 이름이면(주입한 비교) 고친다 — 많은 쪽이 이긴다', () {
      final blocks = [_b(1, _blue), _b(3, _blue), _b(5, _blue)];
      const texts = [
        BlockText('초등과학교육론', '김가나', ''),
        BlockText('초등과힉교육론', '김가니', ''),
        BlockText('초등과학교육론', '김가나', ''),
      ];
      expect(_rows(shareByColor(blocks, texts, sameName: _oneOff)), [
        for (var i = 0; i < 3; i++) ('초등과학교육론', '김가나', ''),
      ]);
      // 기본 비교(띄어쓰기만)로는 다른 이름이라 묶음을 건드리지 않는다.
      expect(_rows(shareByColor(blocks, texts)), _rows(texts));
    });

    test('띄어쓰기만 다른 것은 기본 비교로도 같다 — 수가 같으면 깔끔한 쪽', () {
      final out = shareByColor(
        [_b(1, _mint), _b(2, _mint)],
        const [BlockText('공동체 인성의 함양', '', ''), BlockText('공동체인성의 함양', '', '')],
      );
      expect(out.map((t) => t.name).toSet().length, 1);
      // 수가 같으면 이상한 글자(낱자모·기호)가 적은 쪽
      final odd = shareByColor(
        [_b(1, _mint), _b(2, _mint)],
        const [BlockText('초등과학교육론ㆍ', '', ''), BlockText('초등과학교육론', '', '')],
        sameName: _oneOff,
      );
      expect(odd.map((t) => t.name), everyElement('초등과학교육론'));
    });

    test('아는 과목 이름과 같은 쪽을 고른다', () {
      final out = shareByColor(
        [_b(1, _pink), _b(3, _pink), _b(4, _pink)],
        const [BlockText('일반물리학ㅣ', '', ''), BlockText('일반물리학ㅣ', '', ''), BlockText('일반물리학 I', '', '')],
        known: const ['일반물리학I'],
        sameName: _oneOff,
      );
      expect(out.map((t) => t.name), everyElement('일반물리학I'));
    });

    test('쓰레기 이름(한 글자·한글이 절반 안 됨)은 고친다', () {
      final out = shareByColor(
        [_b(1, _blue), _b(2, _blue), _b(4, _blue)],
        const [BlockText('기본화학및실험I', '이가나', ''), BlockText('기', '', ''), BlockText('Xl7E|', '이', '')],
      );
      expect(_rows(out), [for (var i = 0; i < 3; i++) ('기본화학및실험I', '이가나', '')]);
    });

    test('한 색에 뚜렷이 다른 이름 둘이면 그 묶음은 손대지 않는다(빈 칸·교수도)', () {
      const texts = [
        BlockText('수리물리학I', '홍길동', ''),
        BlockText('초등과학교육론', '', ''),
        BlockText('', '', ''),
      ];
      final out = shareByColor([_b(1, _pink), _b(2, _pink), _b(3, _pink)], texts, sameName: _oneOff);
      expect(_rows(out), _rows(texts));
    });

    test('잘린 이름은 다른 이름으로 본다(일반물리학 / 일반물리학실험)', () {
      const texts = [BlockText('일반물리학', '', ''), BlockText('일반물리학실험', '', '')];
      expect(_rows(shareByColor([_b(1, _mint), _b(2, _mint)], texts)), _rows(texts));
    });

    test('교수만 비었으면 교수를 채운다, 교수가 뚜렷이 다르면 교수는 그대로', () {
      final filled = shareByColor(
        [_b(1, _mint), _b(3, _mint)],
        const [BlockText('역학I', '', ''), BlockText('역학I', '정가나', '')],
      );
      expect(filled.map((t) => t.professor), ['정가나', '정가나']);
      final kept = shareByColor(
        [_b(1, _mint), _b(3, _mint)],
        const [BlockText('역학I', '박다라', ''), BlockText('', '정가나', '')],
      );
      expect(_rows(kept), [('역학I', '박다라', ''), ('역학I', '정가나', '')]);
    });

    test('JPEG 잡음만큼 다른 색은 묶고, 다른 파스텔 색은 묶지 않는다', () {
      const texts = [BlockText('수리물리학I', '', ''), BlockText('', '', '')];
      // 채널마다 3~6 차이 — 같은 색
      expect(shareByColor([_b(1, 0xFFF2E8E7), _b(3, 0xFFEFE4EA)], texts)[1].name, '수리물리학I');
      // 시험 그림에서 가장 가까운 두 과목 색(13 차이) — 다른 색
      expect(shareByColor([_b(1, _blue), _b(3, _mint)], texts)[1].name, '');
      expect(shareByColor([_b(1, _pink), _b(3, _blue)], texts)[1].name, '');
      // 색을 모르는 상자(0)는 묶지 않는다
      expect(shareByColor([_b(1, 0), _b(3, 0)], texts)[1].name, '');
    });

    test('색 묶음은 모든 상자와 가까워야 들어간다(사슬로 번지지 않는다)', () {
      // A–B 5, B–C 5, A–C 10: C는 A·B 묶음에 못 들어간다.
      final g = captureColorGroups([_b(1, 0xFFF0E0E0), _b(2, 0xFFF5E0E0), _b(3, 0xFFFAE0E0)]);
      expect(g, [
        [0, 1],
        [2],
      ]);
    });

    test('빈 목록·길이가 다른 목록', () {
      expect(shareByColor(const [], const []), isEmpty);
      expect(shareByColor([_b(1, _pink)], const []), isEmpty);
      const texts = [BlockText('역학I', '정가나', ''), BlockText('', '', ''), BlockText('', '', '')];
      // 상자가 둘뿐이면 셋째 글자는 그대로 돌려준다.
      final out = shareByColor([_b(1, _pink), _b(2, _pink)], texts);
      expect(_rows(out), [('역학I', '정가나', ''), ('역학I', '정가나', ''), ('', '', '')]);
    });

    test('입력을 바꾸지 않는다', () {
      final texts = [const BlockText('역학I', '', ''), const BlockText('', '', '')];
      shareByColor([_b(1, _pink), _b(2, _pink)], texts);
      expect(texts[1].name, '');
    });
  });

  group('글자 정리와 함께(parseBlockText → shareByColor)', () {
    const known = ['수리물리학I', '수리물리학II', '기술교육론', '미술교육론'];
    bool same(String a, String b) => sameCourseName(a, b, known: known);

    test('한쪽만 잘 읽은 과목: 오타 난 쪽을 고치고, 못 읽은 쪽을 채운다. 강의실은 그대로', () {
      final texts = [
        parseBlockText(['수리물리학I', '홍길동', '자연과학관-441-0'], known: known),
        parseBlockText(['수리물리하ㅣ', '홍길둥', '자연과학관-440-0']),
        parseBlockText(const []),
      ];
      final out = shareByColor([_b(1, _pink), _b(3, _pink), _b(5, _pink)], texts, known: known, sameName: same);
      expect([for (final t in out) t.name], ['수리물리학I', '수리물리학I', '수리물리학I']);
      expect([for (final t in out) t.professor], ['홍길동', '홍길동', '홍길동']);
      expect([for (final t in out) t.room], ['자연과학관-441-0', '자연과학관-440-0', '']);
      // 로마 숫자 I를 한글 'ㅣ'로 읽은 것도 혼자서 맞춘다.
      expect(parseBlockText(['수리물리하ㅣ', '홍길동', '자연과학관-441-0'], known: known).name, '수리물리학I');
    });

    test('자모 하나 차이인 다른 과목은 같은 색이어도 합치지 않는다', () {
      final texts = [
        parseBlockText(['기술교육론', '김가나', '교양학관-208-0'], known: known),
        parseBlockText(['미술교육론', '이다라', '미술관-101-0'], known: known),
      ];
      final out = shareByColor([_b(1, _pink), _b(2, _pink)], texts, known: known, sameName: same);
      expect([for (final t in out) t.name], ['기술교육론', '미술교육론']);
    });
  });
}
