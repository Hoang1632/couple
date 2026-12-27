import 'package:meta/meta.dart';

/// Typed domain/infrastructure errors surfaced safely to UI.
@immutable
class AppFailure implements Exception {
  const AppFailure({
    required this.code,
    required this.userMessage,
    this.isRecoverable = true,
  });

  final String code;
  final String userMessage;
  final bool isRecoverable;

  @override
  String toString() => 'AppFailure($code: $userMessage)';
}
