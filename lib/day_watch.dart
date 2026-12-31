import 'dart:async';

import 'package:flutter/material.dart';

/// 날짜가 바뀐 것을 화면에 알린다.
///
/// 앱을 끄지 않고 두면 화면이 처음 열린 날에 멈춰 있었다 — 1월 1일 아침에
/// 어제 날짜와 어제 식단이 그대로 보였다. 자정이 지날 때와 앱으로 돌아올 때
/// 오늘을 다시 확인하고, 바뀌었으면 [today]로 알린다.
class DayWatch with WidgetsBindingObserver {
  DayWatch._();
  static final DayWatch _instance = DayWatch._();

  /// 오늘(시각 없음).
  static final ValueNotifier<DateTime> today = ValueNotifier<DateTime>(
    DateUtils.dateOnly(DateTime.now()),
  );

  static Timer? _midnight;

  /// 앱을 켤 때 한 번 부른다.
  static void start() {
    WidgetsBinding.instance.addObserver(_instance);
    check();
  }

  /// 오늘을 다시 확인하고 다음 자정에 또 확인하도록 맞춘다.
  static void check([DateTime? now]) {
    final at = now ?? DateTime.now();
    today.value = DateUtils.dateOnly(at);
    _midnight?.cancel();
    _midnight = Timer(untilNextDay(at), check);
  }

  @visibleForTesting
  static void stop() => _midnight?.cancel();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }
}


/// 다음 날 0시 1초까지 남은 시간. 순수 함수 — 테스트 대상.
Duration untilNextDay(DateTime now) =>
    DateTime(now.year, now.month, now.day + 1, 0, 0, 1).difference(now);
