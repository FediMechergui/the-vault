import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:the_vault/api.dart';
import 'package:the_vault/capture_screen.dart';
import 'package:the_vault/main.dart';

class FaceFlowApi extends VaultApi {
  final List<String> started = [];
  @override
  Future<void> refreshProfile() async {}

  @override
  Future<Map<String, dynamic>> start(String layer, bool enrollment) async {
    started.add('$layer:$enrollment');
    throw VaultException('Camera session requested');
  }
}

void main() {
  test('a legacy server cannot silently omit the identity check', () {
    final current = <String, dynamic>{
      'workflow': 'face-person-expression-v2',
      'layer': 'face',
      'repetitions': 1,
      'duration_ms': 6500,
    };
    expect(() => validateFaceChallenge(current), returnsNormally);
    expect(
      () => validateFaceChallenge({...current, 'workflow': null}),
      throwsA(isA<VaultException>()),
    );
    expect(
      () => validateFaceChallenge({...current, 'layer': 'hand'}),
      throwsA(isA<VaultException>()),
    );
  });

  test(
    'the camera guide moves through both expressions and neutral pauses',
    () {
      expect(faceRecordingPrompt(0), contains('relaxed'));
      expect(faceRecordingPrompt(1499), contains('relaxed'));
      expect(
        faceRecordingPrompt(1500),
        'Hold a smile with your mouth mostly closed.',
      );
      expect(
        faceRecordingPrompt(2999),
        'Hold a smile with your mouth mostly closed.',
      );
      expect(faceRecordingPrompt(3000), 'Relax your face again.');
      expect(faceRecordingPrompt(4000), 'Open your mouth and hold it.');
      expect(faceRecordingPrompt(5499), 'Open your mouth and hold it.');
      expect(faceRecordingPrompt(5500), 'Close your mouth. Relax your face.');
    },
  );

  testWidgets(
    'old templates lead to a single face recording, without layer selection',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = FaceFlowApi()
        ..managementToken = 'paired-account'
        ..profile = {
          'id': 'existing',
          'pseudo': 'tester',
          'sequence': ['face'],
          'enrolled': ['face'],
          'needs_reenrollment': true,
        };
      await tester.pumpWidget(VaultApp(api: api, initialize: false));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open my vault'));
      await tester.tap(find.text('Open my vault'));
      await tester.pumpAndSettle();
      expect(find.text('One face.\nTwo checks.'), findsOneWidget);
      expect(
        find.textContaining('Your earlier recording needs updating'),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Save my ritual'), findsNothing);
      expect(api.started, isEmpty);
      await tester.ensureVisible(find.text('Replace my face recording'));
      await tester.tap(find.text('Replace my face recording'));
      await tester.pumpAndSettle();
      expect(api.started, ['face:true']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
