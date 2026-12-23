import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/warehouse_categories.dart';
import '../../../core/errors/supabase_error_mapper.dart';
import '../domain/admin_user_record.dart';
import '../domain/custom_field_definition.dart';
import '../domain/studio_settings.dart';

class AdminStudioRepository {
  AdminStudioRepository(this._client);

  final SupabaseClient _client;

  Future<List<CustomFieldDefinition>> fetchCustomFields() async {
    try {
      final rows = await _client
          .from('custom_fields')
          .select()
          .order('sort_order', ascending: true)
          .order('created_at', ascending: true);

      return rows
          .map<CustomFieldDefinition>(
            (row) => CustomFieldDefinition.fromJson(row),
          )
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Stream<List<CustomFieldDefinition>> watchCustomFields() {
    late StreamController<List<CustomFieldDefinition>> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      try {
        final fields = await fetchCustomFields();
        if (!controller.isClosed) controller.add(fields);
      } catch (error) {
        if (!controller.isClosed) {
          controller.addError(SupabaseErrorMapper.map(error));
        }
      }
    }

    controller = StreamController<List<CustomFieldDefinition>>(
      onListen: () {
        reload();
        final channelName =
            'custom_fields_rt_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'custom_fields',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) await _client.removeChannel(channel!);
        await controller.close();
      },
    );

    return controller.stream;
  }

  Future<void> createCustomField({
    required FieldTargetEntity targetEntity,
    required String fieldKey,
    required String label,
    required CustomFieldType fieldType,
    required List<String> options,
    required bool isRequired,
    required bool isActive,
    String? appliesToMainCategory,
    String? appliesToSubCategory,
    String? appliesToMovementType,
    String? placeholder,
    required int sortOrder,
  }) async {
    try {
      await _client.from('custom_fields').insert({
        'target_entity': targetEntity.dbValue,
        'field_key': fieldKey.trim(),
        'label': label.trim(),
        'field_type': fieldType.dbValue,
        'options': options,
        'is_required': isRequired,
        'is_active': isActive,
        'applies_to_main_category': appliesToMainCategory,
        'applies_to_sub_category': appliesToSubCategory,
        'applies_to_movement_type': appliesToMovementType,
        'placeholder':
            placeholder?.trim().isEmpty == true ? null : placeholder?.trim(),
        'sort_order': sortOrder,
      });
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> updateCustomField({
    required String id,
    required FieldTargetEntity targetEntity,
    required String fieldKey,
    required String label,
    required CustomFieldType fieldType,
    required List<String> options,
    required bool isRequired,
    required bool isActive,
    String? appliesToMainCategory,
    String? appliesToSubCategory,
    String? appliesToMovementType,
    String? placeholder,
    required int sortOrder,
  }) async {
    try {
      await _client.from('custom_fields').update({
        'target_entity': targetEntity.dbValue,
        'field_key': fieldKey.trim(),
        'label': label.trim(),
        'field_type': fieldType.dbValue,
        'options': options,
        'is_required': isRequired,
        'is_active': isActive,
        'applies_to_main_category': appliesToMainCategory,
        'applies_to_sub_category': appliesToSubCategory,
        'applies_to_movement_type': appliesToMovementType,
        'placeholder':
            placeholder?.trim().isEmpty == true ? null : placeholder?.trim(),
        'sort_order': sortOrder,
      }).eq('id', id);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> deleteCustomField(String id) async {
    try {
      await _client.from('custom_fields').delete().eq('id', id);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<StudioConfig> fetchStudioConfig() async {
    try {
      final rows = await _client.from('studio_settings').select();
      BuiltInFieldsConfig builtIn = BuiltInFieldsConfig.defaults;
      List<String> units = AppConstants.commonUnits;
      List<String> warehouses = AppConstants.defaultWarehouses;
      AnnouncementBannerConfig banner = AnnouncementBannerConfig.empty;

      for (final row in rows) {
        final key = row['key'] as String?;
        final value = row['value'];
        if (key == 'built_in_fields_config' && value is Map<String, dynamic>) {
          builtIn = BuiltInFieldsConfig.fromJson(value);
        } else if (key == 'announcement_banner' &&
            value is Map<String, dynamic>) {
          banner = AnnouncementBannerConfig.fromJson(value);
        } else if (key == 'measurement_units' && value is List) {
          final parsed = value
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList(growable: false);
          if (parsed.isNotEmpty) {
            units = parsed;
          }
        } else if (key == 'warehouses_list' && value is List) {
          final parsed = value
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList(growable: false);
          if (parsed.isNotEmpty) {
            warehouses = parsed;
          }
        }
      }

      return StudioConfig(
        builtInFields: builtIn,
        units: units,
        warehouses: warehouses,
        announcementBanner: banner,
      );
    } catch (_) {
      return StudioConfig.defaults;
    }
  }

  Stream<StudioConfig> watchStudioConfig() {
    late StreamController<StudioConfig> controller;
    RealtimeChannel? channel;

    Future<void> reload() async {
      if (controller.isClosed) return;
      final cfg = await fetchStudioConfig();
      if (!controller.isClosed) controller.add(cfg);
    }

    controller = StreamController<StudioConfig>(
      onListen: () {
        reload();
        final channelName =
            'studio_settings_rt_${DateTime.now().microsecondsSinceEpoch}';
        channel = _client
            .channel(channelName)
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'studio_settings',
              callback: (_) => reload(),
            )
            .subscribe();
      },
      onCancel: () async {
        if (channel != null) await _client.removeChannel(channel!);
        await controller.close();
      },
    );

    return controller.stream;
  }

  Future<void> saveBuiltInFieldsConfig(BuiltInFieldsConfig config) async {
    try {
      await _client.from('studio_settings').upsert({
        'key': 'built_in_fields_config',
        'value': config.toJson(),
        'updated_by': _client.auth.currentUser?.id,
      });
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> saveMeasurementUnits(List<String> units) async {
    try {
      await _client.from('studio_settings').upsert({
        'key': 'measurement_units',
        'value': units,
        'updated_by': _client.auth.currentUser?.id,
      });
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> saveWarehousesList(List<String> warehouses) async {
    try {
      await _client.from('studio_settings').upsert({
        'key': 'warehouses_list',
        'value': warehouses,
        'updated_by': _client.auth.currentUser?.id,
      });
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> saveAnnouncementBanner(AnnouncementBannerConfig banner) async {
    try {
      await _client.from('studio_settings').upsert({
        'key': 'announcement_banner',
        'value': banner.toJson(),
        'updated_by': _client.auth.currentUser?.id,
      });
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<List<AdminUserRecord>> fetchAllUsers() async {
    try {
      final dynamic result = await _client.rpc('admin_list_users');
      if (result is! List) return const [];
      return result
          .map<AdminUserRecord>(
            (row) => AdminUserRecord.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList(growable: false);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<AdminUserRecord> createUserAccount({
    required String email,
    required String password,
    required String fullName,
    required String employeeCode,
    required UserRole role,
    bool canViewReports = false,
    List<String> allowedReportScopes = const [],
    bool canViewConsolidatedReport = false,
    bool canViewTeamEngagement = false,
    LogEditScope editLogsScope = LogEditScope.none,
    LogEditScope deleteLogsScope = LogEditScope.none,
    bool canViewWalletReports = false,
    double annualLeaveBalance = 21,
  }) async {
    try {
      final dynamic result = await _client.rpc(
        'admin_create_user',
        params: {
          'p_email': email.trim(),
          'p_password': password,
          'p_full_name': fullName.trim(),
          'p_employee_code': employeeCode.trim(),
          'p_role': role.dbValue,
          'p_can_view_reports': canViewReports,
          'p_allowed_report_scopes': allowedReportScopes,
          'p_can_view_consolidated_report': canViewConsolidatedReport,
          'p_can_view_team_engagement': canViewTeamEngagement,
          'p_edit_logs_scope': editLogsScope.dbValue,
          'p_delete_logs_scope': deleteLogsScope.dbValue,
          'p_can_view_wallet_reports': canViewWalletReports,
          'p_annual_leave_balance': annualLeaveBalance,
        },
      );

      final list = result as List;
      return AdminUserRecord.fromJson(
        Map<String, dynamic>.from(list.first as Map),
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> updateUserAccount({
    required String userId,
    required String fullName,
    required String employeeCode,
    required UserRole role,
    required bool isActive,
    bool canViewReports = false,
    List<String> allowedReportScopes = const [],
    bool canViewConsolidatedReport = false,
    bool canViewTeamEngagement = false,
    LogEditScope editLogsScope = LogEditScope.none,
    LogEditScope deleteLogsScope = LogEditScope.none,
    bool canViewWalletReports = false,
    double annualLeaveBalance = 21,
  }) async {
    try {
      await _client.rpc(
        'admin_update_user',
        params: {
          'p_user_id': userId,
          'p_full_name': fullName.trim(),
          'p_employee_code': employeeCode.trim(),
          'p_role': role.dbValue,
          'p_is_active': isActive,
          'p_can_view_reports': canViewReports,
          'p_allowed_report_scopes': allowedReportScopes,
          'p_can_view_consolidated_report': canViewConsolidatedReport,
          'p_can_view_team_engagement': canViewTeamEngagement,
          'p_edit_logs_scope': editLogsScope.dbValue,
          'p_delete_logs_scope': deleteLogsScope.dbValue,
          'p_can_view_wallet_reports': canViewWalletReports,
          'p_annual_leave_balance': annualLeaveBalance,
        },
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) async {
    try {
      await _client.rpc(
        'admin_reset_user_password',
        params: {
          'p_user_id': userId,
          'p_new_password': newPassword,
        },
      );
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }

  Future<void> deleteItem(String itemId) async {
    try {
      await _client.from('items').delete().eq('id', itemId);
    } catch (error) {
      throw SupabaseErrorMapper.map(error);
    }
  }
}
