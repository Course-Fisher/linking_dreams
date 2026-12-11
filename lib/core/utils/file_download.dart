import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import 'logger.dart';

/// Downloads a class file (assignment attachment, resource) to the device.
///
/// The file is fetched, then handed to the system save dialog under its own
/// name — the way into Downloads / Files on both platforms without a storage
/// permission (the same route the invoice uses). [openFile] then hands the
/// bytes to the system share sheet, whose "Open in …" targets are the
/// installed viewers.
abstract final class FileDownload {
  const FileDownload._();

  /// A bare client: file URLs are absolute (Cloudinary and the like), and the
  /// API client would attach the student's bearer token to a third-party host.
  static final Dio _dio = Dio(
    BaseOptions(
      responseType: ResponseType.bytes,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 2),
    ),
  );

  /// Fetches [url]. Reports progress as 0–1 when the size is known. Throws on
  /// failure.
  static Future<Uint8List> fetch(
    String url, {
    ValueChanged<double>? onProgress,
  }) async {
    final response = await _dio.get<List<int>>(
      url,
      onReceiveProgress: (received, total) {
        if (total > 0) onProgress?.call(received / total);
      },
    );
    final data = response.data;
    if (data == null) throw StateError('Empty download from $url');
    return data is Uint8List ? data : Uint8List.fromList(data);
  }

  /// Opens the system save dialog for [bytes] as [fileName]. Returns the saved
  /// path, or null when the student backed out.
  static Future<String?> save(Uint8List bytes, {required String fileName}) {
    final ext = _extension(fileName);
    return FilePicker.saveFile(
      dialogTitle: 'Save file',
      fileName: fileName,
      type: ext == null ? FileType.any : FileType.custom,
      allowedExtensions: ext == null ? null : [ext],
      bytes: bytes,
    );
  }

  /// Offers [bytes] to the apps that can open it.
  static Future<void> openFile(
    Uint8List bytes, {
    required String fileName,
    String? mimeType,
    Rect? origin,
  }) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
          fileNameOverrides: [fileName],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e, st) {
      AppLogger.e('Open file failed', name: 'FILES', error: e, stackTrace: st);
      rethrow;
    }
  }

  static String? _extension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) return null;
    final ext = fileName.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext) ? ext : null;
  }

  /// A file name worth saving under: [name] when it has one, else the URL's
  /// last segment.
  static String fileNameFor(String url, {String? name}) {
    final given = name?.trim();
    if (given != null && given.isNotEmpty) return given;
    final segments = Uri.tryParse(url)?.pathSegments ?? const [];
    final last = segments.isNotEmpty ? segments.last : '';
    return last.isNotEmpty ? Uri.decodeComponent(last) : 'download';
  }
}
