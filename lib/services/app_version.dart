import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// The version this phone has installed, as the store shows it ("1.0.3").
/// It was typed in by hand and stayed "1.0.0" through every release, so the
/// update message would have come back even on the newest version.
/// Null when the phone cannot tell; the server then asks for no update.
Future<String?> installedAppVersion() async {
  try {
    return (await PackageInfo.fromPlatform()).version;
  } catch (error) {
    debugPrint('[APP VERSION] $error');
    return null;
  }
}
