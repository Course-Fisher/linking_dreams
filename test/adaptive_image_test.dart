// Smoke test for AdaptiveImage: builds it across every source/fallback mode and
// asserts it renders something without throwing. Network bytes never actually
// load in a test binding, so these exercise detection, the loading/placeholder
// fallbacks, and the decoration wrappers rather than real image decode.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:linking_dreams/config/feature_custom_widgets/adaptive_image.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: Center(child: child))),
  );
  await tester.pump();
}

void main() {
  testWidgets('null url shows the built-in placeholder, no throw', (
    tester,
  ) async {
    await _pump(tester, const AdaptiveImage(imageUrl: null, width: 40, height: 40));
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('null url with icon renders the icon fallback', (tester) async {
    await _pump(tester, const AdaptiveImage(imageUrl: null, icon: Icons.person));
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('network url renders its fallback chain without throwing', (
    tester,
  ) async {
    // In the test binding network loads return HTTP 400, so this exercises the
    // load → error → placeholder path. Either a spinner (mid-load) or the
    // placeholder glyph is acceptable; what matters is nothing throws.
    await _pump(
      tester,
      const AdaptiveImage(imageUrl: 'https://example.com/a.png', width: 50, height: 50),
    );
    await tester.pump(const Duration(milliseconds: 100));
    // Raster path mounts a real Image; the load resolves to error → placeholder
    // asynchronously. What we assert here is that building/mounting never throws.
    expect(find.byType(Image), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('circle + border decoration wraps without throwing', (
    tester,
  ) async {
    await _pump(
      tester,
      AdaptiveImage(
        imageUrl: 'https://example.com/a.jpg',
        width: 60,
        height: 60,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        onTap: () {},
        semanticLabel: 'avatar',
      ),
    );
    expect(find.byType(ClipOval), findsOneWidget);
    expect(find.byType(GestureDetector), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('source & render detection classify correctly', () {
    expect(
      AdaptiveImage.resolveSourceType('https://x.com/a.png'),
      ImageSourceType.network,
    );
    expect(
      AdaptiveImage.resolveSourceType('assets/img/a.png'),
      ImageSourceType.asset,
    );
    expect(
      AdaptiveImage.resolveSourceType('/var/tmp/a.png'),
      ImageSourceType.file,
    );
    expect(
      AdaptiveImage.resolveSourceType('data:image/png;base64,AAAA'),
      ImageSourceType.base64,
    );
    expect(
      AdaptiveImage.resolveRenderType('https://x.com/logo.svg'),
      ImageRenderType.vector,
    );
    expect(
      AdaptiveImage.resolveRenderType('https://x.com/logo.png'),
      ImageRenderType.raster,
    );
    // A real asset path must NOT be misread as base64.
    expect(
      AdaptiveImage.resolveSourceType('assets/brands/google.svg'),
      ImageSourceType.asset,
    );
  });
}
