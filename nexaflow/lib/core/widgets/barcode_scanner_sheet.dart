import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../utils/feedback_service.dart';

class BarcodeScannerSheet extends StatefulWidget {
  const BarcodeScannerSheet({
    super.key,
    this.title = 'مسح الباركود بالكاميرا',
  });

  final String title;

  static Future<String?> show(
    BuildContext context, {
    String title = 'مسح الباركود بالكاميرا',
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => BarcodeScannerSheet(title: title),
    );
  }

  @override
  State<BarcodeScannerSheet> createState() => _BarcodeScannerSheetState();
}

class _BarcodeScannerSheetState extends State<BarcodeScannerSheet> {
  static bool get _supportsCameraScanner =>
      kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.windows &&
          defaultTargetPlatform != TargetPlatform.linux);

  MobileScannerController? _controller;
  final TextEditingController _manualController = TextEditingController();
  bool _hasPopped = false;

  @override
  void initState() {
    super.initState();
    if (_supportsCameraScanner) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _manualController.dispose();
    super.dispose();
  }

  void _submitBarcode(String code) {
    final trimmed = code.trim();
    if (_hasPopped || trimmed.isEmpty) return;
    _hasPopped = true;
    FeedbackService.onBarcodeScanned();
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasCamera = _supportsCameraScanner && _controller != null;
    final displayTitle = !hasCamera && widget.title == 'مسح الباركود بالكاميرا'
        ? 'قراءة الباركود (قارئ USB / يدوي)'
        : widget.title;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  displayTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (hasCamera) ...[
                IconButton(
                  tooltip: 'الفلاش',
                  onPressed: () => _controller?.toggleTorch(),
                  icon: const Icon(Icons.flash_on_rounded),
                ),
                IconButton(
                  tooltip: 'تبديل الكاميرا',
                  onPressed: () => _controller?.switchCamera(),
                  icon: const Icon(Icons.cameraswitch_rounded),
                ),
              ],
              IconButton(
                tooltip: 'إغلاق',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (hasCamera)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 260,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _controller!,
                      onDetect: (capture) {
                        if (capture.barcodes.isEmpty) return;
                        final rawValue = capture.barcodes.first.rawValue;
                        if (rawValue != null && rawValue.trim().isNotEmpty) {
                          _submitBarcode(rawValue);
                        }
                      },
                    ),
                    Center(
                      child: Container(
                        width: 220,
                        height: 130,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Colors.lightGreenAccent,
                            width: 2.5,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.barcode_reader,
                    size: 36,
                    color: Color(0xFF1E3A8A),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'وضع الكمبيوتر: وجّه جهاز قارئ الباركود (USB) على الصنف مباشرة أو اكتب الرقم أدناه واضغط Enter.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _manualController,
                  autofocus: !hasCamera,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _submitBarcode,
                  decoration: InputDecoration(
                    labelText: hasCamera
                        ? 'أو أدخل رقم الباركود يدوياً'
                        : 'امسح بقارئ USB أو اكتب الباركود',
                    prefixIcon: const Icon(Icons.qr_code_rounded),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(88, 52),
                  ),
                  onPressed: () => _submitBarcode(_manualController.text),
                  child: const Text('تأكيد'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
