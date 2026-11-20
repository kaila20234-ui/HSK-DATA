part of '../../main.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({this.versionLoader, super.key});

  final Future<String> Function()? versionLoader;

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  static const _faqs = <_FaqEntry>[
    _FaqEntry(
      question: 'Will a payment be made from this app?',
      answer:
          'Airtime and bill purchases use a server-side mock provider in test '
          'mode. No real airtime or bill payment is made. Internal transfers '
          'move only the app wallet ledger balance.',
    ),
    _FaqEntry(
      question: 'Is my HSK-DATA account ID a bank account?',
      answer:
          'No. It is an internal HSK-DATA identifier, not a bank account '
          'number or virtual account.',
    ),
    _FaqEntry(
      question: 'How do I update my personal details?',
      answer:
          'Open Profile, choose Personal details, update the editable fields '
          'and save. Your verified phone number and account ID cannot be changed there.',
    ),
    _FaqEntry(
      question: 'Can my transaction PIN authorize a payment?',
      answer:
          'Signed-in PINs are verified by HSK-DATA. Five incorrect attempts '
          'temporarily lock verification for 15 minutes.',
    ),
  ];

  bool _loadingVersion = true;
  String? _appVersion;
  String? _versionError;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    setState(() {
      _loadingVersion = true;
      _versionError = null;
    });
    try {
      final version = widget.versionLoader == null
          ? await _readPackageVersion()
          : await widget.versionLoader!();
      if (!mounted) return;
      setState(() {
        _appVersion = version;
        _loadingVersion = false;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _versionError = error.message ?? 'App version is unavailable.';
        _loadingVersion = false;
      });
    } on MissingPluginException catch (error) {
      if (!mounted) return;
      setState(() {
        _versionError = 'App version is unavailable: ${error.message}';
        _loadingVersion = false;
      });
    }
  }

  Future<String> _readPackageVersion() async {
    final packageInfo = await PackageInfo.fromPlatform();
    return '${packageInfo.version}+${packageInfo.buildNumber}';
  }

  Future<void> _launchSupport(Uri uri, String fallbackMessage) async {
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      _showMessage(launched ? fallbackMessage : 'Could not open that app.');
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Could not open that app.');
    } on MissingPluginException {
      if (!mounted) return;
      _showMessage('Support links are unavailable on this platform.');
    }
  }

  void _openEmailSupport() {
    _launchSupport(
      Uri(
        scheme: 'mailto',
        path: SupportConfig.email,
        queryParameters: {'subject': 'HSK-DATA support request'},
      ),
      'Email app opened for ${SupportConfig.email}.',
    );
  }

  void _openWhatsAppSupport() {
    _launchSupport(
      Uri.parse(SupportConfig.whatsAppUrl),
      'WhatsApp opened for support.',
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openReportForm() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ReportProblemScreen(
          repository: const FirebaseSupportRepository(),
          appVersion: _appVersion ?? 'unavailable',
        ),
      ),
    );
  }

  Widget _faqList() {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var index = 0; index < _faqs.length; index++)
            AnimatedEntry(
              delay: Duration(milliseconds: 45 * index),
              child: ExpansionTile(
                leading: Icon(
                  Icons.help_outline_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(_faqs[index].question),
                childrenPadding: const EdgeInsets.fromLTRB(
                  AppSpacing.x6,
                  0,
                  AppSpacing.x6,
                  AppSpacing.x4,
                ),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _faqs[index].answer,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _versionTile() {
    final scheme = Theme.of(context).colorScheme;
    return AppCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        leading: Icon(Icons.info_outline_rounded, color: scheme.primary),
        title: const Text('App version'),
        subtitle: _loadingVersion
            ? const ShimmerBox(width: 100, height: 14)
            : Text(_versionError ?? _appVersion ?? 'Version unavailable'),
        trailing: _versionError == null
            ? null
            : IconButton(
                tooltip: 'Retry app version',
                onPressed: _loadVersion,
                icon: const Icon(Icons.refresh_rounded),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Help & support')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.contentMaxWidth,
              ),
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                children: [
                  Text(
                    'Find answers or get in touch.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  _groupHeading(context, 'FREQUENTLY ASKED QUESTIONS'),
                  _faqList(),
                  const SizedBox(height: AppSpacing.x6),
                  _groupHeading(context, 'CONTACT'),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          minVerticalPadding: AppSpacing.x2,
                          leading: const Icon(Icons.chat_rounded),
                          title: const Text('WhatsApp support'),
                          subtitle: Text(
                            '+${SupportConfig.whatsAppNumber.substring(0, 3)} '
                            '${SupportConfig.whatsAppNumber.substring(3, 6)} '
                            '${SupportConfig.whatsAppNumber.substring(6)}',
                          ),
                          trailing: const Icon(Icons.open_in_new_rounded),
                          onTap: _openWhatsAppSupport,
                        ),
                        ListTile(
                          minVerticalPadding: AppSpacing.x2,
                          leading: const Icon(Icons.email_outlined),
                          title: const Text('Email support'),
                          subtitle: const Text(SupportConfig.email),
                          trailing: const Icon(Icons.open_in_new_rounded),
                          onTap: _openEmailSupport,
                        ),
                        ListTile(
                          minVerticalPadding: AppSpacing.x2,
                          leading: const Icon(
                            Icons.report_gmailerrorred_rounded,
                          ),
                          title: const Text('Report a problem'),
                          subtitle: const Text(
                            'Prepare an email with details of an issue',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _openReportForm,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x6),
                  _groupHeading(context, 'LEGAL'),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          minVerticalPadding: AppSpacing.x2,
                          leading: const Icon(Icons.description_outlined),
                          title: const Text('Terms of service'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const _LegalPlaceholderScreen(
                                title: 'Terms of service',
                              ),
                            ),
                          ),
                        ),
                        ListTile(
                          minVerticalPadding: AppSpacing.x2,
                          leading: const Icon(Icons.privacy_tip_outlined),
                          title: const Text('Privacy policy'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => const _LegalPlaceholderScreen(
                                title: 'Privacy policy',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x6),
                  _versionTile(),
                  const SizedBox(height: AppSpacing.x3),
                  Text(
                    'Support contacts are configured for HSK-DATA. Legal '
                    'content must be reviewed before release.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FaqEntry {
  const _FaqEntry({required this.question, required this.answer});

  final String question;
  final String answer;
}

class ReportProblemScreen extends StatefulWidget {
  const ReportProblemScreen({
    required this.repository,
    required this.appVersion,
    super.key,
  });

  final SupportRepository repository;
  final String appVersion;

  @override
  State<ReportProblemScreen> createState() => _ReportProblemScreenState();
}

class _ReportProblemScreenState extends State<ReportProblemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  String _category = 'Service issue';
  bool _submitting = false;
  bool _submitted = false;

  static const _categories = [
    'Service issue',
    'Transaction or account',
    'Security concern',
    'Other',
  ];

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await widget.repository.submitReport(
        category: _category,
        description: _descriptionController.text.trim(),
        appVersion: widget.appVersion,
      );
      if (!mounted) return;
      setState(() => _submitted = true);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Could not send your report. Try again.');
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Sign in before sending a report.');
    } on StateError catch (error) {
      if (!mounted) return;
      _showMessage(error.message);
    } on PlatformException catch (error) {
      if (!mounted) return;
      _showMessage(error.message ?? 'Could not send your report. Try again.');
    } on MissingPluginException {
      if (!mounted) return;
      _showMessage('Support service is unavailable on this platform.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return ShineEffectScope(
      slots: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Report a problem')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.contentMaxWidth,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Describe the issue and our support team will review your report.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        'Reports are stored securely with your signed-in account '
                        'and limited to three submissions per hour.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.x4),
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Problem type',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: _categories
                            .map(
                              (category) => DropdownMenuItem(
                                value: category,
                                child: Text(category),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) setState(() => _category = value);
                        },
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      TextFormField(
                        controller: _descriptionController,
                        minLines: 5,
                        maxLines: 8,
                        maxLength: 1000,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'What happened?',
                          alignLabelWithHint: true,
                        ),
                        validator: (value) {
                          final description = value?.trim() ?? '';
                          if (description.length < 10) {
                            return 'Describe the problem in at least 10 characters.';
                          }
                          if (description.length > 1000) {
                            return 'Keep your description within 1000 characters.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.x4),
                      EffectButton(
                        enabled: !_submitting && !_submitted,
                        color: Theme.of(context).colorScheme.primary,
                        glowIntensity: 0.42,
                        shineMode: ShineTriggerMode.idle,
                        child: FilledButton(
                          onPressed: _submitting || _submitted ? null : _submit,
                          child: _submitting
                              ? const SizedBox.square(
                                  dimension: AppSize.mediumIcon,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  _submitted
                                      ? 'Report sent'
                                      : 'Send report',
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LegalPlaceholderScreen extends StatelessWidget {
  const _LegalPlaceholderScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.contentMaxWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x6),
              child: AppCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    Text(
                      '$title is not available yet.',
                      style: Theme.of(context).textTheme.titleLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    Text(
                      'Reviewed legal content must be added before launch. '
                      'This placeholder does not describe final terms or '
                      'privacy practices.',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
