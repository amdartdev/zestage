import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/licensing/license_controller.dart';

/// Opens the checkout in the default browser. If the browser cannot be opened,
/// the URL is copied so the operator can still reach the checkout manually.
Future<bool> openLicensePurchase({Future<bool> Function(Uri)? launch}) async {
  final uri = Uri.parse(LicenseController.purchaseUrl);
  try {
    final opened = await (launch != null
        ? launch(uri)
        : launchUrl(uri, mode: LaunchMode.externalApplication));
    if (opened) return true;
  } on PlatformException {
    // Fall back to copying the link.
  } on MissingPluginException {
    // Fall back to copying the link.
  }
  await Clipboard.setData(
    const ClipboardData(text: LicenseController.purchaseUrl),
  );
  return false;
}
