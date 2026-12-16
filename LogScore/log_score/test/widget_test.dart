//**************************************************************************
// Widget tests verifying responsive rendering across desktop and mobile,  *
// navigation across all 4 pages + drawer, interactive Wi-Fi Burst sim,    *
// /prva-pomoc mockup tab, Light/Dark toggle, QR cards, and author meta.   *
//**************************************************************************

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:log_score/config/app_config.dart';
import 'package:log_score/main.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  testWidgets(
      'LogScore Web izriše vse 4 strani, simulator, preklop teme in QR kode brez prelivov',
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
      expect(find.text(AppConfig.authorName), findsWidgets);
      expect(find.text(AppConfig.contactEmail), findsWidgets);
      expect(find.text('@${AppConfig.githubHandle}'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.takeException(), isNull);

      if (size.width >= 1080) {
        // 2. Navigacija na Sistem skupaj + interaktivna simulacija Wi-Fi Burst
        await tester.tap(find.byKey(const ValueKey('top_nav_ecosystem')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('SK-Evidenca in ZGS-Sodnik z roko v roki'), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Simuliraj Wi-Fi Burst'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 1200));
        expect(find.text('Hotspot prost (8/8)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. Navigacija na SK-Evidenca in zavihek /prva-pomoc
        await tester.tap(find.byKey(const ValueKey('top_nav_skEvidenca')));
        await tester.pumpAndSettle();
        expect(find.text('SK-Evidenca — Centralno tajništvo tekmovanja'), findsOneWidget);
        await tester.tap(find.text('Forma /prva-pomoc'));
        await tester.pumpAndSettle();
        expect(find.text('Spletna forma /prva-pomoc (100 % offline)'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 4. Navigacija na ZGS-Sodnik
        await tester.tap(find.byKey(const ValueKey('top_nav_zgsSodnik')));
        await tester.pumpAndSettle();
        expect(find.text('ZGS-Sodnik — Hitro in natančno ocenjevanje na terenu'), findsOneWidget);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(tester.takeException(), isNull);
      } else {
        // Preveri mobilni meni (Drawer) na ozkem zaslonu
        await tester.tap(find.byTooltip('Odpri meni'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SK-Evidenca').last);
        await tester.pumpAndSettle();
        expect(find.text('SK-Evidenca — Centralno tajništvo tekmovanja'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      // 5. Preizkusi preklop v Temni način
      await tester.tap(find.byIcon(Icons.dark_mode_outlined).first);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.light_mode_outlined), findsWidgets);
      expect(tester.takeException(), isNull);
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
