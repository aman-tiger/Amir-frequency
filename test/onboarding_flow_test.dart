import 'package:flutter_test/flutter_test.dart';
import 'package:hertz_frequency/features/onboarding/models/onboarding_flow.dart';

void main() {
  test('requires a goal and asks primary only for multiple selections', () {
    final flow = OnboardingFlow();
    expect(flow.next(), isFalse);
    flow.select('focus');
    expect(flow.primaryGoal, 'focus');
    expect(flow.steps, isNot(contains('primary')));
    flow.select('speaker-check');
    expect(flow.primaryGoal, isNull);
    expect(flow.next(), isTrue);
    expect(flow.step, 'primary');
    expect(flow.canContinue, isFalse);
    flow.select('speaker-check');
    flow.next();
    expect(flow.step, 'utility');
    expect(flow.steps, isNot(contains('context')));
  });

  test(
    'back keeps answers, changing the main goal clears dependent answers',
    () {
      final flow = OnboardingFlow()
        ..select('focus')
        ..next()
        ..select('background-noise')
        ..next()
        ..select('most-days');
      flow.back();
      expect(flow.answers['context'], 'background-noise');
      flow.back();
      flow.select('focus'); // deselect
      flow.select('wind-down');
      expect(flow.answers, isEmpty);
      flow.next();
      expect(flow.options, contains('bedtime'));
      expect(flow.options, isNot(contains('background-noise')));
    },
  );

  test('session changes invalidate starting sound and IDs remain stable', () {
    final flow = OnboardingFlow()
      ..select('wind-down')
      ..next()
      ..select('bedtime')
      ..next()
      ..select('occasionally')
      ..next()
      ..next();
    expect(flow.step, 'session');
    flow.select('before-bed');
    flow.next();
    flow.select('velvet_night');
    expect(flow.attributes['preferred_sound_id'], 'velvet_night');
    flow.back();
    flow.select('break-time');
    flow.next();
    expect(flow.answers['sound'], isNull);
    expect(flow.canContinue, isFalse);
    expect(flow.options, contains('tranquil_stream'));
    flow.select('tranquil_stream');
    flow.next();
    expect(flow.step, 'summary');
    expect(flow.attributes['session_context'], 'break-time');
  });

  test('invalid answers cannot bypass question validation', () {
    final flow = OnboardingFlow()..select('invented');
    expect(flow.selectedGoals, isEmpty);
    flow.select('frequencies');
    flow.next();
    flow.select('bedtime');
    expect(flow.canContinue, isFalse);
    flow.select('choose-frequency');
    flow.next();
    flow.next();
    expect(flow.step, 'summary');
    expect(flow.next(), isFalse);
  });
}
