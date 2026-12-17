import 'package:flutter_test/flutter_test.dart';

import 'package:church_service_management_system/features/bonus_points/domain/manual_bonus_exception.dart';
import 'package:church_service_management_system/features/bonus_points/presentation/manual_bonus_error_messages.dart';

void main() {
  group('manualBonusErrorMessage', () {
    test('manual_bonus_season_is_closed has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '55000',
          backendMessage: 'manual_bonus_season_is_closed',
        ),
      );
      expect(message, 'لا يمكن عكس المكافأة لأن موسم النقاط الذي سُجلت فيه مغلق.');
      
    });

    test('bonus_already_reversed has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '23505',
          backendMessage: 'bonus_already_reversed',
        ),
      );
      expect(message, 'تم عكس هذه المكافأة من قبل.');
    });

    test('manual_bonus_not_allowed has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '42501',
          backendMessage: 'manual_bonus_not_allowed',
        ),
      );
      expect(message, 'ليس لديك صلاحية تسجيل مكافأة إضافية لهذا التلميذ.');
    });

    test('student_out_of_scope has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '42501',
          backendMessage: 'student_out_of_scope',
        ),
      );
      expect(message, 'هذا التلميذ خارج نطاق الفصل أو المرحلة المسموح لك بخدمتها.');
    });

    test('module_disabled:bonus_points has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '55000',
          backendMessage: 'module_disabled:bonus_points',
        ),
      );
      expect(message, 'وحدة نقاط المكافآت غير مفعّلة في هذه الخدمة.');
    });

    test('open_points_season_not_found has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: 'P0002',
          backendMessage: 'open_points_season_not_found',
        ),
      );
      expect(message, 'لا توجد فترة نقاط مفتوحة حاليًا لهذه الخدمة.');
    });

    test('invalid_bonus_points_amount has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '22023',
          backendMessage: 'invalid_bonus_points_amount',
        ),
      );
      expect(message, 'عدد النقاط يجب أن يكون من 1 إلى الحد الأقصى المحدد للخدمة.');
    });

    test('manual_bonus_reason_required has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '22023',
          backendMessage: 'manual_bonus_reason_required',
        ),
      );
      expect(message, 'سبب المكافأة أو العكس مطلوب، ويجب ألا يتجاوز 200 حرف.');
    });
  });
}
