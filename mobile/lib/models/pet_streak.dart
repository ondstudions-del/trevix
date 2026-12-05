import 'models.dart';

class PetStreakMission {
  PetStreakMission({required this.key, required this.label, required this.points, required this.progress, required this.goal, this.completed = false});

  factory PetStreakMission.fromJson(Json j) => PetStreakMission(
        key: asStr(j['key']),
        label: asStr(j['label']),
        points: asInt(j['points']),
        progress: asInt(j['progress']),
        goal: asInt(j['goal'], 1),
        completed: asBool(j['completed']),
      );

  final String key;
  final String label;
  final int points;
  final int progress;
  final int goal;
  final bool completed;
}

class PetStreak {
  PetStreak({
    required this.status,
    required this.stage,
    required this.streakDays,
    this.petName,
    required this.growthPoints,
    required this.growthLevel,
    required this.growthNext,
    required this.myAccepted,
    required this.partnerAccepted,
    required this.petHidden,
    required this.missions,
    this.assetsVersion = 1,
  });

  factory PetStreak.fromJson(Json? j) {
    if (j == null) {
      return PetStreak(
        status: 'none',
        stage: 'egg',
        streakDays: 0,
        growthPoints: 0,
        growthLevel: 1,
        growthNext: 100,
        myAccepted: false,
        partnerAccepted: false,
        petHidden: false,
        missions: const [],
      );
    }
    return PetStreak(
      status: asStr(j['status'], 'none'),
      stage: asStr(j['stage'], 'egg'),
      streakDays: asInt(j['streak_days']),
      petName: asStrOrNull(j['pet_name']),
      growthPoints: asInt(j['growth_points']),
      growthLevel: asInt(j['growth_level'], 1),
      growthNext: asInt(j['growth_next'], 100),
      myAccepted: asBool(j['my_accepted']),
      partnerAccepted: asBool(j['partner_accepted']),
      petHidden: asBool(j['pet_hidden']),
      missions: asList(j['missions'], PetStreakMission.fromJson),
      assetsVersion: asInt(j['assets_version'], 1),
    );
  }

  final String status;
  final String stage;
  final int streakDays;
  final String? petName;
  final int growthPoints;
  final int growthLevel;
  final int growthNext;
  final bool myAccepted;
  final bool partnerAccepted;
  final bool petHidden;
  final List<PetStreakMission> missions;
  final int assetsVersion;

  bool get isInvite => status == 'invite';
  bool get isActive => status == 'active';
  bool get isDeclined => status == 'declined';
  bool get showPet => isActive && !petHidden;
  bool get bothAccepted => myAccepted && partnerAccepted;
  String get displayName => (petName != null && petName!.trim().isNotEmpty) ? petName!.trim() : 'Tu mascota';
}