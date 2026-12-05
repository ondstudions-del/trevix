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

class PetAttentionTip {
  PetAttentionTip({required this.key, required this.title, required this.body, required this.emoji});

  factory PetAttentionTip.fromJson(Json j) => PetAttentionTip(
        key: asStr(j['key']),
        title: asStr(j['title']),
        body: asStr(j['body']),
        emoji: asStr(j['emoji'], '🔥'),
      );

  final String key;
  final String title;
  final String body;
  final String emoji;
}

class PetStreak {
  PetStreak({
    required this.status,
    required this.stage,
    required this.streakDays,
    this.streakOn = false,
    this.petName,
    required this.growthPoints,
    required this.growthLevel,
    required this.growthNext,
    required this.myAccepted,
    required this.partnerAccepted,
    required this.petHidden,
    this.petAttentionPush = true,
    this.myActiveOn,
    this.streakToday,
    required this.missions,
    this.attentionTips = const [],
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
    final days = asInt(j['streak_days']);
    return PetStreak(
      status: asStr(j['status'], 'none'),
      stage: asStr(j['stage'], 'egg'),
      streakDays: days,
      streakOn: j.containsKey('streak_on') ? asBool(j['streak_on']) : days > 0,
      petName: asStrOrNull(j['pet_name']),
      growthPoints: asInt(j['growth_points']),
      growthLevel: asInt(j['growth_level'], 1),
      growthNext: asInt(j['growth_next'], 100),
      myAccepted: asBool(j['my_accepted']),
      partnerAccepted: asBool(j['partner_accepted']),
      petHidden: asBool(j['pet_hidden']),
      petAttentionPush: asBool(j['pet_attention_push'] ?? 1),
      myActiveOn: asStrOrNull(j['my_active_on']),
      streakToday: asStrOrNull(j['streak_today']),
      missions: asList(j['missions'], PetStreakMission.fromJson),
      attentionTips: asList(j['attention_tips'], PetAttentionTip.fromJson),
      assetsVersion: asInt(j['assets_version'], 1),
    );
  }

  final String status;
  final String stage;
  final int streakDays;
  final bool streakOn;
  final String? petName;
  final int growthPoints;
  final int growthLevel;
  final int growthNext;
  final bool myAccepted;
  final bool partnerAccepted;
  final bool petHidden;
  final bool petAttentionPush;
  final String? myActiveOn;

  /// Día local del iniciador (YYYY-MM-DD) según el servidor.
  final String? streakToday;
  final List<PetStreakMission> missions;
  final List<PetAttentionTip> attentionTips;
  final int assetsVersion;

  bool get isInvite => status == 'invite';
  bool get isActive => status == 'active';
  bool get isDeclined => status == 'declined';
  bool get showPet => isActive && !petHidden;
  bool get bothAccepted => myAccepted && partnerAccepted;
  /// Tras 3 días el huevo pasa a baby: ahí empieza el contador visible ×N.
  bool get hatched => stage == 'baby' || streakDays >= 3;
  String get displayName => (petName != null && petName!.trim().isNotEmpty) ? petName!.trim() : 'Tu mascota';

  /// Hoy (día local del iniciador) aún no aportó mensaje → conviene mostrar tips.
  bool get needsAttentionToday {
    if (!isActive) return false;
    final on = myActiveOn;
    if (on == null || on.isEmpty) return true;
    final today = streakToday;
    if (today != null && today.isNotEmpty) return on != today;
    final now = DateTime.now().toUtc();
    final stamp = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    return on != stamp;
  }
}
