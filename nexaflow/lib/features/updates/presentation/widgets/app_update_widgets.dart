import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/app_release_info.dart';
import '../app_update_providers.dart';
import '../utils/web_reload_stub.dart'
    if (dart.library.js_interop) '../utils/web_reload_web.dart';

class AppUpdateListener extends ConsumerStatefulWidget {
  const AppUpdateListener({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<AppUpdateListener> createState() => _AppUpdateListenerState();
}

class _AppUpdateListenerState extends ConsumerState<AppUpdateListener> {
  int? _promptedBuildNumber;
  bool _isDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkAndPrompt(ref.read(latestAppReleaseStreamProvider).valueOrNull);
    });
  }

  void _checkAndPrompt(AppReleaseInfo? release) {
    if (!mounted || release == null) return;
    if (release.buildNumber <= AppConstants.appBuildNumber) return;

    final dismissedBuild = ref.read(dismissedUpdateBuildProvider);
    if (!release.isMandatory && dismissedBuild == release.buildNumber) {
      return;
    }
    if (_promptedBuildNumber == release.buildNumber && !release.isMandatory) {
      return;
    }

    _promptedBuildNumber = release.buildNumber;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showUpdateDialog(release);
    });
  }

  Future<void> _showUpdateDialog(AppReleaseInfo release) async {
    if (!mounted || _isDialogOpen) return;
    _isDialogOpen = true;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !release.isMandatory,
        builder: (ctx) => _AppUpdateDialog(release: release),
      );
    } finally {
      _isDialogOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppReleaseInfo?>>(
      latestAppReleaseStreamProvider,
      (_, next) => _checkAndPrompt(next.valueOrNull),
    );

    return widget.child;
  }
}

class _AppUpdateDialog extends ConsumerWidget {
  const _AppUpdateDialog({required this.release});

  final AppReleaseInfo release;

  bool get _isWindowsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Future<void> _applyUpdate(BuildContext context) async {
    if (kIsWeb) {
      reloadWebApp();
      return;
    }

    final preferredUrl = _isWindowsDesktop
        ? release.windowsUrl.trim()
        : release.apkUrl.trim();
    final urlStr =
        preferredUrl.isNotEmpty ? preferredUrl : release.webUrl.trim();
    if (urlStr.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('رابط تحميل التحديث غير متوفر حالياً.'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    final uri = Uri.tryParse(urlStr);
    if (uri == null) return;

    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر فتح رابط التحديث، يرجى المحاولة مرة أخرى.'),
          backgroundColor: AppTheme.errorColor,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopScope(
      canPop: !release.isMandatory,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.system_update_rounded,
              color: AppTheme.primaryColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                release.isMandatory
                    ? 'تحديث إجباري للتطبيق'
                    : 'يتوفر تحديث جديد للتطبيق',
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'الإصدار الجديد: v${release.versionName} (بناء ${release.buildNumber}) • إصدارك الحالي: v${AppConstants.appVersion}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'تاريخ النشر: ${AppDateFormatter.formatFull(release.publishedAt)}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
            if (release.releaseNotes.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'ما الجديد في هذا التحديث:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                release.releaseNotes.trim(),
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ],
            if (!kIsWeb) ...[
              const SizedBox(height: 10),
              Text(
                _isWindowsDesktop
                    ? 'سيتم تحميل ملف نسخة الكمبيوتر المضغوطة (ZIP)، فك ضغطها واستبدل الملفات لإكمال التحديث.'
                    : 'سيتم تحميل ملف التحديث (APK)، افتحه واضغط «تحديث» لإكمال التثبيت.',
                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
              ),
            ],
          ],
        ),
        actions: [
          if (!release.isMandatory)
            TextButton(
              onPressed: () {
                ref.read(dismissedUpdateBuildProvider.notifier).state =
                    release.buildNumber;
                Navigator.of(context).pop();
              },
              child: const Text('لاحقاً'),
            ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(140, 44),
              backgroundColor: const Color(0xFF16A34A),
            ),
            onPressed: () => _applyUpdate(context),
            icon: Icon(
              kIsWeb ? Icons.refresh_rounded : Icons.download_rounded,
            ),
            label: Text(kIsWeb ? 'تحديث الصفحة الآن' : 'تحديث التطبيق الآن'),
          ),
        ],
      ),
    );
  }
}

Future<void> checkAppUpdateManually(BuildContext context, WidgetRef ref) async {
  try {
    final release =
        await ref.read(appUpdatesRepositoryProvider).fetchLatestRelease();
    if (!context.mounted) return;

    if (release == null || release.buildNumber <= AppConstants.appBuildNumber) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'أنت تستخدم أحدث إصدار بالفعل (v${AppConstants.appVersion} - بناء ${AppConstants.appBuildNumber})',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: !release.isMandatory,
      builder: (_) => _AppUpdateDialog(release: release),
    );
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تعذر التحقق من التحديثات حالياً.'),
        backgroundColor: AppTheme.warningColor,
      ),
    );
  }
}
