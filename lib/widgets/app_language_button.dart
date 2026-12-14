part of '../main.dart';

const appLanguages = [
  ('hinglish', 'Hindi + English', 'Hinglish'),
  ('en', 'English', 'English'),
  ('hi', 'हिन्दी', 'Hindi'),
  ('mr', 'मराठी', 'Marathi'),
  // Kannada is hidden until its catalogue is translated: picking it only
  // showed English.
  ('te', 'తెలుగు', 'Telugu'),
  ('ta', 'தமிழ்', 'Tamil'),
  ('bn', 'বাংলা', 'Bangla'),
];

const _serverLocaleKey = 'app_locale_on_server';

/// The server writes alerts and pushes in the karigar's saved language, but a
/// language picked before sign-in (the login screen, or the Hindi default)
/// stayed on the phone, so the account kept the server's English (QA 14 Dec
/// 2026: app in Hindi, every alert in English). Sends the app language when
/// the server doesn't have it yet; [force] after a sign-in, since that can be
/// another account.
Future<void> syncAppLocaleToServer({bool force = false}) async {
  if (!ApiClient.instance.isAuthenticated) return;
  final language = selectedLanguageCode.value;
  try {
    final preferences = await SharedPreferences.getInstance();
    if (!force && preferences.getString(_serverLocaleKey) == language) return;
    final saved = await WorkerApiService().setLocale(language);
    await preferences.setString(_serverLocaleKey, saved);
  } catch (error) {
    debugPrint('[LOCALE] sync failed: $error');
  }
}

class AppLanguageButton extends StatelessWidget {
  const AppLanguageButton({super.key, this.saveLocale});
  final Future<String> Function(String)? saveLocale;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: context.tr('Choose language'),
    icon: const Icon(LucideIcons.languages, size: 21),
    onPressed: () => showDialog<void>(
      context: context,
      // Signed out (login screen): kept on this phone only; there is no
      // account to save it to yet.
      builder: (_) => _LanguageDialog(
        saveLocale: saveLocale,
        persistLocally: !ApiClient.instance.isAuthenticated,
      ),
    ),
  );
}

class _LanguageDialog extends StatefulWidget {
  const _LanguageDialog({this.saveLocale, this.persistLocally = false});
  final Future<String> Function(String)? saveLocale;
  final bool persistLocally;
  @override
  State<_LanguageDialog> createState() => _LanguageDialogState();
}

class _LanguageDialogState extends State<_LanguageDialog> {
  bool saving = false;
  String? error;
  late String selectedCode = selectedLanguageCode.value;

  Future<void> _submit() async {
    if (saving) return;
    if (selectedCode == selectedLanguageCode.value) {
      Navigator.pop(context);
      return;
    }
    final previousCode = selectedLanguageCode.value;
    final previousLocale = appLocale.value;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      saving = true;
      error = null;
    });

    // Switch the in-memory locale before any disk or network work. Every
    // AppText listens to MaterialApp's locale, so open and cached tabs update
    // in the same frame instead of waiting for the API response.
    selectedLanguageCode.value = selectedCode;
    appLocale.value = _localeForLanguage(selectedCode);
    Navigator.pop(context);

    try {
      // The server takes "hinglish" too, and now writes alerts and pushes in
      // the saved language, so Hinglish is saved as itself: saved as Hindi,
      // a Hinglish karigar got Devanagari alerts (QA 4 Dec 2026).
      late final String saved;
      if (widget.persistLocally) {
        saved = selectedCode;
      } else {
        saved =
            await (widget.saveLocale?.call(selectedCode) ??
                WorkerApiService().setLocale(selectedCode));
      }
      if (!appLanguages.any((language) => language.$1 == saved)) {
        throw StateError('Unsupported language');
      }
      final preferences = await SharedPreferences.getInstance();
      if (!await preferences.setString('app_locale', saved)) {
        throw StateError('Could not save language');
      }
      if (!widget.persistLocally) {
        await preferences.setString(_serverLocaleKey, saved);
      }
      // The API can normalize a code; keep the visible locale aligned with it.
      if (saved != selectedLanguageCode.value) {
        selectedLanguageCode.value = saved;
        appLocale.value = _localeForLanguage(saved);
      }
      // Server text (alerts, statuses) comes in the new language from now on;
      // the tabs reload it.
      if (!widget.persistLocally) languageSaved.value++;
    } catch (exception) {
      // Do not leave the UI in a language that could not be saved or synced.
      selectedLanguageCode.value = previousCode;
      appLocale.value = previousLocale;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: AppText(
            exception is ApiException
                ? exception.message
                : 'Could not change language. Please try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: AppText(context.tr('Choose language')),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (saving) const LinearProgressIndicator(),
              for (final language in appLanguages)
                ListTile(
                  // Never translated: each language keeps its own name, and
                  // its English one, so the way back is always readable.
                  title: Text(language.$2),
                  subtitle: Text(
                    language.$3,
                    style: const TextStyle(color: muted),
                  ),
                  selected: language.$1 == selectedCode,
                  trailing: language.$1 == selectedCode
                      ? const Icon(Icons.check, color: brand)
                      : null,
                  enabled: !saving,
                  onTap: () {
                    setState(() => selectedCode = language.$1);
                    _submit();
                  },
                ),
              if (error != null)
                AppText(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
