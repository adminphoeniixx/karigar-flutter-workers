import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:io';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'controllers/auth_controller.dart';
import 'firebase_options.dart';
import 'models/api_models.dart';
import 'services/api_client.dart';
import 'services/meta_events_service.dart';
import 'services/auth_service.dart';
import 'services/push_notification_service.dart';
import 'services/worker_api_service.dart';
import 'services/feed_location_service.dart';
import 'services/app_launch_service.dart';
import 'services/app_version.dart';
import 'widgets/formatted_text.dart';
import 'widgets/mobile_number_formatter.dart';

part 'models/job.dart';
part 'widgets/app_language_button.dart';
part 'widgets/localized_text.dart';
part 'widgets/image_source_picker.dart';
part 'widgets/profile_options_picker.dart';
part 'l10n/translations.dart';
part 'l10n/extra_translations.dart';
part 'screens/splash_screen.dart';
part 'screens/auth/onboarding_screen.dart';
part 'screens/auth/login_screen.dart';
part 'screens/auth/registration_screen.dart';
part 'screens/main_shell.dart';
part 'screens/home_screen.dart';
part 'screens/jobs/jobs_screen.dart';
part 'screens/jobs/job_detail_screen.dart';
part 'screens/applications_screen.dart';
part 'screens/notifications_screen.dart';
part 'screens/profile/profile_screen.dart';
part 'screens/profile/edit_profile_screen.dart';
part 'screens/profile/kyc_screen.dart';
part 'screens/profile/digilocker_webview_screen.dart';
part 'screens/jobs/saved_screen.dart';
part 'screens/profile/reviews_screen.dart';
part 'screens/profile/settings_screen.dart';
part 'screens/profile/resume_screen.dart';
part 'screens/profile/resume_builder_screen.dart';
part 'screens/profile/sessions_screen.dart';
part 'screens/conversations_screen.dart';
part 'widgets/common_widgets.dart';
part 'widgets/searchable_option_sheet.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // This worker app is designed for a phone portrait layout. Lock it before
  // rendering so rotating the device never switches the UI to landscape.
  unawaited(
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
  );
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const KarigarApp(onInitialize: _initializeApp));
}

Future<void> _initializeApp() async {
  final preferences = await SharedPreferences.getInstance();
  // Hindi is the default until a worker chooses a different app language.
  var savedLanguage = preferences.getString('app_locale') ?? 'hi';
  // A language taken out of the picker (Kannada) falls back to Hindi.
  if (!appLanguages.any((language) => language.$1 == savedLanguage)) {
    savedLanguage = 'hi';
  }
  selectedLanguageCode.value = savedLanguage;
  ApiClient.instance.language = () => selectedLanguageCode.value;
  // The theme used to live only on the server and was applied only when
  // Settings opened, so every app start came up light.
  if (preferences.getString(appThemeKey) == 'dark') {
    appThemeMode.value = ThemeMode.dark;
  }
  appLocale.value = _localeForLanguage(savedLanguage);
  await ApiClient.instance.initialize();
  unawaited(syncAppLocaleToServer());
  unawaited(MetaEventsService.instance.initialize());
  // The splash waits for these, so they run side by side and each one has a
  // time limit: a slow server or a stuck Firebase never keeps a worker out.
  final launch = AppLaunchService();
  await Future.wait([
    _quietly('maintenance', () async {
      final maintenance = await launch.maintenance();
      if (maintenance['maintenance'] == true) {
        AppAvailability.maintenance.value = maintenance;
      }
    }),
    _quietly('update', () async {
      final update = await launch.update();
      if (update['update_available'] == true) {
        AppLaunchState.update.value = update;
      }
    }),
    _quietly('firebase', () async {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await PushNotificationService.instance.initialize();
    }),
  ]);
}

/// Runs one start-up step for at most [startupStepLimit]; a failure is logged
/// and the app carries on.
Future<void> _quietly(String step, Future<void> Function() action) async {
  try {
    await action().timeout(startupStepLimit);
  } catch (error) {
    debugPrint('[APP LAUNCH] $step: $error');
  }
}

const startupStepLimit = Duration(seconds: 8);

/// Where Update goes. Admin → Settings → Mobile apps may leave the store link
/// empty (live does), and Update then did nothing; on Android it falls back
/// to the app's Play Store page.
Uri? appStoreUri(String? storeUrl) {
  final url = Uri.tryParse(storeUrl?.trim() ?? '');
  if (url != null && url.hasScheme) return url;
  if (Platform.isAndroid) {
    return Uri.parse(
      'https://play.google.com/store/apps/details?id=com.superkarigar.workerapp',
    );
  }
  return null;
}

/// The largest phone text size the app follows.
const maxTextScale = 1.25;

// Warm "Paper & Ink" palette shared with the approved worker-app HTML.
const brand = Color(0xFFBF3A16);
const bg = Color(0xFFF4EFE7);
const card = Color(0xFFFBF8F3);
const line = Color(0xFFE3DBD0);
const ink = Color(0xFF1E1712);
const muted = Color(0xFF6B5F55);
final appThemeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
const appThemeKey = 'app_theme';

/// Keeps the chosen theme on the phone too, for the next app start.
Future<void> rememberAppTheme(ThemeMode mode) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString(
    appThemeKey,
    mode == ThemeMode.dark ? 'dark' : 'light',
  );
}

final appLocale = ValueNotifier<Locale>(const Locale('hi'));
final selectedLanguageCode = ValueNotifier<String>('hi');
final profileAvatarUrl = ValueNotifier<String?>(null);

/// Bumped once a new language is saved on the server, so the tabs fetch
/// their server text (alerts, statuses) again in that language.
final languageSaved = ValueNotifier<int>(0);
// MaterialApp can rebuild while a new locale is applied. Keep this launch-only
// flag outside that subtree so choosing a language never opens a second dialog.
bool _hasShownStartupLanguagePrompt = false;
const _languagePromptSeenKey = 'language_prompt_seen';

/// Hinglish: Hindi for Material's own strings (dates, pickers), but a locale
/// of its own (Latin script), so switching Hindi ↔ Hinglish changes the
/// locale and every `const AppText` rebuilds. With plain `hi` for both, the
/// cached tabs kept their Devanagari titles in Hinglish (QA 4 Dec 2026).
const _hinglishLocale = Locale.fromSubtags(
  languageCode: 'hi',
  scriptCode: 'Latn',
);

/// Material's own strings (date picker, chip tooltips) in Latin script for
/// Hinglish: Indian English instead of Hindi's Devanagari (QA 7 Dec 2026).
class _HinglishMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _HinglishMaterialDelegate();
  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'hi' && locale.scriptCode == 'Latn';
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      GlobalMaterialLocalizations.delegate.load(const Locale('en', 'IN'));
  @override
  bool shouldReload(_HinglishMaterialDelegate old) => false;
}

Locale _localeForLanguage(String code) =>
    code == 'hinglish' ? _hinglishLocale : Locale(code);

const _translations = <String, Map<String, String>>{
  'hi': {
    "Welcome back 👋": "वापसी पर स्वागत है 👋",
    "Available for work": "काम के लिए उपलब्ध",
    "Employers can discover you": "नियोक्ता आपको खोज सकते हैं",
    "You're hidden from employers": "आप नियोक्ताओं से छिपे हैं",
    "Available Jobs": "उपलब्ध नौकरियां",
    "KYC Status": "KYC स्थिति",
    "Applications": "आवेदन",
    "Profile complete": "प्रोफ़ाइल पूर्ण",
    "Add skills & KYC to get more jobs":
        "अधिक नौकरियों के लिए कौशल और KYC जोड़ें",
    "Complete": "पूरा करें",
    "LATEST JOBS NEAR YOU": "आपके पास नई नौकरियां",
    "See all →": "सभी देखें →",
    "No jobs available near you yet": "अभी आपके पास कोई नौकरी उपलब्ध नहीं है",
    "New matching jobs will appear here.": "नई उपयुक्त नौकरियां यहां दिखेंगी।",
    'Home': 'होम',
    'Jobs': 'नौकरियां',
    'Applied': 'आवेदन',
    'Alerts': 'सूचनाएं',
    'Profile': 'प्रोफ़ाइल',
    'Settings': 'सेटिंग्स',
    'Preferences': 'प्राथमिकताएं',
    'Language': 'भाषा',
    'Dark theme': 'डार्क थीम',
    'Job alerts': 'नौकरी सूचनाएं',
    'Account & security': 'खाता और सुरक्षा',
    'Login & security': 'लॉगिन और सुरक्षा',
    'Terms & Privacy': 'नियम और गोपनीयता',
    'Help & Support': 'सहायता',
    'Delete account': 'खाता हटाएं',
    'Log out': 'लॉग आउट',
    'Choose language': 'भाषा चुनें',
    'Pick your preferred app language.': 'ऐप की भाषा चुनें।',
  },
  'ta': {
    "Welcome back 👋": "மீண்டும் வரவேற்கிறோம் 👋",
    "Available for work": "வேலைக்குத் தயார்",
    "Employers can discover you": "முதலாளிகள் உங்களைக் கண்டறியலாம்",
    "You're hidden from employers": "முதலாளிகளுக்கு உங்கள் விவரம் தெரியாது",
    "Available Jobs": "கிடைக்கும் வேலைகள்",
    "KYC Status": "KYC நிலை",
    "Applications": "விண்ணப்பங்கள்",
    "Profile complete": "சுயவிவரம் நிறைவு",
    "Add skills & KYC to get more jobs":
        "மேலும் வேலைகளுக்குத் திறன்கள் மற்றும் KYC சேர்க்கவும்",
    "Complete": "நிறைவு செய்",
    "LATEST JOBS NEAR YOU": "அருகிலுள்ள புதிய வேலைகள்",
    "See all →": "அனைத்தையும் காண்க →",
    "No jobs available near you yet": "அருகில் இன்னும் வேலைகள் இல்லை",
    "New matching jobs will appear here.":
        "பொருத்தமான புதிய வேலைகள் இங்கே தோன்றும்.",
    'Home': 'முகப்பு',
    'Jobs': 'வேலைகள்',
    'Applied': 'விண்ணப்பங்கள்',
    'Alerts': 'அறிவிப்புகள்',
    'Profile': 'சுயவிவரம்',
    'Settings': 'அமைப்புகள்',
    'Preferences': 'விருப்பங்கள்',
    'Language': 'மொழி',
    'Dark theme': 'இருண்ட தோற்றம்',
    'Job alerts': 'வேலை அறிவிப்புகள்',
    'Account & security': 'கணக்கு மற்றும் பாதுகாப்பு',
    'Login & security': 'உள்நுழைவு மற்றும் பாதுகாப்பு',
    'Terms & Privacy': 'விதிமுறைகள் மற்றும் தனியுரிமை',
    'Help & Support': 'உதவி',
    'Delete account': 'கணக்கை நீக்கு',
    'Log out': 'வெளியேறு',
    'Choose language': 'மொழியைத் தேர்ந்தெடுக்கவும்',
    'Pick your preferred app language.':
        'உங்களுக்கு விருப்பமான மொழியைத் தேர்ந்தெடுக்கவும்.',
  },
  'te': {
    "Welcome back 👋": "మళ్లీ స్వాగతం 👋",
    "Available for work": "పని చేయడానికి సిద్ధం",
    "Employers can discover you": "యజమానులు మిమ్మల్ని కనుగొనగలరు",
    "You're hidden from employers": "మీ వివరాలు యజమానులకు కనిపించవు",
    "Available Jobs": "అందుబాటులో ఉన్న ఉద్యోగాలు",
    "KYC Status": "KYC స్థితి",
    "Applications": "దరఖాస్తులు",
    "Profile complete": "ప్రొఫైల్ పూర్తి",
    "Add skills & KYC to get more jobs":
        "మరిన్ని ఉద్యోగాల కోసం నైపుణ్యాలు మరియు KYC జోడించండి",
    "Complete": "పూర్తి చేయండి",
    "LATEST JOBS NEAR YOU": "మీ సమీపంలోని కొత్త ఉద్యోగాలు",
    "See all →": "అన్నీ చూడండి →",
    "No jobs available near you yet": "మీ సమీపంలో ఇంకా ఉద్యోగాలు లేవు",
    "New matching jobs will appear here.":
        "కొత్త అనుకూల ఉద్యోగాలు ఇక్కడ కనిపిస్తాయి.",
    'Home': 'హోమ్',
    'Jobs': 'ఉద్యోగాలు',
    'Applied': 'దరఖాస్తులు',
    'Alerts': 'నోటిఫికేషన్లు',
    'Profile': 'ప్రొఫైల్',
    'Settings': 'సెట్టింగ్‌లు',
    'Preferences': 'ప్రాధాన్యతలు',
    'Language': 'భాష',
    'Dark theme': 'డార్క్ థీమ్',
    'Job alerts': 'ఉద్యోగ నోటిఫికేషన్లు',
    'Account & security': 'ఖాతా మరియు భద్రత',
    'Login & security': 'లాగిన్ మరియు భద్రత',
    'Terms & Privacy': 'నిబంధనలు మరియు గోప్యత',
    'Help & Support': 'సహాయం',
    'Delete account': 'ఖాతాను తొలగించండి',
    'Log out': 'లాగ్ అవుట్',
    'Choose language': 'భాషను ఎంచుకోండి',
    'Pick your preferred app language.': 'మీకు నచ్చిన యాప్ భాషను ఎంచుకోండి.',
  },
  'bn': {
    "Welcome back 👋": "আবার স্বাগতম 👋",
    "Available for work": "কাজের জন্য উপলব্ধ",
    "Employers can discover you": "নিয়োগকর্তারা আপনাকে খুঁজে পাবেন",
    "You're hidden from employers": "নিয়োগকর্তারা আপনাকে দেখতে পাবেন না",
    "Available Jobs": "উপলব্ধ চাকরি",
    "KYC Status": "KYC অবস্থা",
    "Applications": "আবেদন",
    "Profile complete": "প্রোফাইল সম্পূর্ণ",
    "Add skills & KYC to get more jobs":
        "আরও চাকরির জন্য দক্ষতা ও KYC যোগ করুন",
    "Complete": "সম্পূর্ণ করুন",
    "LATEST JOBS NEAR YOU": "আপনার কাছের নতুন চাকরি",
    "See all →": "সব দেখুন →",
    "No jobs available near you yet": "এখনও আপনার কাছে চাকরি নেই",
    "New matching jobs will appear here.": "নতুন উপযুক্ত চাকরি এখানে দেখাবে।",
    'Home': 'হোম',
    'Jobs': 'চাকরি',
    'Applied': 'আবেদন',
    'Alerts': 'বিজ্ঞপ্তি',
    'Profile': 'প্রোফাইল',
    'Settings': 'সেটিংস',
    'Preferences': 'পছন্দসমূহ',
    'Language': 'ভাষা',
    'Dark theme': 'ডার্ক থিম',
    'Job alerts': 'চাকরির বিজ্ঞপ্তি',
    'Account & security': 'অ্যাকাউন্ট ও নিরাপত্তা',
    'Login & security': 'লগইন ও নিরাপত্তা',
    'Terms & Privacy': 'শর্তাবলী ও গোপনীয়তা',
    'Help & Support': 'সহায়তা',
    'Delete account': 'অ্যাকাউন্ট মুছুন',
    'Log out': 'লগ আউট',
    'Choose language': 'ভাষা বেছে নিন',
    'Pick your preferred app language.': 'আপনার পছন্দের অ্যাপ ভাষা বেছে নিন।',
  },
  'mr': {
    "Welcome back 👋": "पुन्हा स्वागत आहे 👋",
    "Available for work": "कामासाठी उपलब्ध",
    "Employers can discover you": "नियोक्ते तुम्हाला शोधू शकतात",
    "You're hidden from employers": "तुम्ही नियोक्त्यांना दिसत नाही",
    "Available Jobs": "उपलब्ध नोकऱ्या",
    "KYC Status": "KYC स्थिती",
    "Applications": "अर्ज",
    "Profile complete": "प्रोफाइल पूर्ण",
    "Add skills & KYC to get more jobs":
        "अधिक नोकऱ्यांसाठी कौशल्ये आणि KYC जोडा",
    "Complete": "पूर्ण करा",
    "LATEST JOBS NEAR YOU": "तुमच्या जवळील नवीन नोकऱ्या",
    "See all →": "सर्व पहा →",
    "No jobs available near you yet": "सध्या जवळ नोकऱ्या उपलब्ध नाहीत",
    "New matching jobs will appear here.": "नवीन योग्य नोकऱ्या येथे दिसतील.",
    'Home': 'मुख्यपृष्ठ',
    'Jobs': 'नोकऱ्या',
    'Applied': 'अर्ज',
    'Alerts': 'सूचना',
    'Profile': 'प्रोफाइल',
    'Settings': 'सेटिंग्ज',
    'Preferences': 'प्राधान्ये',
    'Language': 'भाषा',
    'Dark theme': 'डार्क थीम',
    'Job alerts': 'नोकरी सूचना',
    'Account & security': 'खाते आणि सुरक्षा',
    'Login & security': 'लॉगिन आणि सुरक्षा',
    'Terms & Privacy': 'अटी आणि गोपनीयता',
    'Help & Support': 'मदत',
    'Delete account': 'खाते हटवा',
    'Log out': 'लॉग आउट',
    'Choose language': 'भाषा निवडा',
    'Pick your preferred app language.': 'तुमची पसंतीची ॲप भाषा निवडा.',
  },
};

extension AppTranslations on BuildContext {
  String trArgs(String key, Map<String, String> arguments) {
    var translated = tr(key);
    for (final entry in arguments.entries) {
      translated = translated.replaceAll('{${entry.key}}', entry.value);
    }
    return translated;
  }

  String tr(String english) {
    final materialLanguage = Localizations.localeOf(this).languageCode;
    return translateAppText(
      english,
      selectedLanguageCode.value == 'hinglish' ? 'hinglish' : materialLanguage,
    );
  }
}

extension AppThemeColors on BuildContext {
  Color get surfaceColor => Theme.of(this).colorScheme.surface;
  Color get foregroundColor => Theme.of(this).colorScheme.onSurface;
  Color get borderColor => Theme.of(this).dividerColor;
  Color get fieldColor => Theme.of(this).inputDecorationTheme.fillColor!;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get brandTint =>
      isDark ? const Color(0xFF3A2119) : const Color(0xFFFDF3EE);
  Color get amberTint =>
      isDark ? const Color(0xFF332719) : const Color(0xFFFDF3E3);
  Color get greenTint =>
      isDark ? const Color(0xFF1D2C1B) : const Color(0xFFEEF4EC);
  Color get subduedColor =>
      isDark ? const Color(0xFF2B251F) : const Color(0xFFECE5DA);

  /// [brand] as text or an icon: lightened in dark mode, where the deep
  /// orange is hard to read on the dark surface.
  Color get brandText => isDark ? const Color(0xFFFFB39A) : brand;

  /// The border that goes with [brandTint].
  Color get brandTintBorder =>
      isDark ? const Color(0xFF68402F) : const Color(0xFFF4C3AD);

  /// Secondary text that stays readable in dark mode ([muted] is light-only).
  Color get mutedText => Theme.of(this).colorScheme.onSurfaceVariant;
}

class KarigarApp extends StatelessWidget {
  const KarigarApp({super.key, this.initialization, this.onInitialize});

  final Future<void>? initialization;
  final Future<void> Function()? onInitialize;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: selectedLanguageCode,
    builder: (context, _, _) => ValueListenableBuilder<Locale>(
      valueListenable: appLocale,
      builder: (context, locale, _) => ValueListenableBuilder<ThemeMode>(
        valueListenable: appThemeMode,
        builder: (context, mode, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Super Karigar',
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: mode,
          locale: locale,
          supportedLocales: const [
            Locale('en'),
            Locale('hi'),
            _hinglishLocale,
            Locale('ta'),
            Locale('te'),
            Locale('bn'),
            Locale('mr'),
            Locale('kn'),
          ],
          localizationsDelegates: const [
            _HinglishMaterialDelegate(),
            ...GlobalMaterialLocalizations.delegates,
          ],
          // Follow the phone's text size (many karigars need larger text),
          // up to a size the layouts still fit.
          // The app draws edge to edge, and screens that set their own list
          // padding put their last button (Save Profile, Log out, Submit
          // Application) under the phone's navigation bar. Keep every
          // screen and sheet above it.
          builder: (context, child) => ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: SafeArea(
              top: false,
              left: false,
              right: false,
              child: MediaQuery.withClampedTextScaling(
                minScaleFactor: 1,
                maxScaleFactor: maxTextScale,
                child: child!,
              ),
            ),
          ),
          home: initialization != null || onInitialize == null
              ? AuthGate(
                  initialization: initialization,
                  onInitialize: onInitialize,
                )
              : AppLaunchGate(child: AuthGate(onInitialize: onInitialize)),
        ),
      ),
    ),
  );

  ThemeData _theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF211B17) : card;
    final canvas = dark ? const Color(0xFF17120F) : bg;
    final border = dark ? const Color(0xFF443A32) : line;
    final foreground = dark ? const Color(0xFFF7F0E8) : ink;
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: brightness,
      primary: brand,
      surface: surface,
      onSurface: foreground,
      onPrimary: Colors.white,
      surfaceContainerHighest: dark
          ? const Color(0xFF2B251F)
          : const Color(0xFFECE5DA),
      outline: border,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Outfit',
      scaffoldBackgroundColor: canvas,
      colorScheme: scheme,
      dividerColor: border,
      cardColor: surface,
      canvasColor: surface,
      textTheme: TextTheme(
        displaySmall: TextStyle(
          color: foreground,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        headlineSmall: TextStyle(
          color: foreground,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: TextStyle(
          color: foreground,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          color: foreground,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(color: foreground, fontSize: 16),
        bodyMedium: TextStyle(color: foreground, fontSize: 14),
        bodySmall: TextStyle(color: foreground, fontSize: 12),
        labelLarge: TextStyle(
          color: foreground,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Outfit',
          color: foreground,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
        shape: Border(bottom: BorderSide(color: border)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        hintStyle: TextStyle(
          color: dark ? const Color(0xFFA99B90) : const Color(0xFF8A7C70),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: brand, width: 1.5),
        ),
        // Fainter than a field that can be used, not darker.
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border.withValues(alpha: .6)),
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 2,
        shadowColor: const Color(0x1F1E1712),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border),
        ),
        surfaceTintColor: Colors.transparent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          // A textStyle without the family fell back to Roboto.
          textStyle: const TextStyle(
            fontFamily: 'Outfit',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          // A textStyle without the family fell back to Roboto.
          textStyle: const TextStyle(
            fontFamily: 'Outfit',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          side: BorderSide(color: border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: dark
            ? const Color(0xFF3A2119)
            : const Color(0xFFFDF3EE),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.selected) ? brand : foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class AppLaunchGate extends StatefulWidget {
  const AppLaunchGate({super.key, required this.child});
  final Widget child;
  @override
  State<AppLaunchGate> createState() => _AppLaunchGateState();
}

class _AppLaunchGateState extends State<AppLaunchGate> {
  Timer? _poller;
  @override
  void initState() {
    super.initState();
    _poller = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _pollMaintenance(),
    );
  }

  Future<void> _pollMaintenance() async {
    if (AppAvailability.maintenance.value == null) return;
    try {
      final value = await AppLaunchService().maintenance();
      if (mounted) {
        AppAvailability.maintenance.value = value['maintenance'] == true
            ? value
            : null;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: AppAvailability.maintenance,
        builder: (context, maintenance, _) {
          if (maintenance?['maintenance'] == true) {
            return _MaintenancePage(
              data: maintenance!,
              onRetry: _pollMaintenance,
            );
          }
          return _UpdateGate(child: widget.child);
        },
      );
}

class _MaintenancePage extends StatelessWidget {
  const _MaintenancePage({required this.data, required this.onRetry});
  final Map<String, dynamic> data;
  final Future<void> Function() onRetry;
  @override
  Widget build(BuildContext context) {
    final until = DateTime.tryParse(data['until']?.toString() ?? '')?.toLocal();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(
                    Icons.construction_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 46,
                  ),
                ),
                const SizedBox(height: 26),
                AppText(
                  'We’ll be back soon',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                AppText(
                  data['message']?.toString() ??
                      'We are improving Super Karigar. Back soon.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                if (until != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    context.trArgs('Expected back by {date}', {
                      'date': MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(until),
                    }),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 26),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const AppText('Check again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateGate extends StatefulWidget {
  const _UpdateGate({required this.child});
  final Widget child;
  @override
  State<_UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<_UpdateGate> {
  bool dismissed = false;
  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<Map<String, dynamic>?>(
    valueListenable: AppLaunchState.update,
    builder: (context, update, _) {
      if (update == null || dismissed) return widget.child;
      final force = update['force_update'] == true;
      if (!force) {
        return _OptionalWorkerUpdateDialog(
          message:
              update['message']?.toString() ??
              'Update Super Karigar for the latest improvements.',
          storeUrl: update['store_url']?.toString(),
          child: widget.child,
        );
      }
      return Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.download,
                          size: 45,
                          color: brand,
                        ),
                        const SizedBox(height: 14),
                        const AppText(
                          'New version available',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        AppText(
                          update['message']?.toString() ??
                              'Update Super Karigar for the latest improvements.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: () async {
                            final url = appStoreUri(
                              update['store_url']?.toString(),
                            );
                            if (url != null) {
                              await launchUrl(
                                url,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          child: const AppText('Update'),
                        ),
                        if (!force)
                          TextButton(
                            onPressed: () => setState(() => dismissed = true),
                            child: const AppText('Not now'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _OptionalWorkerUpdateDialog extends StatefulWidget {
  const _OptionalWorkerUpdateDialog({
    required this.child,
    required this.message,
    this.storeUrl,
  });
  final Widget child;
  final String message;
  final String? storeUrl;
  @override
  State<_OptionalWorkerUpdateDialog> createState() =>
      _OptionalWorkerUpdateDialogState();
}

class _OptionalWorkerUpdateDialogState
    extends State<_OptionalWorkerUpdateDialog> {
  bool shown = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (shown) return;
    shown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('New version available'),
            content: Text(widget.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const AppText('Later'),
              ),
              FilledButton(
                onPressed: () async {
                  final url = appStoreUri(widget.storeUrl);
                  if (url != null) {
                    await launchUrl(url, mode: LaunchMode.externalApplication);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const AppText('Update'),
              ),
            ],
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, this.initialization, this.onInitialize});

  final Future<void>? initialization;
  final Future<void> Function()? onInitialize;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<bool> _session = _initialize();
  bool _languagePromptShown = false;
  bool _checkingLanguagePrompt = false;

  Future<void> _showLanguagePrompt() async {
    if (_languagePromptShown ||
        _checkingLanguagePrompt ||
        _hasShownStartupLanguagePrompt) {
      return;
    }
    _checkingLanguagePrompt = true;
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    if (preferences.getBool(_languagePromptSeenKey) == true) {
      _hasShownStartupLanguagePrompt = true;
      _checkingLanguagePrompt = false;
      return;
    }
    _languagePromptShown = true;
    _hasShownStartupLanguagePrompt = true;
    _checkingLanguagePrompt = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => const _LanguageDialog(persistLocally: true),
      ).whenComplete(() => preferences.setBool(_languagePromptSeenKey, true));
    });
  }

  Future<bool> _initialize() async {
    final results = await Future.wait<dynamic>([
      _restoreSession(),
      Future<void>.delayed(const Duration(milliseconds: 1400)),
    ]);
    return results.first as bool;
  }

  // Signed in, but the sign-up form was closed halfway: it opens again.
  bool _signUpUnfinished = false;

  Future<bool> _restoreSession() async {
    // The first frame always renders AppSplash before platform initialization.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return false;
    await widget.initialization;
    await widget.onInitialize?.call();
    if (!ApiClient.instance.isAuthenticated) return false;
    try {
      final user = await AuthService().me();
      if (!user.isWorker) {
        await ApiClient.instance.setToken(null);
        return false;
      }
      try {
        _signUpUnfinished =
            (await WorkerApiService().profile()).signUpUnfinished;
      } on ApiException {
        // Without an answer the app opens as usual; the next start asks again.
      }
      return true;
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        await ApiClient.instance.setToken(null);
        return false;
      }
      // Keep an existing session during temporary connectivity/server failures.
      return true;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _session,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AppSplash();
      }
      unawaited(_showLanguagePrompt());
      if (snapshot.data != true) return const OnboardingPage();
      return _signUpUnfinished ? const RegistrationPage() : const MainShell();
    },
  );
}
