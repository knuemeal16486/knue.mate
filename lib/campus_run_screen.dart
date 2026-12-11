import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'ui_utils.dart';

const String _kFavoriteClassroomsKey = 'campus_run_favorite_names';

/// 1초 틱마다 화면을 다시 그릴지. 달리는 중이면 매초(경과 시간), 아니면 시각의
/// 분이 바뀔 때만. 순수 함수 — 테스트 대상.
bool runTickNeedsRebuild(DateTime prev, DateTime now, {required bool running}) =>
    running ||
    prev.minute != now.minute ||
    prev.hour != now.hour ||
    prev.day != now.day;

class Classroom {
  final String name;
  final double lat;
  final double lng;
  Classroom(this.name, this.lat, this.lng);
}

class CampusRunScreen extends StatefulWidget {
  const CampusRunScreen({super.key});
  @override
  State<CampusRunScreen> createState() => _CampusRunScreenState();
}

class _CampusRunScreenState extends State<CampusRunScreen>
    with SingleTickerProviderStateMixin {
  final List<Classroom> _allClassrooms = [
    Classroom("다정관", 36.613407, 127.359612),
    Classroom("다감관", 36.614059, 127.360068),
    Classroom("기숙사 식당", 36.612763, 127.360502),
    Classroom("종합교육관", 36.6107112, 127.3609668),
    Classroom("인문과학관", 36.6105993, 127.3598135),
    Classroom("호연관", 36.609594, 127.358824),
    Classroom("미래도서관", 36.6090868, 127.3585314),
    Classroom("자연과학관", 36.6086658, 127.3616172),
    Classroom("융합과학관", 36.609389, 127.361463),
    Classroom("응용과학관", 36.6082061, 127.3621926),
    Classroom("학생회관", 36.608378, 127.359853),
    Classroom("미술관", 36.6079338, 127.3604786),
    Classroom("음악관", 36.6075107, 127.3614496),
    Classroom("교원문화관", 36.6078498, 127.3586534),
    Classroom("교육박물관", 36.6073352, 127.3572828),
    Classroom("대학본부", 36.608845, 127.357247),
    Classroom("버스정류장", 36.608214, 127.358542),
    Classroom("대학원", 36.6100459, 127.3578957),
    Classroom("교육연구관", 36.610903, 127.357467),
    Classroom("한국교원대 정문", 36.606836, 127.354341),
    Classroom("한국교원대 후문", 36.615347, 127.356506),
    Classroom("한국교원대 쪽문", 36.614480, 127.360430),
    Classroom("제2 체육관", 36.609988, 127.362383),
    Classroom("제1 체육관", 36.610104, 127.362667),
    Classroom("복지관", 36.613194, 127.35902),
    Classroom("학군단", 36.606149, 127.360594),
    Classroom("교수아파트", 36.612203, 127.352673),
    Classroom("국제연수관", 36.613791, 127.356961),
    Classroom("함덕당", 36.611962, 127.357349),
    Classroom("교원연수관", 36.612614, 127.357145),
    Classroom("교양학관", 36.6095798, 127.3607777),
  ];

  Set<String> _favoriteNames = {"한국교원대 정문", "버스정류장"};
  Classroom? _targetClassroom;
  StreamSubscription<Position>? _positionStream;
  Timer? _timer;
  final List<double> _recentSpeeds = [];
  final double _pathFactor = 1.3;

  double _currentSpeedKmh = 0.0;
  double _distanceRemaining = 0.0;
  int _estimatedSeconds = 0;
  bool _isRunning = false;
  bool _togglingTracking = false;
  String _statusMessage = "목표 강의실을 선택하세요";
  DateTime _currentTime = DateTime.now();
  DateTime? _runStartTime;
  Duration _elapsedDuration = Duration.zero;
  bool _isPaceMode = false;
  int? _targetDurationSeconds;
  double _requiredSpeedKmh = 0.0;
  final double _walkingSpeedMs = 1.11;

  late AnimationController _animationController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _loadFavorites();

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      final now = DateTime.now();
      // 달리지 않을 땐 화면에 "현재 시각 HH:MM"뿐이라 분이 바뀔 때만 다시 그린다
      // (예전엔 매초 화면 전체를 다시 그렸다).
      if (!runTickNeedsRebuild(_currentTime, now, running: _isRunning)) return;
      setState(() {
        _currentTime = now;
        if (_isRunning && _runStartTime != null) {
          _elapsedDuration = now.difference(_runStartTime!);
          if (_targetDurationSeconds != null) _updateRequiredSpeedOnly();
        }
      });
    });
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _timer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_kFavoriteClassroomsKey);
    if (saved != null && mounted) {
      setState(() => _favoriteNames = saved.toSet());
    }
  }

  Future<void> _saveFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kFavoriteClassroomsKey, _favoriteNames.toList());
  }

  void _showClassroomSelector(Color neonColor) {
    if (_isRunning) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      isScrollControlled: true,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: BoxDecoration(
            color: KnueTokens.surface(isDark),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: neonColor.withValues(alpha: 0.2),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _ClassroomList(
                  allClassrooms: _allClassrooms,
                  favoriteNames: _favoriteNames,
                  neonColor: neonColor,
                  onSelect: (room) {
                    setState(() {
                      _targetClassroom = room;
                      _distanceRemaining = 0;
                      _estimatedSeconds = 0;
                      _statusMessage = "준비 완료";
                    });
                    Navigator.pop(context);
                  },
                  onToggleFavorite: (name) {
                    setState(() {
                      if (_favoriteNames.contains(name)) {
                        _favoriteNames.remove(name);
                      } else {
                        _favoriteNames.add(name);
                      }
                    });
                    _saveFavorites();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showTargetSettingDialog(Color accentColor) {
    if (_isRunning) return;
    int inputMinutes = _targetDurationSeconds != null
        ? (_targetDurationSeconds! / 60).round().clamp(1, 60)
        : 5;
    showDialog(
      context: context,
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final fg = KnueTokens.accentForeground(accentColor, isDark);
        return AlertDialog(
          title: const Text("목표 시간 설정"),
          content: StatefulBuilder(
            builder: (context, setStateSB) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [3, 5, 10, 15].map((preset) {
                      final active = inputMinutes == preset;
                      return ChoiceChip(
                        label: Text('$preset분'),
                        selected: active,
                        selectedColor: accentColor,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: active
                              ? KnueTokens.onAccent(accentColor)
                              : (isDark ? Colors.white70 : Colors.black87),
                        ),
                        onSelected: (_) {
                          KnueHaptics.selection();
                          setStateSB(() => inputMinutes = preset);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        icon: Icon(Icons.remove_circle_outline, color: fg),
                        onPressed: () {
                          if (inputMinutes > 1) {
                            KnueHaptics.selection();
                            setStateSB(() => inputMinutes--);
                          }
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          "$inputMinutes분",
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            fontFeatures: KnueTokens.tabularFigures,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.add_circle_outline, color: fg),
                        onPressed: () {
                          if (inputMinutes < 60) {
                            KnueHaptics.selection();
                            setStateSB(() => inputMinutes++);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () {
                setState(() => _targetDurationSeconds = null);
                Navigator.pop(context);
              },
              child: Text("해제", style: TextStyle(color: KnueTokens.caption(isDark))),
            ),
            TextButton(
              onPressed: () {
                KnueHaptics.light();
                setState(() => _targetDurationSeconds = inputMinutes * 60);
                Navigator.pop(context);
              },
              child: Text(
                "설정",
                style: TextStyle(color: fg, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _toggleTracking() async {
    if (_targetClassroom == null) {
      showToast(context, "먼저 목표 강의실을 선택해주세요!");
      return;
    }

    if (_togglingTracking) return;
    if (_isRunning) {
      _positionStream?.cancel();
      _positionStream = null;
      _animationController.stop();
      _animationController.reset();
      setState(() {
        _isRunning = false;
        _currentSpeedKmh = 0;
        _statusMessage = "안내 종료";
        _recentSpeeds.clear();
      });
    } else {
      _togglingTracking = true;
      try {
        LocationPermission permission = await Geolocator.checkPermission();
        if (!mounted) return;
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          if (!mounted) return;
          if (permission == LocationPermission.denied) {
            showToast(context, "위치 권한이 필요합니다.");
            return;
          }
        }
        if (permission == LocationPermission.deniedForever) {
          showToast(context, "위치 권한이 거부되어 있습니다. 설정에서 허용해주세요.");
          await Geolocator.openAppSettings();
          return;
        }

        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!mounted) return;
        if (!serviceEnabled) {
          showToast(context, "위치 서비스를 활성화해주세요.");
          return;
        }

        await _positionStream?.cancel();
        if (!mounted) return;
        _animationController.repeat(reverse: true);
        setState(() {
          _isRunning = true;
          _statusMessage = "GPS 신호 수신 중...";
          _runStartTime = DateTime.now();
          _elapsedDuration = Duration.zero;
          _requiredSpeedKmh = 0.0;
          _recentSpeeds.clear();
        });

        const LocationSettings locationSettings = LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 1, // 1m 이상 이동 시에만 업데이트하여 UI 멈춤 방지
        );

        _positionStream =
            Geolocator.getPositionStream(
              locationSettings: locationSettings,
            ).listen(
              (Position position) {
                if (mounted) _updateMetrics(position);
              },
              onError: (error) {
                debugPrint("위치 오류: $error");
                if (mounted) {
                  setState(() {
                    _statusMessage = "위치 정보를 가져올 수 없습니다";
                  });
                }
              },
            );
      } finally {
        _togglingTracking = false;
      }
    }
  }

  void _updateRequiredSpeedOnly() {
    if (_runStartTime == null || _targetDurationSeconds == null) return;
    final remainTime = _targetDurationSeconds! - _elapsedDuration.inSeconds;
    if (remainTime <= 0) {
      _requiredSpeedKmh = 999.0;
    } else {
      double reqSpeedMs = _distanceRemaining / remainTime;
      _requiredSpeedKmh = reqSpeedMs * 3.6;
    }
  }

  void _updateMetrics(Position position) {
    if (_targetClassroom == null) return;

    double straightDist = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      _targetClassroom!.lat,
      _targetClassroom!.lng,
    );

    double factor = straightDist < 30 ? 1.1 : _pathFactor;
    double realDist = straightDist * factor;

    double rawSpeed = position.speed < 0 ? 0 : position.speed;
    _recentSpeeds.add(rawSpeed);
    if (_recentSpeeds.length > 5) _recentSpeeds.removeAt(0);

    double avgSpeedMs = _recentSpeeds.isNotEmpty
        ? _recentSpeeds.reduce((a, b) => a + b) / _recentSpeeds.length
        : 0.0;

    double calcSpeed = avgSpeedMs < 0.5 ? _walkingSpeedMs : avgSpeedMs;
    int seconds = (realDist / calcSpeed).ceil();

    if (mounted) {
      setState(() {
        _distanceRemaining = realDist;
        _currentSpeedKmh = avgSpeedMs * 3.6;
        _estimatedSeconds = seconds;

        if (straightDist < 20) {
          _statusMessage = "도착했습니다! 🏁";
          _isRunning = false;
          _positionStream?.cancel();
          _recentSpeeds.clear();
        } else {
          _statusMessage = "목표까지 달리는 중!";
        }
      });
    }
  }

  String _formatDuration(int totalSeconds) {
    if (totalSeconds > 3600) return "60분+";
    int min = totalSeconds ~/ 60;
    int sec = totalSeconds % 60;
    return "$min분 ${sec.toString().padLeft(2, '0')}초";
  }

  String _getSpeedOrPaceString() {
    if (!_isPaceMode) return _currentSpeedKmh.toStringAsFixed(1);
    if (_currentSpeedKmh < 0.5) return "-'--''";
    double pace = 60 / _currentSpeedKmh;
    int min = pace.floor();
    int sec = ((pace - min) * 60).round();
    return "$min'${sec.toString().padLeft(2, '0')}''";
  }

  String _getRequiredSpeedString() {
    if (_requiredSpeedKmh >= 999.0) return "늦음!";
    if (_requiredSpeedKmh <= 0.0) return "-";
    return "${_requiredSpeedKmh.toStringAsFixed(1)} km/h";
  }

  String _formatTimeHHMMSS(DateTime dt) =>
      "${dt.hour.toString().padLeft(2, '0')}시 ${dt.minute.toString().padLeft(2, '0')}분 ${dt.second.toString().padLeft(2, '0')}초";

  String _formatTimeHHMM(DateTime dt) =>
      "${dt.hour.toString().padLeft(2, '0')}시 ${dt.minute.toString().padLeft(2, '0')}분";

  String _formatDurationMMSS(Duration d) =>
      "${d.inMinutes.toString().padLeft(2, '0')}분 ${(d.inSeconds % 60).toString().padLeft(2, '0')}초";

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Color>(
      valueListenable: themeColor,
      builder: (builderContext, primaryColor, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final neonColor = KnueTokens.accentForeground(primaryColor, isDark);
        final onBrand = KnueTokens.onAccent(primaryColor);
        final bgBase = KnueTokens.bg(isDark);
        final textMain = isDark ? Colors.white : const Color(0xFF1C1C1E);
        final textSub = KnueTokens.caption(isDark);

        final bool isTargetSelected = _targetClassroom != null;
        final isArrived = _distanceRemaining < 20 && _distanceRemaining > 0;

        return Scaffold(
          backgroundColor: bgBase,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            flexibleSpace: AppleAppBarFlexibleSpace(
              themeColor: primaryColor,
              isDark: isDark,
            ),
            iconTheme: IconThemeData(color: onBrand, size: 22),
            elevation: 0,
            centerTitle: false,
            titleSpacing: 16,
            title: Text(
              "캠퍼스런",
              style: KnueTokens.appBarTitleStyle(primaryColor),
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 7,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: KnueTokens.surface(isDark),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: KnueTokens.hairline(isDark),
                      width: 0.5,
                    ),
                  ),
                  child: Text(
                    "현재 시각  ${_formatTimeHHMM(_currentTime)}",
                    style: TextStyle(
                      color: textSub,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: KnueTokens.tabularFigures,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // 강의실 선택
                GestureDetector(
                  onTap: () {
                    KnueHaptics.selection();
                    _showClassroomSelector(neonColor);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: isTargetSelected ? 12 : 16,
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: KnueTokens.surface(isDark),
                      borderRadius: BorderRadius.circular(KnueTokens.radiusCard),
                      border: Border.all(
                        color: isTargetSelected
                            ? neonColor.withValues(alpha: 0.6)
                            : KnueTokens.hairline(isDark),
                        width: isTargetSelected ? 1.2 : 0.6,
                      ),
                      boxShadow: KnueTokens.cardShadow(isDark),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "목표 강의실",
                                style: TextStyle(
                                  color: textSub,
                                  fontSize: 12,
                                ),
                              ),
                              if (!isTargetSelected) const SizedBox(height: 3),
                              Text(
                                _targetClassroom?.name ?? "강의실을 선택하세요",
                                style: TextStyle(
                                  color: _targetClassroom == null
                                      ? textSub
                                      : textMain,
                                  fontSize: isTargetSelected ? 16 : 17,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.location_on_rounded, color: neonColor),
                      ],
                    ),
                  ),
                ),

                if (!_isRunning)
                  GestureDetector(
                    onTap: () {
                      KnueHaptics.selection();
                      _showTargetSettingDialog(primaryColor);
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 15,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: _targetDurationSeconds != null
                              ? neonColor.withValues(alpha: 0.5)
                              : KnueTokens.hairline(isDark),
                        ),
                        borderRadius: BorderRadius.circular(20),
                        color: _targetDurationSeconds != null
                            ? neonColor.withValues(alpha: 0.10)
                            : KnueTokens.surface(isDark),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 17,
                            color: _targetDurationSeconds != null
                                ? neonColor
                                : textSub,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            _targetDurationSeconds != null
                                ? "목표: ${(_targetDurationSeconds! / 60).round()}분 안에 도착하기"
                                : "목표 시간 설정 (선택)",
                            style: TextStyle(
                              fontSize: 13,
                              color: _targetDurationSeconds != null
                                  ? neonColor
                                  : textSub,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_runStartTime != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildMiniStat(
                        "시작 시각",
                        _formatTimeHHMMSS(_runStartTime!),
                        textMain,
                        isDark,
                      ),
                      Container(width: 1, height: 30, color: isDark ? Colors.white24 : Colors.black12),
                      _buildMiniStat(
                        "경과 시간",
                        _formatDurationMMSS(_elapsedDuration),
                        neonColor,
                        isDark,
                      ),
                    ],
                  ),
                  Divider(color: isDark ? Colors.white12 : Colors.black12, height: 30),
                ] else ...[
                  const Spacer(),
                ],
                Text(
                  "예상 도착까지",
                  style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 14),
                ),
                const SizedBox(height: 4),
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: isArrived ? _pulseAnimation.value : 1.0,
                      child: Text(
                        _formatDuration(_estimatedSeconds),
                        style: TextStyle(
                          color: textMain,
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -2.0,
                          // 예전엔 숫자 폭을 고정하려고 fontFamily: 'Roboto'를
                          // 박아놨는데, 그 바람에 이 화면만 기본 글씨체였다.
                          // 앱 폰트를 그대로 쓰고 폭 고정은 tabular figures로.
                          fontFeatures: KnueTokens.tabularFigures,
                        ),
                      ),
                    );
                  },
                ),
                Text(
                  _statusMessage,
                  style: TextStyle(
                    color: neonColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildMetricBlock(
                      "남은 거리",
                      "${_distanceRemaining.toStringAsFixed(0)}m",
                      textMain,
                      isDark,
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _isPaceMode = !_isPaceMode),
                      child: _buildMetricBlock(
                        _isPaceMode ? "현재 페이스" : "현재 속도",
                        _getSpeedOrPaceString(),
                        neonColor,
                        isDark,
                        unit: _isPaceMode ? "min/km" : "km/h",
                      ),
                    ),
                  ],
                ),
                if (_targetDurationSeconds != null && _isRunning) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "목표 달성 필요 속도",
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          _getRequiredSpeedString(),
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 30),
                AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return Transform.scale(
                      scale: _isRunning ? _pulseAnimation.value : 1.0,
                      child: child,
                    );
                  },
                  child: GestureDetector(
                    onTap: _toggleTracking,
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: _isRunning ? Colors.redAccent : neonColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (_isRunning ? Colors.redAccent : neonColor)
                                .withValues(alpha: 0.4),
                            blurRadius: 20,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: Icon(
                        _isRunning ? Icons.stop : Icons.play_arrow,
                        size: 45,
                        color: _isRunning
                            ? Colors.white
                            : KnueTokens.onAccent(neonColor),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniStat(String label, String value, Color color, bool isDark) {
    return Column(
      children: [
        Text(label, style: TextStyle(color: isDark ? Colors.grey : Colors.grey[600], fontSize: 12)),
        Text(
          value,
          style: TextStyle(color: color, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildMetricBlock(
    String label,
    String value,
    Color valueColor,
    bool isDark, {
    String unit = "",
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDark ? Colors.grey[600] : Colors.grey[700],
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 32,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (unit.isNotEmpty) ...[
              const SizedBox(width: 4),
              Text(
                unit,
                style: TextStyle(
                  color: isDark ? Colors.grey[600] : Colors.grey[700],
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

// 검색 기능이 포함된 리스트 위젯
class _ClassroomList extends StatefulWidget {
  final List<Classroom> allClassrooms;
  final Set<String> favoriteNames;
  final Color neonColor;
  final Function(Classroom) onSelect;
  final Function(String) onToggleFavorite;

  const _ClassroomList({
    required this.allClassrooms,
    required this.favoriteNames,
    required this.neonColor,
    required this.onSelect,
    required this.onToggleFavorite,
  });

  @override
  State<_ClassroomList> createState() => _ClassroomListState();
}

class _ClassroomListState extends State<_ClassroomList> {
  String _query = "";
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    List<Classroom> filteredList = widget.allClassrooms.where((room) {
      return room.name.toLowerCase().contains(_query.toLowerCase());
    }).toList();

    filteredList.sort((a, b) {
      bool isFavA = widget.favoriteNames.contains(a.name);
      bool isFavB = widget.favoriteNames.contains(b.name);
      if (isFavA && !isFavB) return -1;
      if (!isFavA && isFavB) return 1;
      return a.name.compareTo(b.name);
    });

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _controller,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            onChanged: (value) {
              setState(() {
                _query = value;
              });
            },
            decoration: InputDecoration(
              hintText: "장소 검색...",
              hintStyle: TextStyle(color: isDark ? Colors.grey[600] : Colors.grey[500]),
              prefixIcon: Icon(Icons.search, color: isDark ? Colors.grey : Colors.grey[600]),
              filled: true,
              fillColor: isDark ? Colors.grey[900] : Colors.grey[200],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: filteredList.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final room = filteredList[index];
              final isFav = widget.favoriteNames.contains(room.name);
              return Container(
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[900] : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: isDark ? null : Border.all(color: Colors.black12),
                  boxShadow: isDark ? null : [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2))
                  ],
                ),
                child: ListTile(
                  onTap: () => widget.onSelect(room),
                  leading: Icon(Icons.location_on, color: isDark ? Colors.grey[700] : Colors.grey[600]),
                  title: Text(
                    room.name,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                  trailing: IconButton(
                    icon: Icon(
                      isFav ? Icons.star : Icons.star_border,
                      color: isFav ? Colors.amber : (isDark ? Colors.grey[600] : Colors.grey[400]),
                    ),
                    onPressed: () {
                      widget.onToggleFavorite(room.name);
                      setState(() {});
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
