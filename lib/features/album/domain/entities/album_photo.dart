import 'package:meta/meta.dart';

/// Immutable photo metadata matching V1.1 ERD `media` table (PDF p.4).
/// Location is strictly optional (nullable) — GPS is never mandatory.
@immutable
class AlbumPhoto {
  const AlbumPhoto({
    required this.id,
    required this.albumId,
    required this.assetPath,
    required this.title,
    required this.caption,
    required this.capturedAtUtc,
    required this.uploadedAtUtc,
    required this.uploaderLabel,
    this.locationLabel,
  });

  final String id;
  final String albumId;
  final String assetPath;
  final String title;
  final String caption;
  final DateTime capturedAtUtc;
  final DateTime uploadedAtUtc;
  final String uploaderLabel;

  /// Voluntary human-readable place label (nullable; GPS not required).
  final String? locationLabel;

  /// Formatted date in local display style (DD/MM/YYYY · HH:mm).
  String formattedLocalDateTime() {
    final local = capturedAtUtc.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${local.year} · $hh:$min';
  }
}
