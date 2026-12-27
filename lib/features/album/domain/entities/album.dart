import 'package:meta/meta.dart';

import 'album_photo.dart';

enum AlbumState { active, burning, deleted }

/// Shared album aggregate matching V1.1 ERD `albums` table (PDF p.4).
@immutable
class SharedAlbum {
  const SharedAlbum({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.subtitle,
    required this.state,
    required this.version,
    required this.membershipVersion,
    required this.anniversaryDate,
    required this.timezoneId,
    required this.photos,
  });

  final String id;
  final String coupleId;
  final String title;
  final String subtitle;
  final AlbumState state;
  final int version;
  final int membershipVersion;
  final DateTime anniversaryDate;
  final String timezoneId;
  final List<AlbumPhoto> photos;
}
