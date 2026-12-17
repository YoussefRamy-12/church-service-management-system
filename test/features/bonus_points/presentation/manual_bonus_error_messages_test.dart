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
      expect(message, contains('موسم النقاط'));
      expect(message, contains('مغلق'));
    });

    test('bonus_already_reversed has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '23505',
          backendMessage: 'bonus_already_reversed',
        ),
      );
      expect(message, contains('تم عكس هذه المكافأة من قبل'));
    });

    test('manual_bonus_not_allowed has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '42501',
          backendMessage: 'manual_bonus_not_allowed',
        ),
      );
      expect(message, contains('ليس لديك صلاحية تسجيل مكافأة إضافية'));
    });

    test('student_out_of_scope has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '42501',
          backendMessage: 'student_out_of_scope',
        ),
      );
      expect(message, contains('خارج نطاق الفصل أو المرحلة'));
    });

    test('module_disabled:bonus_points has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '55000',
          backendMessage: 'module_disabled:bonus_points',
        ),
      );
      expect(message, contains('غير مفعّلة'));
    });

    test('open_points_season_not_found has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: 'P0002',
          backendMessage: 'open_points_season_not_found',
        ),
      );
      expect(message, contains('لا توجد فترة نقاط مفتوحة'));
    });

    test('invalid_bonus_points_amount has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '22023',
          backendMessage: 'invalid_bonus_points_amount',
        ),
      );
      expect(message, contains('عدد النقاط يجب أن يكون'));
    });

    test('manual_bonus_reason_required has a clear Arabic message', () {
      final message = manualBonusErrorMessage(
        const ManualBonusException(
          code: '22023',
          backendMessage: 'manual_bonus_reason_required',
        ),
      );
      expect(message, contains('سبب المكافأة أو العكس مطلوب'));
    });
  });
}
