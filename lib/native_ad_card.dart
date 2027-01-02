import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'ad_service.dart';
import 'analytics.dart';
import 'ui_utils.dart';

/// 앱 디자인(Apple Inset Grouped & Squircle)에 완벽하게 일치하는
/// 원격 실시간 제휴 / 네이티브 인라인 광고 컴포넌트
///
/// Firebase Firestore 'sponsors' 컬렉션과 실시간 동기화되며,
/// 활성화된 제휴 광고가 없을 시 자동으로 기본 캠퍼스 제휴/안내 카드로 롤백됩니다.
class KnueNativeAdCard extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final String? callToAction;
  final IconData? icon;
  final String? imageUrl;
  final String? targetUrl;
  final bool isCompact;
  final String placement; // 'all', 'home', 'meal', 'bus', 'settings'
  final VoidCallback? onTap;

  const KnueNativeAdCard({
    super.key,
    this.title,
    this.subtitle,
    this.callToAction,
    this.icon,
    this.imageUrl,
    this.targetUrl,
    this.isCompact = false,
    this.placement = 'all',
    this.onTap,
  });

  // StatelessWidget이라 build()가 부모 rebuild마다 다시 불린다 — 매번
  // .snapshots()를 새로 부르면 StreamBuilder가 "스트림이 바뀌었다"고 보고
  // 기존 구독을 버리고 새로 구독하는데, 그 순간 자식(KnueAdmobNativeAd)도
  // 새 State로 다시 만들어져 이미 로드된 AdMob 광고까지 처음부터 다시 요청한다.
  // 그렇다고 무조건 하나만 만들어 영원히 재사용하면, Firestore 권한 오류처럼
  // 스트림이 한 번 error로 끝나버리는 사고가 나면(과거에 sponsors 규칙이
  // 안 배포돼 실제로 겪었다) 그 뒤로는 규칙을 고쳐도 앱을 껐다 켜기 전까진
  // 영영 복구가 안 된다. 그래서 "죽은 뒤에만" 새로 만든다 — 평소엔 하나를
  // 계속 재사용하고, 마지막으로 만든 스트림이 에러로 끝난 경우에만 다음
  // build()에서 새로 구독한다.
  static Stream<QuerySnapshot>? _cachedSponsorsStream;
  static bool _sponsorsStreamErrored = false;

  static Stream<QuerySnapshot> get _sponsorsStream {
    if (_cachedSponsorsStream == null || _sponsorsStreamErrored) {
      _sponsorsStreamErrored = false;
      _cachedSponsorsStream = FirebaseFirestore.instance
          .collection('sponsors')
          .snapshots()
          .transform(
            StreamTransformer.fromHandlers(
              handleError: (error, stackTrace, sink) {
                _sponsorsStreamErrored = true;
                sink.addError(error, stackTrace);
              },
            ),
          );
    }
    return _cachedSponsorsStream!;
  }

  Future<void> _handleTap(BuildContext context, String? url) async {
    if (onTap != null) {
      onTap!();
      return;
    }
    if (url != null && url.isNotEmpty) {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } else {
      _showAdInfoDialog(context);
    }
  }

  void _showAdInfoDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                "AD",
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Theme.of(context).primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text("청람 제휴 & 스폰서", style: TextStyle(fontSize: 17)),
          ],
        ),
        content: Text(
          "KNUE Mate는 한국교원대학교 학생들을 위한 비영리 서비스입니다.\n\n"
          "쾌적한 서버 운영 및 서비스 유지를 위한 제휴/광고 영역입니다.\n"
          "제휴 및 광고 문의: KNUE Mate 운영팀",
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("확인"),
          ),
        ],
      ),
    );
  }

  IconData _parseIcon(dynamic iconVal) {
    if (iconVal is! String) return Icons.campaign_rounded;
    switch (iconVal.toLowerCase().trim()) {
      case 'restaurant':
      case 'food':
      case 'meal':
      case 'dining':
        return Icons.restaurant_rounded;
      case 'cafe':
      case 'coffee':
        return Icons.local_cafe_rounded;
      case 'store':
      case 'shop':
      case 'mart':
        return Icons.storefront_rounded;
      case 'school':
      case 'study':
      case 'book':
        return Icons.school_rounded;
      case 'bus':
      case 'transport':
        return Icons.directions_bus_rounded;
      case 'event':
      case 'party':
      case 'festival':
        return Icons.celebration_rounded;
      case 'game':
      case 'esports':
        return Icons.sports_esports_rounded;
      case 'discount':
      case 'coupon':
        return Icons.local_offer_rounded;
      case 'housing':
      case 'room':
      case 'home':
        return Icons.home_rounded;
      case 'fitness':
      case 'gym':
      case 'sport':
        return Icons.fitness_center_rounded;
      case 'beer':
      case 'pub':
        return Icons.sports_bar_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  bool _isAdValid(Map<String, dynamic> data, DateTime now) {
    if (data['isActive'] == false) return false;

    // placement 체크
    final docPlacement = (data['placement'] ?? 'all').toString().toLowerCase().trim();
    final targetPlacement = placement.toLowerCase().trim();
    if (docPlacement != 'all' && targetPlacement != 'all' && docPlacement != targetPlacement) {
      return false;
    }

    // 시작일 체크
    if (data['startDate'] != null) {
      DateTime? start;
      final val = data['startDate'];
      if (val is Timestamp) {
        start = val.toDate();
      } else if (val is String) {
        start = DateTime.tryParse(val);
      }
      if (start != null && now.isBefore(start)) return false;
    }

    // 종료일 체크
    if (data['endDate'] != null) {
      DateTime? end;
      final val = data['endDate'];
      if (val is Timestamp) {
        end = val.toDate();
      } else if (val is String) {
        end = DateTime.tryParse(val);
        if (end != null && val.length <= 10) {
          end = DateTime(end.year, end.month, end.day, 23, 59, 59);
        }
      }
      if (end != null && now.isAfter(end)) return false;
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    // 1. 직접 넘겨준 데이터가 있는 경우 우선 사용
    if (title != null || targetUrl != null) {
      return _buildCardContent(
        context: context,
        cardTitle: title ?? "교원대생 맞춤 혜택 & 캠퍼스 소식",
        cardSubtitle: subtitle ?? "KNUE Mate와 함께하는 유용한 정보와 제휴 혜택을 확인해보세요.",
        cardCta: callToAction ?? "자세히 보기",
        cardIcon: icon ?? Icons.campaign_rounded,
        cardImageUrl: imageUrl,
        cardTargetUrl: targetUrl,
      );
    }

    // 2. Firebase 미초기화 시 — Firestore는 못 쓰지만 AdMob은 Firebase와
    //    무관하니 그쪽부터 시도한다.
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (Firebase.apps.isEmpty) {
      return KnueAdmobNativeAd(
        isCompact: isCompact,
        placement: placement,
        dark: dark,
      );
    }

    // 3. Firestore 'sponsors' 컬렉션 실시간 구독
    return StreamBuilder<QuerySnapshot>(
      stream: _sponsorsStream,
      builder: (context, snapshot) {
        // 규칙 미배포·권한 오류는 hasData가 false로만 나타나 조용히
        // fallback으로 넘어간다. 그 자체는 맞는 동작(광고 하나 때문에 화면이
        // 깨지면 안 된다)이지만, 로그가 없으면 "광고가 계속 안 뜬다"는 문제를
        // 진단할 길이 없다 — 실제로 sponsors 컬렉션에 규칙이 없어 전부
        // PERMISSION_DENIED였던 적이 있다.
        if (snapshot.hasError) {
          debugPrint('KnueNativeAdCard: sponsors 구독 실패: ${snapshot.error}');
        }
        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          final now = DateTime.now();
          final validDocs = snapshot.data!.docs
              .map((doc) => {
                    ...doc.data() as Map<String, dynamic>,
                    _kSponsorIdField: doc.id,
                  })
              .where((data) => _isAdValid(data, now))
              .toList();

          if (validDocs.isNotEmpty) {
            // priority 높은 순, 없으면 기본 정렬
            validDocs.sort((a, b) {
              final int pa = (a['priority'] is num) ? (a['priority'] as num).toInt() : 0;
              final int pb = (b['priority'] is num) ? (b['priority'] as num).toInt() : 0;
              return pb.compareTo(pa);
            });

            final sponsor = validDocs.first;
            final sponsorTitle = sponsor['title']?.toString() ?? "교원대 제휴 스폰서";
            final sponsorSubtitle = sponsor['subtitle']?.toString() ?? "KNUE Mate 제휴 혜택을 확인해보세요.";
            final sponsorCta = sponsor['callToAction']?.toString() ?? "자세히 보기";
            final sponsorIcon = _parseIcon(sponsor['icon']);
            final sponsorImageUrl = sponsor['imageUrl']?.toString();
            final sponsorUrl = sponsor['targetUrl']?.toString();

            final sponsorId = sponsor[_kSponsorIdField] as String;
            return _SponsorImpression(
              sponsorId: sponsorId,
              placement: placement,
              child: _buildCardContent(
                context: context,
                cardTitle: sponsorTitle,
                cardSubtitle: sponsorSubtitle,
                cardCta: sponsorCta,
                cardIcon: sponsorIcon,
                cardImageUrl: sponsorImageUrl,
                cardTargetUrl: sponsorUrl,
                sponsorId: sponsorId,
              ),
            );
          }
        }

        // 제휴 스폰서가 없거나 기간 만료 시 — AdMob으로 먼저 채워보고,
        // 그것도 안 되면 기본 안내 카드.
        return KnueAdmobNativeAd(
          isCompact: isCompact,
          placement: placement,
          dark: dark,
        );
      },
    );
  }

  Widget _buildDefaultFallback(BuildContext context) {
    return _buildCardContent(
      context: context,
      cardTitle: "교원대생 맞춤 혜택 & 캠퍼스 소식",
      cardSubtitle: "KNUE Mate와 함께하는 유용한 정보와 제휴 혜택을 확인해보세요.",
      cardCta: "자세히 보기",
      cardIcon: Icons.campaign_rounded,
      cardImageUrl: null,
      cardTargetUrl: null,
    );
  }

  Widget _buildCardContent({
    required BuildContext context,
    required String cardTitle,
    required String cardSubtitle,
    required String cardCta,
    required IconData cardIcon,
    required String? cardImageUrl,
    required String? cardTargetUrl,
    String? sponsorId,
  }) {
    void onCardTap() {
      if (sponsorId != null) AppAnalytics.logSponsorClick(sponsorId, placement);
      _handleTap(context, cardTargetUrl);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    // 스폰서가 로고/사진(imageUrl)을 넣었으면 그걸, 아니면 아이콘을 담는
    // 정사각 박스. 예전에는 imageUrl을 받기만 하고 그리는 코드가 없어서
    // 제휴처가 이미지를 등록해도 항상 기본 아이콘만 나왔다.
    Widget mediaBox({
      required double size,
      required double radius,
      required double iconSize,
    }) {
      final iconBox = Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: isDark ? 0.2 : 0.1),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Center(child: Icon(cardIcon, size: iconSize, color: primaryColor)),
      );
      if (cardImageUrl == null || cardImageUrl.isEmpty) return iconBox;
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.network(
          cardImageUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          // 잘못된 URL이거나 오프라인이면 조용히 아이콘으로 돌아간다 —
          // 광고 하나 때문에 깨진 이미지 아이콘이 보이면 안 된다.
          errorBuilder: (_, _, _) => iconBox,
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : iconBox,
        ),
      );
    }

    if (isCompact) {
      // 슬림형 인셋 스타일 (식단, 버스, 설정 탭 등)
      return Container(
        decoration: BoxDecoration(
          color: KnueTokens.cardSurfaceOf(context, isDark),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: KnueTokens.hairline(isDark),
            width: 0.8,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onCardTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  mediaBox(size: 36, radius: 10, iconSize: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white12
                                    : Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                "AD",
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.grey.shade600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                cardTitle,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          cardSubtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white54
                                : Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: isDark ? Colors.white30 : Colors.grey.shade400,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 메인 홈 화면용 인라인 카드 스타일
    return Container(
      decoration: BoxDecoration(
        color: KnueTokens.cardSurfaceOf(context, isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: KnueTokens.hairline(isDark),
          width: 0.8,
        ),
        boxShadow: KnueTokens.cardShadowOf(context, isDark),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onCardTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 상단: AD 라벨 + 스폰서 태그
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white12
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "AD",
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "청람 추천 & 스폰서",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: isDark ? Colors.white24 : Colors.grey.shade400,
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // 본문: 아이콘 + 제목/설명
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    mediaBox(size: 44, radius: 14, iconSize: 24),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cardTitle,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.3,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            cardSubtitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: isDark
                                  ? Colors.white60
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 하단: 액션 버튼
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: isDark ? 0.16 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        cardCta,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: primaryColor,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: primaryColor,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 스폰서 문서 번호를 데이터 맵에 함께 싣는 키(Firestore 필드와 겹치지 않게).
const String _kSponsorIdField = '__sponsorId';

/// 스폰서 카드가 화면에 50% 이상 1초 넘게 보이면 `sponsor_impression`을 센다
/// (스폰서마다 실행당 1회는 [AppAnalytics]가 지킨다). 제휴처에 보여 줄 노출 수다.
class _SponsorImpression extends StatefulWidget {
  const _SponsorImpression({
    required this.sponsorId,
    required this.placement,
    required this.child,
  });

  final String sponsorId;
  final String placement;
  final Widget child;

  @override
  State<_SponsorImpression> createState() => _SponsorImpressionState();
}

class _SponsorImpressionState extends State<_SponsorImpression> {
  Timer? _timer;

  void _onVisibility(VisibilityInfo info) {
    if (!mounted) return;
    if (info.visibleFraction >= 0.5) {
      _timer ??= Timer(const Duration(seconds: 1), () {
        AppAnalytics.logSponsorImpression(widget.sponsorId, widget.placement);
      });
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => VisibilityDetector(
        key: ValueKey('sponsor-${widget.sponsorId}-${widget.placement}'),
        onVisibilityChanged: _onVisibility,
        child: widget.child,
      );
}

/// 받은 지 이만큼 지난 네이티브 광고는 다시 쓰지 않는다
/// (애드몹 권장: 1시간 넘은 네이티브 광고는 보여주지 않는다).
const Duration kNativeAdMaxAge = Duration(minutes: 55);

/// 광고를 새로 요청해야 하나. [cachedAt]은 그 자리에 맡아 둔 광고를 받은 시각
/// (맡아 둔 게 없으면 null). 순수 함수 — 테스트 대상.
///
/// 스폰서가 그 자리를 채우면 [KnueNativeAdCard]가 애드몹 위젯을 아예 만들지
/// 않으므로 여기까지 오지 않는다.
bool shouldRequestNativeAd({required DateTime? cachedAt, required DateTime now}) =>
    cachedAt == null || now.difference(cachedAt) >= kNativeAdMaxAge;

/// 화면에서 내려간 광고를 자리(placement×크기)마다 하나씩 맡아 둔다.
///
/// 하단 탭은 PageView라 벗어난 탭이 dispose되고, 예전엔 돌아올 때마다 광고를
/// 새로 요청했다(요청 6.5건당 노출 1건, 2026-12). 이제 카드가 사라질 때 광고를
/// 여기 돌려주고, 다시 생기면 꺼내 쓴다. 화면에 붙어 있는 광고는 여기 없다 —
/// 꺼내 간 쪽이 돌려줄 때까지 아무도 못 가져가므로 한 광고가 두 AdWidget에
/// 동시에 붙지 않는다. 앱이 꺼지면 같이 사라진다(세션 동안만).
///
/// [T]는 테스트에서 광고 대신 아무 값이나 넣으려고 둔 것이다.
class NativeAdPool<T> {
  NativeAdPool(this._dispose);

  final void Function(T ad) _dispose;
  final Map<String, (T, DateTime)> _idle = {};

  /// 맡아 둔 광고와 받은 시각을 꺼낸다. 없거나 오래됐으면 null(오래된 건 버린다).
  (T, DateTime)? take(String key, DateTime now) {
    final entry = _idle.remove(key);
    if (entry == null) return null;
    if (shouldRequestNativeAd(cachedAt: entry.$2, now: now)) {
      _dispose(entry.$1);
      return null;
    }
    return entry;
  }

  /// 다 쓴 광고를 돌려준다. 자리마다 하나만 남긴다 — 더 최근에 받은 것.
  void giveBack(String key, T ad, DateTime loadedAt) {
    final old = _idle[key];
    if (old != null) {
      if (old.$2.isAfter(loadedAt)) {
        _dispose(ad);
        return;
      }
      _dispose(old.$1);
    }
    _idle[key] = (ad, loadedAt);
  }
}

final NativeAdPool<NativeAd> _nativeAdPool = NativeAdPool((ad) => ad.dispose());

/// 스폰서(Firestore `sponsors` 컬렉션)가 없을 때 마지막 대체 수단.
/// AdMob 네이티브 광고를 먼저 띄워보고, 못 띄우면(웹·데스크톱, 미지원 플랫폼,
/// 노 필, 로드 실패) 기존 기본 안내 카드로 조용히 물러난다 — 광고 하나
/// 때문에 화면에 빈 공간이나 깨진 모습이 남으면 안 된다.
///
/// 처음부터 기본 안내 카드를 그려두고, AdMob이 로드에 성공했을 때만 그
/// 자리를 native 광고로 바꿔치기한다. 로딩 중 빈 화면이 잠깐 보이는 것보다
/// 이쪽이 덜 어색하다.
///
/// 컴팩트(isCompact) 자리(식단·버스·설정 탭)는 전용 압축 레이아웃
/// (native_ad_layout_compact.xml, NativeAdFactoryImpl(isCompact: true))을 쓴다
/// — KnueNativeAdCard의 압축 스폰서 카드와 같은 한 줄짜리 모양으로, 이미지
/// 없이 아이콘+제목/설명+버튼만 있다.
/// 받은 광고는 [NativeAdPool]에 맡겼다가 같은 자리에서 다시 쓴다.
class KnueAdmobNativeAd extends StatefulWidget {
  final bool isCompact;

  /// 광고 자리('home'·'meal'·'bus'·'settings'). 크기·밝기와 함께 캐시 열쇠가 된다.
  final String placement;

  /// 네이티브 카드는 한 번 그리면 색이 안 바뀐다. 그래서 밝기가 바뀌면 새로 받는다(key).
  final bool dark;

  KnueAdmobNativeAd({
    required this.isCompact,
    required this.placement,
    required this.dark,
  }) : super(key: ValueKey(dark));

  @override
  State<KnueAdmobNativeAd> createState() =>
      _KnueAdmobNativeAdState();
}

class _KnueAdmobNativeAdState extends State<KnueAdmobNativeAd>
    with AutomaticKeepAliveClientMixin<KnueAdmobNativeAd> {
  NativeAd? _ad;
  DateTime? _loadedAt;

  String get _poolKey =>
      '${widget.placement}/${widget.isCompact}/${widget.dark}';

  // bus_screen.dart처럼 ListView 안에 놓이면 스크롤에 화면 밖으로 나갔다
  // 들어올 때마다 State가 파괴·재생성되어 이미 로드된 광고를 또 요청하게
  // 된다. AutomaticKeepAliveClientMixin이 그 재생성을 막아준다(리스트가
  // 아닌 곳에 있으면 그냥 아무 효과 없이 무시된다).
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final cached = _nativeAdPool.take(_poolKey, DateTime.now());
    if (cached != null) {
      _ad = cached.$1;
      _loadedAt = cached.$2;
    } else {
      _loadAd();
    }
  }

  Future<void> _loadAd() async {
    final adUnitId = AdService.nativeAdUnitId;
    if (adUnitId == null) return; // 웹·데스크톱 등 미지원 플랫폼

    // 플러그인은 준비를 시작할 때 그때까지 받은 광고를 모두 버린다 — 먼저 청하면
    // "받았다"고 와도 빈칸만 남는다.
    await AdService.initialize();
    if (!mounted) return;

    debugPrint('KnueAdmobNativeAd: 광고 요청 $_poolKey');
    NativeAd(
      adUnitId: adUnitId,
      factoryId: AdService.nativeAdFactoryId(widget.isCompact),
      customOptions: {'dark': widget.dark},
      request: const AdRequest(),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          final loadedAt = DateTime.now();
          if (!mounted) {
            // 받는 사이 화면이 사라졌다 — 버리지 않고 다음에 쓴다.
            _nativeAdPool.giveBack(_poolKey, ad as NativeAd, loadedAt);
            return;
          }
          setState(() {
            _ad = ad as NativeAd;
            _loadedAt = loadedAt;
          });
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('KnueNativeAdCard: AdMob 대체 광고 로드 실패: $error');
          ad.dispose();
          // 실패해도 이미 그려져 있는 기본 안내 카드가 그대로 남는다.
        },
      ),
    ).load();
  }

  @override
  void dispose() {
    final ad = _ad;
    final loadedAt = _loadedAt;
    if (ad != null && loadedAt != null) {
      _nativeAdPool.giveBack(_poolKey, ad, loadedAt);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // AutomaticKeepAliveClientMixin 요구사항
    final ad = _ad;
    if (ad != null) {
      // 네이티브 레이아웃의 실제 렌더 높이에 맞춘 고정 높이 — 플랫폼 뷰는
      // Flutter가 내재 크기를 알 수 없어 반드시 필요하다.
      final height = widget.isCompact ? 80.0 : 290.0;
      return SizedBox(height: height, child: AdWidget(ad: ad));
    }
    // 같은 파일(라이브러리) 안이라 private 메서드를 직접 호출할 수 있다.
    return KnueNativeAdCard(
      isCompact: widget.isCompact,
    )._buildDefaultFallback(context);
  }
}
