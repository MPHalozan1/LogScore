//**************************************************************************
// Widget tests verifying responsive rendering, navigation across all 4    *
// pages, Light/Dark theme toggling, QR download card, and author metadata.*
//**************************************************************************

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:log_score/config/app_config.dart';
import 'package:log_score/main.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets(
      'LogScore Web izriše vse 4 strani, preklop teme, QR kodo in kontakt brez prelivov',
      (WidgetTester tester) async {
    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(LogScoreWebApp(key: ValueKey(size)));
      await tester.pumpAndSettle();

      // 1. Preveri začetno stran (Domov)
      expect(
        find.text('LogScore — Sodoben offline sistem za vodenje gozdarskih tekmovanj'),
        findsOneWidget,
      );
      expect(find.text(AppConfig.authorName), findsOneWidget);
      expect(find.text(AppConfig.contactEmail), findsOneWidget);
      expect(find.text('@${AppConfig.githubHandle}'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. Navigiraj na stran Sistem skupaj (samo na širokem zaslonu prek gumbov v glavi)
      if (size.width >= 880) {
        await tester.tap(find.text('Sistem skupaj').first);
        // EcosystemPage vsebuje neskončno animacijo mostu sinhronizacije, zato uporabimo fiksni korak.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('SK-Evidenca in ZGS-Sodnik z roko v roki'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('SK-Evidenca').first);
        await tester.pumpAndSettle();
        expect(find.text('SK-Evidenca — Centralno tajništvo tekmovanja'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('ZGS-Sodnik').first);
        await tester.pumpAndSettle();
        expect(find.text('ZGS-Sodnik — Hitro in natančno ocenjevanje na terenu'), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      // 3. Preizkusi preklop v Temni način
      await tester.tap(find.byIcon(Icons.dark_mode_outlined).first);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.light_mode_outlined), findsWidgets);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
