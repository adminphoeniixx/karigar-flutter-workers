part of '../../main.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key, this.api});
  final WorkerApiService? api;
  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final service = widget.api ?? WorkerApiService();
  List<String> educationOptions = [
    'Below 10th',
    '10th Pass',
    '12th Pass',
    'ITI / Diploma',
    'Graduate',
    'Post Graduate',
  ];

  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final experience = TextEditingController();
  final bio = TextEditingController();
  final wage = TextEditingController();
  final upi = TextEditingController();
  final address = TextEditingController();
  final area = TextEditingController();
  List<String> skillOptions = [], languageOptions = [];
  String? loadError;
  List<String> skills = [], languages = [], states = [], cities = [];
  Map<String, List<String>> categorySkills = const {};
  List<Map<String, dynamic>> areas = const [];
  bool loadingAreas = false;
  String? education, state, city;
  bool available = true, loading = true, saving = false;
  bool uploadingAvatar = false;
  bool locating = false;
  bool loadingCities = false;
  int cityRequest = 0;
  String? avatarUrl;
  double? latitude, longitude;
  String? locationSource;
  int travelRadiusKm = 15;

  // QA 7 Dec 2026: how the karigar wants to be paid, and what employers'
  // Karigar Database filters ask about. All optional.
  String wageType = 'monthly';
  DateTime? birthDate;
  String? englishLevel;
  bool _birthDateCleared = false, _englishCleared = false;
  final certificate = TextEditingController();
  final Set<String> resources = {};
  final Set<String> shiftPreferences = {};
  static const wageTypes = {
    'monthly': 'Monthly salary',
    'daily': 'Daily wage (Dihadi)',
    'piece': 'Per-piece rate',
  };
  static const englishLevels = {
    'none': 'No English',
    'basic': 'Basic reading & billing',
    'conversational': 'Conversational',
    'fluent': 'Fluent',
  };
  static const resourceOptions = {
    'aadhaar': 'Aadhaar card',
    'pan': 'PAN card',
    'bank_account': 'Bank account',
    'driving_licence': 'Driving licence',
    'smartphone': 'Smartphone',
    'bike': 'Bike',
    'bicycle': 'Cycle',
    'laptop': 'Laptop',
    'own_tools': 'Own tools',
  };
  static const shiftOptions = {
    'day': 'Day shift',
    'night': 'Night shift',
    'part_time': 'Part-time',
    'overtime': 'Overtime ready',
    'rotational': 'Rotational',
    'flexible': 'Flexible',
  };

  String _loadedAddress(Map<String, dynamic> data) {
    // Different profile endpoints use either `address` or `full_address`.
    // Prefer the latter because it already contains every address line.
    for (final key in ['full_address', 'fullAddress', 'address']) {
      final value = data[key]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return [
          data['house_number'],
          data['address_line_1'],
          data['address_line_2'],
          data['street'],
          data['landmark'],
          data['postal_code'] ?? data['pincode'],
        ]
        .whereType<Object>()
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(', ');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final worker = await service.profile();
      final reference = await service.reference();
      final data = worker.data;
      final stateOptions = ProfileDropdownOptions(
        reference.states,
        data['state']?.toString(),
      );
      final selectedState = stateOptions.selected;
      final loadedCities = selectedState == null
          ? <String>[]
          : await service.cities(selectedState);
      if (!mounted) return;
      setState(() {
        address.text = _loadedAddress(data);
        area.text = data['area']?.toString() ?? '';
        locationSource = data['location_source']?.toString();
        name.text = worker.ownName;
        email.text = data['email']?.toString() ?? '';
        phone.text = data['phone']?.toString() ?? '';
        experience.text = data['experience_years']?.toString() ?? '';
        bio.text = data['bio']?.toString() ?? '';
        final savedType = data['wage_type']?.toString();
        // Daily and per-piece pay stay as they are; anything else is shown
        // as a month's amount, as before.
        wageType = wageTypes.containsKey(savedType) ? savedType! : 'monthly';
        wage.text = wageType == 'monthly'
            ? monthlyProfileWage(data['expected_wage'], data['wage_type'])
            : monthlyProfileWage(data['expected_wage'], 'monthly');
        birthDate = DateTime.tryParse('${data['birth_date'] ?? ''}');
        final english = data['english_level']?.toString();
        englishLevel = englishLevels.containsKey(english) ? english : null;
        certificate.text = data['skill_certificate']?.toString() ?? '';
        resources
          ..clear()
          ..addAll(
            (data['resources'] as List? ?? const [])
                .map((e) => '$e')
                .where(resourceOptions.containsKey),
          );
        shiftPreferences
          ..clear()
          ..addAll(
            (data['shift_preferences'] as List? ?? const [])
                .map((e) => '$e')
                .where(shiftOptions.containsKey),
          );
        upi.text = data['payout_upi']?.toString() ?? '';
        avatarUrl = data['avatar_url']?.toString();
        latitude = (data['latitude'] as num?)?.toDouble();
        longitude = (data['longitude'] as num?)?.toDouble();
        travelRadiusKm = (data['travel_radius_km'] as num?)?.toInt() ?? 15;
        skills = (data['skills'] as List? ?? [])
            .map((e) => e.toString())
            .toList();
        languages = (data['spoken_languages'] as List? ?? [])
            .map((e) => e.toString())
            .toList();
        categorySkills = reference.categorySkills;
        final ofCategories = {
          for (final group in categorySkills.values) ...group,
        };
        skillOptions = ProfileDropdownOptions([
          ...reference.skills,
          ...reference.jobCategories,
          // A category's skills show under it when it is ticked.
          ...skills.where(
            (skill) =>
                !ofCategories.contains(skill) ||
                !categorySkills.entries.any(
                  (entry) =>
                      skills.contains(entry.key) && entry.value.contains(skill),
                ),
          ),
        ], null).items;
        languageOptions = ProfileDropdownOptions([
          ...reference.spokenLanguages,
          ...languages,
        ], null).items;
        skills = skills
            .map(
              (value) => ProfileDropdownOptions([
                ...skillOptions,
                ...ofCategories,
              ], value).selected!,
            )
            .toSet()
            .toList();
        languages = languages
            .map(
              (value) =>
                  ProfileDropdownOptions(languageOptions, value).selected!,
            )
            .toSet()
            .toList();
        available = data['available'] == true;
        final educationChoices = ProfileDropdownOptions(
          reference.educationLevels.isEmpty
              ? educationOptions
              : reference.educationLevels,
          data['education']?.toString(),
        );
        final cityChoices = ProfileDropdownOptions(
          loadedCities,
          data['city']?.toString(),
        );
        educationOptions = educationChoices.items;
        education = educationChoices.selected;
        state = selectedState;
        states = stateOptions.items;
        city = cityChoices.selected;
        cities = cityChoices.items;
      });
      unawaited(_loadAreas());
    } on ApiException catch (error) {
      if (mounted) setState(() => loadError = error.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _editOptions(bool isSkills) async {
    final result = await showProfileOptionsPicker(
      context,
      title: isSkills ? 'Skills' : 'Languages you speak',
      options: isSkills ? skillOptions : languageOptions,
      selected: isSkills ? skills : languages,
      related: isSkills ? categorySkills : const {},
    );
    if (!mounted || result == null) return;
    setState(() {
      if (isSkills) {
        skills = result;
      } else {
        languages = result;
      }
    });
  }

  /// The picked city's areas. Without them the area can still be typed.
  Future<void> _loadAreas() async {
    final ofState = state, ofCity = city;
    if (ofState == null || ofCity == null) return;
    setState(() {
      areas = const [];
      loadingAreas = true;
    });
    List<Map<String, dynamic>> result = const [];
    try {
      result = await service.areas(ofState, ofCity);
    } catch (_) {}
    if (!mounted || ofState != state || ofCity != city) return;
    setState(() {
      areas = result;
      loadingAreas = false;
    });
  }

  /// Nearest first only from their own spot, not from the middle of a city.
  NearbyAreas get nearby {
    final own = locationSource == 'gps';
    return NearbyAreas(areas, own ? latitude : null, own ? longitude : null);
  }

  void _selectCity(String value) {
    if (value == city) return;
    setState(() {
      if (!cities.contains(value)) cities = [...cities, value];
      city = value;
      area.clear();
      latitude = null;
      longitude = null;
      locationSource = null;
    });
    _loadAreas();
  }

  void _selectArea(String value) {
    final pin = nearby.pinFor(value, fromPhone: locationSource == 'gps');
    setState(() {
      area.text = value;
      if (pin != null) {
        latitude = pin.latitude;
        longitude = pin.longitude;
      }
      if (pin != null || locationSource != 'gps') locationSource = 'area';
    });
  }

  Future<void> _selectState(String value) async {
    final request = ++cityRequest;
    setState(() {
      state = value;
      city = null;
      cities = [];
      loadingCities = true;
      area.clear();
      areas = const [];
      latitude = null;
      longitude = null;
      locationSource = null;
    });
    try {
      final result = await service.cities(value);
      if (mounted && request == cityRequest) {
        setState(() => cities = ProfileDropdownOptions(result, null).items);
      }
    } on ApiException catch (error) {
      if (mounted && request == cityRequest) _error(error.message);
    } finally {
      if (mounted && request == cityRequest) {
        setState(() => loadingCities = false);
      }
    }
  }

  Future<void> _save() async {
    if (saving || loadingCities || loading || loadError != null) return;
    final missing = [
      if (name.text.trim().isEmpty) 'name',
      if (state == null) 'State',
      if (city == null) 'City / District',
      if (area.text.trim().isEmpty) 'Area / Mohalla',
      if (languages.isEmpty) 'language',
      if (education == null) 'Education',
    ];
    if (missing.isNotEmpty) {
      _error(
        context.trArgs('Please select: {fields}.', {
          'fields': missing.map(context.tr).join(', '),
        }),
      );
      return;
    }
    if (!_looksLikeEmail(email.text)) {
      _error('Enter your email address.');
      return;
    }
    // The category is kept among the skills: it alone is not a skill.
    final listed = {for (final group in categorySkills.values) ...group};
    if (!skills.any(
      (skill) => !categorySkills.containsKey(skill) || listed.contains(skill),
    )) {
      _error('Choose at least one skill of your work.');
      return;
    }
    if (int.tryParse(experience.text) == null) {
      _error('Enter your experience in years. Enter 0 if you are new.');
      return;
    }
    if ((num.tryParse(wage.text) ?? 0) <= 0) {
      _error('Enter the salary you expect.');
      return;
    }
    setState(() => saving = true);
    try {
      final values = <String, dynamic>{
        'address': address.text.trim(),
        'name': name.text.trim(),
        'email': email.text.trim(),
        'skills': skills,
        'experience_years': int.tryParse(experience.text),
        'education': education,
        'spoken_languages': languages,
        'bio': bio.text.trim(),
        'expected_wage': num.tryParse(wage.text),
        'wage_type': wageType,
        'birth_date': birthDate == null
            ? null
            : '${birthDate!.year.toString().padLeft(4, '0')}-${birthDate!.month.toString().padLeft(2, '0')}-${birthDate!.day.toString().padLeft(2, '0')}',
        'english_level': englishLevel,
        'skill_certificate': certificate.text.trim(),
        'resources': resources.toList(),
        'shift_preferences': shiftPreferences.toList(),
        'state': state,
        'city': city,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (area.text.trim().isNotEmpty) 'area': area.text.trim(),
        if (locationSource != null) 'location_source': locationSource,
        'travel_radius_km': travelRadiusKm,
        'available': available,
        'payout_upi': upi.text.trim(),
      }..removeWhere((key, value) => value == null);
      // Cleared on purpose: tell the server, which keeps it otherwise.
      if (birthDate == null && _birthDateCleared) values['birth_date'] = null;
      if (englishLevel == null && _englishCleared) {
        values['english_level'] = null;
      }
      await service.updateProfile(values);
      unawaited(MetaEventsService.instance.profileUpdated());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: AppText('Profile updated successfully.')),
        );
        Navigator.pop(context, true);
      }
    } on ApiException catch (error) {
      if (mounted) _error(error.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _pickAvatar() async {
    if (uploadingAvatar) return;
    try {
      final picked = await pickAppImage(
        context,
        imageQuality: 85,
        maxWidth: 1200,
      );
      if (picked == null || !mounted) return;
      final file = File(picked.path);
      if (await file.length() > 2 * 1024 * 1024) {
        _error('Avatar image must be 2 MB or smaller.');
        return;
      }
      setState(() => uploadingAvatar = true);
      final uploadedUrl = await service.uploadAvatar(file);
      if (!mounted) return;
      setState(() => avatarUrl = uploadedUrl);
      profileAvatarUrl.value = uploadedUrl;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: AppText('Profile photo updated.')),
      );
    } on ApiException catch (error) {
      if (mounted) _error(error.message);
    } on MissingPluginException catch (error) {
      debugPrint('[AVATAR PICKER] Missing plugin: $error');
      if (mounted) {
        _error(
          'Photo picker is not initialized. Stop the app and run it again.',
        );
      }
    } on PlatformException catch (error) {
      debugPrint('[AVATAR PICKER] ${error.code}: ${error.message}');
      if (mounted) {
        final denied =
            error.code.toLowerCase().contains('permission') ||
            (error.message?.toLowerCase().contains('permission') ?? false);
        _error(
          denied
              ? 'Photo permission is required. Enable it in app settings.'
              : error.message ?? 'Unable to open the photo picker.',
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[AVATAR PICKER] $error\n$stackTrace');
      if (mounted) _error('Unable to select profile photo: $error');
    } finally {
      if (mounted) setState(() => uploadingAvatar = false);
    }
  }

  Future<void> _pinCurrentLocation() async {
    if (locating) return;
    setState(() => locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _error('Please turn on device location.');
        await Geolocator.openLocationSettings();
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _error('Location permission is required to pin your location.');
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
      if (!mounted) return;
      if (places.isNotEmpty) {
        final place = places.first;
        final detectedState = ProfileDropdownOptions(
          states,
          place.administrativeArea,
        );
        final detectedCity =
            (place.locality?.trim().isNotEmpty == true
                    ? place.locality
                    : place.subAdministrativeArea)
                ?.trim();
        if (detectedState.selected != null) {
          await _selectState(detectedState.selected!);
          if (!mounted) return;
          states = detectedState.items;
        }
        if (detectedCity?.isNotEmpty == true) {
          cities = ProfileDropdownOptions(cities, detectedCity).items;
          city = ProfileDropdownOptions(cities, detectedCity).selected;
        }
        address.text = [place.street, place.subLocality, place.postalCode]
            .whereType<String>()
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toSet()
            .join(', ');
      }
      setState(() {
        latitude = position.latitude;
        longitude = position.longitude;
        locationSource = 'gps';
      });
      _loadAreas();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: AppText(
            'Location pinned successfully. Save profile to update it.',
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        _error('Unable to get your current location. Please try again.');
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: birthDate ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 80),
      lastDate: DateTime(now.year - 14, now.month, now.day),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null && mounted) setState(() => birthDate = picked);
  }

  void _error(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: AppText(message)));

  @override
  void dispose() {
    for (final item in [
      name,
      email,
      phone,
      experience,
      bio,
      wage,
      upi,
      address,
      area,
      certificate,
    ]) {
      item.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(LucideIcons.arrowLeft),
      ),
      title: const AppText('Edit Profile', style: TextStyle(fontSize: 16)),
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : loadError != null
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(loadError!),
                TextButton(onPressed: _load, child: const AppText('Try again')),
              ],
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Center(
                child: InkWell(
                  borderRadius: BorderRadius.circular(52),
                  onTap: uploadingAvatar ? null : _pickAvatar,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 44,
                        backgroundColor: const Color(0xFFFFE3D8),
                        backgroundImage:
                            avatarUrl != null && avatarUrl!.isNotEmpty
                            ? NetworkImage(avatarUrl!)
                            : null,
                        child: uploadingAvatar
                            ? const CircularProgressIndicator()
                            : avatarUrl == null || avatarUrl!.isEmpty
                            ? AppText(
                                name.text.trim().isEmpty
                                    ? 'W'
                                    : name.text
                                          .trim()
                                          .split(RegExp(r'\s+'))
                                          .take(2)
                                          .map((e) => e[0])
                                          .join()
                                          .toUpperCase(),
                                style: const TextStyle(
                                  color: Color(0xFFC93A06),
                                  fontSize: 30,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      const Positioned(
                        bottom: 0,
                        right: 0,
                        child: CircleAvatar(
                          radius: 15,
                          backgroundColor: brand,
                          child: Icon(
                            LucideIcons.camera,
                            color: Colors.white,
                            size: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const AppText(
                'Tap to change photo',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 20),
              const FieldLabel('Full name'),
              TextField(controller: name),
              const SizedBox(height: 14),
              const FieldLabel('Email'),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  hintText: context.tr('you@example.com'),
                ),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Mobile number'),
              TextField(controller: phone, enabled: false),
              const SizedBox(height: 14),
              const FieldLabel('Skills'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: skills
                    .map(
                      (value) => InputChip(
                        label: AppText(value),
                        onDeleted: () => setState(() => skills.remove(value)),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const ValueKey('edit-skills'),
                onPressed: () => _editOptions(true),
                icon: const Icon(LucideIcons.pencil),
                label: const AppText('Edit skills'),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Experience'),
              TextField(
                controller: experience,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                decoration: InputDecoration(suffixText: context.tr('years')),
              ),
              const SizedBox(height: 6),
              const AppText(
                'New to this work? Enter 0.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const AppText('Available for work'),
                value: available,
                activeTrackColor: brand,
                onChanged: (value) => setState(() => available = value),
              ),
              const FieldLabel('Languages you speak'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: languages
                    .map(
                      (value) => InputChip(
                        label: AppText(value),
                        onDeleted: () =>
                            setState(() => languages.remove(value)),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const ValueKey('edit-languages'),
                onPressed: () => _editOptions(false),
                icon: const Icon(LucideIcons.pencil),
                label: const AppText('Edit languages'),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Education'),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: education,
                items: educationOptions
                    .map((e) => DropdownMenuItem(value: e, child: AppText(e)))
                    .toList(),
                onChanged: (value) => setState(() => education = value),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Bio'),
              TextField(controller: bio, maxLines: 4),
              const SizedBox(height: 14),
              const FieldLabel('How do you want to be paid?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in wageTypes.entries)
                    ChoiceChip(
                      key: ValueKey('wage-type-${entry.key}'),
                      label: AppText(entry.value),
                      selected: wageType == entry.key,
                      onSelected: (_) => setState(() => wageType = entry.key),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              const FieldLabel('Expected pay'),
              TextField(
                controller: wage,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  prefixText: '₹ ',
                  suffixText: context.tr(switch (wageType) {
                    'daily' => '/day',
                    'piece' => '/piece',
                    _ => '/month',
                  }),
                ),
              ),
              const SizedBox(height: 14),
              const SectionTitle('More about you'),
              const AppText(
                'These help employers find you. All optional.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              const FieldLabel('Date of birth'),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const ValueKey('birth-date'),
                      onPressed: _pickBirthDate,
                      icon: const Icon(LucideIcons.calendar, size: 18),
                      label: AppText(
                        birthDate == null
                            ? 'Pick date'
                            : '${birthDate!.day.toString().padLeft(2, '0')}/${birthDate!.month.toString().padLeft(2, '0')}/${birthDate!.year}',
                      ),
                    ),
                  ),
                  if (birthDate != null)
                    TextButton(
                      onPressed: () => setState(() {
                        birthDate = null;
                        _birthDateCleared = true;
                      }),
                      child: const AppText('Clear'),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const FieldLabel('How well do you know English?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in englishLevels.entries)
                    ChoiceChip(
                      label: AppText(entry.value),
                      selected: englishLevel == entry.key,
                      onSelected: (_) => setState(() {
                        if (englishLevel == entry.key) {
                          englishLevel = null;
                          _englishCleared = true;
                        } else {
                          englishLevel = entry.key;
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const FieldLabel('Skill certificate'),
              TextField(
                key: const ValueKey('skill-certificate'),
                controller: certificate,
                maxLength: 150,
                decoration: InputDecoration(
                  hintText: context.tr(
                    'Certificate name (e.g. ITI Electrician)',
                  ),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),
              const FieldLabel('What do you have?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in resourceOptions.entries)
                    FilterChip(
                      label: AppText(entry.value),
                      selected: resources.contains(entry.key),
                      onSelected: (on) => setState(
                        () => on
                            ? resources.add(entry.key)
                            : resources.remove(entry.key),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const FieldLabel('Which shifts can you do?'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in shiftOptions.entries)
                    FilterChip(
                      label: AppText(entry.value),
                      selected: shiftPreferences.contains(entry.key),
                      onSelected: (on) => setState(
                        () => on
                            ? shiftPreferences.add(entry.key)
                            : shiftPreferences.remove(entry.key),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              const SectionTitle('Location'),
              const FieldLabel('Full address'),
              TextField(
                key: const ValueKey('profile-address'),
                controller: address,
                minLines: 2,
                maxLines: 4,
                keyboardType: TextInputType.streetAddress,
                decoration: InputDecoration(
                  hintText: context.tr(
                    'House, street, area, landmark and PIN code',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const FieldLabel('State'),
              SizedBox(
                key: const ValueKey('edit-state'),
                child: SearchableOptionField(
                  title: 'State',
                  options: states,
                  value: state,
                  hint: 'Select state',
                  enabled: !locating,
                  onChanged: (value) {
                    if (value != null && value != state) _selectState(value);
                  },
                ),
              ),
              const SizedBox(height: 12),
              const FieldLabel('City / District'),
              SizedBox(
                key: const ValueKey('edit-city'),
                child: SearchableOptionField(
                  title: 'City / District',
                  options: cities,
                  value: city,
                  hint: state == null
                      ? 'Select state first'
                      : loadingCities
                      ? 'Loading cities...'
                      : 'Select city',
                  enabled: state != null && !loadingCities && !locating,
                  allowCustom: true,
                  onChanged: (value) => _selectCity(value!),
                ),
              ),
              const SizedBox(height: 12),
              const FieldLabel('Area / Mohalla'),
              SizedBox(
                key: const ValueKey('edit-area'),
                child: SearchableOptionField(
                  title: 'Area / Mohalla',
                  options: nearby.names,
                  notes: nearby.notes,
                  value: area.text.trim().isEmpty ? null : area.text.trim(),
                  hint: city == null
                      ? 'Select city first'
                      : loadingAreas
                      ? 'Loading areas...'
                      : 'Select area',
                  enabled: city != null && !loadingAreas && !locating,
                  allowCustom: true,
                  onChanged: (value) => _selectArea(value!),
                ),
              ),
              const SizedBox(height: 12),

              const FieldLabel('Pin your location'),
              MapBox(
                onTap: locating ? null : _pinCurrentLocation,
                latitude: latitude,
                longitude: longitude,
                address: [address.text, area.text, city, state]
                    .whereType<String>()
                    .where((value) => value.trim().isNotEmpty)
                    .join(', '),
                onLocationChanged: (position) => setState(() {
                  latitude = position.latitude;
                  longitude = position.longitude;
                  locationSource = 'gps';
                }),
                label: locating
                    ? 'Detecting location...'
                    : latitude == null || longitude == null
                    ? 'Tap to use current location'
                    : '${latitude!.toStringAsFixed(5)}, ${longitude!.toStringAsFixed(5)}',
              ),
              const SizedBox(height: 6),
              AppText(
                latitude == null
                    ? 'Tap the map to pin your exact location.'
                    : 'Pinned coordinates will be used to match nearby jobs.',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              const FieldLabel('Travel radius'),
              Wrap(
                spacing: 8,
                children:
                    [
                          (5, '5 km'),
                          (10, '10 km'),
                          (15, '15 km'),
                          (20, '20 km'),
                          (25, '25 km'),
                          (30, '30 km'),
                          (35, '35 km'),
                          (40, '40 km'),
                          (100, 'Anywhere'),
                        ]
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
              // const SectionTitle('Payout'),
              // const FieldLabel('UPI ID'),
              // TextField(
              //   controller: upi,
              //   decoration: InputDecoration(
              //     prefixIcon: Icon(LucideIcons.indianRupee, size: 18),
              //   ),
              // ),
              const SizedBox(height: 20),
              PrimaryButton(
                'Save Profile',
                isLoading: saving,
                onPressed: _save,
              ),
            ],
          ),
  );
}
