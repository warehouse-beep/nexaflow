abstract final class AppConstants {
  static const String appName = 'إدارة عمليات المخازن';

  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.0',
  );

  static const int appBuildNumber = int.fromEnvironment(
    'APP_BUILD_NUMBER',
    defaultValue: 1,
  );

  static const String githubRepo = String.fromEnvironment(
    'GITHUB_REPO',
    defaultValue: '',
  );

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static const String storageBucketWarehouseImages = 'warehouse_images';

  static const int maxCompressedImageBytes = 80 * 1024;

  static const List<String> commonUnits = [
    'كرتونة',
    'كجم',
    'باليت',
    'قطعة',
    'طن',
    'شكارة',
  ];

  static const List<String> defaultWarehouses = [
    'المخزن الرئيسي',
    'مخزن الخامات',
    'مخزن التام',
    'الثلاجة 1',
    'الثلاجة 2',
    'مخزن التعبئة',
    'مخزن التصدير',
  ];
}
