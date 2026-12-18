// 시간표 캡처 가져오기 — 사진에서 요일·시각·상자를 읽고(capture_reader.dart), 상자 안 글자는 기기 안
// 글자 인식(ML Kit, 한국어 모델이 앱에 들어 있다)으로 미리 채운다(capture_text.dart). 사람이 상자 그림을 보며
// 확인·고친다. 사진은 기기 밖으로 보내지 않고 저장하지도 않는다.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../building_data.dart';
import '../../ui_utils.dart';
import 'capture_merge.dart';
import 'capture_ocr.dart';
import 'capture_reader.dart';
import 'capture_text.dart';
import 'timetable_logic.dart';
import 'timetable_store.dart';

const _days = ['월', '화', '수', '목', '금', '토', '일'];

/// 사진을 고르고 읽어 확인 화면을 연다. 넣었으면 true.
Future<bool> importTimetableCapture(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final bundle = DefaultAssetBundle.of(context);
  // requestFullMetadata: false — 사진 보관함 권한 없이 고른 한 장만 받는다(iOS PHPicker).
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
  if (picked == null || !context.mounted) return false;
  // 읽는 동안(상자마다 잘라 키워 읽느라 몇 초 걸린다) 멈춘 것처럼 보이지 않게 닫을 수 없는 안내 창을 띄운다.
  final busy = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: _ReadingDialog()),
  );
  nav.push(busy);
  void closeBusy() {
    if (busy.isActive) nav.removeRoute(busy);
  }

  // 읽기에 실패하면(깨진 사진·예상 못 한 그림) 조용히 끝나지 않고 안내를 띄운다.
  ui.Image? image;
  CaptureReading? reading;
  var originalWidth = 0;
  try {
    final bytes = await picked.readAsBytes();
    // 카메라 사진(4800만 화소면 RGBA 약 200MB)은 폭 1600으로 줄여 연다. 스크린샷은 대개 그대로다.
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    originalWidth = desc.width;
    final codec = await desc.instantiateCodec(targetWidth: desc.width > 1600 ? 1600 : null);
    image = (await codec.getNextFrame()).image;
    codec.dispose();
    desc.dispose();
    buffer.dispose();
    final raw = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (raw != null) {
      reading = await compute(_read, (image.width, image.height, raw.buffer.asUint8List()));
    }
  } catch (_) {
    reading = null;
  }
  if (image == null || reading == null || reading.blocks.isEmpty) {
    closeBusy();
    image?.dispose();
    messenger.showSnackBar(
      const SnackBar(content: Text('시간표를 찾지 못했어요. 에브리타임 시간표 화면(밝은 화면)을 캡처해 주세요.')),
    );
    return false;
  }
  // 사진은 화면이 치운다(State.dispose) — 닫히는 애니메이션 동안에도 상자 그림을 그리기 때문이다.
  final shown = image, read = reading;
  List<String> names = const [];
  (List<BlockText>, int?, CaptureReading)? ocr;
  try {
    names = await TimetableStore.courseNames(bundle);
    ocr = await _recognize(picked.path, shown, read, scale: shown.width / originalWidth, known: names);
  } finally {
    closeBusy();
  }
  final done = await nav.push<bool>(
    MaterialPageRoute(
      builder: (_) => CaptureImportScreen(
        image: shown,
        reading: ocr?.$3 ?? read,
        courseNames: names,
        prefill: ocr?.$1,
        firstHourGuess: ocr?.$2,
        ownsImage: true,
      ),
    ),
  );
  return done == true;
}

CaptureReading? _read((int, int, Uint8List) a) => readTimetableCapture(a.$1, a.$2, a.$3);

/// 기기 안 글자 인식. 실패하면(모델 없음·예상 못 한 오류) null — 사람이 적는 원래 흐름으로 간다.
/// 돌려주는 것: 상자마다의 글자, 첫 줄 시각, 글자 묶음으로 가른 뒤의 상자들.
///
/// 상자·시각 칸마다 [shown]을 잘라 키워 읽는다(capture_ocr.dart). 잘라 읽기가 통째로 실패하면 사진 한 장째로
/// 읽고([path] 원본, 글자 좌표 × [scale] = 상자 좌표), 글자가 안 나온 상자가 있으면 그 상자만 한 장째 결과로 채운다.
Future<(List<BlockText>, int?, CaptureReading)?> _recognize(
  String path,
  ui.Image shown,
  CaptureReading reading, {
  required double scale,
  required List<String> known,
}) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
  try {
    final rects = captureTextRects(reading);
    final nBlocks = reading.blocks.length;
    List<List<OcrRow>>? rows;
    try {
      rows = await _recognizeCrops(recognizer, shown, reading, rects);
    } catch (e) {
      debugPrint('시간표 글자 인식(잘라 읽기) 실패: $e');
    }
    final anyBlockEmpty = rows == null || rows.take(nBlocks).any((r) => r.isEmpty);
    final labelsEmpty = rows == null || rows.skip(nBlocks).every((r) => r.isEmpty);
    if (anyBlockEmpty || labelsEmpty) {
      try {
        final words = _words(await recognizer.processImage(InputImage.fromFilePath(path)));
        final whole = rowsByRect(words, rects, scale: scale);
        rows = rows == null ? whole : fillEmptyRows(rows, whole);
      } catch (e) {
        if (rows == null) rethrow;
        debugPrint('시간표 글자 인식(한 장째) 실패: $e');
      }
    }
    if (rows.every((r) => r.isEmpty)) return null;
    final (split, blockRows) = splitBlocksByText(reading, rows.sublist(0, nBlocks));
    final buildingNames = {...kPortalBuildingNames, for (final b in kBuildings) b.name}.toList();
    final texts = [
      for (final r in blockRows) parseBlockText([for (final x in r) x.text], known: known, buildings: buildingNames),
    ];
    return (
      // 같은 색 상자(같은 과목)끼리 잘 읽은 이름·교수로 맞춘다(capture_merge.dart). 같은 과목인지는 교육과정 이름까지
      // 보고 가린다 — 안 주면 기술교육론·미술교육론처럼 자모 하나 차이 과목을 같은 과목으로 본다.
      shareByColor(split.blocks, texts, known: known, sameName: (a, b) => sameCourseName(a, b, known: known)),
      firstHourFromLabels([
        for (final r in rows.sublist(nBlocks)) [for (final x in r) x.text],
      ]),
      split,
    );
  } catch (e) {
    debugPrint('시간표 글자 인식 실패: $e');
    return null;
  } finally {
    await recognizer.close();
  }
}

/// ML Kit 결과를 단어(글자 포함) 조각으로.
List<OcrPiece> _words(RecognizedText text) {
  OcrPiece piece(String t, Rect r, [List<OcrPiece> glyphs = const []]) =>
      OcrPiece(t, r.left, r.top, r.right, r.bottom, glyphs);
  return [
    for (final b in text.blocks)
      for (final l in b.lines)
        for (final e in l.elements)
          piece(e.text, e.boundingBox, [for (final s in e.symbols) piece(s.text, s.boundingBox)]),
  ];
}

/// 조각마다 잘라 키운 그림을 임시 파일(PNG)로 써서 차례로 읽는다. 임시 폴더는 끝나면(실패해도) 통째로 지운다 —
/// 사진 조각을 기기에 남기지 않는다. ML Kit은 파일 경로로 주는 게 두 플랫폼에서 똑같이 된다
/// (바이트로 주면 Android는 NV21, iOS는 BGRA로 따로 만들어야 한다).
Future<List<List<OcrRow>>> _recognizeCrops(
  TextRecognizer recognizer,
  ui.Image shown,
  CaptureReading reading,
  List<CaptureRect> rects,
) async {
  final crops = planCaptureCrops(reading, shown.width, shown.height);
  final dir = await (await getTemporaryDirectory()).createTemp('timetable_ocr_');
  try {
    final words = <List<OcrPiece>>[];
    for (var i = 0; i < crops.length; i++) {
      final file = File('${dir.path}/crop_$i.png');
      await file.writeAsBytes(await _cropPng(shown, crops[i].plan), flush: true);
      words.add(_words(await recognizer.processImage(InputImage.fromFilePath(file.path))));
      await file.delete();
    }
    return rowsFromCrops(rects, crops, words);
  } finally {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// [plan]대로 흰 바탕에 사진 한 부분을 키워 그린 PNG.
Future<Uint8List> _cropPng(ui.Image image, CropPlan plan) async {
  final s = plan.source;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, plan.width.toDouble(), plan.height.toDouble()), Paint()..color = Colors.white);
  canvas.drawImageRect(
    image,
    Rect.fromLTRB(s.left.toDouble(), s.top.toDouble(), s.right.toDouble(), s.bottom.toDouble()),
    Rect.fromLTWH(plan.margin, plan.margin, s.width * plan.scale, s.height * plan.scale),
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final out = await picture.toImage(plan.width, plan.height);
  picture.dispose();
  try {
    final png = await out.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('PNG 변환 실패');
    return png.buffer.asUint8List();
  } finally {
    out.dispose();
  }
}

class _ReadingDialog extends StatelessWidget {
  const _ReadingDialog();

  @override
  Widget build(BuildContext context) => const Center(
    child: Card(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
            SizedBox(width: 16),
            Text('시간표를 읽고 있어요'),
          ],
        ),
      ),
    ),
  );
}

class CaptureImportScreen extends StatefulWidget {
  final ui.Image image;
  final CaptureReading reading;

  /// 자동완성 이름·건물(테스트·미리보기용). 없으면 교육과정 자료·건물 안내 자료에서.
  final List<String>? courseNames;
  final List<BuildingData>? buildings;

  /// 글자 인식으로 미리 채운 값(상자 순서). 없으면 빈 칸.
  final List<BlockText>? prefill;
  final int? firstHourGuess;

  /// true면 화면이 사라질 때 [image]를 해제한다.
  final bool ownsImage;
  const CaptureImportScreen({
    super.key,
    required this.image,
    required this.reading,
    this.courseNames,
    this.buildings,
    this.prefill,
    this.firstHourGuess,
    this.ownsImage = false,
  });

  @override
  State<CaptureImportScreen> createState() => _CaptureImportScreenState();
}

class _CaptureImportScreenState extends State<CaptureImportScreen> {
  // 에브리타임은 9시부터 그리고, 더 이른 수업이 있으면 위로 늘린다. 사진 숫자를 보고 사람이 맞춘다.
  late int _firstHour = widget.firstHourGuess ?? 9;
  late final List<TextEditingController> _names = _fields((t) => t.name);
  late final List<TextEditingController> _profs = _fields((t) => t.professor);
  late final List<TextEditingController> _rooms = _fields((t) => t.room);
  List<String> _courseNames = const [];
  int? _focused; // 자동완성을 보여 줄 상자
  List<String> _hits = const [];

  @override
  void initState() {
    super.initState();
    final given = widget.courseNames;
    if (given != null) {
      _courseNames = given;
    } else {
      TimetableStore.courseNames(DefaultAssetBundle.of(context)).then((n) {
        if (mounted) _courseNames = n;
      });
    }
  }

  List<TextEditingController> _fields(String Function(BlockText) pick) {
    final p = widget.prefill;
    return [
      for (var i = 0; i < widget.reading.blocks.length; i++)
        TextEditingController(text: p != null && i < p.length ? pick(p[i]) : ''),
    ];
  }

  bool get _prefilled => widget.prefill?.any((t) => t.name.isNotEmpty) ?? false;

  @override
  void dispose() {
    for (final c in [..._names, ..._profs, ..._rooms]) {
      c.dispose();
    }
    if (widget.ownsImage) widget.image.dispose();
    super.dispose();
  }

  /// 이 화면에서 이미 적은 이름이 먼저 — 같은 과목의 다른 요일 상자를 빨리 채운다.
  void _suggest(int i, String q) {
    final typed = {
      for (var j = 0; j < _names.length; j++)
        if (j != i && _names[j].text.trim().isNotEmpty) _names[j].text.trim(),
    };
    setState(() {
      _focused = i;
      _hits = q.trim().isEmpty
          ? typed.toList()
          : {...courseNameCandidates(typed, q), ...courseNameCandidates(_courseNames, q)}.take(8).toList();
    });
  }

  List<CaptureEntry> get _entries => [
    for (var i = 0; i < widget.reading.blocks.length; i++)
      CaptureEntry(widget.reading.blocks[i], _names[i].text, _rooms[i].text, _profs[i].text),
  ];

  // 버튼 숫자는 실제로 넣을 과목 수와 같게 — 24시를 넘는 상자(첫 줄 시각을 늦게 고른 경우)는 빠진다.
  int get _courseCount => coursesFromCapture(
    _entries,
    firstHour: _firstHour,
    buildings: const [],
    usedColors: const {},
    newId: (i) => '$i',
  ).length;

  Future<void> _save() async {
    final existing = TimetableStore.courses.value;
    var replace = false;
    if (existing.isNotEmpty) {
      final choice = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('지금 시간표가 있어요'),
          content: const Text('읽은 과목을 지금 시간표에 더할까요, 지금 시간표를 지우고 바꿀까요?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('취소')),
            TextButton(onPressed: () => Navigator.pop(c, 'replace'), child: const Text('바꾸기')),
            TextButton(onPressed: () => Navigator.pop(c, 'add'), child: const Text('더하기')),
          ],
        ),
      );
      if (choice == null) return;
      replace = choice == 'replace';
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final added = coursesFromCapture(
      _entries,
      firstHour: _firstHour,
      buildings: widget.buildings ?? kBuildings,
      usedColors: replace ? const {} : {for (final c in existing) c.colorIndex},
      newId: (i) => 'c${stamp}_$i',
    );
    await TimetableStore.save([if (!replace) ...existing, ...added]);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${added.length}과목을 넣었어요')));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final caption = KnueTokens.caption(isDark);
    final blocks = widget.reading.blocks;
    final count = _courseCount;
    return Scaffold(
      backgroundColor: KnueTokens.bg(isDark),
      appBar: AppBar(title: const Text('캡처로 가져오기')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            key: const ValueKey('capture-save'),
            onPressed: count == 0 ? null : _save,
            child: Text(count == 0 ? '과목 이름을 적어 주세요' : '$count과목 넣기'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          KnueCard(
            isDark: isDark,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                _Crop(image: widget.image, rect: widget.reading.firstLabel, width: 40, maxHeight: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '사진 맨 윗줄 숫자에 맞춰 주세요',
                    style: TextStyle(fontSize: 13, color: caption),
                  ),
                ),
                IconButton(
                  onPressed: _firstHour > 6 ? () => setState(() => _firstHour--) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                Text(
                  '$_firstHour시',
                  key: const ValueKey('capture-first-hour'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                IconButton(
                  onPressed: _firstHour < 12 ? () => setState(() => _firstHour++) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
            child: Text(
              '${_prefilled ? '수업 상자 ${blocks.length}개를 찾아 글자를 자동으로 읽었어요. 그림과 다르면 고쳐 주세요' : '수업 상자 ${blocks.length}개를 찾았어요. 그림을 보고 과목 이름을 적어 주세요'} — '
              '같은 이름은 한 과목으로 묶이고, 이름을 비운 상자는 넣지 않아요. 시간이 틀리면 넣은 뒤 고칠 수 있어요.',
              style: TextStyle(fontSize: 12, height: 1.45, color: caption),
            ),
          ),
          for (var i = 0; i < blocks.length; i++) _blockCard(i, isDark, caption),
        ],
      ),
    );
  }

  Widget _blockCard(int i, bool isDark, Color caption) {
    final b = widget.reading.blocks[i];
    final start = _firstHour * 60 + b.startOffsetMin, end = _firstHour * 60 + b.endOffsetMin;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: KnueCard(
        isDark: isDark,
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Crop(image: widget.image, rect: b.rect, width: 96, maxHeight: 150),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${_days[b.weekday - 1]} ${hhmm(start)}~${hhmm(end)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (b.weekday == 7)
                    Text('일요일은 시간표에 넣지 못해요', style: TextStyle(fontSize: 12, color: caption)),
                  const SizedBox(height: 8),
                  TextField(
                    key: ValueKey('capture-name-$i'),
                    controller: _names[i],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: '과목 이름', isDense: true, border: OutlineInputBorder()),
                    onTap: () => _suggest(i, _names[i].text),
                    onChanged: (v) => _suggest(i, v),
                  ),
                  if (_focused == i && _hits.isNotEmpty && !_hits.contains(_names[i].text.trim()))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final n in _hits)
                            ActionChip(
                              label: Text(n),
                              onPressed: () => setState(() {
                                _names[i].text = n;
                                _hits = const [];
                              }),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    key: ValueKey('capture-prof-$i'),
                    controller: _profs[i],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: '교수 (선택)', isDense: true, border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: ValueKey('capture-room-$i'),
                    controller: _rooms[i],
                    decoration: const InputDecoration(
                      labelText: '강의실 (선택)',
                      hintText: '자연과학관-441-0',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 사진의 한 부분을 [width] 폭으로 줄여 그린다(높이는 [maxHeight]까지).
class _Crop extends StatelessWidget {
  final ui.Image image;
  final CaptureRect rect;
  final double width, maxHeight;
  const _Crop({required this.image, required this.rect, required this.width, required this.maxHeight});

  @override
  Widget build(BuildContext context) {
    final h = (rect.height * width / rect.width).clamp(16.0, maxHeight);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: CustomPaint(size: Size(width, h), painter: _CropPainter(image, rect)),
    );
  }
}

class _CropPainter extends CustomPainter {
  final ui.Image image;
  final CaptureRect rect;
  _CropPainter(this.image, this.rect);

  @override
  void paint(Canvas canvas, Size size) {
    // 위쪽(과목 이름 자리)부터 보이게, 넘치는 아래는 자른다.
    final src = Rect.fromLTWH(
      rect.left.toDouble(),
      rect.top.toDouble(),
      rect.width.toDouble(),
      (size.height * rect.width / size.width).clamp(1.0, rect.height.toDouble()),
    );
    canvas.drawImageRect(image, src, Offset.zero & Size(size.width, src.height * size.width / src.width), Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_CropPainter old) => old.image != image || old.rect != rect;
}
