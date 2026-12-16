import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/warehouse_categories.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/custom_field_definition.dart';
import '../admin_studio_providers.dart';

class DynamicFieldsFormSection extends ConsumerWidget {
  const DynamicFieldsFormSection({
    super.key,
    required this.targetEntity,
    required this.values,
    required this.onChanged,
    this.mainCategory,
    this.subCategory,
    this.movementType,
  });

  final FieldTargetEntity targetEntity;
  final Map<String, dynamic> values;
  final void Function(String fieldKey, dynamic value) onChanged;
  final MainCategory? mainCategory;
  final SubCategory? subCategory;
  final MovementType? movementType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fieldsAsync = ref.watch(customFieldsStreamProvider);

    return fieldsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (allFields) {
        final fields = allFields
            .where((f) =>
                f.targetEntity == targetEntity &&
                f.matchesContext(
                  mainCategory: mainCategory,
                  subCategory: subCategory,
                  movementType: movementType,
                ))
            .toList(growable: false);

        if (fields.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 12),
            Text(
              'حقول إضافية مخصصة',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            ...fields.map((field) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _DynamicFieldInput(
                  field: field,
                  value: values[field.fieldKey],
                  onChanged: (val) => onChanged(field.fieldKey, val),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _DynamicFieldInput extends StatelessWidget {
  const _DynamicFieldInput({
    required this.field,
    required this.value,
    required this.onChanged,
  });

  final CustomFieldDefinition field;
  final dynamic value;
  final ValueChanged<dynamic> onChanged;

  @override
  Widget build(BuildContext context) {
    final label = field.isRequired ? '${field.label} *' : field.label;

    switch (field.fieldType) {
      case CustomFieldType.text:
        return TextFormField(
          key: ValueKey('dyn_${field.id}'),
          initialValue: value?.toString() ?? '',
          decoration: InputDecoration(
            labelText: label,
            hintText: field.placeholder,
            prefixIcon: const Icon(Icons.edit_note_rounded),
          ),
          onChanged: (v) => onChanged(v.trim().isEmpty ? null : v.trim()),
          validator: (v) {
            if (field.isRequired && (v == null || v.trim().isEmpty)) {
              return 'هذا الحقل مطلوب';
            }
            return null;
          },
        );

      case CustomFieldType.number:
        return TextFormField(
          key: ValueKey('dyn_${field.id}'),
          initialValue: value?.toString() ?? '',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: label,
            hintText: field.placeholder,
            prefixIcon: const Icon(Icons.pin_outlined),
          ),
          onChanged: (v) {
            final trimmed = v.trim();
            if (trimmed.isEmpty) {
              onChanged(null);
            } else {
              onChanged(num.tryParse(trimmed) ?? trimmed);
            }
          },
          validator: (v) {
            final trimmed = v?.trim() ?? '';
            if (field.isRequired && trimmed.isEmpty) {
              return 'هذا الحقل مطلوب';
            }
            if (trimmed.isNotEmpty && num.tryParse(trimmed) == null) {
              return 'يرجى إدخال رقم صحيح';
            }
            return null;
          },
        );

      case CustomFieldType.dropdown:
        final options = field.options;
        final current = options.contains(value?.toString())
            ? value?.toString()
            : null;
        return DropdownButtonFormField<String>(
          key: ValueKey('dyn_${field.id}'),
          initialValue: current,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: const Icon(Icons.arrow_drop_down_circle_outlined),
          ),
          items: [
            if (!field.isRequired)
              const DropdownMenuItem<String>(
                value: null,
                child: Text('بدون اختيار'),
              ),
            ...options.map(
              (opt) => DropdownMenuItem<String>(
                value: opt,
                child: Text(opt),
              ),
            ),
          ],
          onChanged: onChanged,
          validator: (val) {
            if (field.isRequired && (val == null || val.isEmpty)) {
              return 'يرجى اختيار قيمة';
            }
            return null;
          },
        );

      case CustomFieldType.boolean:
        final boolVal = value is bool ? value : false;
        return Card(
          child: SwitchListTile(
            title: Text(label),
            subtitle:
                field.placeholder != null ? Text(field.placeholder!) : null,
            value: boolVal,
            onChanged: onChanged,
          ),
        );

      case CustomFieldType.date:
        final parsed = value is String ? DateTime.tryParse(value) : null;
        return FormField<String>(
          key: ValueKey('dyn_${field.id}_$value'),
          initialValue: value?.toString(),
          validator: (val) {
            if (field.isRequired && (val == null || val.isEmpty)) {
              return 'يرجى اختيار التاريخ';
            }
            return null;
          },
          builder: (formState) {
            return InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: parsed ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (picked != null) {
                  final iso = picked.toIso8601String().split('T').first;
                  onChanged(iso);
                  formState.didChange(iso);
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: label,
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                  errorText: formState.errorText,
                  suffixIcon: parsed != null
                      ? IconButton(
                          onPressed: () {
                            onChanged(null);
                            formState.didChange(null);
                          },
                          icon: const Icon(Icons.clear_rounded),
                        )
                      : null,
                ),
                child: Text(
                  parsed != null
                      ? AppDateFormatter.formatShortDate(parsed)
                      : (field.placeholder ?? 'اضغط لاختيار التاريخ'),
                  style: TextStyle(
                    color: parsed != null
                        ? const Color(0xFF0F172A)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            );
          },
        );
    }
  }
}
