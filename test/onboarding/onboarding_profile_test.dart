import 'package:flutter_test/flutter_test.dart';
import 'package:nyto_app/features/onboarding/interest_bubbles.dart';
import 'package:nyto_app/features/onboarding/onboarding_data.dart';
import 'package:nyto_app/features/onboarding/steps/intents_step.dart';

void main() {
  group('OnboardingData.toProfilePatch', () {
    test('sends only the answers the member gave', () {
      final data = OnboardingData();
      expect(data.toProfilePatch(), isEmpty);
    });

    test('carries intents, interests and the trimmed first name', () {
      final data = OnboardingData()
        ..firstName = '  Meera '
        ..gender = 'woman'
        ..socialEnergy = 'extrovert';
      data.intents.addAll(['discover', 'host']);
      data.interests.addAll(['fine_dining', 'tea_coffee']);

      final patch = data.toProfilePatch();
      expect(patch['firstName'], 'Meera');
      expect(patch['intents'], ['discover', 'host']);
      expect(patch['interests'], ['fine_dining', 'tea_coffee']);
      expect(patch['gender'], 'woman');
      expect(patch['socialEnergy'], 'extrovert');
    });

    test('never re-sends the phone number already proven by OTP', () {
      final data = OnboardingData()..phone = '9876543210';
      expect(data.toProfilePatch().containsKey('phone'), isFalse);
    });
  });

  group('onboarding catalogues', () {
    test('the flow is the agreed 10 steps', () {
      expect(OnboardingData.totalSteps, 10);
    });

    test('interest ids are unique across every bubble', () {
      final ids = [for (final b in interestBubbles) ...b.interestIds];
      expect(ids.toSet().length, ids.length);
      for (final id in ids) {
        expect(interestById(id), isNotNull, reason: id);
      }
    });

    test('intent ids match what the server accepts', () {
      expect(onboardingIntents.map((i) => i.id).toSet(), {'discover', 'join', 'host', 'spontaneous'});
    });
  });
}
