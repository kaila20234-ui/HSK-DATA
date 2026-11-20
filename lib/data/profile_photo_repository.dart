part of '../main.dart';

abstract interface class ProfilePhotoRepository {
  Future<String?> loadPhotoPath();
  Future<String> savePhoto(String sourcePath);
  Future<void> removePhoto();
}

class ProfilePhotoController extends ChangeNotifier {
  ProfilePhotoController({required this.repository});

  final ProfilePhotoRepository repository;
  String? _photoPath;
  Object? _loadError;
  bool _loading = true;

  String? get photoPath => _photoPath;
  Object? get loadError => _loadError;
  bool get isLoading => _loading;

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      _photoPath = await repository.loadPhotoPath();
    } catch (error) {
      _loadError = error;
      rethrow;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<String> savePhoto(String sourcePath) async {
    final path = await repository.savePhoto(sourcePath);
    _photoPath = path;
    notifyListeners();
    return path;
  }

  Future<void> removePhoto() async {
    await repository.removePhoto();
    _photoPath = null;
    notifyListeners();
  }
}

class LocalProfilePhotoRepository implements ProfilePhotoRepository {
  const LocalProfilePhotoRepository();

  Future<File> _photoFile() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${documents.path}${Platform.pathSeparator}profile',
    );
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}avatar.jpg');
  }

  @override
  Future<String?> loadPhotoPath() async {
    final file = await _photoFile();
    return await file.exists() ? file.path : null;
  }

  @override
  Future<String> savePhoto(String sourcePath) async {
    final target = await _photoFile();
    await File(sourcePath).copy(target.path);
    return target.path;
  }

  @override
  Future<void> removePhoto() async {
    final file = await _photoFile();
    if (await file.exists()) await file.delete();
  }
}

class InMemoryProfilePhotoRepository implements ProfilePhotoRepository {
  String? _photoPath;

  @override
  Future<String?> loadPhotoPath() async => _photoPath;

  @override
  Future<String> savePhoto(String sourcePath) async {
    _photoPath = sourcePath;
    return sourcePath;
  }

  @override
  Future<void> removePhoto() async {
    _photoPath = null;
  }
}

class FirebaseProfilePhotoRepository implements ProfilePhotoRepository {
  FirebaseProfilePhotoRepository({FirebaseStorage? storage, FirebaseAuth? auth})
    : _storage = storage ?? FirebaseStorage.instance,
      _auth = auth ?? FirebaseAuth.instance;

  static const _maxPhotoBytes = 5 * 1024 * 1024;
  final FirebaseStorage _storage;
  final FirebaseAuth _auth;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Sign in before accessing your profile photo.');
    }
    return uid;
  }

  Reference _photoReference(String uid) =>
      _storage.ref().child('users/$uid/profile/avatar');

  Future<Directory> _cacheDirectory(String uid) async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      '${documents.path}${Platform.pathSeparator}profile'
      '${Platform.pathSeparator}$uid',
    );
    await directory.create(recursive: true);
    return directory;
  }

  String? _extensionForContentType(String? contentType) =>
      switch (contentType) {
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        _ => null,
      };

  String? _contentTypeForBytes(List<int> bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0d &&
        bytes[5] == 0x0a &&
        bytes[6] == 0x1a &&
        bytes[7] == 0x0a) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  @override
  Future<String?> loadPhotoPath() async {
    final uid = _uid;
    final reference = _photoReference(uid);
    try {
      final metadata = await reference.getMetadata();
      final extension = _extensionForContentType(metadata.contentType);
      if (extension == null) {
        throw StateError('The stored profile photo has an unsupported type.');
      }
      final bytes = await reference.getData(_maxPhotoBytes);
      if (bytes == null) {
        throw StateError('The profile photo could not be downloaded.');
      }
      final contentType = _contentTypeForBytes(bytes);
      if (contentType != metadata.contentType) {
        throw StateError('The stored profile photo content is invalid.');
      }
      final directory = await _cacheDirectory(uid);
      final file = File(
        '${directory.path}${Platform.pathSeparator}avatar.$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } on FirebaseException catch (error) {
      if (error.code == 'object-not-found') return null;
      rethrow;
    }
  }

  @override
  Future<String> savePhoto(String sourcePath) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    if (bytes.isEmpty || bytes.length > _maxPhotoBytes) {
      throw ArgumentError.value(
        bytes.length,
        'sourcePath',
        'Profile photos must be 5 MB or smaller.',
      );
    }
    final contentType = _contentTypeForBytes(bytes);
    final extension = _extensionForContentType(contentType);
    if (contentType == null || extension == null) {
      throw ArgumentError.value(
        sourcePath,
        'sourcePath',
        'Profile photos must be JPEG, PNG, or WebP images.',
      );
    }
    final uid = _uid;
    await _photoReference(
      uid,
    ).putData(bytes, SettableMetadata(contentType: contentType));
    final directory = await _cacheDirectory(uid);
    final file = File(
      '${directory.path}${Platform.pathSeparator}avatar.$extension',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<void> removePhoto() async {
    final uid = _uid;
    try {
      await _photoReference(uid).delete();
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
    }
    final directory = await _cacheDirectory(uid);
    for (final extension in ['jpg', 'png', 'webp']) {
      final file = File(
        '${directory.path}${Platform.pathSeparator}avatar.$extension',
      );
      if (await file.exists()) await file.delete();
    }
  }
}
