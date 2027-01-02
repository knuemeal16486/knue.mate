// 좋아하는 메뉴 고르기 시트. 이번 주 식단에 나온 메뉴와 전에 고른 메뉴를 보여 준다(meal_favorites.dart).

import 'package:flutter/material.dart';

import 'constants.dart' show NotificationService;
import 'meal_favorites.dart';

Future<void> showMealFavoritesSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _MealFavoritesSheet(),
  );
}

class _MealFavoritesSheet extends StatefulWidget {
  const _MealFavoritesSheet();

  @override
  State<_MealFavoritesSheet> createState() => _MealFavoritesSheetState();
}

class _MealFavoritesSheetState extends State<_MealFavoritesSheet> {
  List<String>? _menus;
  bool _noWeek = false;
  Set<String> _picked = {};

  /// 톺아보기가 짚을 메뉴. 이미 고른 것을 짚으면 누를 때 풀린다.
  String? _tourMenu;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final week = distinctMenus(await loadWeekDays());
    final picked = await MealFavorites.load();
    if (!mounted) return;
    setState(() {
      _noWeek = week.isEmpty;
      // 이번 주에 안 나오는 것도 고른 것은 남긴다 — 안 그러면 풀 방법이 없다.
      _menus = {...week, ...picked}.toList()..sort();
      _picked = picked;
      _tourMenu = _menus!.where((m) => !picked.contains(m)).firstOrNull;
    });
  }

  Future<void> _toggle(String menu, bool on) async {
    setState(() {
      on ? _picked.add(menu) : _picked.remove(menu);
    });
    await MealFavorites.save(_picked);
    // 고른 메뉴는 알림으로 알려 준다. 권한이 없으면 고르기만 되고 아무 알림도 안 온다.
    if (on && mounted) await NotificationService().askPermission(context);
  }

  @override
  Widget build(BuildContext context) {
    final menus = _menus;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '좋아하는 메뉴',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            '고른 메뉴가 이번 주 식단에 나오면, 그 끼니 30분 전에 한 번 더 알려 드려요. 식단 알림과 따로 옵니다.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (menus == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (_noWeek)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('이번 주 식단이 아직 없어요. 식단 탭에서 날짜를 넘겨 보면 불러와요.'),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final m in menus)
                    CheckboxListTile(
                      key: m == _tourMenu
                          ? const ValueKey('tour-fav-menu')
                          : null,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(m),
                      value: _picked.contains(m),
                      onChanged: (v) => _toggle(m, v ?? false),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
