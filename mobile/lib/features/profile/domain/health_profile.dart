enum Gender { male, female }

enum ActivityLevel { sedentary, light, moderate, active, veryActive }

enum Goal { lose, maintain, gain }

enum BmiCategory { underweight, normal, overweight, obese }

String _activityToJson(ActivityLevel a) => a == ActivityLevel.veryActive ? 'very_active' : a.name;
ActivityLevel _activityFromJson(String s) =>
    s == 'very_active' ? ActivityLevel.veryActive : ActivityLevel.values.byName(s);

List<String> _strings(Object? v) => (v as List? ?? const []).cast<String>();

/// "HH:mm" 24h.
class ClockTime {
  const ClockTime(this.hour, this.minute);
  final int hour;
  final int minute;

  factory ClockTime.parse(String s) {
    final p = s.split(':');
    return ClockTime(int.parse(p[0]), int.parse(p[1]));
  }

  String toJson() => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  @override
  bool operator ==(Object other) => other is ClockTime && other.hour == hour && other.minute == minute;
  @override
  int get hashCode => Object.hash(hour, minute);
}

class HealthProfile {
  const HealthProfile({
    required this.fullName,
    required this.dateOfBirth,
    required this.gender,
    required this.heightCm,
    required this.weightKg,
    required this.targetWeightKg,
    required this.activityLevel,
    required this.goal,
    required this.sleepTime,
    required this.wakeTime,
    this.dietaryPreferences = const [],
    this.allergies = const [],
    this.intolerances = const [],
    this.medicalConditions = const [],
  });

  final String fullName;
  final DateTime dateOfBirth;
  final Gender gender;
  final double heightCm;
  final double weightKg;
  final double targetWeightKg;
  final ActivityLevel activityLevel;
  final Goal goal;
  final List<String> dietaryPreferences;
  final List<String> allergies;
  final List<String> intolerances;
  final List<String> medicalConditions;
  final ClockTime sleepTime;
  final ClockTime wakeTime;

  factory HealthProfile.fromJson(Map<String, dynamic> j) => HealthProfile(
        fullName: j['fullName'] as String,
        dateOfBirth: DateTime.parse(j['dateOfBirth'] as String),
        gender: Gender.values.byName(j['gender'] as String),
        heightCm: (j['heightCm'] as num).toDouble(),
        weightKg: (j['weightKg'] as num).toDouble(),
        targetWeightKg: (j['targetWeightKg'] as num).toDouble(),
        activityLevel: _activityFromJson(j['activityLevel'] as String),
        goal: Goal.values.byName(j['goal'] as String),
        dietaryPreferences: _strings(j['dietaryPreferences']),
        allergies: _strings(j['allergies']),
        intolerances: _strings(j['intolerances']),
        medicalConditions: _strings(j['medicalConditions']),
        sleepTime: ClockTime.parse(j['sleepTime'] as String),
        wakeTime: ClockTime.parse(j['wakeTime'] as String),
      );

  /// Never includes any user/owner id — the server derives it from the JWT.
  Map<String, dynamic> toJson() => {
        'fullName': fullName,
        'dateOfBirth':
            '${dateOfBirth.year.toString().padLeft(4, '0')}-${dateOfBirth.month.toString().padLeft(2, '0')}-${dateOfBirth.day.toString().padLeft(2, '0')}',
        'gender': gender.name,
        'heightCm': _r1(heightCm),
        'weightKg': _r1(weightKg),
        'targetWeightKg': _r1(targetWeightKg),
        'activityLevel': _activityToJson(activityLevel),
        'goal': goal.name,
        'dietaryPreferences': dietaryPreferences,
        'allergies': allergies,
        'intolerances': intolerances,
        'medicalConditions': medicalConditions,
        'sleepTime': sleepTime.toJson(),
        'wakeTime': wakeTime.toJson(),
      };

  static double _r1(double v) => (v * 10).roundToDouble() / 10;
}

class Macros {
  const Macros({required this.proteinG, required this.carbsG, required this.fatG});
  final int proteinG;
  final int carbsG;
  final int fatG;
}

/// Server-computed estimates (Mifflin-St Jeor). Always estimates.
class HealthEstimates {
  const HealthEstimates({
    required this.ageYears,
    required this.bmi,
    required this.bmiCategory,
    required this.bmrKcal,
    required this.tdeeKcal,
    required this.calorieTargetKcal,
    required this.macros,
  });

  final int ageYears;
  final double bmi;
  final BmiCategory bmiCategory;
  final int bmrKcal;
  final int tdeeKcal;
  final int calorieTargetKcal;
  final Macros macros;

  factory HealthEstimates.fromJson(Map<String, dynamic> j) {
    final m = j['macros'] as Map<String, dynamic>;
    return HealthEstimates(
      ageYears: (j['ageYears'] as num).toInt(),
      bmi: (j['bmi'] as num).toDouble(),
      bmiCategory: BmiCategory.values.byName(j['bmiCategory'] as String),
      bmrKcal: (j['bmrKcal'] as num).toInt(),
      tdeeKcal: (j['tdeeKcal'] as num).toInt(),
      calorieTargetKcal: (j['calorieTargetKcal'] as num).toInt(),
      macros: Macros(
        proteinG: (m['proteinG'] as num).toInt(),
        carbsG: (m['carbsG'] as num).toInt(),
        fatG: (m['fatG'] as num).toInt(),
      ),
    );
  }
}

class ProfileBundle {
  const ProfileBundle(this.profile, this.estimates);
  final HealthProfile profile;
  final HealthEstimates estimates;

  factory ProfileBundle.fromJson(Map<String, dynamic> j) => ProfileBundle(
        HealthProfile.fromJson(j['profile'] as Map<String, dynamic>),
        HealthEstimates.fromJson(j['estimates'] as Map<String, dynamic>),
      );
}
