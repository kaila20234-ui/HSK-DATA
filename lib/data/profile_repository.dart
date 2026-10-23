part of '../main.dart';

class ProfileDetails {
  const ProfileDetails({
    required this.fullName,
    this.email,
    this.dateOfBirth,
    this.gender,
    this.address,
    this.phoneNumber,
    this.accountNumber,
  });

  final String fullName;
  final String? email;
  final DateTime? dateOfBirth;
  final String? gender;
  final String? address;
  final String? phoneNumber;
  final String? accountNumber;

  Map<String, String> toCallableData() => {
    'fullName': fullName.trim(),
    'email': email?.trim() ?? '',
    'dateOfBirth': dateOfBirth == null ? '' : _formatProfileDate(dateOfBirth!),
    'gender': gender ?? '',
    'address': address?.trim() ?? '',
  };

  static ProfileDetails fromCallableData(Map<Object?, Object?> data) {
    final rawDate = data['dateOfBirth'];
    final fullName = data['fullName'];
    if (fullName is! String) {
      throw StateError('The profile service returned an invalid full name.');
    }
    return ProfileDetails(
      fullName: fullName,
      email: _stringOrNull(data['email']),
      dateOfBirth: rawDate is String && rawDate.isNotEmpty
          ? DateTime.tryParse(rawDate)
          : null,
      gender: _stringOrNull(data['gender']),
      address: _stringOrNull(data['address']),
      phoneNumber: _stringOrNull(data['phoneNumber']),
      accountNumber: _stringOrNull(data['accountNumber']),
    );
  }
}

String? _stringOrNull(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return value;
}

String _formatProfileDate(DateTime value) {
  final date = value.toLocal();
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

abstract interface class ProfileRepository {
  Future<ProfileDetails> getProfile();
  Future<ProfileDetails> updateProfile(ProfileDetails details);
}

class FirebaseProfileRepository implements ProfileRepository {
  FirebaseProfileRepository({FirebaseFunctions? functions})
    : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<ProfileDetails> getProfile() async {
    final result = await _functions.httpsCallable('getProfile').call();
    final data = result.data;
    if (data is! Map) {
      throw StateError('The profile service returned an invalid response.');
    }
    return ProfileDetails.fromCallableData(data);
  }

  @override
  Future<ProfileDetails> updateProfile(ProfileDetails details) async {
    final result = await _functions
        .httpsCallable('updateProfile')
        .call(details.toCallableData());
    final data = result.data;
    if (data is! Map) {
      throw StateError('The profile service returned an invalid response.');
    }
    return ProfileDetails.fromCallableData(data);
  }
}

class InMemoryProfileRepository implements ProfileRepository {
  static ProfileDetails _sampleProfile = const ProfileDetails(
    fullName: 'Ada Okafor',
    email: 'ada@example.com',
    dateOfBirth: null,
    gender: 'female',
    address: 'Lagos, Nigeria',
    phoneNumber: '+234 801 234 5678',
    accountNumber: 'DEMO-1000000001',
  );

  @override
  Future<ProfileDetails> getProfile() async => _sampleProfile;

  @override
  Future<ProfileDetails> updateProfile(ProfileDetails details) async {
    _sampleProfile = ProfileDetails(
      fullName: details.fullName,
      email: details.email,
      dateOfBirth: details.dateOfBirth,
      gender: details.gender,
      address: details.address,
      phoneNumber: _sampleProfile.phoneNumber,
      accountNumber: _sampleProfile.accountNumber,
    );
    return _sampleProfile;
  }
}

class ProfileController extends ChangeNotifier {
  ProfileController({required this.repository});

  final ProfileRepository repository;
  ProfileDetails? _profile;
  Object? _loadError;
  bool _loading = true;
  bool _loaded = false;

  ProfileDetails? get profile => _profile;
  Object? get loadError => _loadError;
  bool get isLoading => _loading;
  bool get hasLoaded => _loaded;

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      _profile = await repository.getProfile();
      _loaded = true;
    } catch (error) {
      _loadError = error;
      _loaded = false;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<ProfileDetails> updateProfile(ProfileDetails details) async {
    final saved = await repository.updateProfile(details);
    _profile = saved;
    _loaded = true;
    _loadError = null;
    notifyListeners();
    return saved;
  }

  void clear() {
    _profile = null;
    _loadError = null;
    _loading = false;
    _loaded = false;
    notifyListeners();
  }
}
