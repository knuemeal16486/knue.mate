import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/features/timetable/capture_ocr.dart';
import 'package:knue_mate/features/timetable/capture_reader.dart';
import 'package:knue_mate/features/timetable/capture_text.dart';

// 사진 1000×2000, 한 시간 100픽셀, 시각 칸 x 0~40, 9시 줄부터 12줄(y 100~1300).
CaptureReading _reading(List<CaptureRect> rects) => CaptureReading(
  dayCount: 5,
  firstLabel: const CaptureRect(0, 100, 40, 200),
  rows: 12,
  blocks: [
    for (var i = 0; i < rects.length; i++)
      CaptureBlock(weekday: i + 1, startOffsetMin: 0, endOffsetMin: 60, rect: rects[i], color: 0xFFFFCC99),
  ],
  hourLines: [for (var k = 0; k <= 12; k++) 100 + k * 100],
);

/// 사진 좌표의 단어를 [plan]의 키운 그림 좌표로 — ML Kit이 조각에서 읽었을 자리.
OcrPiece _inCrop(CropPlan plan, String t, double l, double top, double r, double b) =>
    OcrPiece(t, plan.toCropX(l), plan.toCropY(top), plan.toCropX(r), plan.toCropY(b));

void main() {
  group('planCrop', () {
    test('둘레를 넓히고 3배로 키운다', () {
      final p = planCrop(const CaptureRect(100, 200, 300, 380), 1000, 2000)!;
      expect(
        (p.source.left, p.source.top, p.source.right, p.source.bottom),
        (100 - kCropPad, 200 - kCropPad, 300 + kCropPad, 380 + kCropPad),
      );
      expect(p.scale, kCropScale);
      expect(p.width, ((200 + kCropPad * 2) * kCropScale + kCropMargin * 2).ceil());
    });

    test('사진 가장자리에서는 사진 안으로 자른다', () {
      final p = planCrop(const CaptureRect(0, 0, 120, 90), 120, 1000)!;
      expect((p.source.left, p.source.top, p.source.right, p.source.bottom), (0, 0, 120, 90 + kCropPad));
      final q = planCrop(const CaptureRect(900, 1950, 1000, 2000), 1000, 2000)!;
      expect((q.source.right, q.source.bottom), (1000, 2000));
    });

    test('사진 밖 네모는 null', () {
      expect(planCrop(const CaptureRect(1200, 0, 1300, 50), 1000, 2000, pad: 0), isNull);
    });

    test('긴 상자는 배율을 낮춰 한도 안에, 1배 아래로는 안 줄인다', () {
      final p = planCrop(const CaptureRect(0, 0, 200, 1000), 1000, 3000)!;
      expect(p.scale, lessThan(kCropScale));
      expect(p.height, lessThanOrEqualTo(kCropMaxSide + 1));
      final huge = planCrop(const CaptureRect(0, 0, 200, 2900), 1000, 3000)!;
      expect(huge.scale, 1.0);
    });

    test('키운 그림 좌표 ↔ 사진 좌표가 서로 되돌아간다', () {
      final p = planCrop(const CaptureRect(321, 457, 503, 700), 1000, 2000)!;
      for (final (x, y) in [(321.0, 457.0), (400.5, 512.25), (503.0, 700.0)]) {
        expect(p.toImageX(p.toCropX(x)), closeTo(x, 1e-9));
        expect(p.toImageY(p.toCropY(y)), closeTo(y, 1e-9));
      }
      // 원래 네모의 왼쪽 위는 흰 여백 + 둘레 × 배율 자리에 그려진다.
      expect(p.toCropX(321), closeTo(kCropMargin + kCropPad * p.scale, 1e-9));
    });

    test('조각을 되돌릴 때 글자 자리도 같이 되돌린다', () {
      final p = planCrop(const CaptureRect(100, 100, 300, 300), 1000, 2000)!;
      final w = OcrPiece('가나', p.toCropX(110), p.toCropY(120), p.toCropX(150), p.toCropY(135), [
        OcrPiece('가', p.toCropX(110), p.toCropY(120), p.toCropX(130), p.toCropY(135)),
        OcrPiece('나', p.toCropX(130), p.toCropY(120), p.toCropX(150), p.toCropY(135)),
      ]);
      final back = p.toImage(w);
      expect([back.left, back.top, back.right, back.bottom], [
        closeTo(110, 1e-9),
        closeTo(120, 1e-9),
        closeTo(150, 1e-9),
        closeTo(135, 1e-9),
      ]);
      expect(back.glyphs.map((g) => (g.text, g.left.round(), g.right.round())), [('가', 110, 130), ('나', 130, 150)]);
    });
  });

  group('planCaptureCrops', () {
    test('상자마다 한 조각, 시각 칸은 한도 안에 드는 만큼씩 묶는다', () {
      final reading = _reading(const [CaptureRect(41, 100, 230, 300), CaptureRect(231, 300, 420, 450)]);
      final crops = planCaptureCrops(reading, 1000, 2000);
      expect(crops.take(2).map((c) => c.targets), [
        [0],
        [1],
      ]);
      final labelCrops = crops.skip(2).toList();
      // 시각 칸 12줄이 빠짐없이 한 번씩, 차례대로.
      expect(labelCrops.expand((c) => c.targets), [for (var k = 0; k < 12; k++) 2 + k]);
      expect(labelCrops.length, greaterThan(1));
      for (final c in labelCrops) {
        expect(c.plan.scale, kCropScale);
        expect(c.plan.height, lessThanOrEqualTo(kCropMaxSide));
      }
    });
  });

  group('rowsFromCrops', () {
    test('조각에서 읽은 글자가 제 상자로 간다(사진 좌표로 되돌려)', () {
      final reading = _reading(const [CaptureRect(41, 100, 230, 300), CaptureRect(231, 100, 420, 300)]);
      final rects = captureTextRects(reading);
      final crops = planCaptureCrops(reading, 1000, 2000);
      final a = crops[0].plan, b = crops[1].plan;
      final words = [
        [
          _inCrop(a, '일반물리학I', 50, 110, 200, 124),
          _inCrop(a, '홍길동', 50, 128, 100, 140),
          // 둘레로 들어온 옆 상자 글자 끝 — 이 상자와 겹치지 않으니 버린다.
          _inCrop(a, '수', 231, 110, 232, 124),
        ],
        [
          _inCrop(b, '수리물리학', 240, 110, 360, 124),
          _inCrop(b, '자연과학관-441-0', 240, 146, 400, 158),
        ],
        for (final c in crops.skip(2))
          [
            // 시각 칸 첫 줄 '9', 둘째 줄 '10'
            if (c.targets.contains(2)) _inCrop(c.plan, '9', 20, 104, 36, 118),
            if (c.targets.contains(3)) _inCrop(c.plan, '10', 14, 204, 36, 218),
          ],
      ];
      final rows = rowsFromCrops(rects, crops, words);
      expect(rows[0].map((r) => r.text), ['일반물리학I', '홍길동']);
      expect(rows[1].map((r) => r.text), ['수리물리학', '자연과학관-441-0']);
      expect(rows[0].first.top, closeTo(110, 1e-6)); // 사진 좌표
      expect(rows[1].last.bottom, closeTo(158, 1e-6));
      expect(rows[2].map((r) => r.text), ['9']);
      expect(rows[3].map((r) => r.text), ['10']);
      expect(rows.skip(4).every((r) => r.isEmpty), isTrue);
      expect(firstHourFromLabels([for (final r in rows.skip(2)) r.map((x) => x.text).toList()]), 9);
    });

    test('빈 상자만 한 장째 결과로 채운다', () {
      const a = [OcrRow('잘라 읽음', 0, 10)];
      const b = [OcrRow('한 장째', 0, 10)];
      final out = fillEmptyRows([a, const [], a], [b, b, const []]);
      expect(out.map((r) => r.map((x) => x.text).join()), ['잘라 읽음', '한 장째', '잘라 읽음']);
    });
  });
}
