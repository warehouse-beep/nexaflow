import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../constants/app_constants.dart';
import '../errors/app_exception.dart';

abstract final class ImageCompressor {
  static const int _desktopMaxRawImageBytes = 1024 * 1024;

  static bool get _isDesktopWithoutNativeCompress =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);

  static Future<Uint8List> compressToMax80Kb(XFile file) async {
    final originalBytes = await file.readAsBytes();
    if (originalBytes.isEmpty) {
      throw const AppException('الملف المختار فارغ أو تالف.');
    }

    if (originalBytes.lengthInBytes <= AppConstants.maxCompressedImageBytes) {
      return originalBytes;
    }

    if (_isDesktopWithoutNativeCompress) {
      if (originalBytes.lengthInBytes <= _desktopMaxRawImageBytes) {
        return originalBytes;
      }
      throw const AppException(
        'على نسخة الكمبيوتر يرجى اختيار صورة بحجم أقل من 1 ميجابايت.',
      );
    }

    Uint8List currentBytes = originalBytes;
    const List<int> dimensions = [1200, 960, 768, 600, 480];
    const List<int> qualities = [75, 60, 45, 30, 20];

    try {
      for (final maxDim in dimensions) {
        for (final quality in qualities) {
          final compressed = await FlutterImageCompress.compressWithList(
            originalBytes,
            minWidth: maxDim,
            minHeight: maxDim,
            quality: quality,
            format: CompressFormat.jpeg,
            keepExif: false,
          );

          currentBytes = Uint8List.fromList(compressed);
          if (currentBytes.lengthInBytes <=
              AppConstants.maxCompressedImageBytes) {
            return currentBytes;
          }
        }
      }
    } on MissingPluginException {
      if (originalBytes.lengthInBytes <= _desktopMaxRawImageBytes) {
        return originalBytes;
      }
      throw const AppException(
        'حجم الصورة كبير جداً. يرجى اختيار صورة بحجم أقل من 1 ميجابايت.',
      );
    }

    if (currentBytes.lengthInBytes > AppConstants.maxCompressedImageBytes) {
      throw const AppException(
        'حجم الصورة كبير جداً حتى بعد الضغط. يرجى التقاط صورة أخرى بدقة أقل.',
      );
    }

    return currentBytes;
  }
}
