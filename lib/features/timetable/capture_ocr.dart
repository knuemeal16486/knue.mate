// 시간표 캡처 글자 인식의 자르기 계산 — 상자(와 시각 칸)마다 사진을 잘라 키워서 읽는다. 순수 Dart.
// 그림을 자르고 ML Kit을 부르는 건 capture_import_screen.dart가 한다.
//
// 에브리타임 상자 글자는 11~12픽셀이라 캡처 한 장째로 읽으면 ML Kit이 많이 틀리거나 빠뜨렸다. 잘라서 3배로
// 키우면 33~36픽셀이 된다(ML Kit 안내: 한중일 글자는 24×24픽셀 이상).
//
// 조각마다 따로 한 번씩, 차례로 읽는다. 여러 조각을 한 장에 모아 한 번 읽지 않는 까닭:
// - 모아 붙이면 ML Kit이 옆 조각 글자를 한 줄로 묶는 문제(capture_text.dart 머리말)가 다시 생긴다.
// - 상자 20개를 3배로 붙인 그림은 수천 픽셀이라 인식기가 도로 줄일 수 있다.
// - 한 조각이 실패해도 나머지는 남는다.
// 동시에 돌리지 않는 건 인식기 하나를 같이 쓰고, 키운 그림이 한꺼번에 메모리에 올라가지 않게 하려는 것이다.
import 'dart:math' as math;

import 'capture_reader.dart';
import 'capture_text.dart';

/// 키우는 배율. 11~12픽셀 글자를 30픽셀 넘게.
const kCropScale = 3.0;

/// 키운 그림의 긴 변 한도(여백 포함). 넘으면 배율을 낮춘다(1배 아래로는 안 줄인다).
const kCropMaxSide = 2000;

/// 네모 둘레로 더 자르는 폭(사진 픽셀). 읽은 네모가 1~2픽셀 좁아도 글자 끝이 잘리지 않게.
/// 옆 상자 글자는 이만큼 들어와도 [rowsFromCrops]가 네모와 겹치지 않는 조각으로 보고 버린다.
const kCropPad = 2;

/// 키운 그림 둘레의 흰 여백(키운 그림 픽셀). 글자가 그림 가장자리에 붙으면 인식이 떨어진다 —
/// 옆 사진을 더 자르는 대신 흰색을 둘러 옆 상자 글자가 섞이지 않게 한다.
const kCropMargin = 16.0;

/// 사진의 한 부분을 [scale]배로 키우고 [margin]만큼 흰 여백을 둘러 그린 그림.
class CropPlan {
  /// 잘라 낼 자리(사진 좌표, 사진 안으로 자른 것).
  final CaptureRect source;
  final double scale;
  final double margin;
  const CropPlan(this.source, this.scale, {this.margin = kCropMargin});

  int get width => (source.width * scale + margin * 2).ceil();
  int get height => (source.height * scale + margin * 2).ceil();

  /// 키운 그림 좌표 → 사진 좌표.
  double toImageX(double x) => source.left + (x - margin) / scale;
  double toImageY(double y) => source.top + (y - margin) / scale;

  /// 사진 좌표 → 키운 그림 좌표(그릴 때·테스트용).
  double toCropX(double x) => (x - source.left) * scale + margin;
  double toCropY(double y) => (y - source.top) * scale + margin;

  /// 키운 그림에서 읽은 조각(글자들까지)을 사진 좌표로.
  OcrPiece toImage(OcrPiece p) => OcrPiece(
    p.text,
    toImageX(p.left),
    toImageY(p.top),
    toImageX(p.right),
    toImageY(p.bottom),
    [for (final g in p.glyphs) toImage(g)],
  );
}

/// [rect]를 [pad]만큼 넓혀 사진([imageWidth]×[imageHeight]) 안으로 자르고 배율을 정한다. 남는 게 없으면 null.
CropPlan? planCrop(
  CaptureRect rect,
  int imageWidth,
  int imageHeight, {
  int pad = kCropPad,
  double scale = kCropScale,
  int maxSide = kCropMaxSide,
  double margin = kCropMargin,
}) {
  final src = CaptureRect(
    math.max(0, rect.left - pad),
    math.max(0, rect.top - pad),
    math.min(imageWidth, rect.right + pad),
    math.min(imageHeight, rect.bottom + pad),
  );
  if (src.width <= 0 || src.height <= 0) return null;
  return CropPlan(src, _fitScale(math.max(src.width, src.height), scale, maxSide, margin), margin: margin);
}

double _fitScale(int longest, double scale, int maxSide, double margin) =>
    math.max(1.0, math.min(scale, (maxSide - margin * 2) / longest));

/// 조각 하나와 그 조각이 맡는 네모 번호([captureTextRects] 순서).
class CaptureCrop {
  final CropPlan plan;
  final List<int> targets;
  const CaptureCrop(this.plan, this.targets);
}

/// 글자를 읽을 네모들: 상자들(reading.blocks 순서) 다음에 시각 칸 줄들.
List<CaptureRect> captureTextRects(CaptureReading reading) => [
  for (final b in reading.blocks) b.rect,
  ...reading.labelRows,
];

/// 상자마다 한 조각, 시각 칸은 위에서부터 [kCropScale]배로 키워도 [kCropMaxSide]에 드는 만큼씩 묶어 한 조각.
/// 시각 칸 줄을 하나씩 자르면 조각이 열 개 넘게 늘고, 통째로 자르면 길어서 배율이 1.4배쯤으로 떨어진다.
List<CaptureCrop> planCaptureCrops(
  CaptureReading reading,
  int imageWidth,
  int imageHeight, {
  int pad = kCropPad,
  double scale = kCropScale,
  int maxSide = kCropMaxSide,
  double margin = kCropMargin,
}) {
  CropPlan? plan(CaptureRect r) =>
      planCrop(r, imageWidth, imageHeight, pad: pad, scale: scale, maxSide: maxSide, margin: margin);
  final crops = <CaptureCrop>[];
  for (var i = 0; i < reading.blocks.length; i++) {
    final p = plan(reading.blocks[i].rect);
    if (p != null) crops.add(CaptureCrop(p, [i]));
  }
  final labels = reading.labelRows;
  final base = reading.blocks.length;
  // 한 묶음의 높이 한도(사진 픽셀): 여백·둘레를 빼고 배율로 나눈 것.
  final limit = (maxSide - margin * 2) / scale - pad * 2;
  var start = 0;
  while (start < labels.length) {
    var end = start + 1; // [start, end)
    while (end < labels.length && labels[end].bottom - labels[start].top <= limit) {
      end++;
    }
    final union = CaptureRect(
      labels.sublist(start, end).map((r) => r.left).reduce(math.min),
      labels[start].top,
      labels.sublist(start, end).map((r) => r.right).reduce(math.max),
      labels[end - 1].bottom,
    );
    final p = plan(union);
    if (p != null) crops.add(CaptureCrop(p, [for (var k = start; k < end; k++) base + k]));
    start = end;
  }
  return crops;
}

/// 조각마다 읽은 글자([cropWords] — 키운 그림 좌표, [crops]와 같은 순서)를 사진 좌표로 되돌려
/// 그 조각이 맡은 네모에 나눈다. 돌려주는 것은 [rects] 순서의 줄들(사진 좌표). 맡은 조각이 없는 네모는 빈 줄.
/// 조각을 자를 때 둘레로 들어온 옆 상자 글자는 맡은 네모와 겹치지 않으면 버려진다.
List<List<OcrRow>> rowsFromCrops(
  List<CaptureRect> rects,
  List<CaptureCrop> crops,
  List<List<OcrPiece>> cropWords,
) {
  final out = [for (final _ in rects) <OcrRow>[]];
  for (var c = 0; c < crops.length && c < cropWords.length; c++) {
    final crop = crops[c];
    final words = [for (final w in cropWords[c]) crop.plan.toImage(w)];
    final rows = rowsByRect(words, [for (final t in crop.targets) rects[t]]);
    for (var k = 0; k < crop.targets.length; k++) {
      out[crop.targets[k]] = rows[k];
    }
  }
  return out;
}

/// [primary]에서 빈 네모만 [fallback](사진 한 장째로 읽은 것)으로 채운다.
List<List<OcrRow>> fillEmptyRows(List<List<OcrRow>> primary, List<List<OcrRow>> fallback) => [
  for (var i = 0; i < primary.length; i++)
    primary[i].isEmpty && i < fallback.length ? fallback[i] : primary[i],
];
