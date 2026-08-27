import 'package:windwalker/features/update/domain/update_check_result.dart';
import 'package:windwalker/l10n/app_localizations.dart';

abstract final class UpdatePresentationCopy {
  static String availableMessage({
    required AppLocalizations l10n,
    required UpdateSource source,
  }) => switch (source) {
    UpdateSource.playStore => l10n.updateAvailableMessage,
    UpdateSource.disabled => throw StateError(
      'Disabled update sources cannot present an available update.',
    ),
  };

  static String actionLabel({
    required AppLocalizations l10n,
    required UpdateSource source,
  }) => switch (source) {
    UpdateSource.playStore => l10n.openGooglePlay,
    UpdateSource.disabled => throw StateError(
      'Disabled update sources do not have an update action.',
    ),
  };
}
