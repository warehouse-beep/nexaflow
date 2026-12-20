import 'package:flutter/material.dart';

enum WalletEntryType {
  overtime(
    dbValue: 'overtime',
    label: 'ساعات إضافية',
    defaultUnit: 'ساعة',
    color: Color(0xFF0284C7),
    icon: Icons.more_time_rounded,
  ),
  allowance(
    dbValue: 'allowance',
    label: 'بدل',
    defaultUnit: 'ج.م',
    color: Color(0xFF15803D),
    icon: Icons.account_balance_wallet_outlined,
  ),
  leave(
    dbValue: 'leave',
    label: 'إجازة',
    defaultUnit: 'يوم',
    color: Color(0xFF7C3AED),
    icon: Icons.beach_access_rounded,
  ),
  bonus(
    dbValue: 'bonus',
    label: 'مكافأة',
    defaultUnit: 'ج.م',
    color: Color(0xFFD97706),
    icon: Icons.workspace_premium_rounded,
  ),
  deduction(
    dbValue: 'deduction',
    label: 'خصم / سلفة',
    defaultUnit: 'ج.م',
    color: Color(0xFFDC2626),
    icon: Icons.remove_circle_outline_rounded,
  );

  const WalletEntryType({
    required this.dbValue,
    required this.label,
    required this.defaultUnit,
    required this.color,
    required this.icon,
  });

  final String dbValue;
  final String label;
  final String defaultUnit;
  final Color color;
  final IconData icon;

  static WalletEntryType fromDb(String value) {
    return WalletEntryType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => WalletEntryType.allowance,
    );
  }
}

class WalletEntry {
  const WalletEntry({
    required this.id,
    required this.userId,
    required this.entryType,
    required this.title,
    required this.value,
    required this.unitLabel,
    required this.entryDate,
    this.notes,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final WalletEntryType entryType;
  final String title;
  final double value;
  final String unitLabel;
  final DateTime entryDate;
  final String? notes;
  final DateTime createdAt;

  factory WalletEntry.fromJson(Map<String, dynamic> json) {
    return WalletEntry(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      entryType: WalletEntryType.fromDb(json['entry_type'] as String),
      title: json['title'] as String,
      value: (json['value'] as num).toDouble(),
      unitLabel: json['unit_label'] as String? ?? '',
      entryDate: DateTime.parse(json['entry_date'].toString()),
      notes: json['notes'] as String?,
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }
}
