import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'join_link.dart';

/// Full-screen camera scanner for the `sangmorse://join` QR code.
///
/// Pops with the parsed [JoinLink] as soon as a valid code is found. Invalid
/// barcodes are ignored so the camera can stay open until the teacher's code
/// appears in the frame.
class QrScanScreen extends StatefulWidget {
  /// Creates the scanner.
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  bool _handled = false;

  void _onDetect(BarcodeCapture capture) {
    if (_handled || !mounted) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null) continue;
      final link = JoinLink.parse(value);
      if (link == null) continue;
      _handled = true;
      Navigator.of(context).pop(link);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Quét mã QR ca thi')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(onDetect: _onDetect),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: theme.colorScheme.primary,
                    width: 3,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Đưa mã QR do giáo viên cung cấp vào khung. '
                'Mã đúng sẽ tự điền máy chủ, cổng và mã ca thi.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
