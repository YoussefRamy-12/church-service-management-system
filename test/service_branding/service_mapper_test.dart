import 'package:flutter_test/flutter_test.dart';
import 'package:church_service_management_system/features/service/data/service_mapper.dart';
import 'package:church_service_management_system/features/service/domain/entities/service.dart';

void main() {
  group('ServiceMapper.fromSupabaseRow', () {
    test('maps a legacy service without branding fields', () {
      final service = ServiceMapper.fromSupabaseRow({
        'id': 'service-1',
        'name': 'خدمة ابتدائي',
        'church_name': 'كنيسة',
        'meeting_start_time': '15:00:00',
        'meeting_frequency': 'weekly',
        'meeting_weekday': 5,
        'meeting_month_day': 1,
        'early_attendance_minutes': 15,
      });

      expect(service.name, 'خدمة ابتدائي');
      expect(service.nameEn, isNull);
      expect(service.description, isNull);
      expect(service.logoPath, isNull);
      expect(service.primaryColor, isNull);
      expect(service.secondaryColor, isNull);
      expect(service.accentColor, isNull);
      expect(service.paletteSource, PaletteSource.auto);
    });

    test('maps all optional branding fields', () {
      final service = ServiceMapper.fromSupabaseRow({
        'id': 'service-2',
        'name': 'خدمة إعدادي',
        'church_name': 'كنيسة',
        'meeting_start_time': '16:00:00',
        'name_en': 'Preparatory Service',
        'description': 'وصف الخدمة',
        'logo_path': 'service-2/logo.webp',
        'logo_version': 1765300000000000,
        'primary_color': '#112233',
        'secondary_color': '#445566',
        'accent_color': '#778899',
        'palette_source': 'manual',
      });

      expect(service.nameEn, 'Preparatory Service');
      expect(service.description, 'وصف الخدمة');
      expect(service.logoPath, 'service-2/logo.webp');
      expect(service.logoVersion, 1765300000000000);
      expect(service.primaryColor, '#112233');
      expect(service.secondaryColor, '#445566');
      expect(service.accentColor, '#778899');
      expect(service.paletteSource, PaletteSource.manual);
    });
  });
}
