// 시간표 캡처의 글자 정리 — 기기 안 글자 인식(ML Kit)이 준 줄을 상자마다 이름·교수·강의실로 나눈다.
// 순수 Dart. 인식 자체는 capture_import_screen.dart가 한다.
import 'capture_reader.dart';

/// 인식된 한 줄과 그 자리(사진 픽셀).
class OcrLine {
  final String text;
  final double left, top, right, bottom;
  const OcrLine(this.text, this.left, this.top, this.right, this.bottom);
}

class BlockText {
  final String name, professor, room;
  const BlockText(this.name, this.professor, this.room);
}

/// 가운데가 [r] 안에 드는 줄을 위에서 아래로. [scale]은 상자 좌표 ÷ 글자 좌표(사진을 줄여 읽었을 때).
List<String> linesInside(List<OcrLine> lines, CaptureRect r, {double scale = 1}) {
  final inside = [
    for (final l in lines)
      if (_within((l.left + l.right) / 2 * scale, r.left, r.right) &&
          _within((l.top + l.bottom) / 2 * scale, r.top, r.bottom))
        l,
  ]..sort((a, b) => a.top != b.top ? a.top.compareTo(b.top) : a.left.compareTo(b.left));
  return [for (final l in inside) l.text];
}

bool _within(double v, int lo, int hi) => v >= lo && v <= hi;

/// 첫 줄 시각 칸의 숫자(6~12시). 못 읽으면 null — 화면이 기본값을 쓴다.
int? hourFromLabel(List<OcrLine> lines, CaptureRect label, {double scale = 1}) {
  for (final t in linesInside(lines, label, scale: scale)) {
    final n = int.tryParse(t.trim());
    // 첫 줄은 아침이다. 1~5는 오후 숫자라 첫 줄일 수 없다.
    if (n != null && n >= 6 && n <= 12) return n;
  }
  return null;
}

final _roomPart = RegExp(r'-\s*\d'); // '교양학관-208-0', '-408-0'
final _roomTail = RegExp(r'^[\d\s-]+$'); // 줄에서 끊긴 꼬리 '0', '41-0'
final _personName = RegExp(r'^[가-힣]{2,4}$');

/// 에브리타임 상자 글자: 과목 이름(여러 줄일 수 있다) → 교수 → 강의실(포털 표기). 칸이 작으면 뒤가 잘린다.
/// [known]은 교육과정 과목 이름 — 띄어쓰기·로마 숫자가 흔들려도 같으면 그 이름을 쓴다.
BlockText parseBlockText(List<String> raw, {List<String> known = const []}) {
  final lines = [
    for (final l in raw)
      if (l.replaceAll(RegExp('[★☆]'), '').trim().isNotEmpty) l.replaceAll(RegExp('[★☆]'), '').trim(),
  ];
  // 강의실: 하이픈 뒤 숫자가 처음 나오는 줄부터. 그 줄이 하이픈으로 시작하면 건물 이름은 윗줄이다.
  var roomAt = lines.indexWhere((l) => _roomPart.hasMatch(l));
  var room = '';
  if (roomAt >= 0) {
    if (lines[roomAt].startsWith('-') && roomAt > 0) roomAt--;
    final parts = [lines[roomAt]];
    for (var i = roomAt + 1; i < lines.length; i++) {
      if (_roomTail.hasMatch(lines[i]) || (i == roomAt + 1 && lines[i].startsWith('-'))) parts.add(lines[i]);
    }
    room = parts.join().replaceAll(' ', '');
    while (room.endsWith('-')) {
      room = room.substring(0, room.length - 1);
    }
  }
  final head = roomAt >= 0 ? lines.sublist(0, roomAt) : lines;
  // 교수: 이름 줄 뒤의 한글 2~4자. 강의실이 있거나 줄이 셋 이상일 때만 — '일반물리학/연습'의 '연습'을 교수로 읽지 않게.
  var professor = '';
  var nameLines = head;
  if (head.length >= 2 &&
      _personName.hasMatch(head.last) &&
      (roomAt >= 0 || head.length >= 3) &&
      _knownMatch(head.join(), known) == null) {
    professor = head.last;
    nameLines = head.sublist(0, head.length - 1);
  }
  final joined = nameLines.join();
  return BlockText(_knownMatch(joined, known) ?? joined, professor, room);
}

String? _knownMatch(String name, List<String> known) {
  if (name.isEmpty) return null;
  final key = _norm(name);
  for (final k in known) {
    if (_norm(k) == key) return k;
  }
  return null;
}

// 비교용: 띄어쓰기를 빼고, 인식이 헷갈리는 로마 숫자(Ⅰ·l·|·1)를 I로 맞춘다.
String _norm(String s) => s
    .replaceAll(RegExp(r'\s'), '')
    .replaceAll('Ⅲ', 'III')
    .replaceAll('Ⅱ', 'II')
    .replaceAll(RegExp('[Ⅰl|1]'), 'I');
