import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_exception.dart';

abstract final class SupabaseErrorMapper {
  static AppException map(Object error) {
    if (error is AppException) {
      return error;
    }

    if (error is TimeoutException) {
      return const AppException(
        'انتهت مهلة الاتصال بالخادم. يرجى التحقق من شبكة الإنترنت والمحاولة مرة أخرى.',
      );
    }

    if (error is AuthException) {
      return AppException(
        _mapAuthMessage(error.message),
        code: error.statusCode,
      );
    }

    if (error is PostgrestException) {
      return AppException(
        _mapPostgrestError(error),
        code: error.code,
      );
    }

    if (error is StorageException) {
      return AppException(
        _mapStorageError(error),
        code: error.statusCode,
      );
    }

    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('clientexception') ||
        text.contains('network')) {
      return const AppException(
        'تعذر الاتصال بالخادم. تأكد من اتصال الجهاز بالإنترنت.',
      );
    }

    return AppException('حدث خطأ غير متوقع: $error');
  }

  static String _mapAuthMessage(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'بيانات الدخول غير صحيحة. تأكد من البريد الإلكتروني أو كود الموظف وكلمة المرور.';
    }
    if (lower.contains('email not confirmed')) {
      return 'الحساب غير مفعّل بعد. يرجى مراجعة المشرف.';
    }
    if (lower.contains('user not found')) {
      return 'لم يتم العثور على هذا الحساب.';
    }
    if (lower.contains('too many requests')) {
      return 'تم تجاوز عدد محاولات الدخول المسموح بها. يرجى الانتظار قليلاً.';
    }
    return 'تعذر إتمام المصادقة: $message';
  }

  static String _mapPostgrestError(PostgrestException error) {
    switch (error.code) {
      case '23505':
        final msg = error.message.toLowerCase();
        if (msg.contains('sku_barcode')) {
          return 'رقم الباركود مسجل مسبقاً لصنف آخر.';
        }
        if (msg.contains('order_number')) {
          return 'رقم أمر الشغل مسجل مسبقاً. يرجى إدخال رقم مختلف.';
        }
        if (msg.contains('employee_code')) {
          return 'كود الموظف مستخدم مسبقاً.';
        }
        return 'هذه البيانات مسجلة مسبقاً ولا يمكن تكرارها.';
      case '23503':
        return 'البيانات المرتبطة (الصنف أو أمر الشغل) غير موجودة أو لا يمكن تعديلها.';
      case '23514':
        return 'البيانات المدخلة لا تطابق قواعد النظام (تأكد من الكمية والأقسام المختارة).';
      case '42501':
        return 'ليس لديك صلاحية لتنفيذ هذا الإجراء، أو تم إيقاف حسابك (${error.message}).';
      case 'PGRST116':
        return 'لم يتم العثور على السجل المطلوب.';
      default:
        return 'خطأ في قاعدة البيانات: ${error.message}';
    }
  }

  static String _mapStorageError(StorageException error) {
    final msg = error.message.toLowerCase();
    if (msg.contains('payload too large') ||
        msg.contains('exceeded the maximum')) {
      return 'حجم الصورة يتجاوز الحد الأقصى المسموح به (100 كيلوبايت).';
    }
    if (msg.contains('mime type')) {
      return 'صيغة الصورة غير مدعومة. يرجى اختيار صورة JPG أو PNG.';
    }
    return 'تعذر رفع الصورة إلى الخادم: ${error.message}';
  }
}
