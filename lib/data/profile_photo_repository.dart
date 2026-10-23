part of '../main.dart';

abstract interface class ProfilePhotoRepository {
  Future<String?> loadPhotoPath();
  Future<String> savePhoto(String sourcePath);
  Future<void> removePhoto();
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
