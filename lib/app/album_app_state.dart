import 'package:flutter/foundation.dart';

import '../../core/auth/session_identity.dart';
import '../../features/album/domain/entities/album.dart';
import '../../features/album/domain/entities/album_photo.dart';
import '../../features/album/domain/repositories/album_repository.dart';
import '../../features/burn_album/domain/burn_album_contracts.dart';
import '../../features/recap/domain/recap_contracts.dart';
import '../../features/streak/domain/streak_contracts.dart';

/// Active QA test perspective (kept strictly outside normal user UI).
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
  /// remaining accessible forever inside "Kho Recap".
  final int hoursRemainingInReminder;

  bool get isReminderBannerActive => hoursRemainingInReminder > 0;

  String get milestoneLabel => 'Mốc ${period.milestoneMonths} tháng';
}

/// Unified v1.3 reactive state store enforcing all P0 & P1 business invariants:
/// - Strict isolation between `personalMedia` and `sharedMedia`
/// - Idempotent YYYY-MM-DD daily post sets (`dailyPostsA`, `dailyPostsB`)
/// - Dynamic calendar-month Recap (3/6/9/12m) with month-end clamping + 72h banner + Archive
/// - Two-sided invite/accept pairing + opt-in `publicCoupleBadge` (default false)
/// - Independent 2-step x 2-user Burn Album locking/clearing `sharedMedia` permanently until QA reset
class AlbumAppState extends ChangeNotifier {
  AlbumAppState({
    required this.albumRepository,
    DateTime? initialClockUtc,
  }) : _clockUtc = initialClockUtc ?? DateTime.utc(2026, 12, 27, 10, 0);

  final AlbumRepository albumRepository;

  DateTime _clockUtc;
  bool _isLoading = false;
  SharedAlbum? _seedAlbum;

  // Strict media separation (P0.2)
  List<AlbumPhoto> _personalMedia = <AlbumPhoto>[];
  List<AlbumPhoto> _sharedMedia = <AlbumPhoto>[];

  // Relationship & Privacy (P1.8)
  RelationshipStage _relationshipStage = RelationshipStage.official;
  String? _pendingInviteFromRole;
  bool _publicCoupleBadge = false; // Default OFF per v1.3 spec
  DateTime _anniversaryDate = DateTime.utc(2026, 3, 27); // 9 months before 27/12/2026
  int _anniversaryAnchorVersion = 1;
  int _membershipVersion = 1;
  int _albumVersion = 1;

  // User status pill & streak reminder
  String _statusEmoji = '☕';
  String _statusText = 'Đang uống cà phê sáng';
  bool _streakReminderEnabled = true;

  // Idempotent YYYY-MM-DD sets for streak calculation (P1.5)
  final Set<String> _dailyPostsA = <String>{};
  final Set<String> _dailyPostsB = <String>{};

  // Burn album 2-step x 2-person state (P0.3)
  AlbumState _sharedAlbumState = AlbumState.active;
  BurnRequest? _activeBurnRequest;

  // Camera single source of truth (P2.9)
  int _selectedCameraPhotoIdx = 0;
  bool _isFrontCamera = false;
  bool _flashEnabled = false;
  int _timerSeconds = 0; // 0 or 3
  double _zoomLevel = 1.0;

  // QA Simulator controls (strictly isolated in QA Drawer, P0.1)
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
      note: 'Vừa mở mốc 3 tháng',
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

  // --- Getters ---
  bool get isLoading => _isLoading;
  DateTime get nowUtc => _clockUtc;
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

  void setStreakReminderEnabled(bool value) {
    _streakReminderEnabled = value;
    notifyListeners();
  }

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
  String get currentUserDisplay =>
      _qaRole == QaDeviceRole.personA ? 'An (Máy A)' : 'Minh (Máy B)';
  String get partnerUserDisplay =>
      _qaRole == QaDeviceRole.personA ? 'Minh (Máy B)' : 'An (Máy A)';

  PocDeviceIdentity get currentIdentity => PocDeviceIdentity(
        userId: currentUserId,
        deviceId: currentDeviceId,
        displayLabel: currentUserDisplay,
        coupleId: _seedAlbum?.coupleId ?? 'couple_poc_001',
        membershipVersion: _membershipVersion,
      );

  /// Active media strictly enforces P0.2 & P0.3:
  /// - If `single` / `invitePending`: ONLY `personalMedia` (zero shared leak!).
  /// - If `official` and `sharedAlbumState == deleted`: empty shared album (locked!).
  /// - If `official` and `active`: `sharedMedia`.
  List<AlbumPhoto> get activeMedia {
    if (!isOfficiallyPaired) {
      return List<AlbumPhoto>.unmodifiable(_personalMedia);
    }
    if (isSharedAlbumDeleted) {
      return const <AlbumPhoto>[];
    }
    return List<AlbumPhoto>.unmodifiable(_sharedMedia);
  }

  List<AlbumPhoto> get personalMedia =>
      List<AlbumPhoto>.unmodifiable(_personalMedia);
  List<AlbumPhoto> get sharedMedia =>
      isSharedAlbumDeleted ? const <AlbumPhoto>[] : List<AlbumPhoto>.unmodifiable(_sharedMedia);

  SharedAlbum get currentSharedAlbumSnapshot {
    final seed = _seedAlbum;
    final photos = activeMedia;
    return SharedAlbum(
      id: seed?.id ?? 'album_poc_001',
      coupleId: seed?.coupleId ?? 'couple_poc_001',
      title: isOfficiallyPaired
          ? (seed?.title ?? 'Cuốn album nhỏ của hai đứa')
          : 'Album cá nhân của bạn',
      subtitle: isOfficiallyPaired
          ? 'Album chung mẫu · ${photos.length} ảnh'
          : 'Chế độ cá nhân · ${photos.length} ảnh riêng tư',
      state: _sharedAlbumState,
      version: _albumVersion,
      membershipVersion: _membershipVersion,
      anniversaryDate: _anniversaryDate,
      timezoneId: 'Asia/Ho_Chi_Minh',
      photos: photos,
    );
  }

  /// Camera preview photo from a single source of truth (P2.9).
  List<AlbumPhoto> get cameraSamplePool => _seedAlbum?.photos ?? const <AlbumPhoto>[];

  AlbumPhoto? get selectedCameraPhoto {
    final pool = cameraSamplePool;
    if (pool.isEmpty) return null;
    final idx = _selectedCameraPhotoIdx.clamp(0, pool.length - 1);
    return pool[idx];
  }

  /// Days together (inclusive, minimum 1 when today >= anniversaryDate).
  int get loveDaysCount {
    final today = DateTime.utc(_clockUtc.year, _clockUtc.month, _clockUtc.day);
    final anniv = DateTime.utc(
      _anniversaryDate.year,
      _anniversaryDate.month,
      _anniversaryDate.day,
    );
    final diff = today.difference(anniv).inDays;
    return diff < 0 ? 0 : diff + 1;
  }

  /// Dynamic idempotent streak computed from YYYY-MM-DD sets (P1.5).
  StreakSummary get streakSummary {
    final today = DateTime.utc(_clockUtc.year, _clockUtc.month, _clockUtc.day);
    final aDays = _dailyPostsA.map(_parseDayKey).toSet();
    final bDays = _dailyPostsB.map(_parseDayKey).toSet();
    if (_qaRole == QaDeviceRole.personB) {
      return StreakCalculator.evaluate(
        userADays: bDays,
        userBDays: aDays,
        todayKey: today,
      );
    }
    return StreakCalculator.evaluate(
      userADays: aDays,
      userBDays: bDays,
      todayKey: today,
    );
  }

  /// Dynamic calendar-month Recap milestones (3/6/9/12m) with end-of-month clamping (P1.6).
  List<ReachedRecap> get reachedRecaps {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) return const <ReachedRecap>[];
    final today = DateTime.utc(_clockUtc.year, _clockUtc.month, _clockUtc.day);
    final result = <ReachedRecap>[];

    // Check years 1..5 cleanly
    for (var yearIdx = 1; yearIdx <= 5; yearIdx++) {
      final periods = RecapCalendarCalculator.buildYearMilestones(
        anniversaryDate: _anniversaryDate,
        anchorVersion: _anniversaryAnchorVersion,
        yearIndex: yearIdx,
      );
      for (final p in periods) {
        if (!today.isBefore(p.periodEnd)) {
          final elapsedHours = _clockUtc.difference(p.periodEnd).inHours;
          final remaining = (72 - elapsedHours).clamp(0, 72);
          final periodPhotos = _sharedMedia.where((photo) {
            final d = DateTime.utc(
              photo.capturedAtUtc.year,
              photo.capturedAtUtc.month,
              photo.capturedAtUtc.day,
            );
            return !d.isBefore(p.periodStart) && d.isBefore(p.periodEnd);
          }).toList(growable: false);
          result.add(
            ReachedRecap(
              period: p,
              photos: periodPhotos,
              reachedAtUtc: p.periodEnd,
              hoursRemainingInReminder: remaining,
            ),
          );
        }
      }
    }
    // Newest milestone first
    return result.reversed.toList(growable: false);
  }

  /// Active 72h reminder recap banner (auto-hides after 72h; archived in Kho Recap).
  ReachedRecap? get activeReminderRecap {
    for (final r in reachedRecaps) {
      if (r.isReminderBannerActive) return r;
    }
    return null;
  }

  /// Next upcoming 3/6/9/12m calendar milestone countdown.
  ({int milestoneMonths, DateTime targetDate, int daysRemaining})?
      get nextUpcomingRecap {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) return null;
    final today = DateTime.utc(_clockUtc.year, _clockUtc.month, _clockUtc.day);
    for (var yearIdx = 1; yearIdx <= 5; yearIdx++) {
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

  /// Dedicated QA-only reset restoring all sample fixtures cleanly (P0.3).
  void resetSampleDataFromQa() {
    _resetFixturesInternal();
    notifyListeners();
  }

  void _resetFixturesInternal() {
    final seedPhotos = _seedAlbum?.photos ?? const <AlbumPhoto>[];
    _clockUtc = DateTime.utc(2026, 12, 27, 10, 0);
    _anniversaryDate = DateTime.utc(2026, 3, 27); // Exact 9-month milestone on 27/12/2026
    _anniversaryAnchorVersion = 1;
    _membershipVersion = 1;
    _albumVersion = 1;
    _relationshipStage = RelationshipStage.official;
    _pendingInviteFromRole = null;
    _publicCoupleBadge = false;
    _sharedAlbumState = AlbumState.active;
    _activeBurnRequest = null;
    _qaRole = QaDeviceRole.personA;
    _qaPeerBookConsent = false;
    _qaBleConnected = true;
    _qaBookPhotoCountCap = 30;
    _selectedCameraPhotoIdx = 0;

    // Seed 32 shared photos distributed across 2026 (including Dec 2026 days for calendar testing)
    _sharedMedia = List<AlbumPhoto>.generate(seedPhotos.length, (i) {
      final base = seedPhotos[i];
      // Put last 6 photos in Dec 2026 so calendar immediately showcases multi-photo days
      DateTime captured;
      if (i == 0) {
        captured = DateTime.utc(2026, 12, 5, 9, 15);
      } else if (i == 1) {
        captured = DateTime.utc(2026, 12, 5, 16, 40);
      } else if (i == 2) {
        captured = DateTime.utc(2026, 12, 14, 11, 20);
      } else if (i == 3) {
        captured = DateTime.utc(2026, 12, 24, 19, 30);
      } else if (i == 4) {
        captured = DateTime.utc(2026, 12, 25, 14, 10);
      } else if (i == 5) {
        captured = DateTime.utc(2026, 12, 26, 18, 5);
      } else {
        // Spread remaining 26 photos across Apr–Nov 2026 so 3/6/9m recaps all have authentic photos
        captured = DateTime.utc(2026, 4, 2, 10, 0).add(Duration(days: (i - 5) * 9));
      }
      return AlbumPhoto(
        id: base.id,
        albumId: base.albumId,
        assetPath: base.assetPath,
        title: base.title,
        caption: base.caption,
        capturedAtUtc: captured,
        uploadedAtUtc: captured.add(const Duration(minutes: 5)),
        uploaderLabel: base.uploaderLabel,
        locationLabel: base.locationLabel,
      );
    });

    // Separate personal-only album (strictly isolated from sharedMedia!)
    _personalMedia = seedPhotos.length >= 4
        ? <AlbumPhoto>[
            AlbumPhoto(
              id: 'personal_01',
              albumId: 'album_personal_only',
              assetPath: seedPhotos[7].assetPath,
              title: 'Góc bàn làm việc riêng',
              caption: 'Ảnh trong album cá nhân — không chia sẻ vào album chung.',
              capturedAtUtc: DateTime.utc(2026, 12, 20, 8, 30),
              uploadedAtUtc: DateTime.utc(2026, 12, 20, 8, 35),
              uploaderLabel: 'Cá nhân',
              locationLabel: null,
            ),
            AlbumPhoto(
              id: 'personal_02',
              albumId: 'album_personal_only',
              assetPath: seedPhotos[12].assetPath,
              title: 'Tiệm bánh đầu ngõ',
              caption: 'Lưu giữ riêng ở chế độ cá nhân.',
              capturedAtUtc: DateTime.utc(2026, 12, 25, 9, 10),
              uploadedAtUtc: DateTime.utc(2026, 12, 25, 9, 15),
              uploaderLabel: 'Cá nhân',
              locationLabel: 'Phú Nhuận, TP.HCM',
            ),
          ]
        : <AlbumPhoto>[];

    // Seed 2 consecutive shared days (25/12 & 26/12) -> today (27/12) posting unlocks day 3!
    _dailyPostsA
      ..clear()
      ..addAll(const ['2026-12-24', '2026-12-25', '2026-12-26']);
    _dailyPostsB
      ..clear()
      ..addAll(const ['2026-12-25', '2026-12-26']);

    _notifications
      ..clear()
      ..add('Chào mừng đến với bản mô phỏng Album Cặp Đôi v1.3.');
  }

  // --- Camera Controls (P2.9) ---

  void selectCameraPhotoIndex(int index) {
    final pool = cameraSamplePool;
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
    _statusText = text.trim().isEmpty ? 'Đang ở đây' : text.trim();
    notifyListeners();
  }

  /// Publishes a photo from the exact currently selected camera photo (P2.9)
  /// and records an idempotent YYYY-MM-DD daily post (P1.5).
  AlbumPhoto? publishPhoto({
    required String caption,
    String? locationLabel,
    QaDeviceRole? overrideAuthor,
  }) {
    final source = selectedCameraPhoto;
    if (source == null) return null;
    final author = overrideAuthor ?? _qaRole;
    final authorLabel = author == QaDeviceRole.personA ? 'An (Máy A)' : 'Minh (Máy B)';
    final now = _clockUtc;
    final cleanCaption = caption.trim().isEmpty ? source.title : caption.trim();
    final cleanLoc =
        (locationLabel == null || locationLabel.trim().isEmpty) ? null : locationLabel.trim();

    final created = AlbumPhoto(
      id: 'post_${now.millisecondsSinceEpoch}_${_sharedMedia.length + _personalMedia.length}',
      albumId: isOfficiallyPaired ? 'album_poc_001' : 'album_personal_only',
      assetPath: source.assetPath,
      title: source.title,
      caption: cleanCaption,
      capturedAtUtc: now,
      uploadedAtUtc: now,
      uploaderLabel: isOfficiallyPaired ? authorLabel : 'Cá nhân',
      locationLabel: cleanLoc,
    );

    if (isOfficiallyPaired && !isSharedAlbumDeleted) {
      _sharedMedia = <AlbumPhoto>[created, ..._sharedMedia];
      _albumVersion++;
    } else {
      _personalMedia = <AlbumPhoto>[created, ..._personalMedia];
    }

    // Idempotent YYYY-MM-DD key: multiple uploads same day count ONCE (P1.5).
    final dayKey = formatDayKey(now);
    if (author == QaDeviceRole.personA) {
      _dailyPostsA.add(dayKey);
    } else {
      _dailyPostsB.add(dayKey);
    }

    _notifications.insert(
      0,
      '${created.uploaderLabel} vừa lưu một khoảnh khắc mới ($dayKey).',
    );
    notifyListeners();
    return created;
  }

  // --- Relationship & Profile Controls (P0.2, P1.6, P1.8) ---

  void setAnniversaryDate(DateTime newDate) {
    _anniversaryDate = DateTime.utc(newDate.year, newDate.month, newDate.day);
    _anniversaryAnchorVersion++;
    notifyListeners();
  }

  void setPublicCoupleBadge(bool value) {
    _publicCoupleBadge = value;
    notifyListeners();
  }

  /// Two-sided pairing flow (P1.8): sender sends invite; partner must accept!
  void sendPairInvite() {
    if (isOfficiallyPaired) return;
    _relationshipStage = RelationshipStage.invitePending;
    _pendingInviteFromRole = currentUserId;
    _notifications.insert(
      0,
      '$currentUserDisplay đã gửi lời mời ghép đôi. Hãy chuyển sang $partnerUserDisplay (Bảng QA) để chấp nhận.',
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
    _notifications.insert(
      0,
      '$currentUserDisplay đã chấp nhận lời mời ghép đôi. Album chung đã sẵn sàng.',
    );
    notifyListeners();
  }

  void rejectOrCancelPairInvite() {
    if (_relationshipStage != RelationshipStage.invitePending) return;
    _relationshipStage = RelationshipStage.single;
    _pendingInviteFromRole = null;
    _notifications.insert(0, 'Lời mời ghép đôi đã được hủy.');
    notifyListeners();
  }

  /// Independent 1-sided leave couple (P0.2): immediately isolates to `personalMedia`.
  void leaveCouple() {
    _relationshipStage = RelationshipStage.single;
    _pendingInviteFromRole = null;
    _publicCoupleBadge = false;
    _activeBurnRequest = null;
    _membershipVersion++;
    _notifications.insert(
      0,
      'Bạn đã rời cặp. Toàn bộ ứng dụng đã chuyển sang album cá nhân riêng tư.',
    );
    notifyListeners();
  }

  // --- Burn Album 2-step x 2-person (P0.3) ---

  bool get hasCurrentUserVotedBurn {
    final req = _activeBurnRequest;
    if (req == null || req.status != BurnRequestStatus.pending) return false;
    return req.votes.any((v) => v.userId == currentUserId && v.isActive);
  }

  int get activeBurnVoteCount {
    final req = _activeBurnRequest;
    if (req == null || req.status != BurnRequestStatus.pending) return 0;
    return req.votes.where((v) => v.isActive).map((v) => v.userId).toSet().length;
  }

  /// Confirms burn ONLY after the current user completed 2 explicit UI steps.
  /// - 1st distinct user -> creates pending request (`1/2 phiếu`), keeps album intact.
  /// - 2nd distinct user on same request/version -> commits atomically, locks & clears `sharedMedia`.
  BurnRequestStatus confirmBurnAfterTwoSteps() {
    if (!isOfficiallyPaired || isSharedAlbumDeleted) {
      return BurnRequestStatus.rejected;
    }

    final existing = _activeBurnRequest;
    final activeMembers = const {'poc_user_a', 'poc_user_b'};

    if (existing == null ||
        existing.status != BurnRequestStatus.pending ||
        _clockUtc.isAfter(existing.expiresAtUtc) ||
        existing.membershipVersion != _membershipVersion ||
        existing.albumVersion != _albumVersion) {
      // Create fresh request + vote #1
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
        '$currentUserDisplay đã xác nhận 2 bước yêu cầu đốt album (1/2 phiếu). Album vẫn được giữ nguyên cho tới khi người kia tự xác nhận 2 bước.',
      );
      notifyListeners();
      return BurnRequestStatus.pending;
    }

    // Already voted by this same user -> idempotent, still 1/2
    if (existing.votes.any((v) => v.userId == currentUserId && v.isActive)) {
      return BurnRequestStatus.pending;
    }

    // Add 2nd distinct user's vote & validate via V1.1 BurnCommitRule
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
      _albumVersion++;
      _notifications.insert(
        0,
        'Đủ 2/2 phiếu xác nhận độc lập. Album chung mẫu đã bị khóa và xóa sạch trên mọi màn hình.',
      );
      notifyListeners();
      return BurnRequestStatus.deleted;
    }

    _activeBurnRequest = updatedReq;
    notifyListeners();
    return BurnRequestStatus.pending;
  }

  void cancelOrRejectBurnRequest() {
    final req = _activeBurnRequest;
    if (req == null || req.status != BurnRequestStatus.pending) return;
    _activeBurnRequest = BurnRequest(
      id: req.id,
      albumId: req.albumId,
      membershipVersion: req.membershipVersion,
      albumVersion: req.albumVersion,
      status: BurnRequestStatus.canceled,
      expiresAtUtc: req.expiresAtUtc,
      createdByUserId: req.createdByUserId,
      votes: req.votes,
    );
    _notifications.insert(
      0,
      '$currentUserDisplay đã hủy yêu cầu đốt album. Toàn bộ ảnh vẫn nguyên vẹn.',
    );
    notifyListeners();
  }

  // --- Out-of-Band QA Simulator Controls (strictly in QA Sheet, P0.1) ---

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

  void advanceClockDays(int days) {
    _clockUtc = _clockUtc.add(Duration(days: days));
    notifyListeners();
  }

  /// One-click QA scenario verifying Jan 31 + 3 calendar months -> Apr 30 clamp (P1.6).
  void applyQaClampScenarioJan31ToApr30() {
    _relationshipStage = RelationshipStage.official;
    _sharedAlbumState = AlbumState.active;
    if (_sharedMedia.isEmpty && _seedAlbum != null) {
      _sharedMedia = List<AlbumPhoto>.from(_seedAlbum!.photos);
    }
    _anniversaryDate = DateTime.utc(2026, 1, 31);
    _anniversaryAnchorVersion++;
    _clockUtc = DateTime.utc(2026, 4, 30, 10, 0);
    // Ensure at least 2 photos fall inside [2026-01-31, 2026-04-30)
    if (_sharedMedia.length >= 2) {
      _sharedMedia[0] = AlbumPhoto(
        id: _sharedMedia[0].id,
        albumId: _sharedMedia[0].albumId,
        assetPath: _sharedMedia[0].assetPath,
        title: _sharedMedia[0].title,
        caption: _sharedMedia[0].caption,
        capturedAtUtc: DateTime.utc(2026, 2, 14, 18, 0),
        uploadedAtUtc: DateTime.utc(2026, 2, 14, 18, 5),
        uploaderLabel: _sharedMedia[0].uploaderLabel,
        locationLabel: _sharedMedia[0].locationLabel,
      );
      _sharedMedia[1] = AlbumPhoto(
        id: _sharedMedia[1].id,
        albumId: _sharedMedia[1].albumId,
        assetPath: _sharedMedia[1].assetPath,
        title: _sharedMedia[1].title,
        caption: _sharedMedia[1].caption,
        capturedAtUtc: DateTime.utc(2026, 4, 10, 10, 0),
        uploadedAtUtc: DateTime.utc(2026, 4, 10, 10, 5),
        uploaderLabel: _sharedMedia[1].uploaderLabel,
        locationLabel: _sharedMedia[1].locationLabel,
      );
    }
    notifyListeners();
  }

  void qaPartnerPostToday() {
    final other = _qaRole == QaDeviceRole.personA
        ? QaDeviceRole.personB
        : QaDeviceRole.personA;
    publishPhoto(
      caption: 'Khoảnh khắc đối phương đăng hôm nay (mô phỏng QA)',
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

  static String formatDayKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatDdMmYyyy(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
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
