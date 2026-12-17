import 'package:flutter/widgets.dart';
import 'package:social_gallery/l10n/app_localizations.dart';

/// Access to [AppLocalizations] from a [BuildContext].
extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
