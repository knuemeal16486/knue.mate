// 교양 과목 이름(assets/academic/liberal_courses.json)이 캡처 이름 맞추기 목록에 들어가는지.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/timetable/capture_text.dart';
import 'package:knue_mate/features/timetable/timetable_store.dart';

class _Bundle extends CachingAssetBundle {
  final Map<String, String> files;
  _Bundle(this.files);
  @override
  Future<ByteData> load(String key) async {
    final s = files[key];
    if (s == null) throw StateError('없음: $key');
    return ByteData.sublistView(utf8.encode(s));
  }
}

const _courses = '{"x": [{"name": "수리물리학I", "credits": 3}, {"name": "기술교육론", "credits": 2}]}';

void main() {
  final asset = File('assets/academic/liberal_courses.json').readAsStringSync();
  final liberal = liberalNamesFrom(asset);

  group('교양 과목 파일', () {
    test('형식대로 읽힌다', () {
      expect(liberal.length, greaterThan(300));
      expect(liberal, containsAll(['공동체인성의함양', '더불어사는시민인성', '교양영어회화Ⅰ', '생활과배드민턴']));
    });

    test('띄어쓰기만 다른 이름이 두 번 들지 않는다', () {
      final keys = liberal.map((n) => n.replaceAll(RegExp(r'\s'), '')).toList();
      expect(keys.toSet().length, keys.length);
    });

    test('원문 오타는 고쳐 두었다', () {
      expect(liberal, contains('평생학습과대중문화'));
      expect(liberal.where((n) => n.contains('대준') || n.contains('테이션')), isEmpty);
    });

    test('형식이 틀리면 빈 목록', () {
      expect(liberalNamesFrom(''), isEmpty);
      expect(liberalNamesFrom('{"schema": 2, "names": ["a"]}'), isEmpty);
      expect(liberalNamesFrom('{"schema": 1, "names": "a"}'), isEmpty);
      expect(liberalNamesFrom('{"schema": 1, "names": [" 가나 ", 3, ""]}'), ['가나']);
    });
  });

  group('courseNames', () {
    setUp(TimetableStore.debugReset);

    test('학과 과목에 교양 과목을 더한다', () async {
      final names = await TimetableStore.courseNames(
        _Bundle({
          'assets/academic/courses.json': _courses,
          kLiberalCoursesAsset: '{"schema": 1, "names": ["생활과배드민턴", "기술교육론"]}',
        }),
      );
      expect(names, ['기술교육론', '생활과배드민턴', '수리물리학I']);
    });

    test('교양 파일이 없어도 학과 과목은 나온다', () async {
      final names = await TimetableStore.courseNames(_Bundle({'assets/academic/courses.json': _courses}));
      expect(names, ['기술교육론', '수리물리학I']);
    });
  });

  group('캡처 이름 맞추기', () {
    final known = [...liberal, '수리물리학I', '기술교육론', '미술교육론'];

    test('띄어쓰기 없이 읽은 교양 이름도 맞춘다', () {
      expect(parseBlockText(['청람인의책임과실천', '홍길동', '교양학관-101-0'], known: known).name, '청람인의 책임과 실천');
    });

    test('받침 하나 틀린 교양 이름을 맞춘다', () {
      expect(parseBlockText(['더불어사는시민인성', '홍길동', '교양학관-101-0'], known: known).name, '더불어사는시민인성');
      expect(parseBlockText(['더불어사는시민인셩', '홍길동', '교양학관-101-0'], known: known).name, '더불어사는시민인성');
      expect(parseBlockText(['생활과배드먼턴', '홍길동', '교양학관-101-0'], known: known).name, '생활과배드민턴');
    });

    test('로마 숫자가 다르면 맞추지 않는다', () {
      expect(parseBlockText(['교양영어회화ㅣ', '홍길동', '교양학관-101-0'], known: known).name, '교양영어회화Ⅰ');
      expect(parseBlockText(['교양영어회화II', '홍길동', '교양학관-101-0'], known: known).name, '교양영어회화Ⅱ');
    });
  });
}
