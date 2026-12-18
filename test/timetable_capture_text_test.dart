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

  group('글자 줄 고르기', () {
    const lines = [
      OcrLine('8', 20, 70, 32, 95),
      OcrLine('9', 20, 205, 32, 230),
      OcrLine('홍길동', 70, 400, 150, 425),
      OcrLine('수리물리학I', 70, 345, 260, 375),
      OcrLine('자연과학관-441-0', 70, 440, 290, 465),
      OcrLine('다른 칸 글자', 320, 345, 500, 375),
    ];

    test('상자 안 줄을 위에서 아래로', () {
      expect(linesInside(lines, const CaptureRect(62, 332, 298, 600)), ['수리물리학I', '홍길동', '자연과학관-441-0']);
    });

    test('사진을 줄여 읽었으면 배율을 곱한다', () {
      expect(linesInside(lines, const CaptureRect(31, 166, 149, 300), scale: 0.5), ['수리물리학I', '홍길동', '자연과학관-441-0']);
    });

    test('첫 줄 시각 숫자', () {
      expect(hourFromLabel(lines, const CaptureRect(1, 61, 61, 196)), 8);
      expect(hourFromLabel(lines, const CaptureRect(1, 196, 61, 331)), 9);
      expect(hourFromLabel(const [OcrLine('3', 20, 70, 32, 95)], const CaptureRect(1, 61, 61, 196)), isNull); // 오후 숫자는 첫 줄일 수 없다
      expect(hourFromLabel(const [], const CaptureRect(1, 61, 61, 196)), isNull);
    });
  });
}
