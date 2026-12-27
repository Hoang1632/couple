import 'package:flutter/foundation.dart';

import 'package:album_cap_doi/core/auth/session_identity.dart';
import 'package:album_cap_doi/features/album/domain/entities/album.dart';
import 'package:album_cap_doi/features/album/domain/entities/album_photo.dart';
import 'package:album_cap_doi/features/album/domain/repositories/album_repository.dart';
import 'package:album_cap_doi/features/burn_album/domain/burn_album_contracts.dart';
import 'package:album_cap_doi/features/recap/domain/recap_contracts.dart';
import 'package:album_cap_doi/features/streak/domain/streak_contracts.dart';

/// Active QA test perspective (kept strictly inside the out-of-band QA sheet).
enum QaDeviceRole { personA, personB }

/// Relationship state with strict two-sided invite/accept (never instant 1-sided switch).
enum RelationshipStage { single, invitePending, official }

@immutable
class SampleFriend {
  const SampleFriend({
    required this.id,
    required this.name,
    required this.initials,
    required this.isInCoupleMode,
    this.partnerName,
    this.partnerInitials,
    this.daysTogether,
    this.note,
    this.accentColorValue = 0xFF3A3530,
  });

  final String id;
  final String name;
  final String initials;
  final bool isInCoupleMode;
  final String? partnerName;
  final String? partnerInitials;
  final int? daysTogether;
  final String? note;
  final int accentColorValue;
}

/// Non-album demo catalog entry used strictly by the simulated Camera viewfinder/picker.
/// Completely decoupled from `sharedMedia` so leaving/burning never leaks shared photos (P1-08).
@immutable
class CameraDemoSample {
  const CameraDemoSample({
    required this.id,
    required this.assetPath,
    required this.title,
  });

  final String id;
  final String assetPath;
  final String title;
}

@immutable
class ReachedRecap {
  const ReachedRecap({
    required this.period,
    required this.photos,
    required this.reachedAtUtc,
    required this.hoursRemainingInReminder,
  });

  final RecapPeriod period;
  final List<AlbumPhoto> photos;
  final DateTime reachedAtUtc;

  /// Reminder banner stays visible for 72h (3 days); after that it hides while
  /// remaining accessible forever inside "Xem lại kỷ niệm".
  final int hoursRemainingInReminder;

  bool get isReminderBannerActive => hoursRemainingInReminder > 0;

  String get milestoneLabel => '${period.milestoneMonths} tháng bên nhau';
}

/// Unified v1.3 reactive state store enforcing all P0 & P1 business invariants:
/// - P1-08: Strict separation between `personalMediaA`/`personalMediaB`, `sharedMedia`,
///   and independent `cameraDemoCatalog`; domain blocks publishing to deleted shared album.
/// - P1-09: Fixed couple timezone (`Asia/Ho_Chi_Minh`, UTC+7) day keys; personal vs
///   couple-scoped shared streaks; single-mode posts never leak into couple streak.
/// - P1-10: Calendar-month Recap & calendar grouping in `Asia/Ho_Chi_Minh` (UTC+7);
///   injected clock preserved across reset; no arbitrary 5-year limit.
/// - P1-11: Single `effectivePendingBurnRequest` source of truth with stale-snapshot guard.
class AlbumAppState extends ChangeNotifier {
  AlbumAppState({
    required this.albumRepository,
    DateTime? initialClockUtc,
  })  : _initialClockUtc = initialClockUtc ?? DateTime.utc(2026, 12, 27, 10, 0),
        _clockUtc = initialClockUtc ?? DateTime.utc(2026, 12, 27, 10, 0);

  /// Fixed couple timezone: Asia/Ho_Chi_Minh (UTC+07:00, no DST).
  static const Duration coupleTimezoneOffset = Duration(hours: 7);
  static const String coupleTimezoneId = 'Asia/Ho_Chi_Minh';

  final AlbumRepository albumRepository;
  final DateTime _initialClockUtc;

  DateTime _clockUtc;
  bool _isLoading = false;
  SharedAlbum? _seedAlbum;

  // Strict media isolation (P0.2 & P1-08)
  List<AlbumPhoto> _personalMediaA = <AlbumPhoto>[];
  List<AlbumPhoto> _personalMediaB = <AlbumPhoto>[];
  List<AlbumPhoto> _sharedMedia = <AlbumPhoto>[];
  List<CameraDemoSample> _cameraDemoCatalog = const <CameraDemoSample>[];

  // Relationship & Privacy (P1.8)
  RelationshipStage _relationshipStage = RelationshipStage.official;
  String? _pendingInviteFromRole;
  bool _publicCoupleBadge = false; // Default OFF
  DateTime _anniversaryDate = DateTime.utc(2026, 3, 27);
  int _anniversaryAnchorVersion = 1;
  int _membershipVersion = 1;
  int _albumVersion = 1;

  // User status & streak reminder
  String _statusEmoji = '☕';
  String _statusText = 'Cà phê';
  bool _streakReminderEnabled = true;

  // Idempotent YYYY-MM-DD sets in Asia/Ho_Chi_Minh (UTC+7), strictly scoped (P1-09)
  final Set<String> _personalPostsA = <String>{};
  final Set<String> _personalPostsB = <String>{};
  final Set<String> _sharedCouplePostsA = <String>{};
  final Set<String> _sharedCouplePostsB = <String>{};

  // Burn album 2-step x 2-person state (P0.3 & P1-11)
  AlbumState _sharedAlbumState = AlbumState.active;
  BurnRequest? _activeBurnRequest;

  // Camera controls
  int _selectedCameraPhotoIdx = 0;
  bool _isFrontCamera = false;
  bool _flashEnabled = false;
  int _timerSeconds = 0; // 0 or 3
  double _zoomLevel = 1.0;

  // Out-of-band QA Simulator controls
  QaDeviceRole _qaRole = QaDeviceRole.personA;
  bool _qaPeerBookConsent = false;
  bool _qaBleConnected = true;
  int _qaBookPhotoCountCap = 30;
  final List<String> _notifications = <String>[];

  // Sample friends (ONLY shown in Profile, strictly isolated from albums/media)
  final List<SampleFriend> _friends = const <SampleFriend>[
    SampleFriend(
      id: 'f1',
      name: 'Lan Anh',
      initials: 'LA',
      isInCoupleMode: true,
      partnerName: 'Đức Huy',
      partnerInitials: 'ĐH',
      daysTogether: 142,
      note: 'Đang đi cà phê cuối tuần',
    ),
    SampleFriend(
      id: 'f2',
      name: 'Khánh Linh',
      initials: 'KL',
      isInCoupleMode: true,
      partnerName: 'Quốc Bảo',
      partnerInitials: 'QB',
      daysTogether: 86,
      note: 'Vừa xem lại kỷ niệm 3 tháng',
    ),
    SampleFriend(
      id: 'f3',
      name: 'Gia Hưng',
      initials: 'GH',
      isInCoupleMode: false,
      note: 'Bạn đại học',
      accentColorValue: 0xFF4F6D7A,
    ),
    SampleFriend(
      id: 'f4',
      name: 'Thảo Vy',
      initials: 'TV',
      isInCoupleMode: false,
      note: 'Cùng câu lạc bộ ảnh',
      accentColorValue: 0xFF7D5A50,
    ),
    SampleFriend(
      id: 'f5',
      name: 'Minh Khôi',
      initials: 'MK',
      isInCoupleMode: false,
      note: 'Đồng nghiệp',
      accentColorValue: 0xFF556B2F,
    ),
  ];

  // --- Timezone helpers (Asia/Ho_Chi_Minh = UTC+7) ---

  static DateTime toCoupleLocalDateTime(DateTime dt) =>
      dt.toUtc().add(coupleTimezoneOffset);

  static DateTime toCoupleDateOnly(DateTime dt) {
    final local = toCoupleLocalDateTime(dt);
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// Midnight at the start of [coupleDateOnly] in Asia/Ho_Chi_Minh converted to UTC.
  static DateTime coupleDateStartUtc(DateTime coupleDateOnly) =>
      DateTime.utc(coupleDateOnly.year, coupleDateOnly.month, coupleDateOnly.day)
          .subtract(coupleTimezoneOffset);

  // --- Getters ---
  bool get isLoading => _isLoading;
  DateTime get nowUtc => _clockUtc;
  DateTime get nowCoupleLocal => toCoupleLocalDateTime(_clockUtc);
  RelationshipStage get relationshipStage => _relationshipStage;
  String? get pendingInviteFromRole => _pendingInviteFromRole;
  bool get publicCoupleBadge => _publicCoupleBadge;
  DateTime get anniversaryDate => _anniversaryDate;
  int get anniversaryAnchorVersion => _anniversaryAnchorVersion;
  int get membershipVersion => _membershipVersion;
  int get albumVersion => _albumVersion;
  String get statusEmoji => _statusEmoji;
  String get statusText => _statusText;
  bool get streakReminderEnabled => _streakReminderEnabled;
  AlbumState get sharedAlbumState => _sharedAlbumState;
  BurnRequest? get activeBurnRequest => _activeBurnRequest;
  QaDeviceRole get qaRole => _qaRole;
  bool get qaPeerBookConsent => _qaPeerBookConsent;
  bool get qaBleConnected => _qaBleConnected;
  int get qaBookPhotoCountCap => _qaBookPhotoCountCap;
  List<SampleFriend> get friends => _friends;
  int get totalFriendsCount => _friends.fold<int>(
        0,
        (sum, f) => sum + (f.isInCoupleMode ? 2 : 1),
      );
  List<String> get notifications => List<String>.unmodifiable(_notifications);

  int get selectedCameraPhotoIdx => _selectedCameraPhotoIdx;
  bool get isFrontCamera => _isFrontCamera;
  bool get flashEnabled => _flashEnabled;
  int get timerSeconds => _timerSeconds;
  double get zoomLevel => _zoomLevel;

  bool get isOfficiallyPaired =>
      _relationshipStage == RelationshipStage.official;
  bool get isSharedAlbumDeleted => _sharedAlbumState == AlbumState.deleted;

  String get currentUserId =>
      _qaRole == QaDeviceRole.personA ? 'poc_user_a' : 'poc_user_b';
  String get currentDeviceId =>
      _qaRole == QaDeviceRole.personA ? 'poc_device_a' : 'poc_device_b';
  String get currentUserName =>
      _qaRole == QaDeviceRole.personA ? 'An' : 'Minh';
  String get partnerUserName =>
      _qaRole == QaDeviceRole.personA ? 'Minh' : 'An';
  String get currentUserDisplay =>
      _qaRole == QaDeviceRole.personA ? 'An (Máy A)' : 'Minh (Máy B)';
  String get partnerUserDisplay =>
      _qaRole == QaDeviceRole.personA ? 'Minh (Máy B)' : 'An (Máy A)';

  /// Dedicated profile avatar assets decoupled from shared album photos (P1-08).
  String? get currentUserAvatarAsset {
    if (_cameraDemoCatalog.length < 2) return null;
    return _cameraDemoCatalog[_qaRole == QaDeviceRole.personA ? 0 : 1].assetPath;
  }

  String? get partnerAvatarAsset {
    if (_cameraDemoCatalog.length < 2) return null;
    return _cameraDemoCatalog[_qaRole == QaDeviceRole.personA ? 1 : 0].assetPath;
  }

  String? friendAvatarAsset(int index) {
    if (_cameraDemoCatalog.isEmpty) return null;
    return _cameraDemoCatalog[index % _cameraDemoCatalog.length].assetPath;
  }

  PocDeviceIdentity get currentIdentity => PocDeviceIdentity(
        userId: currentUserId,
        deviceId: currentDeviceId,
        displayLabel: currentUserName,
        coupleId: _seedAlbum?.coupleId ?? 'couple_poc_001',
        membershipVersion: _membershipVersion,
      );

  /// Active media strictly enforces P0.2, P0.3, and P1-08:
  /// - Single / pending invite: ONLY the current user's personal album (zero shared leak, zero A↔B leak).
  /// - Paired & deleted: empty list (locked).
  /// - Paired & active: `sharedMedia`.
  List<AlbumPhoto> get activeMedia {
    if (!isOfficiallyPaired) {
      return personalMedia;
    }
    if (isSharedAlbumDeleted) {
      return const <AlbumPhoto>[];
    }
    return List<AlbumPhoto>.unmodifiable(_sharedMedia);
  }

  List<AlbumPhoto> get personalMedia => List<AlbumPhoto>.unmodifiable(
        _qaRole == QaDeviceRole.personA ? _personalMediaA : _personalMediaB,
      );

  /// Strictly returns empty whenever unpaired or deleted (P1-08).
  List<AlbumPhoto> get sharedMedia {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) {
      return const <AlbumPhoto>[];
    }
    return List<AlbumPhoto>.unmodifiable(_sharedMedia);
  }

  SharedAlbum get currentSharedAlbumSnapshot {
    final seed = _seedAlbum;
    final photos = activeMedia;
    return SharedAlbum(
      id: seed?.id ?? 'album_poc_001',
      coupleId: seed?.coupleId ?? 'couple_poc_001',
      title: isOfficiallyPaired
          ? (seed?.title ?? 'Cuốn album nhỏ của hai bạn')
          : 'Album riêng của bạn',
      subtitle: isOfficiallyPaired
          ? 'Album chung · ${photos.length} ảnh'
          : 'Album riêng · ${photos.length} ảnh',
      state: _sharedAlbumState,
      version: _albumVersion,
      membershipVersion: _membershipVersion,
      anniversaryDate: _anniversaryDate,
      timezoneId: coupleTimezoneId,
      photos: photos,
    );
  }

  /// Independent simulated camera catalog (NEVER returns `_sharedMedia` or `_seedAlbum.photos`, P1-08).
  List<CameraDemoSample> get cameraSamplePool => _cameraDemoCatalog;

  CameraDemoSample? get selectedCameraPhoto {
    final pool = _cameraDemoCatalog;
    if (pool.isEmpty) return null;
    final idx = _selectedCameraPhotoIdx.clamp(0, pool.length - 1);
    return pool[idx];
  }

  /// Days together in couple timezone (`Asia/Ho_Chi_Minh`, inclusive, minimum 1 when today >= anniversaryDate).
  int get loveDaysCount {
    final today = toCoupleDateOnly(_clockUtc);
    final anniv = DateTime.utc(
      _anniversaryDate.year,
      _anniversaryDate.month,
      _anniversaryDate.day,
    );
    final diff = today.difference(anniv).inDays;
    return diff < 0 ? 0 : diff + 1;
  }

  /// Dynamic idempotent streak computed in `Asia/Ho_Chi_Minh` (UTC+7) with strict
  /// separation between personal posts and couple-scoped shared posts (P1-09).
  StreakSummary get streakSummary {
    final today = toCoupleDateOnly(_clockUtc);
    final myPersonalKeys =
        _qaRole == QaDeviceRole.personA ? _personalPostsA : _personalPostsB;
    final mySharedKeys = _qaRole == QaDeviceRole.personA
        ? _sharedCouplePostsA
        : _sharedCouplePostsB;

    final myAllDays = <DateTime>{
      ...myPersonalKeys.map(_parseDayKey),
      if (isOfficiallyPaired && !isSharedAlbumDeleted)
        ...mySharedKeys.map(_parseDayKey),
    };

    final personalOnly = StreakCalculator.evaluate(
      userADays: myAllDays,
      userBDays: const <DateTime>{},
      todayKey: today,
    );

    if (!isOfficiallyPaired || isSharedAlbumDeleted) {
      return StreakSummary(
        personalCurrentDays: personalOnly.personalCurrentDays,
        personalLongestDays: personalOnly.personalLongestDays,
        coupleCurrentDays: 0,
        coupleLongestDays: 0,
        couplePendingDays: 0,
      );
    }

    final sharedADays = _sharedCouplePostsA.map(_parseDayKey).toSet();
    final sharedBDays = _sharedCouplePostsB.map(_parseDayKey).toSet();
    final coupleEval = StreakCalculator.evaluate(
      userADays: sharedADays,
      userBDays: sharedBDays,
      todayKey: today,
    );

    return StreakSummary(
      personalCurrentDays: personalOnly.personalCurrentDays,
      personalLongestDays: personalOnly.personalLongestDays,
      coupleCurrentDays: coupleEval.coupleCurrentDays,
      coupleLongestDays: coupleEval.coupleLongestDays,
      couplePendingDays: coupleEval.couplePendingDays,
    );
  }

  /// Dynamic calendar-month Recap milestones (3/6/9/12m) in `Asia/Ho_Chi_Minh` (UTC+7)
  /// with no 5-year artificial ceiling (P1-10).
  List<ReachedRecap> get reachedRecaps {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) return const <ReachedRecap>[];
    final today = toCoupleDateOnly(_clockUtc);
    final maxYears = ((today.year - _anniversaryDate.year) + 2).clamp(2, 100);
    final result = <ReachedRecap>[];

    for (var yearIdx = 1; yearIdx <= maxYears; yearIdx++) {
      final periods = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: _anniversaryDate,
        anchorVersion: _anniversaryAnchorVersion,
        yearIndex: yearIdx,
      );
      for (final p in periods) {
        if (!today.isBefore(p.periodEnd)) {
          final reachedUtc = coupleDateStartUtc(p.periodEnd);
          final elapsedHours = _clockUtc.difference(reachedUtc).inHours;
          final remaining = (72 - elapsedHours).clamp(0, 72);
          final periodPhotos = _sharedMedia.where((photo) {
            final d = toCoupleDateOnly(photo.capturedAtUtc);
            return !d.isBefore(p.periodStart) && d.isBefore(p.periodEnd);
          }).toList(growable: false);
          result.add(
            ReachedRecap(
              period: p,
              photos: periodPhotos,
              reachedAtUtc: reachedUtc,
              hoursRemainingInReminder: remaining,
            ),
          );
        }
      }
    }
    return result.reversed.toList(growable: false);
  }

  /// Active 72h reminder recap banner (auto-hides after 72h; always archived in Xem lại kỷ niệm).
  ReachedRecap? get activeReminderRecap {
    for (final r in reachedRecaps) {
      if (r.isReminderBannerActive) return r;
    }
    return null;
  }

  /// Next upcoming 3/6/9/12m calendar milestone countdown in `Asia/Ho_Chi_Minh`.
  ({int milestoneMonths, DateTime targetDate, int daysRemaining})?
      get nextUpcomingRecap {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) return null;
    final today = toCoupleDateOnly(_clockUtc);
    final maxYears = ((today.year - _anniversaryDate.year) + 2).clamp(2, 100);
    for (var yearIdx = 1; yearIdx <= maxYears; yearIdx++) {
      final periods = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: _anniversaryDate,
        anchorVersion: _anniversaryAnchorVersion,
        yearIndex: yearIdx,
      );
      for (final p in periods) {
        if (today.isBefore(p.periodEnd)) {
          return (
            milestoneMonths: p.milestoneMonths,
            targetDate: p.periodEnd,
            daysRemaining: p.periodEnd.difference(today).inDays,
          );
        }
      }
    }
    return null;
  }

  // --- Initialization & Reset ---

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    notifyListeners();
    try {
      _seedAlbum = await albumRepository.loadPrimaryAlbum();
      _resetFixturesInternal();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Dedicated QA-only reset restoring all sample fixtures and UI controls cleanly.
  void resetSampleDataFromQa() {
    _resetFixturesInternal();
    notifyListeners();
  }

  void _resetFixturesInternal() {
    final seedPhotos = _seedAlbum?.photos ?? const <AlbumPhoto>[];
    _clockUtc = _initialClockUtc;
    _anniversaryDate = DateTime.utc(2026, 3, 27);
    _anniversaryAnchorVersion = 1;
    _membershipVersion = 1;
    _albumVersion = 1;
    _relationshipStage = RelationshipStage.official;
    _pendingInviteFromRole = null;
    _publicCoupleBadge = false;
    _sharedAlbumState = AlbumState.active;
    _activeBurnRequest = null;

    // Reset all UI + QA controls cleanly (P2)
    _qaRole = QaDeviceRole.personA;
    _qaPeerBookConsent = false;
    _qaBleConnected = true;
    _qaBookPhotoCountCap = 30;
    _selectedCameraPhotoIdx = 0;
    _isFrontCamera = false;
    _flashEnabled = false;
    _timerSeconds = 0;
    _zoomLevel = 1.0;
    _statusEmoji = '☕';
    _statusText = 'Cà phê';
    _streakReminderEnabled = true;

    // Build independent simulated camera demo catalog (decoupled from shared album, P1-08)
    _cameraDemoCatalog = List<CameraDemoSample>.generate(
      seedPhotos.length,
      (i) => CameraDemoSample(
        id: 'cam_demo_${i + 1}',
        assetPath: seedPhotos[i].assetPath,
        title: 'Ảnh mẫu #${i + 1}',
      ),
      growable: false,
    );

    // Seed 32 shared photos distributed across 2026
    _sharedMedia = List<AlbumPhoto>.generate(seedPhotos.length, (i) {
      final base = seedPhotos[i];
      DateTime captured;
      if (i == 0) {
        captured = DateTime.utc(2026, 12, 5, 2, 15); // 09:15 VN
      } else if (i == 1) {
        captured = DateTime.utc(2026, 12, 5, 9, 40); // 16:40 VN
      } else if (i == 2) {
        captured = DateTime.utc(2026, 12, 14, 4, 20); // 11:20 VN
      } else if (i == 3) {
        captured = DateTime.utc(2026, 12, 24, 12, 30); // 19:30 VN
      } else if (i == 4) {
        captured = DateTime.utc(2026, 12, 25, 7, 10); // 14:10 VN
      } else if (i == 5) {
        captured = DateTime.utc(2026, 12, 26, 11, 5); // 18:05 VN
      } else {
        captured =
            DateTime.utc(2026, 4, 2, 3, 0).add(Duration(days: (i - 5) * 9));
      }
      return AlbumPhoto(
        id: base.id,
        albumId: base.albumId,
        assetPath: base.assetPath,
        title: base.title,
        caption: base.caption,
        capturedAtUtc: captured,
        uploadedAtUtc: captured.add(const Duration(minutes: 5)),
        uploaderLabel: i.isEven ? 'An' : 'Minh',
        locationLabel: base.locationLabel,
      );
    });

    // Strictly isolated per-user personal albums (P1-08)
    _personalMediaA = seedPhotos.length >= 13
        ? <AlbumPhoto>[
            AlbumPhoto(
              id: 'personal_a_01',
              albumId: 'album_personal_a',
              assetPath: seedPhotos[7].assetPath,
              title: 'Góc bàn làm việc riêng',
              caption: 'Khoảnh khắc lưu riêng của An.',
              capturedAtUtc: DateTime.utc(2026, 12, 20, 1, 30),
              uploadedAtUtc: DateTime.utc(2026, 12, 20, 1, 35),
              uploaderLabel: 'Riêng của bạn',
              locationLabel: null,
            ),
            AlbumPhoto(
              id: 'personal_a_02',
              albumId: 'album_personal_a',
              assetPath: seedPhotos[12].assetPath,
              title: 'Tiệm bánh đầu ngõ',
              caption: 'Lưu giữ riêng ở album cá nhân.',
              capturedAtUtc: DateTime.utc(2026, 12, 25, 2, 10),
              uploadedAtUtc: DateTime.utc(2026, 12, 25, 2, 15),
              uploaderLabel: 'Riêng của bạn',
              locationLabel: 'Phú Nhuận, TP.HCM',
            ),
          ]
        : <AlbumPhoto>[];

    _personalMediaB = seedPhotos.length >= 16
        ? <AlbumPhoto>[
            AlbumPhoto(
              id: 'personal_b_01',
              albumId: 'album_personal_b',
              assetPath: seedPhotos[15].assetPath,
              title: 'Chiều dạo công viên',
              caption: 'Khoảnh khắc lưu riêng của Minh.',
              capturedAtUtc: DateTime.utc(2026, 12, 22, 9, 0),
              uploadedAtUtc: DateTime.utc(2026, 12, 22, 9, 5),
              uploaderLabel: 'Riêng của bạn',
              locationLabel: null,
            ),
          ]
        : <AlbumPhoto>[];

    // Seed 2 consecutive shared days (25/12 & 26/12) -> posting on 27/12 unlocks day 3!
    _personalPostsA
      ..clear()
      ..add('2026-12-24');
    _personalPostsB.clear();
    _sharedCouplePostsA
      ..clear()
      ..addAll(const ['2026-12-24', '2026-12-25', '2026-12-26']);
    _sharedCouplePostsB
      ..clear()
      ..addAll(const ['2026-12-25', '2026-12-26']);

    _notifications
      ..clear()
      ..add('Chào mừng hai bạn đến với bản thử nghiệm Album cặp đôi.');
  }

  // --- Camera Controls ---

  void selectCameraPhotoIndex(int index) {
    final pool = _cameraDemoCatalog;
    if (pool.isEmpty) return;
    _selectedCameraPhotoIdx = index.clamp(0, pool.length - 1);
    notifyListeners();
  }

  void toggleFrontCamera() {
    _isFrontCamera = !_isFrontCamera;
    notifyListeners();
  }

  void toggleFlash() {
    _flashEnabled = !_flashEnabled;
    notifyListeners();
  }

  void cycleTimer() {
    _timerSeconds = _timerSeconds == 0 ? 3 : 0;
    notifyListeners();
  }

  void cycleZoom() {
    if (_zoomLevel < 1.4) {
      _zoomLevel = 1.5;
    } else if (_zoomLevel < 1.9) {
      _zoomLevel = 2.0;
    } else {
      _zoomLevel = 1.0;
    }
    notifyListeners();
  }

  void updateStatus({required String emoji, required String text}) {
    _statusEmoji = emoji;
    _statusText = text.trim().isEmpty ? 'Cà phê' : text.trim();
    notifyListeners();
  }

  void setStreakReminderEnabled(bool value) {
    _streakReminderEnabled = value;
    notifyListeners();
  }

  /// Publishes a photo from the simulated camera catalog and records an idempotent
  /// `Asia/Ho_Chi_Minh` YYYY-MM-DD daily post scoped to personal vs shared album (P1-08, P1-09).
  /// Returns `null` if the shared album is locked/deleted while paired (domain guard).
  AlbumPhoto? publishPhoto({
    required String caption,
    String? locationLabel,
    QaDeviceRole? overrideAuthor,
  }) {
    // Domain-level guard: never publish into a deleted shared album or silently reroute it (P1-08).
    if (isOfficiallyPaired && isSharedAlbumDeleted) {
      return null;
    }
    final source = selectedCameraPhoto;
    if (source == null) return null;

    final author = overrideAuthor ?? _qaRole;
    final authorName = author == QaDeviceRole.personA ? 'An' : 'Minh';
    final now = _clockUtc;
    final cleanCaption = caption.trim().isEmpty ? source.title : caption.trim();
    final cleanLoc = (locationLabel == null || locationLabel.trim().isEmpty)
        ? null
        : locationLabel.trim();

    final dayKey = formatDayKey(now);

    if (isOfficiallyPaired) {
      final created = AlbumPhoto(
        id: 'post_shared_${now.millisecondsSinceEpoch}_${_sharedMedia.length}',
        albumId: _seedAlbum?.id ?? 'album_poc_001',
        assetPath: source.assetPath,
        title: source.title,
        caption: cleanCaption,
        capturedAtUtc: now,
        uploadedAtUtc: now,
        uploaderLabel: authorName,
        locationLabel: cleanLoc,
      );
      _sharedMedia = <AlbumPhoto>[created, ..._sharedMedia];
      _albumVersion++;

      if (author == QaDeviceRole.personA) {
        _sharedCouplePostsA.add(dayKey);
      } else {
        _sharedCouplePostsB.add(dayKey);
      }
      _notifications.insert(0, '$authorName vừa thêm một ảnh vào album chung.');
      notifyListeners();
      return created;
    }

    // Single / pending-invite mode -> strictly personal album of `author` only (P1-08, P1-09).
    final personalAlbumId =
        author == QaDeviceRole.personA ? 'album_personal_a' : 'album_personal_b';
    final currentPersonal =
        author == QaDeviceRole.personA ? _personalMediaA : _personalMediaB;
    final created = AlbumPhoto(
      id: 'post_personal_${now.millisecondsSinceEpoch}_${currentPersonal.length}',
      albumId: personalAlbumId,
      assetPath: source.assetPath,
      title: source.title,
      caption: cleanCaption,
      capturedAtUtc: now,
      uploadedAtUtc: now,
      uploaderLabel: 'Riêng của bạn',
      locationLabel: cleanLoc,
    );
    if (author == QaDeviceRole.personA) {
      _personalMediaA = <AlbumPhoto>[created, ..._personalMediaA];
      _personalPostsA.add(dayKey);
    } else {
      _personalMediaB = <AlbumPhoto>[created, ..._personalMediaB];
      _personalPostsB.add(dayKey);
    }
    _notifications.insert(0, 'Bạn vừa lưu một ảnh vào album riêng.');
    notifyListeners();
    return created;
  }

  // --- Relationship & Profile Controls ---

  void setAnniversaryDate(DateTime newDate) {
    _anniversaryDate = DateTime.utc(newDate.year, newDate.month, newDate.day);
    _anniversaryAnchorVersion++;
    notifyListeners();
  }

  void setPublicCoupleBadge(bool value) {
    _publicCoupleBadge = value;
    notifyListeners();
  }

  /// Two-sided pairing flow: sender invites; partner must accept.
  void sendPairInvite() {
    if (isOfficiallyPaired) return;
    _relationshipStage = RelationshipStage.invitePending;
    _pendingInviteFromRole = currentUserId;
    _notifications.insert(
      0,
      'Đã gửi lời mời kết nối tới $partnerUserName.',
    );
    notifyListeners();
  }

  bool get canCurrentRoleRespondToInvite =>
      _relationshipStage == RelationshipStage.invitePending &&
      _pendingInviteFromRole != null &&
      _pendingInviteFromRole != currentUserId;

  void acceptPairInvite() {
    if (!canCurrentRoleRespondToInvite) return;
    _relationshipStage = RelationshipStage.official;
    _pendingInviteFromRole = null;
    _membershipVersion++;
    // Fresh couple streak scope on new pairing (single posts never leak into couple streak, P1-09).
    _sharedCouplePostsA.clear();
    _sharedCouplePostsB.clear();
    _notifications.insert(
      0,
      'Hai bạn đã kết nối thành công. Album chung đã sẵn sàng.',
    );
    notifyListeners();
  }

  void rejectOrCancelPairInvite() {
    if (_relationshipStage != RelationshipStage.invitePending) return;
    _relationshipStage = RelationshipStage.single;
    _pendingInviteFromRole = null;
    _notifications.insert(0, 'Lời mời kết nối đã kết thúc.');
    notifyListeners();
  }

  /// Independent 1-sided disconnect: immediately isolates to personal album and clears couple streak scope.
  void leaveCouple() {
    _relationshipStage = RelationshipStage.single;
    _pendingInviteFromRole = null;
    _publicCoupleBadge = false;
    _activeBurnRequest = null;
    _sharedCouplePostsA.clear();
    _sharedCouplePostsB.clear();
    _membershipVersion++;
    _notifications.insert(
      0,
      'Bạn đã ngừng kết nối và chuyển về album riêng của mình.',
    );
    notifyListeners();
  }

  // --- Burn Album 2-step x 2-person (P0.3 & P1-11) ---

  /// Single source of truth for whether a valid, unexpired, version-matching burn request is pending.
  BurnRequest? get effectivePendingBurnRequest {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) return null;
    final req = _activeBurnRequest;
    if (req == null || req.status != BurnRequestStatus.pending) return null;
    if (_clockUtc.isAfter(req.expiresAtUtc)) return null;
    if (req.membershipVersion != _membershipVersion) return null;
    if (req.albumVersion != _albumVersion) return null;
    return req;
  }

  bool get hasCurrentUserVotedBurn {
    final req = effectivePendingBurnRequest;
    if (req == null) return false;
    return req.votes.any((v) => v.userId == currentUserId && v.isActive);
  }

  int get activeBurnVoteCount {
    final req = effectivePendingBurnRequest;
    if (req == null) return 0;
    return req.votes.where((v) => v.isActive).map((v) => v.userId).toSet().length;
  }

  /// Confirms burn ONLY after the current user completed 2 explicit UI steps.
  /// Validates snapshot metadata if [expectingSecondVote] is true so a stale/expired
  /// dialog never silently creates a new request under a "Xác nhận đốt album" button (P1-11).
  BurnRequestStatus confirmBurnAfterTwoSteps({
    String? expectedRequestId,
    int? expectedAlbumVersion,
    int? expectedMembershipVersion,
    bool expectingSecondVote = false,
  }) {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) {
      return BurnRequestStatus.rejected;
    }

    final existing = effectivePendingBurnRequest;
    final activeMembers = const {'poc_user_a', 'poc_user_b'};

    if (expectingSecondVote) {
      if (existing == null) {
        final expired = _activeBurnRequest != null &&
            _activeBurnRequest!.status == BurnRequestStatus.pending &&
            _clockUtc.isAfter(_activeBurnRequest!.expiresAtUtc);
        return expired ? BurnRequestStatus.expired : BurnRequestStatus.rejected;
      }
      if ((expectedRequestId != null && existing.id != expectedRequestId) ||
          (expectedAlbumVersion != null &&
              existing.albumVersion != expectedAlbumVersion) ||
          (expectedMembershipVersion != null &&
              existing.membershipVersion != expectedMembershipVersion)) {
        return BurnRequestStatus.rejected;
      }
    }

    if (existing == null) {
      final reqId = 'burn_${_clockUtc.millisecondsSinceEpoch}';
      _activeBurnRequest = BurnRequest(
        id: reqId,
        albumId: _seedAlbum?.id ?? 'album_poc_001',
        membershipVersion: _membershipVersion,
        albumVersion: _albumVersion,
        status: BurnRequestStatus.pending,
        expiresAtUtc: _clockUtc.add(const Duration(hours: 24)),
        createdByUserId: currentUserId,
        votes: [
          BurnVote(
            requestId: reqId,
            userId: currentUserId,
            confirmedAtUtc: _clockUtc,
          ),
        ],
      );
      _notifications.insert(
        0,
        'Đã gửi yêu cầu đốt album. Kỷ niệm vẫn được giữ nguyên cho đến khi người ấy xác nhận.',
      );
      notifyListeners();
      return BurnRequestStatus.pending;
    }

    if (existing.votes.any((v) => v.userId == currentUserId && v.isActive)) {
      return BurnRequestStatus.pending;
    }

    final updatedReq = BurnRequest(
      id: existing.id,
      albumId: existing.albumId,
      membershipVersion: existing.membershipVersion,
      albumVersion: existing.albumVersion,
      status: BurnRequestStatus.pending,
      expiresAtUtc: existing.expiresAtUtc,
      createdByUserId: existing.createdByUserId,
      votes: [
        ...existing.votes,
        BurnVote(
          requestId: existing.id,
          userId: currentUserId,
          confirmedAtUtc: _clockUtc,
        ),
      ],
    );

    final canCommit = BurnCommitRule.canCommitAtomically(
      request: updatedReq,
      currentMembershipVersion: _membershipVersion,
      currentAlbumVersion: _albumVersion,
      activeMemberIds: activeMembers,
      nowUtc: _clockUtc,
    );

    if (canCommit) {
      _activeBurnRequest = BurnRequest(
        id: updatedReq.id,
        albumId: updatedReq.albumId,
        membershipVersion: updatedReq.membershipVersion,
        albumVersion: updatedReq.albumVersion,
        status: BurnRequestStatus.deleted,
        expiresAtUtc: updatedReq.expiresAtUtc,
        createdByUserId: updatedReq.createdByUserId,
        votes: updatedReq.votes,
      );
      _sharedAlbumState = AlbumState.deleted;
      _sharedMedia = <AlbumPhoto>[];
      _sharedCouplePostsA.clear();
      _sharedCouplePostsB.clear();
      _albumVersion++;
      _notifications.insert(0, 'Cuốn album đã khép lại.');
      notifyListeners();
      return BurnRequestStatus.deleted;
    }

    return BurnRequestStatus.rejected;
  }

  /// Cancels (creator) or rejects (partner) a pending burn request cleanly.
  BurnRequestStatus cancelOrRejectBurnRequest() {
    final req = _activeBurnRequest;
    if (req == null || req.status != BurnRequestStatus.pending) {
      return BurnRequestStatus.canceled;
    }
    final isCreator = req.createdByUserId == currentUserId;
    final nextStatus =
        isCreator ? BurnRequestStatus.canceled : BurnRequestStatus.rejected;
    _activeBurnRequest = BurnRequest(
      id: req.id,
      albumId: req.albumId,
      membershipVersion: req.membershipVersion,
      albumVersion: req.albumVersion,
      status: nextStatus,
      expiresAtUtc: req.expiresAtUtc,
      createdByUserId: req.createdByUserId,
      votes: req.votes,
    );
    _notifications.insert(
      0,
      'Yêu cầu đã kết thúc. Cuốn album vẫn được giữ nguyên.',
    );
    notifyListeners();
    return nextStatus;
  }

  // --- Out-of-Band QA Simulator Controls ---

  void setQaRole(QaDeviceRole role) {
    _qaRole = role;
    notifyListeners();
  }

  void setQaRelationshipStage(RelationshipStage stage) {
    if (stage == RelationshipStage.single) {
      leaveCouple();
      return;
    }
    _relationshipStage = stage;
    _pendingInviteFromRole =
        stage == RelationshipStage.invitePending ? 'poc_user_a' : null;
    notifyListeners();
  }

  void setClockUtc(DateTime newClockUtc) {
    _clockUtc = newClockUtc.toUtc();
    notifyListeners();
  }

  void advanceClockDays(int days) {
    _clockUtc = _clockUtc.add(Duration(days: days));
    notifyListeners();
  }

  /// Dedicated QA fixture scenario verifying Jan 31 + 3 calendar months -> Apr 30 clamp
  /// without mutating `_seedAlbum` source data or silently reopening a burned album unless reset.
  void applyQaClampScenarioJan31ToApr30() {
    _resetFixturesInternal();
    _anniversaryDate = DateTime.utc(2026, 1, 31);
    _anniversaryAnchorVersion++;
    _clockUtc = DateTime.utc(2026, 4, 30, 3, 0); // 10:00 Asia/Ho_Chi_Minh on 30/04/2026
    final catalog = _cameraDemoCatalog;
    if (catalog.length >= 2) {
      _sharedMedia = <AlbumPhoto>[
        AlbumPhoto(
          id: 'qa_clamp_01',
          albumId: _seedAlbum?.id ?? 'album_poc_001',
          assetPath: catalog[0].assetPath,
          title: 'Kỷ niệm tháng 2 (mẫu QA)',
          caption: 'Khoảnh khắc trong kỳ 31/01 – 30/04.',
          capturedAtUtc: DateTime.utc(2026, 2, 14, 11, 0),
          uploadedAtUtc: DateTime.utc(2026, 2, 14, 11, 5),
          uploaderLabel: 'An',
          locationLabel: 'Đà Lạt',
        ),
        AlbumPhoto(
          id: 'qa_clamp_02',
          albumId: _seedAlbum?.id ?? 'album_poc_001',
          assetPath: catalog[1].assetPath,
          title: 'Kỷ niệm tháng 4 (mẫu QA)',
          caption: 'Khoảnh khắc đầu tháng 4.',
          capturedAtUtc: DateTime.utc(2026, 4, 10, 3, 0),
          uploadedAtUtc: DateTime.utc(2026, 4, 10, 3, 5),
          uploaderLabel: 'Minh',
          locationLabel: null,
        ),
        ..._sharedMedia,
      ];
    }
    notifyListeners();
  }

  void qaPartnerPostToday() {
    final other = _qaRole == QaDeviceRole.personA
        ? QaDeviceRole.personB
        : QaDeviceRole.personA;
    publishPhoto(
      caption: 'Khoảnh khắc hôm nay',
      overrideAuthor: other,
    );
  }

  void setQaPeerBookConsent(bool value) {
    _qaPeerBookConsent = value;
    notifyListeners();
  }

  void setQaBleConnected(bool value) {
    _qaBleConnected = value;
    notifyListeners();
  }

  void setQaBookPhotoCountCap(int count) {
    _qaBookPhotoCountCap = count.clamp(0, 31);
    notifyListeners();
  }

  /// Formats `YYYY-MM-DD` in fixed couple timezone (`Asia/Ho_Chi_Minh`, UTC+7).
  static String formatDayKey(DateTime dtUtc) {
    final local = toCoupleLocalDateTime(dtUtc);
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Formats `DD/MM/YYYY` for date-only values (anniversary / calendar dates)
  /// or UTC timestamps (converted to `Asia/Ho_Chi_Minh` when [convertFromUtc] is true).
  static String formatDdMmYyyy(DateTime dt, {bool convertFromUtc = false}) {
    final target = convertFromUtc ? toCoupleLocalDateTime(dt) : dt;
    final d = target.day.toString().padLeft(2, '0');
    final m = target.month.toString().padLeft(2, '0');
    return '$d/$m/${target.year}';
  }

  static DateTime _parseDayKey(String key) {
    final parts = key.split('-');
    return DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
}
