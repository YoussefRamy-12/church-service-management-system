import '../domain/entities/service.dart';

/// Maps the public.services projection into the domain service entity.
abstract final class ServiceMapper {
  static Service fromSupabaseRow(Map<String, dynamic> row) {
    return Service(
      id: row['id'] as String,
      name: row['name'] as String,
      churchName: row['church_name'] as String,
      meetingStartTime: row['meeting_start_time'] as String,
      meetingFrequency: row['meeting_frequency'] as String? ?? 'weekly',
      meetingWeekday: row['meeting_weekday'] as int? ?? 5,
      meetingMonthDay: row['meeting_month_day'] as int? ?? 1,
      earlyAttendanceMinutes:
          row['early_attendance_minutes'] as int? ?? 15,
      nameEn: row['name_en'] as String?,
      description: row['description'] as String?,
      logoPath: row['logo_path'] as String?,
      logoVersion: row['logo_version'] as int?,
      primaryColor: row['primary_color'] as String?,
      secondaryColor: row['secondary_color'] as String?,
      accentColor: row['accent_color'] as String?,
      paletteSource: PaletteSource.values.firstWhere(
        (value) => value.name == row['palette_source'],
        orElse: () => PaletteSource.auto,
      ),
    );
  }
}
