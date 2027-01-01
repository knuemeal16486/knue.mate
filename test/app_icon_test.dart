import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

/// 1주년 아이콘에만 있는 촛불 자리(가로 49%, 세로 17.5%)가 불꽃색인지.
Future<bool> _hasCandle(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final pixels = (await image.toByteData())!;
  final x = (image.width * .49).round(), y = (image.height * .175).round();
  final at = (y * image.width + x) * 4;
  return pixels.getUint8(at) > 200 && pixels.getUint8(at + 2) < 160;
}

void main() {
  // 앱 아이콘은 날짜에 맞춰 저절로 바뀌지 않는다. 1월 25일부터 만드는 버전은 심사를
  // 거쳐 2월에 나가므로, 그때부터 이 테스트가 깨져 1주년 아이콘이 남는 것을 막는다.
  test('1주년 앱 아이콘은 2027년 1월까지만 쓴다', () async {
    expect(await _hasCandle('assets/icons/knue_icon_anniversary.png'), isTrue);
    expect(await _hasCandle('assets/icons/knue_icon.png'), isFalse);

    final android = await _hasCandle(
      'android/app/src/main/res/mipmap-xxxhdpi/launcher_icon.png',
    );
    final ios = await _hasCandle(
      'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png',
    );
    expect(android, ios, reason: '두 플랫폼의 아이콘이 다르다');
    if (!DateTime.now().isBefore(DateTime(2027, 1, 25))) {
      expect(ios, isFalse, reason: '원래 아이콘으로 되돌린다(CLAUDE.md "이벤트 앱 아이콘")');
    }
  });
}
