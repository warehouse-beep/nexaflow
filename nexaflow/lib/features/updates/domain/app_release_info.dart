class AppReleaseInfo {
  const AppReleaseInfo({
    required this.id,
    required this.versionName,
    required this.buildNumber,
    required this.apkUrl,
    required this.windowsUrl,
    required this.webUrl,
    required this.releaseNotes,
    required this.isMandatory,
    required this.publishedAt,
  });

  final String id;
  final String versionName;
  final int buildNumber;
  final String apkUrl;
  final String windowsUrl;
  final String webUrl;
  final String releaseNotes;
  final bool isMandatory;
  final DateTime publishedAt;

  factory AppReleaseInfo.fromJson(Map<String, dynamic> json) {
    return AppReleaseInfo(
      id: json['id']?.toString() ?? '',
      versionName: json['version_name']?.toString() ?? '1.0.0',
      buildNumber: (json['build_number'] as num?)?.toInt() ?? 1,
      apkUrl: json['apk_url']?.toString() ?? '',
      windowsUrl: json['windows_url']?.toString() ?? '',
      webUrl: json['web_url']?.toString() ?? '',
      releaseNotes: json['release_notes']?.toString() ?? '',
      isMandatory: json['is_mandatory'] as bool? ?? false,
      publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
