import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DraftPhotoFileSystem {
  const DraftPhotoFileSystem({
    this.documentsDirectory,
    required this.copy,
    required this.exists,
    required this.delete,
  });

  final Future<Directory> Function()? documentsDirectory;
  final Future<File> Function(File source, File destination) copy;
  final Future<bool> Function(String path) exists;
  final Future<void> Function(File photo) delete;
}

class RestoredReportDraft {
  const RestoredReportDraft({
    required this.description,
    this.categoryId,
    this.photo,
    this.missingPhoto = false,
  });

  final String description;
  final String? categoryId;
  final XFile? photo;
  final bool missingPhoto;
}

/// Utilitas baca/tulis draf laporan & berkas foto lokal di perangkat.
class ReportDraftStorage {
  const ReportDraftStorage({
    required this.userUid,
    required this.locationId,
    this.draftDirectoryProvider,
    this.fileSystem,
  });

  final String userUid;
  final String locationId;
  final Future<Directory> Function()? draftDirectoryProvider;
  final DraftPhotoFileSystem? fileSystem;

  String get draftKey => 'report_draft_${userUid}_$locationId';

  String get _safeBaseName =>
      '${userUid}_$locationId'.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<Directory> draftPhotoDirectory() async {
    final provider = draftDirectoryProvider ?? fileSystem?.documentsDirectory;
    final documentsDirectory = provider == null
        ? await getApplicationDocumentsDirectory()
        : await provider();
    return Directory(
      '${documentsDirectory.path}${Platform.pathSeparator}report_drafts',
    );
  }

  static bool isInsideDirectory(File file, Directory directory) {
    final dirPath = directory.absolute.path;
    final prefix = dirPath.endsWith(Platform.pathSeparator)
        ? dirPath
        : '$dirPath${Platform.pathSeparator}';
    return file.absolute.path.startsWith(prefix);
  }

  Future<File> persistDraftPhoto(
    XFile photo, {
    bool forceNewFile = false,
    String? previousPhotoPath,
    int photoRevision = 0,
  }) async {
    final directory = await draftPhotoDirectory();
    final safeName = _safeBaseName;
    final legacyDestination = File(
      '${directory.path}${Platform.pathSeparator}$safeName.jpg',
    );
    final source = File(photo.path);
    final customFs = fileSystem;
    if (customFs != null) {
      return customFs.copy(source, legacyDestination);
    }

    await directory.create(recursive: true);
    if (!await source.exists()) {
      throw FileSystemException(
        'File foto tidak ditemukan untuk disimpan sebagai draf.',
        photo.path,
      );
    }
    if (!forceNewFile && isInsideDirectory(source, directory)) {
      return source;
    }

    final uniqueName =
        '${safeName}_${DateTime.now().microsecondsSinceEpoch}_${photoRevision + 1}.jpg';
    final destination = File(
      '${directory.path}${Platform.pathSeparator}$uniqueName',
    );
    if (source.absolute.path != destination.absolute.path) {
      await source.copy(destination.path);
    }
    if (previousPhotoPath != null &&
        previousPhotoPath != destination.path &&
        isInsideDirectory(File(previousPhotoPath), directory)) {
      try {
        final previousFile = File(previousPhotoPath);
        if (await previousFile.exists()) {
          await previousFile.delete();
        }
      } catch (_) {}
    }
    if (legacyDestination.absolute.path != destination.absolute.path) {
      try {
        if (await legacyDestination.exists()) {
          await legacyDestination.delete();
        }
      } catch (_) {}
    }
    return destination;
  }

  Future<void> deleteDraftPhoto({String? currentPhotoPath}) async {
    final directory = await draftPhotoDirectory();
    final legacyPhoto = File(
      '${directory.path}${Platform.pathSeparator}$_safeBaseName.jpg',
    );
    final customFs = fileSystem;
    if (customFs != null) {
      await customFs.delete(legacyPhoto);
      return;
    }
    if (currentPhotoPath != null && currentPhotoPath.isNotEmpty) {
      final currentFile = File(currentPhotoPath);
      if (isInsideDirectory(currentFile, directory) &&
          await currentFile.exists()) {
        await currentFile.delete();
      }
    }
    if (await legacyPhoto.exists()) await legacyPhoto.delete();
  }

  Future<RestoredReportDraft?> restoreDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final rawDraft = prefs.getString(draftKey);
    if (rawDraft == null) return null;

    final decoded = jsonDecode(rawDraft);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format draf tidak valid.');
    }
    final description = decoded['description'];
    final categoryId = decoded['category_id'];
    final photoPath = decoded['photo_path'];
    if (description is! String ||
        (categoryId != null && categoryId is! String) ||
        (photoPath != null && photoPath is! String)) {
      throw const FormatException('Data draf tidak valid.');
    }

    XFile? savedPhoto;
    var missingPhoto = false;
    if (photoPath is String && photoPath.isNotEmpty) {
      final exists =
          await (fileSystem?.exists(photoPath) ?? File(photoPath).exists());
      if (exists) {
        savedPhoto = XFile(photoPath);
      } else {
        missingPhoto = true;
      }
    }

    if (missingPhoto) {
      await prefs.setString(
        draftKey,
        jsonEncode({
          'description': description,
          'category_id': categoryId,
          'photo_path': null,
        }),
      );
    }

    return RestoredReportDraft(
      description: description,
      categoryId: categoryId as String?,
      photo: savedPhoto,
      missingPhoto: missingPhoto,
    );
  }

  Future<void> saveDraftJson({
    required String description,
    required String? categoryId,
    required String? photoPath,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      draftKey,
      jsonEncode({
        'description': description,
        'category_id': categoryId,
        'photo_path': photoPath,
      }),
    );
  }

  Future<void> clearDraftPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(draftKey);
  }
}
