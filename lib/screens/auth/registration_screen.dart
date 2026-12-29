part of '../../main.dart';

bool _looksLikeEmail(String text) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text.trim());

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key, this.api});
  final WorkerApiService? api;
  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  int step = 0;
  String? gender;
  String? selectedState;
  String? selectedCity;
  List<String> states = [];
  List<String> cities = [];
  bool loadingStates = false;
  bool loadingCities = false;
  bool locating = false;
  List<Map<String, dynamic>> areas = const [];
  bool loadingAreas = false;
  String? area;

  /// Where the pin came from: 'gps' (the phone, or moved by hand) or 'area'.
  String? locationSource;
  double? latitude;
  double? longitude;
  late final workerApi = widget.api ?? WorkerApiService();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final experienceController = TextEditingController();
  final wageController = TextEditingController();
  final aadhaarController = TextEditingController();
  File? aadhaarDoc;
  bool kycNeeded = true;
  bool openingDigilocker = false;
  int travelRadiusKm = 15;
  bool submitting = false;
  String? education;
  final selectedLanguages = <String>{'Hindi'};
  final selectedSkills = <String>{};
  List<String> skills = [];
  Map<String, List<String>> categorySkills = const {};

  /// Skills typed by the karigar: they stay when the category changes.
  final typedSkills = <String>{};
  List<String> categories = [];
  List<String> languages = [];
  String? selectedCategory;
  String? referenceError;
  String? citiesError;
  int cityRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadStates();
    _loadSaved();
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    experienceController.dispose();
    wageController.dispose();
    aadhaarController.dispose();
    super.dispose();
  }

  Future<void> _pickKycDocument() async {
    final picked = await pickAppImage(
      context,
      imageQuality: 90,
      maxWidth: documentPhotoWidth,
    );
    if (picked == null || !mounted) return;
    final file = File(picked.path);
    if (await file.length() > 4 * 1024 * 1024) {
      _showError('Document must be 4 MB or smaller.');
      return;
    }
    if (mounted) setState(() => aadhaarDoc = file);
  }

  Future<void> _loadStates() async {
    setState(() {
      loadingStates = true;
      referenceError = null;
    });
    try {
      final reference = await workerApi.reference();
      if (mounted) {
        setState(() {
          states = reference.states.toSet().toList();
          skills = reference.skills.toSet().toList();
          categories = reference.jobCategories.toSet().toList();
          languages = reference.spokenLanguages.toSet().toList();
          categorySkills = reference.categorySkills;
          _adoptSavedCategory();
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => referenceError = error.message);
    } finally {
      if (mounted) setState(() => loadingStates = false);
    }
  }

  Future<void> _loadCities(String state) async {
    final request = ++cityRequest;
    setState(() {
      selectedState = state;
      selectedCity = null;
      cities = [];
      loadingCities = true;
      citiesError = null;
      latitude = null;
      longitude = null;
      locationSource = null;
      area = null;
      areas = const [];
    });
    try {
      final result = await workerApi.cities(state);
      if (mounted && request == cityRequest) {
        setState(() => cities = result.toSet().toList());
      }
    } on ApiException catch (error) {
      if (mounted && request == cityRequest) {
        setState(() => citiesError = error.message);
      }
    } finally {
      if (mounted && request == cityRequest) {
        setState(() => loadingCities = false);
      }
    }
  }

  /// The picked city's areas. Without them the area can still be typed.
  Future<void> _loadAreas() async {
    final state = selectedState, city = selectedCity;
    if (state == null || city == null) return;
    setState(() {
      areas = const [];
      loadingAreas = true;
    });
    List<Map<String, dynamic>> result = const [];
    try {
      result = await workerApi.areas(state, city);
    } catch (_) {}
    if (!mounted || state != selectedState || city != selectedCity) return;
    setState(() {
      areas = result;
      loadingAreas = false;
    });
  }

  void _chooseCity(String city) {
    if (city == selectedCity) return;
    setState(() {
      // Another city than before: its area and pin are elsewhere. A first
      // pick keeps the pin the phone just gave.
      if (selectedCity != null) {
        latitude = null;
        longitude = null;
        locationSource = null;
      }
      area = null;
      if (!cities.contains(city)) cities = [...cities, city];
      selectedCity = city;
    });
    _loadAreas();
  }

  void _chooseArea(String name) {
    final pin = NearbyAreas(
      areas,
      latitude,
      longitude,
    ).pinFor(name, fromPhone: locationSource == 'gps');
    setState(() {
      area = name;
      if (pin != null) {
        latitude = pin.latitude;
        longitude = pin.longitude;
        locationSource = 'area';
      }
    });
  }

  Future<void> _useCurrentLocation() async {
    if (locating) return;
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showError('Please turn on device location.');
        await Geolocator.openLocationSettings();
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showError('Location permission is required to detect your city.');
        if (permission == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        }
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final places = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (places.isEmpty) throw Exception('Address not found');
      final place = places.first;
      final detectedState = place.administrativeArea?.trim();
      final detectedCity =
          (place.locality?.trim().isNotEmpty == true
                  ? place.locality
                  : place.subAdministrativeArea)
              ?.trim();
      final matchingState = states.cast<String?>().firstWhere(
        (item) => item!.toLowerCase() == detectedState?.toLowerCase(),
        orElse: () => null,
      );
      if (matchingState == null) {
        _showError(
          'Could not match your detected state. Please select it manually.',
        );
        return;
      }
      final allCities = await workerApi.cities(matchingState);
      final matchingCity = allCities.cast<String?>().firstWhere(
        (item) => item!.toLowerCase() == detectedCity?.toLowerCase(),
        orElse: () => null,
      );
      if (!mounted) return;
      setState(() {
        latitude = position.latitude;
        longitude = position.longitude;
        cityRequest++;
        loadingCities = false;
        citiesError = null;
        selectedState = matchingState;
        locationSource = 'gps';
        cities = allCities;
        selectedCity = matchingCity;
        final detectedArea = place.subLocality?.trim() ?? '';
        area = matchingCity == null || detectedArea.isEmpty
            ? null
            : detectedArea;
        areas = const [];
      });
      _loadAreas();
      if (matchingCity == null) {
        _showError('State detected. Please select the nearest city.');
      }
    } catch (_) {
      if (mounted) _showError('Unable to detect location. Please try again.');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: AppText(message)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        onPressed: () {
          if (step > 0) {
            setState(() => step--);
          } else {
            Navigator.maybePop(context);
          }
        },
        icon: const Icon(LucideIcons.arrowLeft),
      ),
      title: const AppText(
        'Set up your profile',
        style: TextStyle(fontSize: 16),
      ),
      actions: [
        Center(
          child: Padding(
            padding: const EdgeInsets.only(right: 18),
            child: AppText(
              '${step + 1}/6',
              style: const TextStyle(
                color: muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    ),
    body: Column(
      children: [
        LinearProgressIndicator(
          value: (step + 1) / 6,
          minHeight: 4,
          backgroundColor: const Color(0xFFF0F1F4),
          color: brand,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: _stepContent(),
          ),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PrimaryButton(
              step == 5 ? 'Finish setup' : 'Continue',
              isLoading: submitting,
              onPressed: () => step < 5 ? _next() : _finish(),
            ),
          ],
        ),
      ),
    ),
  );

  /// Whether the required answers of these steps are given; says what is missing.
  bool _complete(List<int> steps) {
    final missing = <String>[
      if (steps.contains(0)) ...[
        if (nameController.text.trim().isEmpty) 'name',
        if (gender == null) 'Gender',
      ],
      if (steps.contains(1)) ...[
        if (selectedState == null) 'State',
        if (selectedCity == null) 'City / District',
        if ((area ?? '').trim().isEmpty) 'Area / Mohalla',
      ],
      if (steps.contains(2) && selectedLanguages.isEmpty) 'language',
      if (steps.contains(3) && education == null) 'Education',
      if (steps.contains(4) &&
          selectedSkills.isEmpty &&
          selectedCategory == null)
        'skill/category',
    ];
    if (missing.isNotEmpty) {
      _showError(
        context.trArgs('Please select: {fields}.', {
          'fields': missing.map(context.tr).join(', '),
        }),
      );
      return false;
    }
    if (steps.contains(0) && !_looksLikeEmail(emailController.text)) {
      _showError('Enter your email address.');
      return false;
    }
    if (steps.contains(4)) {
      if (selectedSkills.isEmpty) {
        _showError('Choose at least one skill of your work.');
        return false;
      }
      // 0 is an answer (new to the work), an empty box is not.
      if (int.tryParse(experienceController.text) == null) {
        _showError('Enter your experience in years. Enter 0 if you are new.');
        return false;
      }
      if ((num.tryParse(wageController.text) ?? 0) <= 0) {
        _showError('Enter the salary you expect.');
        return false;
      }
    }
    return true;
  }

  Map<String, dynamic> _person() => {
    'name': nameController.text.trim(),
    'email': emailController.text.trim(),
    'gender': gender!.toLowerCase(),
  };

  Map<String, dynamic> _basics() => {
    ..._person(),
    'state': selectedState,
    'city': selectedCity,
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    'area': ?area,
    'location_source': ?locationSource,
    'travel_radius_km': travelRadiusKm,
  };

  /// On to the next step. The name and the location are saved right here, so
  /// they are known even when the rest of the form is never finished.
  Future<void> _next() async {
    if (submitting || !_complete([step])) return;
    if (step <= 1) {
      setState(() => submitting = true);
      try {
        await workerApi.updateProfile(step == 0 ? _person() : _basics());
      } on ApiException catch (error) {
        if (mounted) _showError(error.message);
        return;
      } finally {
        if (mounted) setState(() => submitting = false);
      }
      if (!mounted) return;
    }
    setState(() => step++);
  }

  /// What an earlier, unfinished try saved. Never over something just typed.
  Future<void> _loadSaved() async {
    final Map<String, dynamic> data;
    try {
      data = (await workerApi.profile()).data;
    } on ApiException {
      return;
    }
    if (!mounted) return;
    final name = data['name']?.toString().trim() ?? '';
    final state = data['state']?.toString().trim() ?? '';
    final city = data['city']?.toString().trim() ?? '';
    final savedGender = data['gender']?.toString().toLowerCase();
    final savedSkills = data['skills'];
    final savedLanguages = data['spoken_languages'];
    setState(() {
      if (nameController.text.isEmpty &&
          !WorkerProfileModel.isStandInName(name)) {
        nameController.text = name;
      }
      if (emailController.text.isEmpty) {
        emailController.text = data['email']?.toString().trim() ?? '';
      }
      gender ??= [
        'Male',
        'Female',
        'Other',
      ].where((item) => item.toLowerCase() == savedGender).firstOrNull;
      if (savedSkills is List && selectedSkills.isEmpty) {
        selectedSkills.addAll(savedSkills.map((item) => item.toString()));
        _adoptSavedCategory();
      }
      if (savedLanguages is List && savedLanguages.isNotEmpty) {
        selectedLanguages
          ..clear()
          ..addAll(savedLanguages.map((item) => item.toString()));
      }
      kycNeeded = data['kyc_needed'] != false;
      // Everything but the KYC was saved before: straight to it, or to the
      // work step while a skill or the experience is missing there.
      if (step == 0 &&
          data['kyc_needed'] == true &&
          !WorkerProfileModel(data).detailsUnfinished &&
          gender != null &&
          _looksLikeEmail(emailController.text) &&
          savedLanguages is List &&
          savedLanguages.isNotEmpty) {
        final workMissing =
            selectedSkills.isEmpty ||
            data['experience_years'] == null ||
            data['expected_wage'] == null;
        step = (data['area']?.toString().trim() ?? '').isEmpty
            ? 1
            : data['education'] == null
            ? 3
            : workMissing
            ? 4
            : 5;
      }
      education = data['education']?.toString() ?? education;
      final years = data['experience_years'];
      if (years != null && experienceController.text.isEmpty) {
        experienceController.text = '$years';
      }
      final wage = data['expected_wage'];
      if (wage != null && wageController.text.isEmpty) {
        wageController.text = '$wage';
      }
    });
    if (state.isEmpty || selectedState != null) return;
    await _loadCities(state);
    if (!mounted || selectedState != state || selectedCity != null) return;
    setState(() {
      if (city.isNotEmpty) {
        if (!cities.contains(city)) cities = [...cities, city];
        selectedCity = city;
      }
      final savedArea = data['area']?.toString().trim() ?? '';
      area = savedArea.isEmpty ? null : savedArea;
      latitude = (data['latitude'] as num?)?.toDouble();
      longitude = (data['longitude'] as num?)?.toDouble();
      travelRadiusKm =
          (data['travel_radius_km'] as num?)?.toInt() ?? travelRadiusKm;
    });
    _loadAreas();
  }

  /// A saved category is kept among the skills: show it as the category.
  void _adoptSavedCategory() {
    if (selectedCategory != null) return;
    selectedCategory = selectedSkills.where(categories.contains).firstOrNull;
    selectedSkills.remove(selectedCategory);
  }

  /// The skills to offer: the picked category's, then anything else chosen.
  /// Every skill only when the server sends none by category.
  List<String> get _skillChoices => {
    if (categorySkills.isEmpty) ...skills,
    ...?categorySkills[selectedCategory],
    ...typedSkills,
    ...selectedSkills,
  }.toList();

  void _chooseCategory(String? category) {
    if (category == null || category == selectedCategory) return;
    setState(() {
      final before = categorySkills[selectedCategory] ?? const [];
      final now = categorySkills[category] ?? const [];
      selectedSkills.removeWhere(
        (skill) =>
            skill == category ||
            (before.contains(skill) &&
                !now.contains(skill) &&
                !typedSkills.contains(skill)),
      );
      selectedCategory = category;
    });
  }

  Future<void> _addSkill() async {
    var typed = '';
    final skill = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const AppText('Add other skill'),
        content: TextField(
          autofocus: true,
          maxLength: 50,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (value) => typed = value,
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const AppText('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, typed),
            child: const AppText('Save'),
          ),
        ],
      ),
    );
    final name = skill?.trim() ?? '';
    if (!mounted || name.isEmpty) return;
    setState(() {
      final known = _skillChoices
          .where((item) => item.toLowerCase() == name.toLowerCase())
          .firstOrNull;
      if (known == null) typedSkills.add(name);
      selectedSkills.add(known ?? name);
    });
  }

  Future<void> _saveProfile() => workerApi.updateProfile({
    ..._basics(),
    'spoken_languages': selectedLanguages.toList(),
    'education': education,
    'skills': {?selectedCategory, ...selectedSkills}.toList(),
    'experience_years': int.tryParse(experienceController.text),
    if (num.tryParse(wageController.text) != null)
      'expected_wage': num.parse(wageController.text),
    'wage_type': 'monthly',
    'available': true,
  });

  /// The Aadhaar straight from DigiLocker: verified at once, no photo and no
  /// waiting. The profile is saved first, so a try left halfway loses nothing.
  Future<void> _verifyWithDigilocker() async {
    if (submitting || openingDigilocker || !_complete([0, 1, 2, 3, 4])) return;
    setState(() => openingDigilocker = true);
    try {
      await _saveProfile();
      if (!mounted) return;
      final failure = await runDigilocker(context, workerApi);
      if (!mounted) return;
      failure == null ? _done('Aadhaar verified') : _showError(failure);
    } on ApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => openingDigilocker = false);
    }
  }

  /// The Aadhaar number and its photo end the sign-up, for who does not use
  /// DigiLocker. Only the server lets anyone through without them (KYC off).
  Future<void> _finish() async {
    if (submitting || !_complete([0, 1, 2, 3, 4])) return;
    final aadhaar = aadhaarController.text.replaceAll(RegExp(r'\D'), '');
    final sendKyc = kycNeeded || aadhaar.isNotEmpty || aadhaarDoc != null;
    if (sendKyc && aadhaar.length != 12) {
      _showError(
        'Enter your 12-digit Aadhaar number, or verify with DigiLocker.',
      );
      return;
    }
    if (sendKyc && aadhaarDoc == null) {
      _showError('Upload a photo of your Aadhaar card.');
      return;
    }
    setState(() => submitting = true);
    try {
      await _saveProfile();
      if (sendKyc) {
        await workerApi.submitKyc(aadhaar: aadhaar, aadhaarDoc: aadhaarDoc);
      }
      if (!mounted) return;
      _done(
        sendKyc
            ? 'Profile created. Your Aadhaar is under review.'
            : 'Profile created successfully. You can submit KYC from your profile.',
      );
    } on ApiException catch (error) {
      if (mounted) _showError(error.message);
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  void _done(String message) {
    unawaited(MetaEventsService.instance.registrationCompleted());
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: AppText(message)));
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MainShell()),
      (_) => false,
    );
  }

  List<Widget> _stepContent() {
    final heads = [
      "What's your name?",
      'Where do you want to work?',
      'Which languages do you speak?',
      'How much have you studied?',
      'What work do you do?',
      'Verify your ID',
    ];
    final subs = [
      'Employers will see this on your profile.',
      "We'll show you jobs near this location first.",
      'Employers prefer karigars who speak their language. Choose all that apply.',
      'Some jobs need a minimum education. This helps us match you.',
      'Pick your main category and add your skills — jobs are matched to these.',
      'Verify with DigiLocker, or enter your Aadhaar number and upload its photo. Jobs open right after this.',
    ];
    final out = <Widget>[
      Row(
        children: [
          Expanded(
            child: AppText(
              heads[step],
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -.4,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      AppText(subs[step], style: const TextStyle(color: muted, height: 1.5)),
      const SizedBox(height: 22),
    ];
    if (step == 0) {
      out.addAll([
        const FieldLabel('Full name'),
        TextField(
          controller: nameController,
          decoration: InputDecoration(
            hintText: context.tr('e.g. Rakesh Kumar'),
          ),
        ),
        const SizedBox(height: 16),
        const FieldLabel('Email'),
        TextField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            hintText: context.tr('you@example.com'),
            helperText: context.tr('Get job & application updates by email.'),
          ),
        ),
        const SizedBox(height: 16),
        const FieldLabel('Gender'),
        Wrap(
          spacing: 8,
          children: ['Male', 'Female', 'Other']
              .map(
                (e) => ChoiceChip(
                  label: AppText(e),
                  selected: gender == e,
                  onSelected: (_) => setState(() => gender = e),
                ),
              )
              .toList(),
        ),
      ]);
    }
    if (step == 1) {
      // Distances only from the karigar's own spot: "near" the middle of an
      // area just picked says nothing.
      final own = locationSource == 'gps';
      final nearby = NearbyAreas(
        areas,
        own ? latitude : null,
        own ? longitude : null,
      );
      out.addAll([
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            foregroundColor: brand,
            backgroundColor: context.brandTint,
            side: BorderSide.none,
          ),
          onPressed: locating ? null : _useCurrentLocation,
          icon: const Icon(LucideIcons.locateFixed),
          label: AppText(
            locating ? 'Detecting location...' : 'Use my current location',
          ),
        ),
        const SizedBox(height: 16),
        if (referenceError != null)
          TextButton(
            onPressed: _loadStates,
            child: const AppText('Could not load options. Tap to retry'),
          ),
        const FieldLabel('State'),
        SearchableOptionField(
          title: 'State',
          options: states,
          value: selectedState,
          hint: loadingStates ? 'Loading states...' : 'Select state',
          enabled: !loadingStates && !locating,
          onChanged: (value) {
            if (value != null && value != selectedState) _loadCities(value);
          },
        ),
        const SizedBox(height: 14),
        const FieldLabel('City / District'),
        SearchableOptionField(
          title: 'City / District',
          options: cities,
          value: selectedCity,
          hint: selectedState == null
              ? 'Select state first'
              : loadingCities
              ? 'Loading cities...'
              : 'Select city',
          enabled: selectedState != null && !loadingCities && !locating,
          allowCustom: true,
          onChanged: (value) => _chooseCity(value!),
        ),
        if (citiesError != null)
          TextButton(
            onPressed: () => _loadCities(selectedState!),
            child: const AppText('Could not load cities. Tap to retry'),
          ),
        const SizedBox(height: 14),
        const FieldLabel('Area / Mohalla'),
        SearchableOptionField(
          title: 'Area / Mohalla',
          options: nearby.names,
          notes: nearby.notes,
          value: area,
          hint: selectedCity == null
              ? 'Select city first'
              : loadingAreas
              ? 'Loading areas...'
              : 'Select area',
          enabled: selectedCity != null && !loadingAreas && !locating,
          allowCustom: true,
          onChanged: (value) => _chooseArea(value!),
        ),
        if (nearby.closest.isNotEmpty) ...[
          const SizedBox(height: 10),
          const AppText(
            'Areas near you',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in nearby.closest)
                ChoiceChip(
                  label: Text('$name · ${nearby.notes[name]}'),
                  selected: name == area,
                  onSelected: (_) => _chooseArea(name),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        const FieldLabel('Pin your exact location'),
        MapBox(
          onTap: locating ? null : _useCurrentLocation,
          latitude: latitude,
          longitude: longitude,
          address: [
            area,
            selectedCity,
            selectedState,
          ].whereType<String>().join(', '),
          onLocationChanged: (position) => setState(() {
            latitude = position.latitude;
            longitude = position.longitude;
            locationSource = 'gps';
          }),
          label: latitude == null
              ? 'Tap map or use current location'
              : '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}',
        ),
        const SizedBox(height: 14),
        const FieldLabel('How far can you travel?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children:
              [(5, 'Within 5 km'), (15, 'Within 15 km'), (100, 'Anywhere')]
                  .map(
                    (item) => ChoiceChip(
                      label: AppText(item.$2),
                      selected: travelRadiusKm == item.$1,
                      onSelected: (_) =>
                          setState(() => travelRadiusKm = item.$1),
                    ),
                  )
                  .toList(),
        ),
      ]);
    }
    if (step == 2) {
      out.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: languages
              .map(
                (e) => FilterChip(
                  label: AppText(e),
                  selected: selectedLanguages.contains(e),
                  onSelected: (v) => setState(
                    () => v
                        ? selectedLanguages.add(e)
                        : selectedLanguages.remove(e),
                  ),
                ),
              )
              .toList(),
        ),
      );
    }
    if (step == 3) {
      out.addAll(
        [
          'Below 10th',
          '10th Pass',
          '12th Pass',
          'ITI / Diploma',
          'Graduate',
          'Post Graduate',
        ].map((e) {
          final active = education == e;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setState(() => education = e),
              child: Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: active
                      ? (context.isDark
                            ? const Color(0xFF30221D)
                            : const Color(0xFFFFF3EE))
                      : context.surfaceColor,
                  border: Border.all(
                    color: active ? brand : context.borderColor,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? brand : context.borderColor,
                          width: 2,
                        ),
                      ),
                      child: active
                          ? const DecoratedBox(
                              decoration: BoxDecoration(
                                color: brand,
                                shape: BoxShape.circle,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    AppText(
                      e,
                      style: TextStyle(
                        color: active
                            ? (context.isDark
                                  ? const Color(0xFFFF8A62)
                                  : const Color(0xFFC93A06))
                            : context.foregroundColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      );
    }
    if (step == 4) {
      out.addAll([
        if (loadingStates) const LinearProgressIndicator(),
        if (referenceError != null || (!loadingStates && skills.isEmpty))
          TextButton(
            onPressed: _loadStates,
            child: const AppText('Reload skills and categories'),
          ),
        const FieldLabel('Main job category'),
        SearchableOptionField(
          title: 'Main job category',
          options: categories,
          value: selectedCategory,
          hint: 'Select category',
          enabled: !loadingStates,
          onChanged: _chooseCategory,
        ),
        const SizedBox(height: 14),
        const FieldLabel('Your skills'),
        if (selectedCategory == null && categorySkills.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: AppText(
              'Choose your category first: its skills show here.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final skill in _skillChoices)
              FilterChip(
                label: AppText(skill),
                selected: selectedSkills.contains(skill),
                onSelected: (on) => setState(
                  () => on
                      ? selectedSkills.add(skill)
                      : selectedSkills.remove(skill),
                ),
              ),
            ActionChip(
              avatar: const Icon(LucideIcons.plus, size: 16),
              label: const AppText('Add other skill'),
              onPressed: _addSkill,
            ),
          ],
        ),
        const SizedBox(height: 6),
        const AppText(
          'Tap to select. You can add more later in your profile.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldLabel('Experience'),
                  TextField(
                    controller: experienceController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    decoration: InputDecoration(
                      suffixText: context.tr('years'),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FieldLabel('Expected salary per month'),
                  TextField(
                    controller: wageController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      prefixText: '₹ ',
                      hintText: '18000',
                      suffixText: context.tr('/month'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const AppText(
          'New to this work? Enter 0.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      ]);
    }
    if (step == 5) {
      out.addAll([
        PrimaryButton(
          'Verify with DigiLocker',
          isLoading: openingDigilocker,
          onPressed: _verifyWithDigilocker,
        ),
        const SizedBox(height: 8),
        const AppText(
          digilockerAtOnce,
          style: TextStyle(color: muted, fontSize: 12),
        ),
        const SizedBox(height: 18),
        const AppText(
          'Or enter Aadhaar number instead',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        const FieldLabel('Aadhaar number'),
        TextField(
          controller: aadhaarController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(12),
          ],
          decoration: InputDecoration(hintText: context.tr('1234 5678 9012')),
        ),
        const SizedBox(height: 12),
        UploadTile(
          aadhaarDoc == null
              ? 'Upload Aadhaar photo\nJPG / PNG · max 4MB'
              : aadhaarDoc!.path.split(Platform.pathSeparator).last,
          LucideIcons.upload,
          dashed: true,
          onTap: _pickKycDocument,
        ),
        const SizedBox(height: 10),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.shield, color: Color(0xFF047857), size: 17),
            SizedBox(width: 6),
            Expanded(
              child: AppText(
                'Documents are encrypted and used only for verification.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
          ],
        ),
      ]);
    }
    return out;
  }
}
