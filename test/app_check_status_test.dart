import 'package:flutter_test/flutter_test.dart';
import 'package:knue_mate/app_check_status.dart';

void main() {
  test('상태 글', () {
    expect(appCheckStateLabel(AppCheckState.ok), '받음');
    expect(appCheckStateLabel(AppCheckState.failed), '실패');
    expect(appCheckStateLabel(AppCheckState.off), '꺼짐(개발 빌드)');
  });

  test('개발 빌드(테스트)는 꺼짐 — 토큰을 묻지 않는다', () async {
    expect(kAppCheckEnabled, isFalse);
    expect(await checkAppCheckToken(), AppCheckState.off);
  });
}
