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
    isUtility ? 'utility' : 'context',
    'experience',
    'frequency',
    if (primaryGoal != 'speaker-check') 'sound',
    'duration',
  ];
  String get step => steps[index];
  bool get canContinue => switch (step) {
    'goals' => selectedGoals.isNotEmpty,
    'context' ||
    'frequency' ||
    'utility' ||
    'experience' ||
    'duration' ||
    'sound' => answers.containsKey(step),
    _ => true,
  };

  void toggleGoal(String goal) {
    if (!goals.contains(goal)) return;
    if (primaryGoal != goal) {
      selectedGoals
        ..clear()
        ..add(goal);
      primaryGoal = goal;
      answers.clear();
    }
  }

  List<String> get options => switch (step) {
    'goals' => goals,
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
    'experience' => ['new-to-sound', 'tried-sound', 'regular-listener'],
    'duration' =>
      primaryGoal == 'speaker-check'
          ? ['water-15', 'water-30', 'water-60']
          : ['timer-15', 'timer-30', 'timer-60', 'timer-off'],
    'sound' =>
      primaryGoal == 'focus'
          ? ['laser_focus', 'clarity_surge', 'power_wave']
          : answers['context'] == 'bedtime'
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
    } else {
      if (step == 'context' && answers[step] != value) answers.remove('sound');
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
    'onboarding_variant': 'guided-v2',
    'onboarding_goals': goals.where(selectedGoals.contains).join(','),
    'onboarding_goal_count': '${selectedGoals.length}',
    if (primaryGoal != null) 'primary_goal': primaryGoal!,
    if (answers['context'] != null) 'use_context': answers['context']!,
    if (answers['frequency'] != null) 'need_frequency': answers['frequency']!,
    if (answers['context'] != null)
      'session_context': answers['context'] == 'bedtime'
          ? 'before-bed'
          : answers['context']!,
    if (answers['experience'] != null)
      'sound_experience': answers['experience']!,
    if (answers['duration'] != null) 'preferred_duration': answers['duration']!,
    if (answers['sound'] != null) 'preferred_sound_id': answers['sound']!,
    if (answers['utility'] != null) 'utility_intent': answers['utility']!,
  };

  Map<String, dynamic> toDraft() => {
    'version': 2,
    'goal': primaryGoal,
    'answers': Map<String, String>.of(answers),
    'step': step,
  };

  void restoreDraft(Map<String, dynamic> draft) {
    if (draft['version'] != 2 || !goals.contains(draft['goal'])) return;
    toggleGoal(draft['goal'] as String);
    final saved = draft['answers'];
    // Keep existing v2 drafts, including ones saved on a removed screen.
    final resumeStep = switch (draft['step']) {
      'explanation' => 'frequency',
      'safety' || 'summary' => 'duration',
      final value => value,
    };
    // Replay validation in dependency order; malformed/stale values cannot skip
    // unanswered steps, and a stale sound cannot belong to another context.
    for (var i = 1; i < steps.length; i++) {
      index = i;
      final value = saved is Map ? saved[step] : null;
      if (value is String && options.contains(value)) select(value);
      if (!canContinue || step == resumeStep) return;
    }
  }
}
