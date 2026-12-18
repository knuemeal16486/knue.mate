import 'package:flutter/material.dart';

import '../../ui_utils.dart';
import 'campus_facilities_data.dart';
import 'facility_hours.dart';

/// 지금 연 시설만 남긴다. 운영 시간을 모르는 시설은 뺀다. 순서는 그대로.
List<(int, MapFacility)> openNowFacilities(
  List<(int, MapFacility)> items,
  DateTime now, {
  required bool vacation,
}) => [
  for (final e in items)
    if (e.$2.hours != null &&
        facilityStatus(e.$2.hours!, now, vacation: vacation).isOpen)
      e,
];

/// 색 점 + "영업 중 · 20:00까지" 한 줄. 넘치면 말줄임.
class FacilityStatusChip extends StatelessWidget {
  final FacilityStatus status;
  final DateTime now;
  final bool isDark;

  const FacilityStatusChip({
    super.key,
    required this.status,
    required this.now,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final dot = switch (status.state) {
      FacilityOpenState.open || FacilityOpenState.allDay =>
        isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      FacilityOpenState.closingSoon => KnueTokens.warm(isDark),
      FacilityOpenState.closed => KnueTokens.caption(isDark),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            facilityStatusLabel(status, now),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: status.isOpen ? dot : KnueTokens.caption(isDark),
            ),
          ),
        ),
      ],
    );
  }
}
