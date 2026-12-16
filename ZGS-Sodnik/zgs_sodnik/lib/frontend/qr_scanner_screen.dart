// ============================================================================
// FILE: zgs_sodnik/lib/frontend/qr_scanner_screen.dart
// ROLE: Full-screen camera QR scanner that decodes SK-Evidenca connection payloads
//       ({"ip": "...", "port": 8080, "pin": "..."}) and returns them to setup.
// LAYER & APP: ZGS-Sodnik, Frontend
// INBOUND CONNECTIONS:
//   - lib/frontend/povezava_frontend.dart (_PovezavaZaslonState._skenirajQr pushes QrScannerScreen)
// OUTBOUND CONNECTIONS:
//   - lib/backend/povezava_backend.dart (PovezavaProvider.parsirajQrKodo)
//   - lib/frontend/editorial_theme.dart (EditorialMobilePalette.of)
//   - package:mobile_scanner/mobile_scanner.dart (MobileScanner, MobileScannerController)
// CROSS-APP LINKS:
//   - SK-Evidenca: lib/backend/local_server.dart (LocalHttpServer.judgeQrPayload encodes {'ip', 'port', 'pin'})
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../backend/povezava_backend.dart';
import 'editorial_theme.dart';

//******************************************************************************
// Full-screen camera QR scanner that decodes unified SK-Evidenca onboarding  *
// payloads (IP, port, PIN, Wi-Fi Hotspot, judge profile and signature) and    *
// returns a ParsedUnifiedQr record via Navigator.pop to PovezavaZaslon.       *
//******************************************************************************
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

// Owns MobileScannerController lifecycle, torch toggle state, single-shot scan guard
// (_obdelano), and invalid-QR inline error banner (_napakaBranja).
class _QrScannerScreenState extends State<QrScannerScreen> {
  // Configured with DetectionSpeed.noDuplicates to avoid flooding _obdelajZaznavo.
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  // Prevents double Navigator.pop if multiple frames detect the same QR code before pop completes.
  bool _obdelano = false;
  bool _svetilka = false;
  String? _napakaBranja;

  @override
  void dispose() {
    // Release native camera & barcode analyzer resources when leaving the screen.
    _controller.dispose();
    super.dispose();
  }

  // Callback for MobileScanner.onDetect: iterates detected barcodes, parses JSON via
  // PovezavaProvider.parsirajQrKodo, triggers haptic feedback, and pops the parsed record
  // back to _PovezavaZaslonState._skenirajQr; shows inline error if QR format does not match.
  void _obdelajZaznavo(BarcodeCapture capture) {
    if (_obdelano) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.isEmpty) continue;
      final parsed = PovezavaProvider.parsirajQrKodo(raw);
      if (parsed != null) {
        _obdelano = true;
        HapticFeedback.mediumImpact();
        Navigator.pop(context, parsed);
        return;
      } else {
        setState(() {
          _napakaBranja =
              'Zaznana QR koda ni povezovalna koda SK-Evidence (pričakovan JSON z IP, vrati in PIN).';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = EditorialMobilePalette.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Skeniraj QR kodo SK-Evidence',
          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: _svetilka ? 'Izklopi svetilko' : 'Vklopi svetilko',
            icon: Icon(_svetilka ? Icons.flash_on_rounded : Icons.flash_off_rounded),
            onPressed: () async {
              try {
                await _controller.toggleTorch();
                if (mounted) {
                  setState(() => _svetilka = !_svetilka);
                }
              } catch (_) {
                // Ignore torch errors on devices without flash hardware.
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Live camera feed with graceful fallback if camera permission is denied.
          MobileScanner(
            controller: _controller,
            onDetect: _obdelajZaznavo,
            errorBuilder: (ctx, error, child) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.videocam_off_outlined, size: 48, color: pal.danger),
                      const SizedBox(height: 12),
                      Text(
                        'Kamera ni dostopna ali dovoljenje ni odobreno.\nIP, vrata in PIN lahko vnesete tudi ročno.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: pal.textPrimary, fontSize: 14),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Nazaj na ročni vnos'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          // Okvir za usmerjanje QR kode
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: pal.primary, width: 3),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 28,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: pal.surface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _napakaBranja != null ? pal.danger : pal.border),
              ),
              child: Text(
                _napakaBranja ??
                    'Usmerite kamero v povezovalno QR kodo v zavihku Strežnik / PIN na računalniku.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _napakaBranja != null ? pal.danger : pal.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
