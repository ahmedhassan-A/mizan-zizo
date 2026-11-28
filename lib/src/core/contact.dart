import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ui_lang.dart';

/// App contact address shown in More, the legal pages and the privacy policy page.
const String kSupportEmail = 'mizan.gold.support@gmail.com';

/// The mailto URI the contact rows open.
Uri get supportMailto => Uri(scheme: 'mailto', path: kSupportEmail, queryParameters: {'subject': 'Mizan'});

/// Opens the mail app addressed to support. If no mail app handles it (or launching throws),
/// the address is copied instead and a snackbar says so. [launcher] is injectable for tests.
Future<void> openSupportEmail(BuildContext context, {Future<bool> Function(Uri uri)? launcher}) async {
  final launch = launcher ?? (Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);
  var ok = false;
  try {
    ok = await launch(supportMailto);
  } catch (_) {
    ok = false;
  }
  if (ok || !context.mounted) return;
  await Clipboard.setData(const ClipboardData(text: kSupportEmail));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(tr('مفيش تطبيق بريد. اتنسخ العنوان.', 'No mail app found. Address copied.')),
  ));
}
