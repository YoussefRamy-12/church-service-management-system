/// Candidate student returned by the student candidate search RPCs.
class StudentCandidate {
  const StudentCandidate({
    required this.studentId,
    required this.displayName,
    this.age,
    this.serviceNames = const [],
    this.alreadyInService = false,
    this.matchScore = 0,
    this.nameSimilarity = 0,
    this.birthDateMatches = false,
    this.phoneMatches = false,
    this.phoneLast3,
    this.existsInOtherService = false,
    this.matchStrength = 'weak',
  });

  final String studentId;
  final String displayName;
  final int? age;
  final List<String> serviceNames;
  final bool alreadyInService;
  final double matchScore;
  final double nameSimilarity;
  final bool birthDateMatches;
  final bool phoneMatches;
  final String? phoneLast3;
  final bool existsInOtherService;
  final String matchStrength;

  factory StudentCandidate.fromMap(Map<String, dynamic> map) {
    final rawServices = map['service_names'] ?? map['candidate_services'];
    final services = rawServices is List
        ? rawServices.map((e) => e.toString()).toList(growable: false)
        : const <String>[];
    return StudentCandidate(
      studentId: (map['student_id'] ?? map['candidate_id'] ?? '').toString(),
      displayName: (map['display_name'] ?? map['candidate_name'] ?? '').toString(),
      age: (map['age'] ?? map['candidate_age']) as int?,
      serviceNames: services,
      alreadyInService:
          (map['already_in_service'] ?? map['in_requested_service']) as bool? ??
              false,
      matchScore: ((map['match_score'] as num?) ?? 0).toDouble(),
      nameSimilarity: ((map['name_similarity'] as num?) ?? 0).toDouble(),
      birthDateMatches: map['birth_date_matches'] as bool? ?? false,
      phoneMatches: map['phone_matches'] as bool? ?? false,
      phoneLast3: map['phone_last3']?.toString(),
      existsInOtherService: map['exists_in_other_service'] as bool? ?? false,
      matchStrength: map['match_strength']?.toString() ?? 'weak',
    );
  }
}

/// Decision passed to `register_service_student_v2`.
enum StudentRegistrationDecision {
  linkExisting('link_existing'),
  createNew('create_new'),
  sendForReview('send_for_review');

  const StudentRegistrationDecision(this.wireValue);
  final String wireValue;
}

/// Result returned by `register_service_student_v2`.
class StudentRegistrationV2Result {
  const StudentRegistrationV2Result({
    required this.outcome,
    this.studentId,
    this.membershipId,
    this.reviewRequestId,
  });

  final String outcome;
  final String? studentId;
  final String? membershipId;
  final String? reviewRequestId;

  factory StudentRegistrationV2Result.fromMap(Map<String, dynamic> map) {
    final decision = (map['decision'] ?? '').toString();
    final String outcome;
    if (decision == 'create_new' || decision == 'created_new') {
      outcome = 'created_new';
    } else if (decision == 'link_existing' || decision == 'linked_existing') {
      outcome = 'linked_existing';
    } else if (decision == 'send_for_review' ||
        decision == 'sent_for_review') {
      outcome = 'queued_for_review';
    } else {
      outcome = 'unknown';
    }
    return StudentRegistrationV2Result(
      outcome: outcome,
      studentId: map['student_id']?.toString(),
      membershipId: map['membership_id']?.toString(),
      reviewRequestId: map['review_request_id']?.toString(),
    );
  }
}
