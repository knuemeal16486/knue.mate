// 스토어에 낼 빌드를 만들기 전에 빠뜨리기 쉬운 것을 확인한다. 하나라도 걸리면 멈춘다(종료 코드 1).
//
//   dart run tool/check_release.dart --map3d=https://…/map3d/2/ [--ios]
//
// 값은 화면에 찍지 않는다. 빌드 로그에 열쇠가 남으면 안 된다.
import 'dart:io';

/// [env]는 `.env` 내용, [map3dUrl]은 빌드에 넘길 `MAP3D_URL`.
/// [androidSigning]은 서명 파일이 있는지. 아이폰 빌드면 null.
/// 순수 함수 — 테스트 대상.
List<String> releaseProblems({
  required String env,
  required String map3dUrl,
  required bool? androidSigning,
}) {
  final values = _envValues(env);
  bool empty(String k) => (values[k] ?? '').isEmpty;
  return [
    if (empty('BUS_API_KEY')) '.env의 BUS_API_KEY가 비어 있다. 버스 도착 정보가 안 나온다.',
    for (final k in ['GEMINI_API_KEY', 'VWORLD_API_KEY'])
      if (!empty(k)) '.env의 $k를 비운다. 앱은 안 쓰는데 앱 파일 안에 그대로 담긴다.',
    if (!RegExp(r'^https://.+/map3d/\d+/$').hasMatch(map3dUrl))
      'MAP3D_URL이 없거나 모양이 다르다. 새 3D 캠퍼스맵이 꺼진 채 나간다.',
    if (androidSigning == false) 'android/key.properties가 없다. 스토어 서명을 할 수 없다.',
  ];
}

/// 없어도 내보낼 수 있는 것. 알리기만 하고 빌드를 막지 않는다.
List<String> releaseNotes(String env) => [
  if ((_envValues(env)['BUS_ROUTE_API_KEY'] ?? '').isEmpty)
    '알림(빌드는 계속): .env의 BUS_ROUTE_API_KEY가 비어 있다. '
        '세종 버스의 노선 화면이 안 열린다(청주는 앱에 든 자료로 나온다).',
];

Map<String, String> _envValues(String env) {
  final values = <String, String>{};
  for (final line in env.split('\n')) {
    final i = line.indexOf('=');
    if (i <= 0 || line.trimLeft().startsWith('#')) continue;
    final v = line.substring(i + 1).trim();
    values[line.substring(0, i).trim()] = v.replaceAll(RegExp('["\']'), '');
  }
  return values;
}

void main(List<String> args) {
  final map = args
      .where((a) => a.startsWith('--map3d='))
      .map((a) => a.substring('--map3d='.length))
      .firstOrNull;
  final file = File('.env');
  final env = file.existsSync() ? file.readAsStringSync() : '';
  releaseNotes(env).forEach(stdout.writeln);
  final problems = releaseProblems(
    env: env,
    map3dUrl: map ?? Platform.environment['MAP3D_URL'] ?? '',
    androidSigning: args.contains('--ios')
        ? null
        : File('android/key.properties').existsSync(),
  );
  if (problems.isEmpty) {
    stdout.writeln('출시 빌드 준비됨');
    return;
  }
  problems.forEach(stderr.writeln);
  exitCode = 1;
}
