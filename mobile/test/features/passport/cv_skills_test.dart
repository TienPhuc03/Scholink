import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/features/passport/passport_edit_view.dart';
import 'package:scholink_mobile/features/passport/passport_repository.dart';
import 'package:scholink_mobile/features/passport/passport_viewmodel.dart';

import '../auth/auth_test_fakes.dart';
import 'passport_test.dart' show grpcPassport;

void main() {
  testWidgets(
      'skills read from the CV are reviewed (untick, fix, add) before they join the form',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ScriptedApiClient api = ScriptedApiClient()
      ..reply(ApiEndpoints.passport, <String, dynamic>{
        ...grpcPassport(),
        'skills': <String>['Python'],
        'cvAssetId': 'ast_cv',
      })
      ..reply(ApiEndpoints.passportCvSkills, <String, dynamic>{
        'skills': <String>['Python', 'Reakt', 'Docker', 'Làm việc nhóm'],
        'source': 'OCR',
        'cvFileName': 'cv.pdf',
      });
    final PassportViewModel vm = PassportViewModel(PassportRepository(api));
    await vm.loadPassport();
    await tester.pumpWidget(MaterialApp(home: PassportEditView(viewModel: vm)));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('skills_from_cv')));
    await tester.tap(find.byKey(const Key('skills_from_cv')));
    await tester.pumpAndSettle();

    // Python is already on the Passport; the scan typo is fixed; teamwork is unticked; one added.
    expect(find.text('Đã có trong hồ sơ'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cv_skill_name_1')), 'React');
    await tester.tap(find.byKey(const Key('cv_skill_pick_3')));
    await tester.enterText(find.widgetWithText(TextField, 'Thêm kỹ năng khác'), 'Figma');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm 3 kỹ năng vào hồ sơ'));
    await tester.pumpAndSettle();

    for (final String s in <String>['Python', 'React', 'Docker', 'Figma']) {
      expect(find.widgetWithText(InputChip, s), findsOneWidget, reason: s);
    }
    expect(find.widgetWithText(InputChip, 'Làm việc nhóm'), findsNothing);
    // Nothing is saved until the student presses Lưu.
    expect(api.calls.where((RecordedCall c) => c.method == 'PUT'), isEmpty);
  });
}
