import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/src/google_fonts_base.dart' as gf;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vectorlab_cientside_flutter_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('VectorLab shell shows Study tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    gf.httpClient = _OutfitFontClient();

    await tester.pumpWidget(const ProviderScope(child: VectorLabApp()));
    await tester.pump();
    // Bootstrap reads storage and the demo catalog on real async work.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(seconds: 2));
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Study'), findsWidgets);
    expect(find.text('Community'), findsOneWidget);
    expect(find.text('Rankings'), findsOneWidget);
    expect(find.text('Exams'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });
}

/// Serves the real Outfit files. The widget test HTTP stack answers 400,
/// and google_fonts rejects any bytes whose hash does not match.
class _OutfitFontClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final name = request.url.pathSegments.last;
    final file = File('/tmp/vl-outfit-fonts/$name');
    if (!file.existsSync()) {
      return http.StreamedResponse(const Stream.empty(), 404);
    }
    final bytes = await file.readAsBytes();
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      200,
      contentLength: bytes.length,
      request: request,
    );
  }
}
