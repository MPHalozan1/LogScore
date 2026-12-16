// ============================================================================
// FILE: lib/backend.dart
// ROLE: Javna izvozna (barrel) datoteka celotne zaledne logike SK-Evidence.
//       Združuje izvoze podatkovnih modelov, pravilniških konstant, lokalnega
//       Hotspot HTTP strežnika, upravljalca stanja ter izvoznikov Excel in PDF.
// LAYER & APP: SK-Evidenca, Barrel (Backend Public Exports)
// INBOUND CONNECTIONS:
//   - lib/main.dart (import 'backend.dart' -> TekmovanjeProvider, GostotaTabel)
//   - test/logscore_qa_suite_test.dart (package:gozdarska_evidenca/backend.dart)
//   - test/server_api_test.dart (package:gozdarska_evidenca/backend.dart)
//   - test/widget_test.dart (package:gozdarska_evidenca/backend.dart)
// OUTBOUND CONNECTIONS (re-exports):
//   - lib/backend/excel_exporter.dart (ExcelExporter)
//   - lib/backend/local_server.dart (LocalServerManager, RezultatObdelave)
//   - lib/backend/models.dart (KonfiguracijaTekmovanja, PredlogaPravil, Oseba,
//     SodnikZGS, TehnicniPregledZage, ZapisnikDiscipline, Tekmovalec,
//     ZadnjiLiveRezultat, DnevnikVnosa, NetworkInterfaceInfo, PovezanaNaprava,
//     Tekmovanje)
//   - lib/backend/pdf_exporter.dart (PdfExporter)
//   - lib/backend/pravilnik_presets.dart (TipTekmovanja, KategorijaTekmovalca,
//     VrstaDokumenta, GostotaTabel, konstante disciplin, Preglednica 2, izjava,
//     normalizatorji in primerjalniki razvrščanja)
//   - lib/backend/tekmovanje_provider.dart (TekmovanjeProvider)
// CROSS-APP LINKS: Posredno izpostavlja vse modele in HTTP API pogodbe,
//   ki komunicirajo z ZGS-Sodnik prek LocalServerManager.
// ============================================================================
//**************
// lib/backend.dart *
// Izvozna datoteka celotne zaledne logike (strežnik, provider, Excel, PDF) *
//**************

export 'backend/database_helper.dart';
export 'backend/excel_exporter.dart';
export 'backend/hotspot_manager.dart';
export 'backend/local_server.dart';
export 'backend/models.dart';
export 'backend/pdf_exporter.dart';
export 'backend/pravilnik_presets.dart';
export 'backend/signature_vector_codec.dart';
export 'backend/tekmovanje_provider.dart';
