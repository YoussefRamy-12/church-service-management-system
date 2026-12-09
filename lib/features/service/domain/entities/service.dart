import 'package:flutter/foundation.dart';

enum PaletteSource { auto, manual }

@immutable
class Service {
  const Service({
    required this.id,
    required this.name,
    required this.churchName,
    required this.meetingStartTime,
    this.meetingFrequency = 'weekly',
    this.meetingWeekday = 5,
    this.meetingMonthDay = 1,
    this.earlyAttendanceMinutes = 15,
    this.nameEn,
    this.description,
    this.logoPath,
    this.logoVersion,
    this.primaryColor,
    this.secondaryColor,
    this.accentColor,
    this.paletteSource = PaletteSource.auto,
  });

  final String id;
  final String name;
  final String churchName;
  final String meetingStartTime;
  final String meetingFrequency;
  final int meetingWeekday;
  final int meetingMonthDay;
  final int earlyAttendanceMinutes;

  final String? nameEn;
  final String? description;
  final String? logoPath;
  final int? logoVersion;
  final String? primaryColor;
  final String? secondaryColor;
  final String? accentColor;
  final PaletteSource paletteSource;

  Service copyWith({
    String? id,
    String? name,
    String? churchName,
    String? meetingStartTime,
    String? meetingFrequency,
    int? meetingWeekday,
    int? meetingMonthDay,
    int? earlyAttendanceMinutes,
    String? nameEn,
    String? description,
    String? logoPath,
    int? logoVersion,
    String? primaryColor,
    String? secondaryColor,
    String? accentColor,
    PaletteSource? paletteSource,
  }) {
    return Service(
      id: id ?? this.id,
      name: name ?? this.name,
      churchName: churchName ?? this.churchName,
      meetingStartTime: meetingStartTime ?? this.meetingStartTime,
      meetingFrequency: meetingFrequency ?? this.meetingFrequency,
      meetingWeekday: meetingWeekday ?? this.meetingWeekday,
      meetingMonthDay: meetingMonthDay ?? this.meetingMonthDay,
      earlyAttendanceMinutes:
          earlyAttendanceMinutes ?? this.earlyAttendanceMinutes,
      nameEn: nameEn ?? this.nameEn,
      description: description ?? this.description,
      logoPath: logoPath ?? this.logoPath,
      logoVersion: logoVersion ?? this.logoVersion,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      accentColor: accentColor ?? this.accentColor,
      paletteSource: paletteSource ?? this.paletteSource,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Service && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
