part of '../../main.dart';

class JobDetailPage extends StatefulWidget {
  const JobDetailPage(this.job, {super.key, this.onApplied});
  final Job job;
  final VoidCallback? onApplied;
  @override
  State<JobDetailPage> createState() => _JobDetailPageState();
}

class _JobDetailPageState extends State<JobDetailPage> {
  bool saved = false, applied = false;
  // The karigar's own application, once they applied: shown on the button
  // ("Not selected", "Selected 🎉") instead of a bare "Applied ✓".
  String? applicationStatus, applicationStatusLabel;
  bool loading = false;
  bool detailLoading = true;
  bool canApply = true;
  VerificationGate? verification;
  bool _viewLogged = false;
  RatingModel employerRating = const RatingModel(average: 0, count: 0);
  String? contactPhone, contactName, contactDesignation;
  Job? detailJob;
  String _applicationWage = '', _applicationNote = '';

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    if (widget.job.id == 0) {
      if (mounted) setState(() => detailLoading = false);
      return;
    }
    try {
      final response = await WorkerApiService().fetchJob(widget.job.id);
      if (mounted) {
        if (!_viewLogged) {
          _viewLogged = true;
          unawaited(MetaEventsService.instance.jobViewed(widget.job.id));
        }
        setState(() {
          detailJob = Job.fromApi(response.job);
          saved = response.isSaved;
          applied = response.application != null;
          applicationStatus = response.application?.status;
          applicationStatusLabel = response.application?.statusLabel;
          canApply = response.canApply;
          verification = response.verification;
          employerRating = response.employerRating;
          contactPhone = response.contactPhone;
          contactName = response.contactName;
          contactDesignation = response.contactDesignation;
        });
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: AppText(error.message)));
      }
    } finally {
      if (mounted) setState(() => detailLoading = false);
    }
  }

  Future<void> _completeKyc() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const KycPage()),
    );
    if (mounted) _loadDetail();
  }

  Future<void> _toggleSaved() async {
    if (widget.job.id == 0 || loading) return;
    setState(() => loading = true);
    try {
      final result = await WorkerApiService().toggleSaved(widget.job.id);
      if (mounted) {
        setState(() => saved = result);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: AppText(
              result
                  ? 'Job saved successfully.'
                  : 'Job removed from saved jobs.',
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      final gate = error.errors['verification'];
      if (error.statusCode == 422 && error.code == 'verification_required') {
        setState(
          () => verification = gate is Map
              ? VerificationGate.fromJson(Map<String, dynamic>.from(gate))
              : const VerificationGate(
                  required: true,
                  status: '',
                  canApply: false,
                  message: 'Complete KYC before applying for jobs.',
                ),
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: AppText(error.message)));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _callEmployer() async {
    final phone = contactPhone?.trim();
    if (phone == null || phone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: AppText(
            'Employer phone number is not available for this job.',
          ),
        ),
      );
      return;
    }
    final dialNumber = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: dialNumber);
    final opened = await launchUrl(uri);
    if (opened) {
      unawaited(MetaEventsService.instance.employerDialerOpened(widget.job.id));
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: AppText(
              context.trArgs('Unable to call {phone} on this device.', {
                'phone': phone,
              }),
            ),
          ),
        );
      }
    }
  }

  Future<void> _emailEmployer(Job job) async {
    final email = job.details['contact_email']?.toString().trim() ?? '';
    final opened = await launchUrl(Uri(scheme: 'mailto', path: email));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: AppText('Unable to open an email app.')),
      );
    }
  }

  Future<void> _openInGoogleMaps(Job job) async {
    final query = job.latitude != null && job.longitude != null
        ? '${job.latitude},${job.longitude}'
        : job.city.trim();
    if (query.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: AppText('Job location is not available.')),
      );
      return;
    }
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: AppText('Unable to open Google Maps.')),
      );
    }
  }

  Future<void> _apply(String? coverNote, num? expectedWage) async {
    if (widget.job.id == 0 || loading) return;
    setState(() => loading = true);
    try {
      final response = await WorkerApiService().apply(
        widget.job.id,
        coverNote: coverNote,
        expectedWage: expectedWage,
      );
      if (!mounted) return;
      // This pops the apply sheet, not the detail page. Update both this
      // screen and its source feed immediately after a successful apply.
      Navigator.pop(context);
      setState(() => applied = true);
      widget.onApplied?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppText(
            response['message']?.toString() ?? 'Application submitted!',
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: AppText(error.message)));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _openApplicationSheet(Job job) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => ApplySheet(
      jobTitle: job.title,
      initialWage: _applicationWage,
      initialNote: _applicationNote,
      onDraftChanged: (wage, note) {
        _applicationWage = wage;
        _applicationNote = note;
      },
      onApply: _apply,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final j = detailJob ?? widget.job;
    final needsKyc = verification?.canApply == false;
    final perks = (j.details['perks'] as List? ?? const [])
        .map((perk) => '$perk'.trim())
        .where((perk) => perk.isNotEmpty)
        .toList();
    final requirements = JobRequirements.rows(
      j,
      language: selectedLanguageCode.value,
    );
    final fee = JobRequirements.feeRows(
      j,
      language: selectedLanguageCode.value,
    );
    // Company, email and address come only on jobs that take calls.
    final contactRows = JobRequirements.contactRows(
      j,
      language: selectedLanguageCode.value,
    );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(LucideIcons.arrowLeft),
        ),
        title: const AppText('Job Details', style: TextStyle(fontSize: 16)),
        actions: [
          if (!detailLoading)
            IconButton(
              tooltip: context.tr(saved ? 'Remove saved job' : 'Save job'),
              onPressed: loading ? null : _toggleSaved,
              icon: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      saved ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
                      color: saved ? brand : context.foregroundColor,
                    ),
            ),
        ],
      ),
      body: detailLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    // "Other (not in the list)" jobs have no category; the
                    // tag was an empty pink pill.
                    Tag(j.category.trim().isEmpty ? 'Other' : j.category),
                    if (j.isUrgent) const _JobUrgentTag(),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  j.title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                AppText(
                  // No reviews yet: just the name, not "★ 0.0 (0 reviews)".
                  employerRating.count == 0
                      ? j.employer
                      : '${j.employer} · ★ ${employerRating.average.toStringAsFixed(1)} (${context.trArgs(employerRating.count == 1 ? '{count} review' : '{count} reviews', {'count': '${employerRating.count}'})})',
                  // muted was too dim on the dark theme.
                  style: TextStyle(color: context.mutedText, fontSize: 12),
                ),
                if (j.employerVerified)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: VerifiedEmployerBadge(),
                  ),
                // The card's distance first, so the page says the same.
                if ((widget.job.distanceKm ?? j.distanceKm) != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: AppText(
                      context.trArgs('{distance} km away', {
                        'distance': formatKm(
                          (widget.job.distanceKm ?? j.distanceKm)!,
                        ),
                      }),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // Every shift the job offers (7 Dec 2026), e.g.
                    // "Day shift · Overtime ready".
                    if (jobShiftNames(j.details).isNotEmpty)
                      JobDetailChip(
                        icon: LucideIcons.sun,
                        label: jobShiftNames(
                          j.details,
                        ).map(context.tr).join(' · '),
                      ),
                    if (j.shiftHoursLabel.isNotEmpty)
                      JobDetailChip(
                        icon: LucideIcons.clock3,
                        label: j.shiftHoursLabel,
                      ),
                    if (j.experienceLabel.isNotEmpty)
                      JobDetailChip(
                        icon: LucideIcons.briefcaseBusiness,
                        label: j.experienceLabel,
                      ),
                    JobDetailChip(
                      icon: LucideIcons.house,
                      label: j.workModeLabel,
                    ),
                    JobDetailChip(
                      icon: j.interviewMode == 'remote'
                          ? LucideIcons.video
                          : LucideIcons.handshake,
                      label: j.interviewModeLabel,
                    ),
                    if (JobRequirements.feeAmount(j).isNotEmpty)
                      JobDetailChip(
                        icon: LucideIcons.badgeIndianRupee,
                        label: context.trArgs('Joining fee: {amount}', {
                          'amount': JobRequirements.feeAmount(j),
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                // Wage gets the full width: in a half-width tile a range
                // broke as "₹25,000 –" / "₹30,000 /" / "monthly".
                _WageStat(
                  wage: j.wage,
                  incentive: JobRequirements.incentiveLabel(
                    j,
                    language: selectedLanguageCode.value,
                  ),
                ),
                const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: MiniStat(
                          'Openings',
                          context.trArgs('{count} needed', {
                            'count': '${j.openings}',
                          }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // A full street address needs more than three lines here.
                      Expanded(
                        child: MiniStat('Location', j.city, maxLines: 6),
                      ),
                    ],
                  ),
                ),
                if (contactRows.isEmpty &&
                    contactPhone?.isNotEmpty == true &&
                    contactName?.isNotEmpty == true)
                  // Labelled: a bare "kaushal · Manager" read like stray text.
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Meta(
                      LucideIcons.userRound,
                      '${context.tr('Contact')}: ${[contactName, contactDesignation].whereType<String>().where((value) => value.trim().isNotEmpty).join(' · ')}',
                    ),
                  ),
                const SectionTitle('Job description'),
                // Keeps the employer's **bold** and bullet points.
                FormattedText(
                  j.description,
                  // Was a fixed dark grey: unreadable on the dark theme.
                  style: TextStyle(
                    height: 1.55,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: .82),
                  ),
                ),
                const SectionTitle('Skills required'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: j.skills.map(Tag.new).toList(),
                ),
                if (requirements.isNotEmpty) ...[
                  const SectionTitle('Requirements'),
                  JobRequirementsList(rows: requirements),
                ],
                if (JobRequirements.relocationAllowed(j))
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: _RelocationNotice(),
                  ),
                if (fee.isNotEmpty) ...[
                  const SectionTitle('Joining fee or deposit'),
                  JobRequirementsList(rows: fee),
                ],
                if (contactRows.isNotEmpty) ...[
                  const SectionTitle('Contact details'),
                  JobRequirementsList(
                    rows: contactRows,
                    links: {'Email': () => _emailEmployer(j)},
                  ),
                ],
                // The employer's own perks. This used to be a fixed
                // "Food, Accommodation" on every job.
                if (perks.isNotEmpty) ...[
                  const SectionTitle('Perks & benefits'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: perks.map(Tag.new).toList(),
                  ),
                ],
                const SectionTitle('Location'),
                Semantics(
                  button: true,
                  label: 'Open ${j.city} in Google Maps',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _openInGoogleMaps(j),
                    child: IgnorePointer(
                      child: MapBox(
                        latitude: j.latitude,
                        longitude: j.longitude,
                        address: j.city,
                        label: 'Tap to open in Google Maps',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openInGoogleMaps(j),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.mapPin, size: 16, color: brand),
                        const SizedBox(width: 5),
                        Expanded(
                          child: AppText(
                            j.city,
                            style: const TextStyle(
                              color: brand,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          LucideIcons.externalLink,
                          size: 15,
                          color: brand,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.amberTint,
                    border: Border.all(color: const Color(0xFFFDE68A)),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        LucideIcons.triangleAlert,
                        color: Color(0xFFB45309),
                        size: 18,
                      ),
                      SizedBox(width: 9),
                      Expanded(
                        child: AppText(
                          'Never pay an advance fee for work. Report anything that seems suspicious.',
                          style: TextStyle(
                            color: Color(0xFFB45309),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 90),
              ],
            ),
      bottomNavigationBar: detailLoading
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: context.surfaceColor,
                  border: Border(top: BorderSide(color: context.borderColor)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (needsKyc && verification!.message.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppText(
                          verification!.message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                    Row(
                      children: [
                        // Only when the employer shares a number: on an
                        // "apply in the app" job the button just said the
                        // number was not available.
                        // Not once the application is closed: no calling
                        // an employer who said no.
                        if (contactPhone?.trim().isNotEmpty == true &&
                            applicationStatus != 'rejected' &&
                            applicationStatus != 'withdrawn') ...[
                          SizedBox(
                            width: 52,
                            height: 50,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: _callEmployer,
                              child: const Icon(
                                LucideIcons.phone,
                                color: brand,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: PrimaryButton(
                            applied
                                ? switch (applicationStatus) {
                                    'accepted' => 'Selected 🎉',
                                    'rejected' => 'Not selected',
                                    'withdrawn' => 'Withdrawn',
                                    _
                                        when (applicationStatusLabel ?? '')
                                                .isNotEmpty &&
                                            applicationStatus != 'pending' =>
                                      applicationStatusLabel!,
                                    _ => 'Applied ✓',
                                  }
                                : needsKyc
                                ? 'Complete KYC'
                                : canApply
                                ? 'Apply Now'
                                : 'Applications closed',
                            isLoading: loading,
                            onPressed: applied || (!canApply && !needsKyc)
                                ? null
                                : needsKyc
                                ? _completeKyc
                                : () => _openApplicationSheet(j),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _JobUrgentTag extends StatelessWidget {
  const _JobUrgentTag();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFFEF2F2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: const AppText(
      'Urgent hiring',
      style: TextStyle(
        color: Color(0xFFB91C1C),
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _RelocationNotice extends StatelessWidget {
  const _RelocationNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFEFF6FF),
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(LucideIcons.circleCheck, color: Color(0xFF2563EB), size: 18),
        SizedBox(width: 8),
        Expanded(
          child: AppText(
            'Karigars from farther away can also apply if they will move here',
            style: TextStyle(fontSize: 12.5, height: 1.35),
          ),
        ),
      ],
    ),
  );
}

class JobRequirementsList extends StatelessWidget {
  const JobRequirementsList({
    super.key,
    required this.rows,
    this.links = const {},
  });
  final List<({String label, String value})> rows;

  /// Rows that do something when tapped, by label.
  final Map<String, VoidCallback> links;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.surfaceColor,
      border: Border.all(color: context.borderColor),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          InkWell(
            onTap: links[rows[i].label],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 116,
                    child: AppText(
                      rows[i].label,
                      style: const TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                  Expanded(
                    // The employer's note keeps its **bold** and bullets.
                    child: rows[i].label == 'Other requirements'
                        ? FormattedText(
                            rows[i].value,
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          )
                        : Text(
                            rows[i].value,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: links.containsKey(rows[i].label)
                                  ? context.brandText
                                  : null,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (i != rows.length - 1)
            Divider(height: 1, color: context.borderColor),
        ],
      ],
    ),
  );
}

class JobRequirements {
  static List<({String label, String value})> rows(
    Job job, {
    required String language,
  }) {
    final hindi = language == 'hi';
    final data = job.details;
    String text(String key) => data[key]?.toString().trim() ?? '';
    List<String> list(String key) => (data[key] as List? ?? const [])
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty)
        .toList();
    String days() {
      final values = list('work_days');
      if (!hindi) return _translatedDays(text('work_days_label'), language);
      if (values.length == 7) return 'हर दिन';
      const names = {
        'mon': 'सोम',
        'tue': 'मंगल',
        'wed': 'बुध',
        'thu': 'गुरु',
        'fri': 'शुक्र',
        'sat': 'शनि',
        'sun': 'रवि',
      };
      return values
          .map((value) => names[value.toLowerCase()] ?? value)
          .join(', ');
    }

    String interview() {
      final parts = [
        text('interview_days_label'),
        text('interview_hours_label'),
      ].where((value) => value.isNotEmpty).toList();
      var address = text('interview_address');
      if (address.isEmpty && job.interviewMode != 'remote') address = job.city;
      if (address.isNotEmpty) parts.add(address);
      return parts.join(' · ');
    }

    final items = <({String label, String value})>[];
    void add(String label, String value) {
      if (value.isNotEmpty) items.add((label: label, value: value));
    }

    add('Qualification', _translated(list('qualifications'), language));
    add('Certification', _translated(list('certifications'), language));
    add('English', _english(text('english'), text('english_label'), language));
    add('Age', text('age_label'));
    final languages = list('languages');
    add('Languages', languages.join(', '));
    final assets = hindi
        ? list('assets').map(_hindiAsset).toList()
        : list(
            'asset_labels',
          ).map((value) => translateAppText(value, language)).toList();
    add('Must have', assets.join(', '));
    add('Karigars from', _reach(data, job.city, language));
    add('Working days', days());
    add('Interview', interview());
    add('When to join', _joining(text('hiring_urgency'), language));
    add('Other requirements', text('other_requirements'));
    return items;
  }

  /// "Mon–Sat", "Every day", "Mon, Wed, Fri" in the app's language.
  static String _translatedDays(String label, String language) {
    if (language == 'en' || label.isEmpty) return label;
    if (label == 'Every day') return translateAppText(label, language);
    return label.replaceAllMapped(
      RegExp(r'Mon|Tue|Wed|Thu|Fri|Sat|Sun'),
      (m) => translateAppText(m.group(0)!, language),
    );
  }

  /// Suggested values in the app's language; the employer's own as written.
  static String _translated(List<String> values, String language) =>
      values.map((value) => translateAppText(value, language)).join(', ');

  static String _joining(String value, String language) {
    final label = const {
      'asap': 'As soon as possible',
      'soon': 'Within 1–2 weeks',
      // What older jobs and the website call it.
      'immediate': 'Within 1–2 weeks',
      'can_wait': 'No hurry, can wait',
    }[value];
    return label == null ? '' : translateAppText(label, language);
  }

  /// What the karigar is asked to pay, why, and to whom.
  static List<({String label, String value})> feeRows(
    Job job, {
    required String language,
  }) {
    final data = job.details;
    String text(String key) => data[key]?.toString().trim() ?? '';
    final amount = feeAmount(job);
    if (amount.isEmpty) return const [];
    // An "other" fee is explained in the employer's own words.
    final note = text('worker_fee_note');
    final purpose = text('worker_fee_purpose_label');
    final receiver = text('worker_fee_receiver_label');
    return [
      (label: 'Amount', value: amount),
      if (note.isNotEmpty)
        (label: 'Reason', value: note)
      else if (purpose.isNotEmpty)
        (label: 'Reason', value: translateAppText(purpose, language)),
      if (receiver.isNotEmpty)
        (label: 'Paid to', value: translateAppText(receiver, language)),
    ];
  }

  /// The contact block of a job that takes calls; empty for the others.
  static List<({String label, String value})> contactRows(
    Job job, {
    String language = 'en',
  }) {
    final data = job.details;
    String text(String key) => data[key]?.toString().trim() ?? '';
    final company = text('contact_company');
    final email = text('contact_email');
    final address = text('contact_address');
    if (company.isEmpty && email.isEmpty && address.isEmpty) return const [];
    final person = [
      text('contact_name'),
      // "Owner", "Manager"… in the app's language.
      if (text('contact_designation').isNotEmpty)
        translateAppText(text('contact_designation'), language),
    ].where((value) => value.isNotEmpty).join(' · ');
    return [
      if (person.isNotEmpty) (label: 'Contact', value: person),
      if (company.isNotEmpty) (label: 'Company', value: company),
      if (email.isNotEmpty) (label: 'Email', value: email),
      if (address.isNotEmpty) (label: 'Address', value: address),
    ];
  }

  static bool relocationAllowed(Job job) =>
      jsonBool(job.details['relocation_allowed']);

  /// "₹500", or empty when the job asks for no fee.
  static String feeAmount(Job job) {
    final data = job.details;
    final raw =
        data['worker_fee_label'] ??
        data['worker_fee'] ??
        data['worker_fee_amount'] ??
        data['fee'];
    final text = raw?.toString().trim() ?? '';
    // The server sends "500.00".
    final amount = num.tryParse(text);
    return amount == null ? text : formatRupees(amount);
  }

  static String _english(String value, String label, String language) {
    if (value.isEmpty) return label;
    if (language == 'hi') return _hindiEnglish(value);
    final english = label.isNotEmpty
        ? label
        : value[0].toUpperCase() + value.substring(1);
    return translateAppText(english, language);
  }

  static String _hindiEnglish(String value) =>
      const {
        'none': 'बेसिक',
        'basic': 'बेसिक',
        'good': 'अच्छी',
        'fluent': 'फ़्लुएंट',
      }[value.toLowerCase()] ??
      value;
  static String _hindiAsset(String value) =>
      const {
        'aadhaar': 'आधार कार्ड',
        'pan': 'पैन कार्ड',
        'bank_account': 'बैंक खाता',
        'smartphone': 'स्मार्टफ़ोन',
        'bike': 'बाइक',
        'driving_licence': 'ड्राइविंग लाइसेंस',
        'own_tools': 'अपने औज़ार',
        'certificate': 'ITI / ट्रेनिंग सर्टिफ़िकेट',
      }[value.toLowerCase()] ??
      value;

  /// The value under "Karigars from": "Within 15 km" or "Anywhere in
  /// Jaipur". Never the server's full "Karigars from anywhere in Jaipur",
  /// which repeated the row's label (QA 3 Dec 2026).
  static String _reach(
    Map<String, dynamic> data,
    String city,
    String language,
  ) {
    final reach = data['reach']?.toString();
    if (reach == 'nearby') {
      final km = (data['reach_km'] ?? 10).toString();
      return translateAppText(
        'Within {km} km',
        language,
      ).replaceAll('{km}', km);
    }
    if (reach == 'city') {
      final name = data['reach_city']?.toString().trim();
      final place = name == null || name.isEmpty ? city : name;
      return translateAppText('Anywhere in {place}', language).replaceAll(
        '{place}',
        place.isEmpty ? translateAppText('the city', language) : place,
      );
    }
    return '';
  }

  /// Uses the API label when possible and composes a locale-aware fallback for
  /// older payloads that only include the amount and type.
  static String incentiveLabel(Job job, {required String language}) {
    final data = job.details;
    final apiLabel = data['incentive_label']?.toString().trim() ?? '';
    final amount = data['incentive_max']?.toString().trim() ?? '';
    final type =
        data['incentive_type_label']?.toString().trim() ??
        data['incentive_type']?.toString().trim() ??
        '';
    if (amount.isEmpty && apiLabel.isEmpty) return '';
    var bonusAmount = amount;
    var bonusType = type;
    if (bonusAmount.isEmpty) {
      final match = RegExp(
        r'^Up to\s+(.+?)\s+a month(?:\s+·\s+(.+))?$',
        caseSensitive: false,
      ).firstMatch(apiLabel);
      if (match == null) {
        return '+ $apiLabel';
      }
      bonusAmount = match.group(1)?.trim() ?? '';
      bonusType = bonusType.isEmpty
          ? (match.group(2)?.trim() ?? '')
          : bonusType;
    }
    final upper = num.tryParse(bonusAmount);
    final formattedAmount = upper != null
        ? formatRupees(upper)
        : bonusAmount.startsWith('₹')
        ? bonusAmount
        : '₹$bonusAmount';
    // Named by what it is paid for ("Overtime up to ₹5,000 a month"), not
    // "Bonus" (17 Dec QA: the extra pay is for overtime, not a bonus).
    final kind = bonusType.isNotEmpty
        ? bonusType
        : switch (language) {
            'hi' => 'अतिरिक्त पैसा',
            _ => 'Extra pay',
          };
    final lower = num.tryParse('${data['incentive_min'] ?? ''}');
    if (upper != null && lower != null && lower > 0 && lower <= upper) {
      final range = lower == upper
          ? formattedAmount
          : '${formatRupees(lower)} – $formattedAmount';
      return switch (language) {
        'hi' => '+ $kind: महीने में $range',
        'hinglish' => '+ $kind: mahine mein $range',
        _ => '+ $kind $range a month',
      };
    }
    return switch (language) {
      'hi' => '+ $kind: महीने में $formattedAmount तक',
      'hinglish' => '+ $kind: mahine mein $formattedAmount tak',
      _ => '+ $kind up to $formattedAmount a month',
    };
  }
}

class _WageStat extends StatelessWidget {
  const _WageStat({required this.wage, required this.incentive});
  final String wage, incentive;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppText(
          'Wage',
          style: TextStyle(
            color: muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        AppText(
          wage,
          maxLines: 3,
          softWrap: true,
          style: const TextStyle(
            fontSize: 15,
            height: 1.2,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (incentive.isNotEmpty) ...[
          const SizedBox(height: 5),
          AppText(
            incentive,
            style: const TextStyle(color: muted, fontSize: 11.5, height: 1.25),
          ),
        ],
      ],
    ),
  );
}

class JobDetailChip extends StatelessWidget {
  const JobDetailChip({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: context.isDark ? const Color(0xFF30221D) : const Color(0xFFFFF3EE),
      border: Border.all(color: context.borderColor),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: brand),
        const SizedBox(width: 5),
        Flexible(
          child: AppText(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

const _jobShiftLabels = {
  'day': 'Day shift',
  'night': 'Night shift',
  'part_time': 'Part-time',
  'overtime': 'Overtime ready',
  'rotational': 'Rotational',
  'flexible': 'Flexible',
};

/// The job's shifts as labels; jobs saved before 7 Dec 2026 have only `shift`.
List<String> jobShiftNames(Map<String, dynamic> details) {
  final list = details['shifts'];
  final keys = list is List && list.isNotEmpty
      ? list.map((e) => '$e')
      : [if (details['shift'] != null) '${details['shift']}'];
  return keys.map((k) => _jobShiftLabels[k]).whereType<String>().toList();
}
