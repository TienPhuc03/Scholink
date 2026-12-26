import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/core/errors/failures.dart';
import 'package:scholink_mobile/core/widgets/refresh_error_banner.dart';
import 'package:scholink_mobile/features/team/team_list_view.dart';
import 'package:scholink_mobile/features/team/team_model.dart';
import 'package:scholink_mobile/features/team/team_repository.dart';
import 'package:scholink_mobile/features/team/team_viewmodel.dart';
import 'package:scholink_mobile/features/team/widgets/team_form_sheet.dart';

import '../auth/auth_test_fakes.dart';

const String _compId = 'comp_ai_2026';
const String _compTitle = 'Scholink AI Challenge 2026';
const String _teamId = 'team_1';
const String _leaderId = 'stu_leader';
const String _memberId = 'stu_member';
const String _outsiderId = 'stu_outsider';

// 1x1 transparent PNG data URI for testing picked images without network calls.
const String _pickedImageDataUri =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

class _ControllableApiClient extends ScriptedApiClient {
  final Map<String, Completer<void>> postGates = <String, Completer<void>>{};
  final Map<String, Completer<void>> patchGates = <String, Completer<void>>{};

  @override
  Future<Response<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    final Completer<void>? gate = postGates.remove(path);
    if (gate != null) {
      await gate.future;
    }
    return super.post<T>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }

  @override
  Future<Response<T>> patch<T>(
    String path, {
    dynamic data,
    Options? options,
  }) async {
    final Completer<void>? gate = patchGates.remove(path);
    if (gate != null) {
      await gate.future;
    }
    return super.patch<T>(path, data: data, options: options);
  }
}

Map<String, dynamic> _teamJson({
  String id = _teamId,
  String name = 'Đội Alpha',
  String description = 'Làm hệ thống gợi ý (Tuyển: Flutter, Python)',
  int minSize = 2,
  int maxSize = 4,
  int memberCount = 2,
  String status = 'FORMING',
  String? competitionStatus,
}) {
  final List<Map<String, dynamic>> members = <Map<String, dynamic>>[
    <String, dynamic>{
      'studentId': _leaderId,
      'role': 'LEADER',
      'fullName': 'Nguyễn Trưởng Đội',
    },
    for (int i = 1; i < memberCount; i++)
      <String, dynamic>{
        'studentId': i == 1 ? _memberId : 'stu_member_$i',
        'role': 'MEMBER',
        'fullName': 'Thành Viên $i',
      },
  ];
  return <String, dynamic>{
    'id': id,
    'competitionId': _compId,
    'competitionTitle': _compTitle,
    'name': name,
    'description': description,
    'leaderId': _leaderId,
    'minSize': minSize,
    'maxSize': maxSize,
    'status': status,
    'members': members,
    if (competitionStatus != null) 'competitionStatus': competitionStatus,
  };
}

Map<String, dynamic> _joinRequestJson(
  int index, {
  String status = 'PENDING',
}) =>
    <String, dynamic>{
      'id': 'req_$index',
      'teamId': _teamId,
      'competitionId': _compId,
      'applicantId': 'stu_app_$index',
      'message': 'Lời nhắn ứng tuyển số $index',
      'status': status,
      'appliedAt': '2026-05-01T10:00:00.000Z',
      'applicant': <String, dynamic>{
        'fullName': 'Ứng Viên $index',
      },
    };

class _TeamViewHarness {
  final _ControllableApiClient api = _ControllableApiClient();
  final InMemorySecureStorage storage = InMemorySecureStorage()
    ..userId = _leaderId;

  _TeamViewHarness() {
    api.reply(ApiEndpoints.opportunities, <String, dynamic>{
      'items': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': _compId,
          'title': _compTitle,
          'status': 'PUBLISHED',
        },
      ],
    });
    api.reply(ApiEndpoints.myCompetitionSuggestions, <dynamic>[]);
    api.reply(
      ApiEndpoints.competitionTeams(_compId),
      <Map<String, dynamic>>[_teamJson()],
    );
    api.reply(ApiEndpoints.myTeams, <Map<String, dynamic>>[_teamJson()]);
    api.reply(ApiEndpoints.myJoinRequests, <dynamic>[]);
    api.reply(ApiEndpoints.teamJoinRequests(_teamId), <dynamic>[]);
  }

  TeamViewModel buildViewModel() => TeamViewModel(
        repository: TeamRepository(api),
        secureStorage: storage,
      );
}

/// Pumps enough frames for async loads and FadeSlideTransition without hanging
/// on PulsingWidget's repeating animation.
Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('TeamListView navigation, card chrome and accessibility', () {
    testWidgets('FE-11: hides BackButton on root tab and shows it when pushed',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey<String>('root_team_tab'),
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);
      expect(find.byType(BackButton), findsNothing);

      final _TeamViewHarness h2 = _TeamViewHarness();
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey<String>('pushed_team_page'),
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  unawaited(
                    Navigator.of(ctx).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => TeamListView(
                          viewModel: h2.buildViewModel(),
                          competitionId: _compId,
                          competitionTitle: _compTitle,
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Mở đội thi'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở đội thi'));
      await _pumpFrames(tester);
      expect(find.byType(BackButton), findsOneWidget);
    });

    testWidgets(
        'FE-24 & FE-18/19: no verified icon on card and 48dp popup menu target',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);

      expect(find.byIcon(Icons.verified_rounded), findsNothing);

      final Finder menuFinder = find.byKey(const Key('team_card_menu_$_teamId'));
      expect(menuFinder, findsOneWidget);
      final Size menuSize = tester.getSize(menuFinder);
      expect(menuSize.width, greaterThanOrEqualTo(48));
      expect(menuSize.height, greaterThanOrEqualTo(48));
      final PopupMenuButton<String> menu =
          tester.widget<PopupMenuButton<String>>(menuFinder);
      expect(menu.tooltip, 'Tùy chọn đội');
    });
  });

  group('TeamListView error and refresh states (FE-08)', () {
    testWidgets(
        'shows error state with retry button on empty list load failure and recovers on retry',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      h.api.reply(
        ApiEndpoints.competitionTeams(_compId),
        const NetworkFailure(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);

      expect(find.byKey(const Key('team_list_error_state')), findsOneWidget);
      expect(find.textContaining('Không thể kết nối'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Không tìm thấy đội thi phù hợp'), findsNothing);

      // Retry succeeds and shows the team.
      h.api.reply(
        ApiEndpoints.competitionTeams(_compId),
        <Map<String, dynamic>>[_teamJson()],
      );
      await tester.tap(find.byKey(const Key('team_list_retry')));
      await _pumpFrames(tester);

      expect(find.byKey(const Key('team_list_error_state')), findsNothing);
      expect(find.text('Đội Alpha'), findsOneWidget);
    });

    testWidgets(
        'keeps loaded teams and shows RefreshErrorBanner when refresh fails',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      final TeamViewModel vm = h.buildViewModel();
      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: vm,
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);
      expect(find.text('Đội Alpha'), findsOneWidget);

      h.api.reply(
        ApiEndpoints.competitionTeams(_compId),
        const NetworkFailure(),
      );
      await vm.loadTeams(_compId);
      await _pumpFrames(tester);

      expect(find.byType(RefreshErrorBanner), findsOneWidget);
      expect(find.text('Đội Alpha'), findsOneWidget);
    });
  });

  group('TeamListView team submission entry (FE-04)', () {
    testWidgets(
        'leader sees "Nộp hồ sơ đội", tapping closes sheet before invoking callback',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      TeamModel? openedTeam;
      String? openedTitle;

      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
            onOpenTeamSubmission: (TeamModel team, String title) {
              openedTeam = team;
              openedTitle = title;
            },
          ),
        ),
      );
      await _pumpFrames(tester);

      await tester.tap(find.text('Đội Alpha'));
      await _pumpFrames(tester);

      expect(find.byKey(const Key('team_detail_open_submission')),
          findsOneWidget);
      expect(find.text('Nộp hồ sơ đội'), findsOneWidget);

      await tester.tap(find.byKey(const Key('team_detail_open_submission')));
      await _pumpFrames(tester);

      expect(find.byKey(const Key('team_detail_open_submission')), findsNothing);
      expect(openedTeam?.id, _teamId);
      expect(openedTitle, _compTitle);
    });

    testWidgets('non-leader member sees "Xem phiên nộp hồ sơ"',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      h.storage.userId = _memberId;
      TeamModel? openedTeam;

      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
            onOpenTeamSubmission: (TeamModel team, String title) {
              openedTeam = team;
            },
          ),
        ),
      );
      await _pumpFrames(tester);

      await tester.tap(find.text('Đã tham gia'));
      await _pumpFrames(tester);

      expect(find.text('Xem phiên nộp hồ sơ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('team_detail_open_submission')));
      await _pumpFrames(tester);
      expect(openedTeam?.id, _teamId);
    });

    testWidgets(
        'hides submission action when competition is pending review or rejected',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      for (final String status in <String>['PENDING_REVIEW', 'REJECTED']) {
        final _TeamViewHarness h = _TeamViewHarness();
        h.api.reply(
          ApiEndpoints.competitionTeams(_compId),
          <Map<String, dynamic>>[_teamJson(competitionStatus: status)],
        );

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey<String>('submission_hidden_$status'),
            home: TeamListView(
              viewModel: h.buildViewModel(),
              competitionId: _compId,
              competitionTitle: _compTitle,
              onOpenTeamSubmission: (TeamModel _, String __) {},
            ),
          ),
        );
        await _pumpFrames(tester);

        await tester.tap(find.text('Đội Alpha'));
        await _pumpFrames(tester);

        expect(
          find.byKey(const Key('team_detail_open_submission')),
          findsNothing,
          reason: 'Should hide submission action for $status',
        );
      }
    });
  });

  group('TeamFormSheet size dropdowns, validation and persistence (FE-06, FE-14, FE-19)',
      () {
    testWidgets(
        'edit sheet with minSize=4, maxSize=5, memberCount=3 opens without crashing and restricts sizes',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      final TeamModel team = TeamModel.fromJson(
        _teamJson(minSize: 4, maxSize: 5, memberCount: 3),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TeamFormSheet(
              viewModel: h.buildViewModel(),
              existingTeam: team,
              currentCompetitionId: _compId,
              onPickImage: ({
                required BuildContext context,
                required bool isBanner,
                required void Function(String) onPicked,
              }) async {},
            ),
          ),
        ),
      );
      await _pumpFrames(tester);

      expect(tester.takeException(), isNull);

      final IconButton closeBtn =
          tester.widget<IconButton>(find.byKey(const Key('team_form_close')));
      expect(closeBtn.tooltip, 'Đóng');
      expect(
        tester.getSize(find.byKey(const Key('team_form_close'))).width,
        greaterThanOrEqualTo(48),
      );

      final DropdownButton<int> minField = tester.widget(
        find.descendant(
          of: find.byKey(const Key('team_form_min_size')),
          matching: find.byType(DropdownButton<int>),
        ),
      );
      final List<int?> minValues =
          minField.items!.map((DropdownMenuItem<int> i) => i.value).toList();
      expect(minValues, contains(4));
      expect(minValues, isNot(contains(1)));

      final DropdownButton<int> maxField = tester.widget(
        find.descendant(
          of: find.byKey(const Key('team_form_max_size')),
          matching: find.byType(DropdownButton<int>),
        ),
      );
      final List<int?> maxValues =
          maxField.items!.map((DropdownMenuItem<int> i) => i.value).toList();
      expect(maxValues, isNot(contains(1)));
      expect(maxValues, isNot(contains(2)));
      expect(maxValues, containsAll(<int>[3, 4, 5]));
    });

    testWidgets(
        'create sheet validates name length, keeps typed text & picked image on error, disables submit while sending, and closes on success',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      final TeamViewModel vm = h.buildViewModel();
      bool sheetClosed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  unawaited(
                    TeamFormSheet.showCreate(
                      context: ctx,
                      viewModel: vm,
                      currentCompetitionId: _compId,
                      initialCompetition: const CompetitionOption(
                        id: _compId,
                        title: _compTitle,
                      ),
                      onPickCompetition: () async => null,
                      onPickImage: ({
                        required BuildContext context,
                        required bool isBanner,
                        required void Function(String) onPicked,
                      }) async {
                        onPicked(_pickedImageDataUri);
                      },
                    ).then((CompetitionOption? res) {
                      if (res != null) {
                        sheetClosed = true;
                      }
                    }),
                  );
                },
                child: const Text('Mở tạo đội'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở tạo đội'));
      await _pumpFrames(tester);

      // Min dropdown never offers 1.
      final DropdownButton<int> minField = tester.widget(
        find.descendant(
          of: find.byKey(const Key('team_form_min_size')),
          matching: find.byType(DropdownButton<int>),
        ),
      );
      expect(
        minField.items!.map((DropdownMenuItem<int> i) => i.value),
        isNot(contains(1)),
      );

      // Too short name (< 3 chars) blocked client-side.
      await tester.enterText(find.byKey(const Key('team_form_name')), 'AB');
      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await _pumpFrames(tester);
      expect(find.text('Tên đội phải có ít nhất 3 ký tự.'), findsOneWidget);
      expect(h.api.callsTo(ApiEndpoints.teams), isEmpty);

      // Too long name (> 50 chars) blocked client-side.
      await tester.enterText(
          find.byKey(const Key('team_form_name')), 'A' * 51);
      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await _pumpFrames(tester);
      expect(find.text('Tên đội tối đa 50 ký tự.'), findsOneWidget);
      expect(h.api.callsTo(ApiEndpoints.teams), isEmpty);

      // Pick a custom banner image and fill valid data.
      await tester.ensureVisible(find.byKey(const Key('team_form_pick_banner')));
      await tester.tap(find.byKey(const Key('team_form_pick_banner')));
      await _pumpFrames(tester);

      await tester.enterText(
          find.byKey(const Key('team_form_name')), 'Đội Mới Sáng Tạo');
      await tester.enterText(
          find.byKey(const Key('team_form_desc')), 'Ý tưởng AI y tế');
      await tester.enterText(
          find.byKey(const Key('team_form_skills')), 'Flutter, PyTorch');

      // Pause POST /teams and fail first attempt.
      final Completer<void> gate = Completer<void>();
      h.api.postGates[ApiEndpoints.teams] = gate;
      h.api.reply(
        ApiEndpoints.teams,
        const ServerFailure(
          message: 'Tên đội đã tồn tại trong cuộc thi.',
          code: 'VALIDATION_ERROR',
          statusCode: 400,
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await tester.pump();

      // While sending: sheet stays open, submit disabled, spinner visible.
      expect(find.byType(TeamFormSheet), findsOneWidget);
      final ElevatedButton sendingBtn = tester.widget<ElevatedButton>(
        find.byKey(const Key('team_form_submit')),
      );
      expect(sendingBtn.onPressed, isNull);
      expect(
        find.descendant(
          of: find.byKey(const Key('team_form_submit')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );

      gate.complete();
      await _pumpFrames(tester);

      // On error: sheet stays open, error shown, typed data & picked banner kept.
      expect(find.byType(TeamFormSheet), findsOneWidget);
      expect(find.byKey(const Key('team_form_error')), findsOneWidget);
      expect(
          find.text('Tên đội đã tồn tại trong cuộc thi.'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('team_form_name')))
            .controller!
            .text,
        'Đội Mới Sáng Tạo',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('team_form_desc')))
            .controller!
            .text,
        'Ý tưởng AI y tế',
      );

      // Retry succeeds: sends the previously picked banner image and closes cleanly.
      h.api.reply(ApiEndpoints.teams, _teamJson(name: 'Đội Mới Sáng Tạo'));
      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await _pumpFrames(tester);
      await tester.pump(const Duration(milliseconds: 400));

      expect(sheetClosed, isTrue);
      expect(find.byType(TeamFormSheet), findsNothing);
      expect(tester.takeException(), isNull);
      final Map<String, dynamic> sentBody =
          h.api.callsTo(ApiEndpoints.teams).last.data as Map<String, dynamic>;
      expect(sentBody['bannerImageUrl'], _pickedImageDataUri);
    });

    testWidgets(
        'edit sheet keeps edited text & picked avatar on error, disables submit while sending, and closes on success',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      final TeamViewModel vm = h.buildViewModel();
      final TeamModel team = TeamModel.fromJson(_teamJson());
      bool editSaved = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  unawaited(
                    TeamFormSheet.showEdit(
                      context: ctx,
                      viewModel: vm,
                      team: team,
                      currentCompetitionId: _compId,
                      onPickImage: ({
                        required BuildContext context,
                        required bool isBanner,
                        required void Function(String) onPicked,
                      }) async {
                        onPicked(_pickedImageDataUri);
                      },
                    ).then((bool? ok) {
                      if (ok == true) {
                        editSaved = true;
                      }
                    }),
                  );
                },
                child: const Text('Mở sửa đội'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Mở sửa đội'));
      await _pumpFrames(tester);

      await tester.ensureVisible(find.byKey(const Key('team_form_pick_avatar')));
      await tester.tap(find.byKey(const Key('team_form_pick_avatar')));
      await _pumpFrames(tester);

      await tester.enterText(
          find.byKey(const Key('team_form_name')), 'Đội Alpha Cập Nhật');

      final String detailPath = ApiEndpoints.teamDetail(_teamId);
      final Completer<void> gate = Completer<void>();
      h.api.patchGates[detailPath] = gate;
      h.api.reply(
        detailPath,
        const ServerFailure(
          message: 'Tên đội không hợp lệ.',
          code: 'VALIDATION_ERROR',
          statusCode: 400,
        ),
      );

      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await tester.pump();

      expect(
        tester
            .widget<ElevatedButton>(find.byKey(const Key('team_form_submit')))
            .onPressed,
        isNull,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('team_form_submit')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );

      gate.complete();
      await _pumpFrames(tester);

      expect(find.byType(TeamFormSheet), findsOneWidget);
      expect(find.text('Tên đội không hợp lệ.'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('team_form_name')))
            .controller!
            .text,
        'Đội Alpha Cập Nhật',
      );

      h.api.reply(detailPath, _teamJson(name: 'Đội Alpha Cập Nhật'));
      await tester.ensureVisible(find.byKey(const Key('team_form_submit')));
      await tester.tap(find.byKey(const Key('team_form_submit')));
      await _pumpFrames(tester);
      await tester.pump(const Duration(milliseconds: 400));

      expect(editSaved, isTrue);
      expect(find.byType(TeamFormSheet), findsNothing);
      expect(tester.takeException(), isNull);
      final Map<String, dynamic> patchBody =
          h.api.callsTo(detailPath).last.data as Map<String, dynamic>;
      expect(patchBody['avatarUrl'], _pickedImageDataUri);
    });

    testWidgets(
        'ask-to-join dialog keeps typed text on error, disables submit while sending, and closes on success',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      h.storage.userId = _outsiderId;

      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);

      await tester.tap(find.text('Xin vào đội'));
      await _pumpFrames(tester);

      await tester.enterText(
        find.byKey(const Key('join_request_message')),
        'Em có kinh nghiệm Flutter và NLP',
      );

      final String joinPath = ApiEndpoints.joinTeam(_teamId);
      final Completer<void> gate = Completer<void>();
      h.api.postGates[joinPath] = gate;
      h.api.reply(
        joinPath,
        const ServerFailure(
          message: 'Bạn đã gửi yêu cầu trước đó.',
          statusCode: 409,
        ),
      );

      await tester.tap(find.byKey(const Key('join_request_submit')));
      await tester.pump();

      expect(
        tester
            .widget<ElevatedButton>(
                find.byKey(const Key('join_request_submit')))
            .onPressed,
        isNull,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('join_request_submit')),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );

      gate.complete();
      await _pumpFrames(tester);

      expect(find.byKey(const Key('join_request_error')), findsOneWidget);
      expect(find.text('Bạn đã gửi yêu cầu trước đó.'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('join_request_message')))
            .controller!
            .text,
        'Em có kinh nghiệm Flutter và NLP',
      );

      // Retry succeeds and dialog closes cleanly.
      h.api.reply(joinPath, _joinRequestJson(99));
      await tester.tap(find.byKey(const Key('join_request_submit')));
      await _pumpFrames(tester);
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const Key('join_request_message')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Leader join request review sheet (FE-09, FE-19)', () {
    testWidgets(
        'disables buttons & shows progress while processing, shows error/success inline, and scrolls cleanly with many requests',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);

      final _TeamViewHarness h = _TeamViewHarness();
      final List<Map<String, dynamic>> manyRequests =
          List<Map<String, dynamic>>.generate(
        12,
        (int i) => _joinRequestJson(i + 1),
      );
      h.api.reply(ApiEndpoints.teamJoinRequests(_teamId), manyRequests);

      await tester.pumpWidget(
        MaterialApp(
          home: TeamListView(
            viewModel: h.buildViewModel(),
            competitionId: _compId,
            competitionTitle: _compTitle,
          ),
        ),
      );
      await _pumpFrames(tester);

      await tester.tap(find.text('Quản lý đội'));
      await _pumpFrames(tester);

      // No overflow with 12 requests; scrollable container present and close tooltip set.
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('join_requests_scroll')), findsOneWidget);
      final IconButton closeBtn = tester.widget<IconButton>(
        find.byKey(const Key('join_requests_close')),
      );
      expect(closeBtn.tooltip, 'Đóng');

      // Pause review request #1 to verify disabled buttons and progress spinner.
      final String reviewPath = ApiEndpoints.reviewJoinRequest(_teamId, 'req_1');
      final Completer<void> gate = Completer<void>();
      h.api.postGates[reviewPath] = gate;
      const String conflictMessage =
          'Đội thi vừa được cập nhật bởi thao tác khác. Vui lòng tải lại trang.';
      h.api.reply(
        reviewPath,
        const ServerFailure(
          message: conflictMessage,
          code: 'STATE_CONFLICT',
          statusCode: 409,
        ),
      );

      await tester.tap(find.byKey(const Key('accept_request_req_1')));
      await tester.pump();

      expect(
        tester
            .widget<OutlinedButton>(
                find.byKey(const Key('reject_request_req_1')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<ElevatedButton>(
                find.byKey(const Key('accept_request_req_1')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const Key('request_progress_req_1')), findsOneWidget);

      gate.complete();
      await _pumpFrames(tester);

      // 409 error is displayed inside the sheet where the leader can see it.
      expect(find.byKey(const Key('join_requests_error')), findsOneWidget);
      expect(find.text(conflictMessage), findsOneWidget);

      // Second tap succeeds and displays success feedback inside the sheet.
      h.api.reply(reviewPath, <String, dynamic>{});
      await tester.tap(find.byKey(const Key('accept_request_req_1')));
      await _pumpFrames(tester);

      expect(find.byKey(const Key('join_requests_feedback')), findsOneWidget);
      expect(find.text('Đã duyệt thành viên vào đội!'), findsOneWidget);
    });
  });
}
