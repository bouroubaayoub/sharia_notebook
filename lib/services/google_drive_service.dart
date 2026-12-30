import 'dart:convert';
import 'dart:typed_data';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

class DriveBackupFile {
  final String id;
  final String name;
  final String createdTime;
  final int sizeBytes;

  const DriveBackupFile({
    required this.id,
    required this.name,
    required this.createdTime,
    required this.sizeBytes,
  });
}

/// Lightweight Google Drive REST API v3 client using free OAuth scopes.
/// Uses `drive.file` / `drive.appdata` so the app only accesses its own backups.
class GoogleDriveService {
  static const List<String> _scopes = [
    'https://www.googleapis.com/auth/drive.appdata',
  ];

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: _scopes);
  GoogleSignInAccount? _account;

  GoogleSignInAccount? get currentAccount => _account ?? _googleSignIn.currentUser;
  bool get isSignedIn => currentAccount != null;

  Future<GoogleSignInAccount?> signIn() async {
    _account = await _googleSignIn.signIn();
    return _account;
  }

  Future<GoogleSignInAccount?> signInSilently() async {
    try {
      _account = await _googleSignIn.signInSilently();
      return _account;
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    _account = null;
  }

  Future<Map<String, String>> _authHeaders() async {
    final user = currentAccount ?? await signInSilently();
    if (user == null) {
      throw StateError('يرجى تسجيل الدخول إلى حساب Google أولاً.');
    }
    return await user.authHeaders;
  }

  Future<List<DriveBackupFile>> listBackups() async {
    final headers = await _authHeaders();
    final uri = Uri.parse(
      'https://www.googleapis.com/drive/v3/files'
      '?spaces=appDataFolder'
      '&fields=files(id,name,createdTime,size)'
      '&orderBy=createdTime desc'
      '&pageSize=30',
    );
    final res = await http.get(uri, headers: headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('فشل جلب قائمة النسخ من Google Drive (${res.statusCode}).');
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final files = (decoded['files'] as List? ?? []);
    return files.map((f) {
      final m = Map<String, dynamic>.from(f as Map);
      return DriveBackupFile(
        id: (m['id'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        createdTime: (m['createdTime'] as String?) ?? '',
        sizeBytes: int.tryParse((m['size'] ?? '0').toString()) ?? 0,
      );
    }).toList();
  }

  Future<DriveBackupFile> uploadBackup({
    required String fileName,
    required Uint8List zipBytes,
  }) async {
    final headers = await _authHeaders();
    final boundary = 'sharia_backup_${DateTime.now().millisecondsSinceEpoch}';
    final metadata = jsonEncode({
      'name': fileName,
      'parents': ['appDataFolder'],
      'mimeType': 'application/zip',
    });

    final body = <int>[
      ...utf8.encode('--$boundary\r\n'),
      ...utf8.encode('Content-Type: application/json; charset=UTF-8\r\n\r\n'),
      ...utf8.encode(metadata),
      ...utf8.encode('\r\n--$boundary\r\n'),
      ...utf8.encode('Content-Type: application/zip\r\n\r\n'),
      ...zipBytes,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];

    final uri = Uri.parse(
      'https://www.googleapis.com/upload/drive/v3/files'
      '?uploadType=multipart&fields=id,name,createdTime,size',
    );
    final res = await http.post(
      uri,
      headers: {
        ...headers,
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: body,
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('فشل رفع النسخة إلى Google Drive (${res.statusCode}).');
    }

    final m = jsonDecode(res.body) as Map<String, dynamic>;
    return DriveBackupFile(
      id: (m['id'] as String?) ?? '',
      name: (m['name'] as String?) ?? fileName,
      createdTime: (m['createdTime'] as String?) ?? DateTime.now().toIso8601String(),
      sizeBytes: int.tryParse((m['size'] ?? zipBytes.length.toString()).toString()) ?? zipBytes.length,
    );
  }

  Future<Uint8List> downloadBackup(String fileId) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId?alt=media');
    final res = await http.get(uri, headers: headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('فشل تنزيل النسخة من Google Drive (${res.statusCode}).');
    }
    return res.bodyBytes;
  }

  Future<void> deleteBackup(String fileId) async {
    final headers = await _authHeaders();
    final uri = Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId');
    final res = await http.delete(uri, headers: headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('فشل حذف النسخة القديمة من Google Drive (${res.statusCode}).');
    }
  }

  /// Keeps only the most recent [keepLast] backups on Google Drive.
  Future<void> pruneOldBackups({int keepLast = 7}) async {
    final files = await listBackups();
    if (files.length <= keepLast) return;
    for (int i = keepLast; i < files.length; i++) {
      try {
        await deleteBackup(files[i].id);
      } catch (_) {
        // Best-effort pruning; do not fail the newly uploaded backup.
      }
    }
  }
}

class HttpException implements Exception {
  final String message;
  const HttpException(this.message);

  @override
  String toString() => message;
}
