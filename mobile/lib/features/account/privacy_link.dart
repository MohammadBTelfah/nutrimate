import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';

Uri privacyUrl(String lang) => Uri.https('nutrimate-azure-alpha.vercel.app', lang == 'ar' ? '/privacy' : '/en/privacy');

final linkOpenerProvider = Provider<Future<bool> Function(Uri)>((_) => (url) => launchUrl(url, mode: LaunchMode.externalApplication));

/// Opens the privacy policy in the browser, in the app's language.
Future<void> openPrivacyPolicy(BuildContext context, WidgetRef ref) async {
  final t = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  try {
    opened = await ref.read(linkOpenerProvider)(privacyUrl(t.localeName));
  } catch (_) {}
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(t.errUnknown)));
}
