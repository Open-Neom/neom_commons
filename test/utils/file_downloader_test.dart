import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:neom_commons/utils/file_downloader.dart';
import 'package:neom_core/utils/platform/core_io.dart' show FileSystemEntityType;

void main() {
  group('FileDownloader.isSafeRemoteDownloadUrl', () {
    test('allows standard Firebase Storage URLs with encoded %2F object paths', () {
      const firebasePdfUrl =
          'https://firebasestorage.googleapis.com/v0/b/emxi-9c5b5.appspot.com/o/releaseItems%2FViabilidad%20de%20Unir%20Segmentos%20Sociales%20y%20Expansio%CC%81n.pdf?alt=media&token=60f057d6-4e40-444e-9175-d5c972695c77';
      const firebaseNestedImgUrl =
          'https://firebasestorage.googleapis.com/v0/b/gig-me-out.appspot.com/o/RehearsalRooms%2FMexico%2FSolaz%2Frecepcion.jpg?alt=media&token=144ec983';

      expect(FileDownloader.isSafeRemoteDownloadUrl(firebasePdfUrl), isTrue);
      expect(FileDownloader.isSafeRemoteDownloadUrl(firebaseNestedImgUrl), isTrue);
      expect(
        FileDownloader.sanitizeDownloadFileName(
          Uri.parse(firebasePdfUrl).path,
          defaultExtension: '.pdf',
        ),
        endsWith('.pdf'),
      );
      expect(
        FileDownloader.sanitizeDownloadFileName(
          Uri.parse(firebasePdfUrl).path,
          defaultExtension: '.pdf',
        ),
        isNot(contains('/')),
      );
    });

    test('still rejects path traversal, null bytes, backslashes, double-encoding and SSRF hosts', () {
      const malicious = [
        'https://firebasestorage.googleapis.com/v0/b/emxi/o/releaseItems%2F..%2Fsecret.pdf',
        'https://firebasestorage.googleapis.com/v0/b/emxi/o/..%2Fsecret.pdf',
        'https://firebasestorage.googleapis.com/v0/b/emxi/o/%2e%2e%2Fsecret.pdf',
        'https://example.com/../secret.pdf',
        'https://example.com/%2e%2e/secret.pdf',
        'https://example.com/a%00.pdf',
        'https://example.com/a%5cb.pdf',
        'https://example.com/%252e%252e/secret.pdf',
        'https://example.com/%252fsecret.pdf',
        'http://127.0.0.1/book.pdf',
        'http://169.254.169.254/latest/meta-data',
        'http://localhost/book.pdf',
        'file:///etc/passwd',
      ];
      for (final url in malicious) {
        expect(
          FileDownloader.isSafeRemoteDownloadUrl(url),
          isFalse,
          reason: 'Expected URL to be rejected: $url',
        );
      }
    });
  });

  group('FileDownloader.getPdfFromUrl redirects', () {
    test('follows safe HTTPS redirect and rejects redirect to loopback', () async {
      final safeClient = MockClient((request) async {
        if (request.url.host == 'archive.org') {
          return http.Response(
            '',
            302,
            headers: {
              'location':
                  'https://firebasestorage.googleapis.com/v0/b/emxi-9c5b5.appspot.com/o/releaseItems%2Fsample.pdf?alt=media&token=ok',
            },
          );
        }
        return http.Response.bytes(Uint8List.fromList('%PDF-1.4\n%%EOF'.codeUnits), 200);
      });

      final tempDir = await Future.value('/tmp');
      final file = await FileDownloader.getPdfFromUrl(
        'https://archive.org/download/book/sample.pdf',
        client: safeClient,
        targetDirectoryPath: tempDir,
      );
      expect(await file.exists(), isTrue);
      await file.delete();

      final ssrfRedirectClient = MockClient((request) async {
        return http.Response(
          '',
          302,
          headers: {'location': 'http://127.0.0.1/secret.pdf'},
        );
      });
      await expectLater(
        () => FileDownloader.getPdfFromUrl(
          'https://archive.org/download/book/bad.pdf',
          client: ssrfRedirectClient,
          targetDirectoryPath: tempDir,
        ),
        throwsException,
      );
    });
  });

  group('FileDownloader.hasUnsafeDestinationPath', () {
    test('allows Android /data/user/0 symlinked root and iOS /var/mobile container', () {
      FileSystemEntityType androidProbe(String path) {
        if (path == '/data/user/0' || path == '/var') {
          return FileSystemEntityType.link;
        }
        if (path.endsWith('.pdf')) return FileSystemEntityType.notFound;
        return FileSystemEntityType.directory;
      }

      const androidDocDir = '/data/user/0/org.emxi.app/app_flutter';
      const androidPdf = '$androidDocDir/releaseItems_ARDE.pdf';
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          androidPdf,
          trustedRoot: androidDocDir,
          typeProbe: androidProbe,
        ),
        isFalse,
      );
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          androidPdf,
          typeProbe: androidProbe,
        ),
        isFalse,
      );

      const androidSecondaryUserPdf =
          '/data/user/10/org.emxi.app/app_flutter/book.pdf';
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          androidSecondaryUserPdf,
          typeProbe: (p) => p == '/data/user/10'
              ? FileSystemEntityType.link
              : (p.endsWith('.pdf')
                  ? FileSystemEntityType.notFound
                  : FileSystemEntityType.directory),
        ),
        isFalse,
      );

      const iosDocDir =
          '/var/mobile/Containers/Data/Application/ABC-123/Documents';
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          '$iosDocDir/book.pdf',
          trustedRoot: iosDocDir,
          typeProbe: androidProbe,
        ),
        isFalse,
      );
    });

    test('still rejects symlinked child directories, symlink targets, and escapes below trustedRoot', () {
      const root = '/data/user/0/org.emxi.app/app_flutter';
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          '$root/evil_link/book.pdf',
          trustedRoot: root,
          typeProbe: (p) => p == '$root/evil_link'
              ? FileSystemEntityType.link
              : (p.endsWith('.pdf')
                  ? FileSystemEntityType.notFound
                  : FileSystemEntityType.directory),
        ),
        isTrue,
      );
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          '$root/book.pdf',
          trustedRoot: root,
          typeProbe: (p) => p == '$root/book.pdf'
              ? FileSystemEntityType.link
              : FileSystemEntityType.directory,
        ),
        isTrue,
      );
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          '/data/user/0/other.app/book.pdf',
          trustedRoot: root,
          typeProbe: (_) => FileSystemEntityType.notFound,
        ),
        isTrue,
      );
      expect(
        FileDownloader.hasUnsafeDestinationPath(
          '$root/../escape.pdf',
          trustedRoot: root,
          typeProbe: (_) => FileSystemEntityType.notFound,
        ),
        isTrue,
      );
    });
  });
}
