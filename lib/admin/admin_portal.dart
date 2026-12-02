import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _green = Color(0xFF087F5B);
const _ink = Color(0xFF172321);
const _muted = Color(0xFF64736F);
const _canvas = Color(0xFFF4F7F5);

const _adminFunctionsRegion = String.fromEnvironment(
  'FUNCTIONS_REGION',
  defaultValue: 'us-central1',
);

FirebaseFunctions get _adminFunctions =>
    FirebaseFunctions.instanceFor(region: _adminFunctionsRegion);

class AdminPortalApp extends StatelessWidget {
  const AdminPortalApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'HSK-DATA Admin',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: _canvas,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _green,
        primary: _green,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: _ink,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDCE5E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDCE5E0)),
        ),
      ),
    ),
    home: const _AdminAuthGate(),
  );
}

class _AdminAuthGate extends StatelessWidget {
  const _AdminAuthGate();

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, authSnapshot) {
      if (authSnapshot.hasError) {
        return _MessagePage(
          title: 'Could not check sign-in',
          message: authSnapshot.error.toString(),
          actionLabel: 'Retry',
          onAction: () => (context as Element).markNeedsBuild(),
        );
      }
      if (!authSnapshot.hasData) return const _AdminSignInPage();
      final user = authSnapshot.data!;
      return FutureBuilder<IdTokenResult>(
        future: user.getIdTokenResult(true),
        builder: (context, claimSnapshot) {
          if (claimSnapshot.connectionState != ConnectionState.done) {
            return const _LoadingPage(
              message: 'Verifying administrator access',
            );
          }
          if (claimSnapshot.hasError) {
            return _MessagePage(
              title: 'Access check failed',
              message: claimSnapshot.error.toString(),
              actionLabel: 'Sign out',
              onAction: () => FirebaseAuth.instance.signOut(),
            );
          }
          if (claimSnapshot.data?.claims?['admin'] != true) {
            return _MessagePage(
              title: 'Administrator access required',
              message:
                  'This account does not have the administrator role. '
                  'Contact the project owner if you need access.',
              actionLabel: 'Sign out',
              onAction: () => FirebaseAuth.instance.signOut(),
            );
          }
          return const _AdminHomePage();
        },
      );
    },
  );
}

class _AdminSignInPage extends StatefulWidget {
  const _AdminSignInPage();

  @override
  State<_AdminSignInPage> createState() => _AdminSignInPageState();
}

class _AdminSignInPageState extends State<_AdminSignInPage> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  String? _emulatorCode;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    setState(() {
      _busy = true;
      _error = null;
      _emulatorCode = null;
    });
    try {
      final response = await _adminFunctions
          .httpsCallable('requestAdminEmailOtp')
          .call({'email': _emailController.text.trim()});
      if (response.data is! Map || (response.data as Map)['accepted'] != true) {
        throw StateError(
          'The verification service returned an invalid response.',
        );
      }
      final debugCode = (response.data as Map)['debugCode'];
      if (debugCode != null && debugCode is! String) {
        throw StateError('The verification service returned an invalid code.');
      }
      if (mounted) {
        setState(() {
          _codeSent = true;
          _emulatorCode = debugCode as String?;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not request verification code: $error');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await _adminFunctions
          .httpsCallable('verifyAdminEmailOtp')
          .call({
            'email': _emailController.text.trim(),
            'code': _codeController.text.trim(),
          });
      if (response.data is! Map ||
          (response.data as Map)['customToken'] is! String) {
        throw StateError(
          'The verification service returned an invalid response.',
        );
      }
      await FirebaseAuth.instance.signInWithCustomToken(
        (response.data as Map)['customToken'] as String,
      );
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not verify code: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Card(
            elevation: 0,
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: Color(0xFFE4EBE7)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CircleAvatar(
                    radius: 26,
                    backgroundColor: Color(0xFFE7F4EE),
                    child: Icon(Icons.admin_panel_settings, color: _green),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'HSK-DATA Admin',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: _ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _codeSent
                        ? 'Enter the verification code sent to your admin email.'
                        : 'Sign in with your verified administrator email.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted),
                  ),
                  const SizedBox(height: 28),
                  if (!_codeSent)
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Administrator email',
                        hintText: 'admin@example.com',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      onSubmitted: (_) => _busy ? null : _sendCode(),
                    )
                  else
                    TextField(
                      controller: _codeController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Verification code',
                        prefixIcon: Icon(Icons.sms_outlined),
                      ),
                      onSubmitted: (_) => _busy ? null : _verifyCode(),
                    ),
                  if (_emulatorCode != null) ...[
                    const SizedBox(height: 12),
                    SelectableText(
                      'Local emulator code: $_emulatorCode',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: _green),
                    ),
                  ],
                  if (_codeSent) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'If this address is an authorized admin account, a code '
                      'will arrive shortly.',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFB42318)),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : !_codeSent
                        ? _sendCode
                        : _verifyCode,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            !_codeSent
                                ? 'Email me a sign-in code'
                                : 'Verify and sign in',
                          ),
                  ),
                  if (_codeSent)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _codeSent = false;
                              _codeController.clear();
                              _error = null;
                              _emulatorCode = null;
                            }),
                      child: const Text('Use a different email'),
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

class _AdminHomePage extends StatelessWidget {
  const _AdminHomePage();

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text(
          'HSK-DATA Admin',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text(
                FirebaseAuth.instance.currentUser?.phoneNumber ?? '',
                style: const TextStyle(color: _muted),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => FirebaseAuth.instance.signOut(),
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 12),
        ],
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(icon: Icon(Icons.price_change_outlined), text: 'Data pricing'),
            Tab(icon: Icon(Icons.people_outline), text: 'Users'),
          ],
        ),
      ),
      body: const TabBarView(
        children: [_DataPricingPage(), _UserManagementPage()],
      ),
    ),
  );
}

class _DataPlan {
  const _DataPlan({
    required this.id,
    required this.network,
    required this.name,
    required this.planCode,
    required this.validity,
    required this.regularPriceKobo,
    required this.specialPriceKobo,
    required this.active,
  });

  final String id;
  final String network;
  final String name;
  final String planCode;
  final String validity;
  final int regularPriceKobo;
  final int? specialPriceKobo;
  final bool active;

  factory _DataPlan.fromValue(Object? value) {
    if (value is! Map ||
        value['id'] is! String ||
        value['name'] is! String ||
        value['planCode'] is! String ||
        value['validity'] is! String ||
        value['priceKobo'] is! int ||
        value['active'] is! bool ||
        (value['network'] != null && value['network'] is! String) ||
        (value['specialPriceKobo'] != null &&
            value['specialPriceKobo'] is! int)) {
      throw StateError('The data plan response is invalid.');
    }
    return _DataPlan(
      id: value['id'] as String,
      network: value['network'] as String? ?? '',
      name: value['name'] as String,
      planCode: value['planCode'] as String,
      validity: value['validity'] as String,
      regularPriceKobo: value['priceKobo'] as int,
      specialPriceKobo: value['specialPriceKobo'] as int?,
      active: value['active'] as bool,
    );
  }
}

String _priceText(int kobo) =>
    '₦${(kobo ~/ 100)}.${(kobo % 100).toString().padLeft(2, '0')}';

int _parseNairaPrice(String value) {
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(value.trim());
  if (match == null) {
    throw const FormatException(
      'Enter a valid naira price, e.g. 500 or 499.50.',
    );
  }
  final naira = int.parse(match.group(1)!);
  final koboText = (match.group(2) ?? '').padRight(2, '0');
  final result = naira * 100 + (koboText.isEmpty ? 0 : int.parse(koboText));
  if (result <= 0 || result > 9007199254740991) {
    throw const FormatException('Price is outside the supported range.');
  }
  return result;
}

class _DataPricingPage extends StatefulWidget {
  const _DataPricingPage();

  @override
  State<_DataPricingPage> createState() => _DataPricingPageState();
}

class _DataPricingPageState extends State<_DataPricingPage> {
  List<_DataPlan> _plans = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _saving = {};

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _adminFunctions
          .httpsCallable('getAdminDataPlans')
          .call();
      if (response.data is! List) {
        throw StateError('The data plan list response is invalid.');
      }
      final plans = (response.data as List)
          .map(_DataPlan.fromValue)
          .toList(growable: false);
      if (mounted) {
        setState(() {
          _plans = plans;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _savePrices(
    _DataPlan plan,
    int regularPriceKobo,
    int? specialPriceKobo,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm data price change'),
        content: Text(
          '${plan.name}\n\n'
          'Regular: ${_priceText(plan.regularPriceKobo)} → '
          '${_priceText(regularPriceKobo)}\n'
          'Special: ${plan.specialPriceKobo == null ? 'Not set' : _priceText(plan.specialPriceKobo!)} → '
          '${specialPriceKobo == null ? 'Not set' : _priceText(specialPriceKobo)}\n\n'
          'The new prices apply to future purchases only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _saving.add(plan.id));
    try {
      await _adminFunctions.httpsCallable('updateDataPlanPricing').call({
        'catalogItemId': plan.id,
        'regularPriceKobo': regularPriceKobo,
        'specialPriceKobo': specialPriceKobo,
      });
      if (mounted) {
        _showMessage('Prices updated for ${plan.name}.');
        await _loadPlans();
      }
    } catch (error) {
      if (mounted) _showMessage('Price update failed: $error', isError: true);
    } finally {
      if (mounted) setState(() => _saving.remove(plan.id));
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB42318) : _green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1180),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Data plan prices',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Set the regular price and the shared price for special accounts. '
              'Changes are audited and affect new purchases only.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 20),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              Expanded(
                child: _MessagePage(
                  title: 'Could not load data plans',
                  message: _error!,
                  actionLabel: 'Try again',
                  onAction: _loadPlans,
                ),
              )
            else if (_plans.isEmpty)
              const Expanded(
                child: Center(child: Text('No data plans are available.')),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: _plans.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final plan = _plans[index];
                    return _DataPlanPriceCard(
                      key: ValueKey(plan.id),
                      plan: plan,
                      saving: _saving.contains(plan.id),
                      onSave: (regular, special) =>
                          _savePrices(plan, regular, special),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _DataPlanPriceCard extends StatefulWidget {
  const _DataPlanPriceCard({
    super.key,
    required this.plan,
    required this.saving,
    required this.onSave,
  });

  final _DataPlan plan;
  final bool saving;
  final Future<void> Function(int regularPriceKobo, int? specialPriceKobo)
  onSave;

  @override
  State<_DataPlanPriceCard> createState() => _DataPlanPriceCardState();
}

class _DataPlanPriceCardState extends State<_DataPlanPriceCard> {
  late final TextEditingController _regularController;
  late final TextEditingController _specialController;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    _regularController = TextEditingController(
      text: _priceText(widget.plan.regularPriceKobo).substring(1),
    );
    _specialController = TextEditingController(
      text: widget.plan.specialPriceKobo == null
          ? ''
          : _priceText(widget.plan.specialPriceKobo!).substring(1),
    );
  }

  @override
  void dispose() {
    _regularController.dispose();
    _specialController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      final regular = _parseNairaPrice(_regularController.text);
      final special = _specialController.text.trim().isEmpty
          ? null
          : _parseNairaPrice(_specialController.text);
      if (special != null && special > regular) {
        throw const FormatException(
          'Special price cannot exceed regular price.',
        );
      }
      setState(() => _inputError = null);
      await widget.onSave(regular, special);
    } on FormatException catch (error) {
      setState(() => _inputError = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: Color(0xFFE2EAE5)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.plan.name,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${widget.plan.network.toUpperCase()} · '
                      '${widget.plan.planCode} · ${widget.plan.validity}'
                      '${widget.plan.active ? '' : ' · Inactive'}',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (!widget.plan.active) const Chip(label: Text('Inactive')),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = [
                _priceField(
                  controller: _regularController,
                  label: 'Regular price (₦)',
                ),
                _priceField(
                  controller: _specialController,
                  label: 'Special price (₦)',
                  hint: 'Leave blank to disable',
                ),
              ];
              if (constraints.maxWidth < 600) {
                return Column(
                  children: [fields[0], const SizedBox(height: 12), fields[1]],
                );
              }
              return Row(
                children: [
                  Expanded(child: fields[0]),
                  const SizedBox(width: 12),
                  Expanded(child: fields[1]),
                ],
              );
            },
          ),
          if (_inputError != null) ...[
            const SizedBox(height: 10),
            Text(
              _inputError!,
              style: const TextStyle(color: Color(0xFFB42318)),
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: widget.saving || !widget.plan.active ? null : _save,
              icon: widget.saving
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save prices'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _priceField({
    required TextEditingController controller,
    required String label,
    String? hint,
  }) => TextField(
    controller: controller,
    enabled: !widget.saving && widget.plan.active,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
    ],
    decoration: InputDecoration(labelText: label, hintText: hint),
  );
}

class _AdminUser {
  const _AdminUser({
    required this.uid,
    required this.fullName,
    required this.phoneNumber,
    required this.accountNumber,
    required this.isSpecialAccount,
  });

  final String uid;
  final String fullName;
  final String phoneNumber;
  final String accountNumber;
  final bool isSpecialAccount;

  factory _AdminUser.fromValue(Object? value) {
    if (value is! Map ||
        value['uid'] is! String ||
        value['fullName'] is! String ||
        value['phoneNumber'] is! String ||
        value['accountNumber'] is! String ||
        value['isSpecialAccount'] is! bool) {
      throw StateError('The user response is invalid.');
    }
    return _AdminUser(
      uid: value['uid'] as String,
      fullName: value['fullName'] as String,
      phoneNumber: value['phoneNumber'] as String,
      accountNumber: value['accountNumber'] as String,
      isSpecialAccount: value['isSpecialAccount'] as bool,
    );
  }
}

class _UserManagementPage extends StatefulWidget {
  const _UserManagementPage();

  @override
  State<_UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<_UserManagementPage> {
  final _searchController = TextEditingController();
  List<_AdminUser> _users = const [];
  String? _cursor;
  bool _hasNextPage = false;
  bool _loading = true;
  bool _searching = false;
  String? _error;
  final Set<String> _updating = {};

  @override
  void initState() {
    super.initState();
    _loadUsers(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers({required bool reset}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _adminFunctions
          .httpsCallable('listAdminUsers')
          .call({
            'limit': 25,
            if (!reset && _cursor != null) 'cursor': _cursor,
          });
      final data = response.data;
      if (data is! Map || data['users'] is! List) {
        throw StateError('The user list response is invalid.');
      }
      final users = (data['users'] as List)
          .map(_AdminUser.fromValue)
          .toList(growable: false);
      final next = data['nextCursor'];
      if (next != null && next is! String) {
        throw StateError('The user page cursor is invalid.');
      }
      if (mounted) {
        setState(() {
          _users = reset ? users : [..._users, ...users];
          _cursor = next as String?;
          _hasNextPage = next != null;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _searchUsers() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searching = false;
        _error = null;
      });
      await _loadUsers(reset: true);
      return;
    }
    setState(() {
      _loading = true;
      _searching = true;
      _error = null;
    });
    try {
      final response = await _adminFunctions
          .httpsCallable('searchAdminUsers')
          .call({'query': query});
      if (response.data is! List) {
        throw StateError('The user search response is invalid.');
      }
      final users = (response.data as List)
          .map(_AdminUser.fromValue)
          .toList(growable: false);
      if (mounted) {
        setState(() {
          _users = users;
          _cursor = null;
          _hasNextPage = false;
          _loading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _toggleSpecial(_AdminUser user) async {
    final becomingSpecial = !user.isSpecialAccount;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          becomingSpecial
              ? 'Make this a special account?'
              : 'Remove special-account status?',
        ),
        content: Text(
          'This changes the data price this customer receives on future '
          'purchases. Previous transactions will not change.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _updating.add(user.uid));
    try {
      await _adminFunctions.httpsCallable('setSpecialAccountStatus').call({
        'uid': user.uid,
        'isSpecialAccount': becomingSpecial,
      });
      if (mounted) {
        _showMessage(
          becomingSpecial
              ? 'Special-account status enabled.'
              : 'Special-account status removed.',
        );
        if (_searching) {
          await _searchUsers();
        } else {
          await _loadUsers(reset: true);
        }
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Could not update account: $error', isError: true);
      }
    } finally {
      if (mounted) setState(() => _updating.remove(user.uid));
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB42318) : _green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1180),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Customer accounts',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Search by exact phone number or user ID. Special status uses '
              'the shared special price for future data purchases.',
              style: TextStyle(color: _muted),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Phone number or user ID',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _searchUsers(),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _loading ? null : _searchUsers,
                  child: const Text('Search'),
                ),
                if (_searching) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Clear search',
                    onPressed: _loading
                        ? null
                        : () {
                            _searchController.clear();
                            _searchUsers();
                          },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: MaterialBanner(
                  content: Text(_error!),
                  actions: [
                    TextButton(
                      onPressed: _searching
                          ? _searchUsers
                          : () => _loadUsers(reset: true),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_users.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    _searching
                        ? 'No matching account found.'
                        : 'No customer accounts yet.',
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  itemCount: _users.length + (_hasNextPage ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index == _users.length) {
                      return Center(
                        child: OutlinedButton(
                          onPressed: _loading
                              ? null
                              : () => _loadUsers(reset: false),
                          child: const Text('Load more users'),
                        ),
                      );
                    }
                    final user = _users[index];
                    return _UserCard(
                      user: user,
                      updating: _updating.contains(user.uid),
                      onToggle: () => _toggleSpecial(user),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.updating,
    required this.onToggle,
  });

  final _AdminUser user;
  final bool updating;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: Color(0xFFE2EAE5)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.fullName.isEmpty ? 'Customer' : user.fullName,
                style: const TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  if (user.phoneNumber.isNotEmpty) user.phoneNumber,
                  if (user.accountNumber.isNotEmpty)
                    'Account ${user.accountNumber}',
                ].join(' · '),
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 4),
              SelectableText(
                'ID: ${user.uid}',
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          );
          final action = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Chip(
                label: Text(user.isSpecialAccount ? 'Special' : 'Regular'),
                backgroundColor: user.isSpecialAccount
                    ? const Color(0xFFE7F4EE)
                    : const Color(0xFFF0F2F1),
                side: BorderSide.none,
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: updating ? null : onToggle,
                child: updating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        user.isSpecialAccount
                            ? 'Remove special'
                            : 'Make special',
                      ),
              ),
            ],
          );
          if (constraints.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [details, const SizedBox(height: 12), action],
            );
          }
          return Row(
            children: [
              Expanded(child: details),
              const SizedBox(width: 16),
              action,
            ],
          );
        },
      ),
    ),
  );
}

class _LoadingPage extends StatelessWidget {
  const _LoadingPage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(message),
        ],
      ),
    ),
  );
}

class _MessagePage extends StatelessWidget {
  const _MessagePage({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  SelectableText(message, textAlign: TextAlign.center),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: onAction, child: Text(actionLabel)),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
