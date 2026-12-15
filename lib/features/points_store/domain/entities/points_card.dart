class PointsCardStudent {
  const PointsCardStudent({
    required this.studentId,
    required this.displayName,
    required this.className,
    required this.balance,
    required this.earnedTotal,
    required this.asOf,
    required this.asOfDateCairo,
  });

  final String studentId;
  final String displayName;
  final String? className;
  final int balance;
  final int earnedTotal;
  final DateTime asOf;
  final String asOfDateCairo;
}

class PointsCardsClass {
  const PointsCardsClass({required this.id, required this.name});

  final String id;
  final String name;
}

enum PointsCardsMetric {
  currentBalance,
  seasonEarned;

  String get label => switch (this) {
    PointsCardsMetric.currentBalance => 'الرصيد الحالي',
    PointsCardsMetric.seasonEarned => 'إجمالي المكتسب في الموسم',
  };

  int valueFor(PointsCardStudent student) => switch (this) {
    PointsCardsMetric.currentBalance => student.balance,
    PointsCardsMetric.seasonEarned => student.earnedTotal,
  };
}
