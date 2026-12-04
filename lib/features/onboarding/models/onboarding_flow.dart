/// Stable IDs are persisted; displayed translations never become answer values.
class OnboardingFlow {
  static const goals = ['wind-down', 'focus', 'frequencies', 'speaker-check'];
  final Set<String> selectedGoals = {};
  final Map<String, String> answers = {};
  String? primaryGoal;
  int index = 0;

  bool get isUtility =>
      primaryGoal == 'frequencies' || primaryGoal == 'speaker-check';
  List<String> get steps => [
    'goals',
    if (selectedGoals.length > 1) 'primary',
    if (isUtility) ...[
      'utility',
      'explanation',
    ] else ...[
      'context',
      'frequency',
      'reflection',
      'session',
      'sound',
    ],
    'summary',
  ];
  String get step => steps[index];
  bool get canContinue => switch (step) {
    'goals' => selectedGoals.isNotEmpty,
    'primary' => primaryGoal != null && selectedGoals.contains(primaryGoal),
    'context' ||
    'frequency' ||
    'utility' ||
    'session' ||
    'sound' => answers.containsKey(step),
    _ => true,
  };

  void toggleGoal(String goal) {
    if (!goals.contains(goal)) return;
    if (!selectedGoals.remove(goal)) selectedGoals.add(goal);
    // Changing the upstream choice invalidates all downstream answers.
    primaryGoal = selectedGoals.length == 1 ? selectedGoals.single : null;
    answers.clear();
  }

  void selectPrimary(String goal) {
    if (!selectedGoals.contains(goal)) return;
    if (primaryGoal != goal) answers.clear();
    primaryGoal = goal;
  }

  List<String> get options => switch (step) {
    'goals' => goals,
    'primary' => goals.where(selectedGoals.contains).toList(),
    'context' =>
      primaryGoal == 'focus'
          ? [
              'background-noise',
              'busy-environment',
              'getting-started',
              'exploring',
            ]
          : ['bedtime', 'after-work', 'short-break', 'exploring'],
    'frequency' => ['most-days', 'few-times-week', 'occasionally', 'unsure'],
    'session' =>
      primaryGoal == 'focus'
          ? ['work', 'study', 'reading', 'other']
          : ['before-bed', 'after-work', 'break-time'],
    'sound' =>
      primaryGoal == 'focus'
          ? ['laser_focus', 'clarity_surge', 'power_wave']
          : answers['session'] == 'before-bed'
          ? ['velvet_night', 'peaceful_drift', 'amber_glow']
          : ['tranquil_stream', 'gentle_meadow', 'harmony_blend'],
    'utility' =>
      primaryGoal == 'frequencies'
          ? ['choose-frequency', 'compare-tones', 'explore-controls']
          : ['test-tone', 'compare-tones', 'speaker-tools'],
    _ => [],
  };

  void select(String value) {
    if (!options.contains(value)) return;
    if (step == 'goals') {
      toggleGoal(value);
    } else if (step == 'primary') {
      selectPrimary(value);
    } else {
      if (step == 'session' && answers[step] != value) answers.remove('sound');
      answers[step] = value;
    }
  }

  bool next() {
    if (!canContinue || index == steps.length - 1) return false;
    index++;
    return true;
  }

  void back() {
    if (index > 0) index--;
  }

  Map<String, String> get attributes => {
    'onboarding_variant': 'guided-v1',
    'onboarding_goals': goals.where(selectedGoals.contains).join(','),
    'onboarding_goal_count': '${selectedGoals.length}',
    if (primaryGoal != null) 'primary_goal': primaryGoal!,
    if (answers['context'] != null) 'use_context': answers['context']!,
    if (answers['frequency'] != null) 'need_frequency': answers['frequency']!,
    if (answers['session'] != null) 'session_context': answers['session']!,
    if (answers['sound'] != null) 'preferred_sound_id': answers['sound']!,
    if (answers['utility'] != null) 'utility_intent': answers['utility']!,
  };
}
