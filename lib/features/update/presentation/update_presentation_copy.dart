import 'package:windwalker/features/update/domain/update_check_result.dart';
import 'package:windwalker/l10n/app_localizations.dart';

abstract final class UpdatePresentationCopy {
  static String availableMessage({
    required AppLocalizations l10n,
    required UpdateSource source,
  }) => switch (source) {
    UpdateSource.playStore => l10n.updateAvailableMessage,
  };

  static String actionLabel({
    required AppLocalizations l10n,
    required UpdateSource source,
  }) => switch (source) {
    UpdateSource.playStore => l10n.openGooglePlay,
  };
}
