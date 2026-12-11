import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:screenshot/screenshot.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'constants.dart' show showToast;
import 'ui_utils.dart';

/// 1주년 카드 설정(`app_settings/anniversary`, 관리자만 쓰고 누구나 읽는다).
///
/// 문서가 없거나 기간·스위치가 맞지 않으면 아무것도 안 보인다. 숫자(`stats`)는
/// 관리자가 손으로 넣는 공용 값이고, 개인 사용 기록은 쓰지 않는다.
class AnniversaryConfig {
  final bool enabled;
  final DateTime? startAt;
  final DateTime? endAt;

  /// https 주소만 남는다(그 밖은 null).
  final String? surveyUrl;

  /// 표시 순서대로 (이름, 값) — 아는 키만([kAnniversaryStatLabels]).
  final List<(String, String)> stats;

  const AnniversaryConfig({
    this.enabled = false,
    this.startAt,
    this.endAt,
    this.surveyUrl,
    this.stats = const [],
  });

  static const none = AnniversaryConfig();
}

/// 카드에 보여 줄 숫자의 키 → (이름, 단위). 여기 없는 키는 보여 주지 않는다.
const Map<String, (String, String)> kAnniversaryStatLabels = {
  'dailyUsers': ('하루 평균 이용자', '명'),
  'noticesCollected': ('모아 온 공지', '건'),
  'housingReports': ('자취방 시세 제보', '건'),
  'topMenu': ('가장 사랑받은 메뉴', ''),
};

DateTime? _parseTime(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v);
  return null;
}

/// https 주소면 그대로, 아니면 null. 순수 함수 — 테스트 대상.
String? safeSurveyUrl(Object? v) {
  if (v is! String) return null;
  final uri = Uri.tryParse(v.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  return uri.toString();
}

/// Firestore 문서 → 설정. 문서가 없거나 값이 엉뚱하면 꺼진 것으로 본다.
/// 순수 함수 — 테스트 대상.
AnniversaryConfig parseAnniversary(Map<String, dynamic>? data) {
  if (data == null) return AnniversaryConfig.none;
  final rawStats = data['stats'];
  final number = NumberFormat.decimalPattern('ko');
  final stats = <(String, String)>[];
  if (rawStats is Map) {
    for (final MapEntry(key: key, value: (label, unit))
        in kAnniversaryStatLabels.entries) {
      final v = rawStats[key];
      final text = v is num
          ? '${number.format(v)}$unit'
          : (v is String && v.trim().isNotEmpty ? v.trim() : null);
      if (text != null) stats.add((label, text));
    }
  }
  return AnniversaryConfig(
    enabled: data['enabled'] == true,
    startAt: _parseTime(data['startAt']),
    endAt: _parseTime(data['endAt']),
    surveyUrl: safeSurveyUrl(data['surveyUrl']),
    stats: stats,
  );
}

/// 카드를 보여 줄지. 켜져 있고, 기간 안이고, 이번 기간에 닫지 않았을 때만.
/// [dismissedStart]는 사용자가 닫았던 기간의 시작 시각(내년 기간엔 다시 뜬다).
/// 순수 함수 — 테스트 대상.
bool isAnniversaryCardVisible(
  AnniversaryConfig c,
  DateTime now, {
  DateTime? dismissedStart,
}) {
  final start = c.startAt, end = c.endAt;
  if (!c.enabled || start == null || end == null) return false;
  if (now.isBefore(start) || !now.isBefore(end)) return false;
  return dismissedStart == null || !dismissedStart.isAtSameMomentAs(start);
}

/// 설정을 앱 실행당 한 번 Firestore에서 받고 기기에도 적어 둔다.
class AnniversarySettings {
  AnniversarySettings._();

  static const _prefsKey = 'anniversary_settings';
  static const _dismissedKey = 'anniversary_dismissed_start';

  static final ValueNotifier<AnniversaryConfig> config =
      ValueNotifier(AnniversaryConfig.none);
  static final ValueNotifier<DateTime?> dismissedStart = ValueNotifier(null);

  static Future<void> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        config.value = parseAnniversary(jsonDecode(raw) as Map<String, dynamic>);
      }
      dismissedStart.value = DateTime.tryParse(prefs.getString(_dismissedKey) ?? '');
    } catch (e) {
      debugPrint('AnniversarySettings: 캐시 읽기 실패: $e');
    }
  }

  /// 앱이 켜질 때 한 번만 부른다(읽기 1건).
  static Future<void> refresh() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('app_settings')
          .doc('anniversary')
          .get();
      final data = snap.data();
      config.value = parseAnniversary(data);
      final prefs = await SharedPreferences.getInstance();
      if (data == null) {
        await prefs.remove(_prefsKey);
      } else {
        // Timestamp는 JSON이 안 되므로 문자열로 바꿔 적는다.
        await prefs.setString(_prefsKey, jsonEncode(data, toEncodable: (v) {
          if (v is Timestamp) return v.toDate().toIso8601String();
          return v.toString();
        }));
      }
    } catch (e) {
      debugPrint('AnniversarySettings: 갱신 실패: $e');
    }
  }

  static Future<void> dismiss() async {
    final start = config.value.startAt;
    if (start == null) return;
    dismissedStart.value = start;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKey, start.toIso8601String());
    } catch (e) {
      debugPrint('AnniversarySettings: 닫기 저장 실패: $e');
    }
  }
}

/// 홈 화면의 1주년 카드. 기간 밖이면 아무것도 그리지 않는다.
class AnniversaryHomeCard extends StatelessWidget {
  const AnniversaryHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AnniversaryConfig>(
      valueListenable: AnniversarySettings.config,
      builder: (context, config, _) => ValueListenableBuilder<DateTime?>(
        valueListenable: AnniversarySettings.dismissedStart,
        builder: (context, dismissed, _) {
          if (!isAnniversaryCardVisible(config, DateTime.now(),
              dismissedStart: dismissed)) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: AnniversaryCard(
              config: config,
              onDismiss: AnniversarySettings.dismiss,
            ),
          );
        },
      ),
    );
  }
}

/// 1주년 카드 본체(테스트에서 바로 그린다).
class AnniversaryCard extends StatefulWidget {
  const AnniversaryCard({
    super.key,
    required this.config,
    required this.onDismiss,
  });

  final AnniversaryConfig config;
  final VoidCallback onDismiss;

  @override
  State<AnniversaryCard> createState() => _AnniversaryCardState();
}

class _AnniversaryCardState extends State<AnniversaryCard> {
  final _shot = ScreenshotController();
  bool _sharing = false;

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    final box = context.findRenderObject() as RenderBox?;
    final origin = (box != null && box.hasSize)
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    try {
      final image = await _shot.capture(pixelRatio: 3);
      if (image == null) throw StateError('캡처 실패');
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(image, mimeType: 'image/png', name: 'knue_mate_1st.png')],
        text: 'KNUE Mate 1주년',
        sharePositionOrigin: origin,
      ));
    } catch (e) {
      debugPrint('1주년 카드 공유 실패: $e');
      if (mounted) showToast(context, '공유할 수 없어요');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _openSurvey(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('설문 열기 실패: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = KnueTokens.accentForeground(theme.primaryColor, isDark);
    final sub = isDark ? Colors.white60 : Colors.black54;
    final survey = widget.config.surveyUrl;

    final body = Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: KnueTokens.surface(isDark),
        borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🎉 KNUE Mate 1주년',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: accent)),
          const SizedBox(height: 4),
          Text('1년 동안 함께해 주셔서 고마워요.',
              style: TextStyle(fontSize: 13, color: sub)),
          if (widget.config.stats.isNotEmpty) const SizedBox(height: 12),
          for (final (label, value) in widget.config.stats)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(label,
                        style: TextStyle(fontSize: 13.5, color: sub)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(value,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Screenshot(controller: _shot, child: body),
            const SizedBox(height: 8),
            Row(
              children: [
                if (survey != null)
                  Expanded(
                    child: FilledButton.tonal(
                      onPressed: () => _openSurvey(survey),
                      child: const Text('설문 참여하기'),
                    ),
                  ),
                if (survey != null) const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _sharing ? null : _share,
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: const Text('카드 공유'),
                  ),
                ),
              ],
            ),
          ],
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton(
            tooltip: '닫기',
            icon: Icon(Icons.close_rounded, size: 18, color: sub),
            onPressed: widget.onDismiss,
          ),
        ),
      ],
    );
  }
}
