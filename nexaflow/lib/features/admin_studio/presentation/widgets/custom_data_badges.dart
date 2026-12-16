import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/custom_field_definition.dart';
import '../admin_studio_providers.dart';

class CustomDataBadges extends ConsumerWidget {
  const CustomDataBadges({
    super.key,
    required this.targetEntity,
    required this.customData,
  });

  final FieldTargetEntity targetEntity;
  final Map<String, dynamic> customData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = customData.entries
        .where((e) => e.value != null && e.value.toString().trim().isNotEmpty)
        .toList(growable: false);

    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }

    final fields = ref.watch(customFieldsStreamProvider).valueOrNull ?? const [];
    final labelByKey = <String, String>{
      for (final f in fields)
        if (f.targetEntity == targetEntity) f.fieldKey: f.label,
    };

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: entries.map((entry) {
          final label = labelByKey[entry.key] ?? entry.key;
          final val = entry.value is bool
              ? (entry.value == true ? 'نعم' : 'لا')
              : entry.value.toString();

          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$label: $val',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF334155),
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}
