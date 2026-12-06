import 'package:flutter_test/flutter_test.dart';
import 'package:hertz_frequency/features/onboarding/models/onboarding_flow.dart';

void main() {
  for (final goal in OnboardingFlow.goals) {
    test('$goal has exactly eight distinct, validated screens', () {
      final flow = OnboardingFlow();
      expect(flow.next(), isFalse);
      flow.select(goal);
      expect(flow.steps, hasLength(8));
      expect(flow.steps.toSet(), hasLength(8));
      expect(flow.steps, isNot(contains('reflection')));
      expect(flow.steps, isNot(contains('primary')));
      expect(flow.steps, isNot(contains('session')));
      final visited = <String>[];
      do {
        visited.add(flow.step);
        if (!flow.canContinue) {
          flow.select('invented');
          expect(flow.canContinue, isFalse);
          flow.select(flow.options.first);
        }
      } while (flow.next());
      expect(visited, flow.steps);
      expect(flow.step, 'summary');
      expect(flow.attributes['primary_goal'], goal);
      expect(flow.attributes['preferred_duration'], isNotNull);
    });
  }

  test('one goal only; changing it invalidates dependent answers', () {
    final flow = OnboardingFlow()
      ..select('focus')
      ..next()
      ..select('background-noise');
    flow.back();
    expect(flow.answers['context'], 'background-noise');
    flow.select('wind-down');
    expect(flow.selectedGoals, {'wind-down'});
    expect(flow.answers, isEmpty);
    flow.next();
    expect(flow.options, contains('bedtime'));
    expect(flow.options, isNot(contains('background-noise')));
  });

  test('changing context invalidates sound; IDs remain stable', () {
    final flow = OnboardingFlow()..select('wind-down');
    flow.next();
    flow.select('bedtime');
    while (flow.step != 'sound') {
      if (!flow.canContinue) flow.select(flow.options.first);
      flow.next();
    }
    flow.select('velvet_night');
    expect(flow.attributes['preferred_sound_id'], 'velvet_night');
    while (flow.step != 'context') {
      flow.back();
    }
    flow.select('short-break');
    expect(flow.answers['sound'], isNull);
    expect(flow.attributes['session_context'], 'short-break');
    while (flow.step != 'sound') {
      flow.next();
    }
    expect(flow.options, contains('tranquil_stream'));
    expect(flow.canContinue, isFalse);
  });

  test('valid draft resumes; malformed answers cannot skip a question', () {
    final original = OnboardingFlow()
      ..select('focus')
      ..next()
      ..select('background-noise')
      ..next()
      ..select('new-to-sound')
      ..next();
    final restored = OnboardingFlow()..restoreDraft(original.toDraft());
    expect(restored.step, 'explanation');
    expect(restored.attributes, original.attributes);
    final invalid = OnboardingFlow()
      ..restoreDraft({
        'version': 2,
        'goal': 'focus',
        'answers': {'context': 'bedtime'},
        'step': 'summary',
      });
    expect(invalid.step, 'context');
    expect(invalid.canContinue, isFalse);
    expect(invalid.answers, isEmpty);
  });
}
