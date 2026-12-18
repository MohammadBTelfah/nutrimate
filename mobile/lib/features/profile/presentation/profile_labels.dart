import '../../../l10n/app_localizations.dart';
import '../domain/health_profile.dart';

extension ProfileLabels on AppLocalizations {
  String genderLabel(Gender g) => switch (g) {
        Gender.male => genderMale,
        Gender.female => genderFemale,
      };

  String activityLabel(ActivityLevel a) => switch (a) {
        ActivityLevel.sedentary => activitySedentary,
        ActivityLevel.light => activityLight,
        ActivityLevel.moderate => activityModerate,
        ActivityLevel.active => activityActive,
        ActivityLevel.veryActive => activityVeryActive,
      };

  String goalLabel(Goal g) => switch (g) {
        Goal.lose => goalLose,
        Goal.maintain => goalMaintain,
        Goal.gain => goalGain,
      };

  String bmiLabel(BmiCategory c) => switch (c) {
        BmiCategory.underweight => bmiUnderweight,
        BmiCategory.normal => bmiNormal,
        BmiCategory.overweight => bmiOverweight,
        BmiCategory.obese => bmiObese,
      };
}
