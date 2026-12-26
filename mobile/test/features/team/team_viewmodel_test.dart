import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholink_mobile/core/constants/api_endpoints.dart';
import 'package:scholink_mobile/core/errors/failures.dart';
import 'package:scholink_mobile/features/team/team_model.dart';
import 'package:scholink_mobile/features/team/team_repository.dart';
import 'package:scholink_mobile/features/team/team_viewmodel.dart';
import 'package:scholink_mobile/features/team/widgets/team_form_sheet.dart';

import '../auth/auth_test_fakes.dart';

const String _compId = 'comp_ai_2026';
const String _teamId = 'team_1';
const String _leaderId = 'stu_leader';
const String _memberId = 'stu_member';

class _DelayableApiClient extends ScriptedApiClient {
  final Map<String, Completer<void>> postGates = <String, Completer<void>>{};
  final Map<String, Completer<void>> getGates = <String, Completer<void>>{};

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    await getGates.remove(path)?.future;
    return super.get<T>(path,
        queryParameters: queryParameters, options: options);
  }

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
}

Map<String, dynamic> _teamJson({
  String id = _teamId,
  String name = 'Đội Alpha',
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
    'name': name,
    'description': 'Xây dựng trợ lý học tập (Tuyển: Flutter, Python)',
    'leaderId': _leaderId,
    'minSize': minSize,
    'maxSize': maxSize,
    'status': status,
    'members': members,
    if (competitionStatus != null) 'competitionStatus': competitionStatus,
  };
}

Map<String, dynamic> _joinRequestJson({
  String id = 'req_1',
  String teamId = _teamId,
  String applicantId = 'stu_applicant',
  String status = 'PENDING',
  String fullName = 'Trần Ứng Viên',
}) =>
    <String, dynamic>{
      'id': id,
      'teamId': teamId,
      'competitionId': _compId,
      'applicantId': applicantId,
      'message': 'Em muốn tham gia đội',
      'status': status,
      'appliedAt': '2026-05-01T10:00:00.000Z',
      'applicant': <String, dynamic>{
        'fullName': fullName,
      },
    };

void main() {
  group('TeamSizeBounds (FE-06)', () {
    test('new team offers valid API sizes >= 2 and never offers 1', () {
      final TeamSizeBounds bounds = TeamSizeBounds.forNewTeam();
      expect(bounds.initialMin, 2);
      expect(bounds.initialMax, 4);
      expect(bounds.minOptions, <int>[2, 3, 4, 5]);
      expect(bounds.maxOptions, <int>[2, 3, 4, 5]);
      expect(bounds.minOptions.contains(1), isFalse);
      expect(bounds.maxOptions.contains(1), isFalse);
    });

    test('edit bounds include minSize >= 4 without crashing and never offer 1',
        () {
      final TeamModel team = TeamModel.fromJson(
        _teamJson(minSize: 4, maxSize: 5, memberCount: 2),
      );
      final TeamSizeBounds bounds = TeamSizeBounds.forTeam(team);
      expect(bounds.initialMin, 4);
      expect(bounds.initialMax, 5);
      expect(bounds.minOptions, containsAll(<int>[2, 3, 4, 5]));
      expect(bounds.minOptions.contains(1), isFalse);
      expect(bounds.maxOptions, containsAll(<int>[2, 3, 4, 5]));
    });

    test('edit bounds never offer maxSize below current member count', () {
      final TeamModel team = TeamModel.fromJson(
        _teamJson(minSize: 2, maxSize: 4, memberCount: 3),
      );
      final TeamSizeBounds bounds = TeamSizeBounds.forTeam(team);
      expect(bounds.maxOptions, <int>[3, 4, 5]);
      expect(bounds.maxOptions.every((int v) => v >= team.memberCount), isTrue);
    });

    test('edit bounds always include larger current min/max values', () {
      final TeamModel team = TeamModel.fromJson(
        _teamJson(minSize: 6, maxSize: 8, memberCount: 5),
      );
      final TeamSizeBounds bounds = TeamSizeBounds.forTeam(team);
      expect(bounds.initialMin, 6);
      expect(bounds.initialMax, 8);
      expect(bounds.minOptions, contains(6));
      expect(bounds.maxOptions, contains(8));
      expect(bounds.maxOptions.every((int v) => v >= 5), isTrue);
    });

    test('legacy minSize below API minimum is raised to 2', () {
      final TeamModel team = TeamModel.fromJson(
        _teamJson(minSize: 1, maxSize: 3, memberCount: 3),
      );
      final TeamSizeBounds bounds = TeamSizeBounds.forTeam(team);
      expect(bounds.initialMin, 2);
      expect(bounds.initialMax, 3);
      expect(bounds.minOptions.contains(1), isFalse);
      expect(bounds.maxOptions, <int>[3, 4, 5]);
    });
  });

  group('TeamViewModel loading, refresh and action error separation (FE-08)',
      () {
    late _DelayableApiClient api;
    late InMemorySecureStorage storage;
    late TeamViewModel vm;

    setUp(() {
      api = _DelayableApiClient();
      storage = InMemorySecureStorage()..userId = _leaderId;
      api.reply(ApiEndpoints.myTeams, <dynamic>[]);
      api.reply(ApiEndpoints.myJoinRequests, <dynamic>[]);
      api.reply(ApiEndpoints.teamJoinRequests(_teamId), <dynamic>[]);
      vm = TeamViewModel(
        repository: TeamRepository(api),
        secureStorage: storage,
      );
    });

    test('sets error state when initial load fails on empty list', () async {
      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        const NetworkFailure(),
      );

      await vm.loadTeams(_compId);

      expect(vm.hasError, isTrue);
      expect(vm.teams, isEmpty);
      expect(vm.refreshError, isNull);
      expect(vm.errorMessage, contains('Không thể kết nối'));
    });

    test('a slow answer for the previous competition does not replace the list',
        () async {
      final Completer<void> slow = Completer<void>();
      api.getGates[ApiEndpoints.competitionTeams(_compId)] = slow;
      api.reply(ApiEndpoints.competitionTeams(_compId),
          <Map<String, dynamic>>[_teamJson(name: 'Đội cũ')]);
      api.reply(ApiEndpoints.competitionTeams('comp_b'),
          <Map<String, dynamic>>[_teamJson(id: 'b1', name: 'Đội mới')]);

      final Future<void> first = vm.loadTeams(_compId);
      await vm.loadTeams('comp_b');
      slow.complete();
      await first;

      expect(vm.teams.single.name, 'Đội mới');
      expect(vm.isRefreshing, isFalse);
    });

    test('keeps existing teams and sets refreshError when refresh fails',
        () async {
      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        <Map<String, dynamic>>[_teamJson()],
      );
      await vm.loadTeams(_compId);
      expect(vm.teams, hasLength(1));
      expect(vm.hasError, isFalse);

      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        const NetworkFailure(),
      );
      await vm.loadTeams(_compId);

      expect(vm.hasError, isFalse);
      expect(vm.teams, hasLength(1));
      expect(vm.refreshError, contains('Không thể kết nối'));

      // Successful reload clears the refresh banner error.
      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        <Map<String, dynamic>>[_teamJson(name: 'Đội Alpha Mới')],
      );
      await vm.loadTeams(_compId);
      expect(vm.refreshError, isNull);
      expect(vm.teams.single.name, 'Đội Alpha Mới');
    });

    test(
        'failed create, update, withdraw, leave and delete do not put loaded list into error state',
        () async {
      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        <Map<String, dynamic>>[_teamJson()],
      );
      await vm.loadTeams(_compId);
      expect(vm.isSuccess, isTrue);

      api.reply(
        ApiEndpoints.teams,
        const ServerFailure(
          message: 'Tên đội phải từ 3 đến 50 ký tự.',
          code: 'VALIDATION_ERROR',
          statusCode: 400,
        ),
      );
      final bool created = await vm.createTeam(
        competitionId: _compId,
        name: 'AB',
      );
      expect(created, isFalse);
      expect(vm.hasError, isFalse);
      expect(vm.teams, hasLength(1));
      expect(vm.actionError, 'Tên đội phải từ 3 đến 50 ký tự.');

      api.reply(
        ApiEndpoints.teamDetail(_teamId),
        const ServerFailure(
          message: 'Số lượng tối đa không được nhỏ hơn số thành viên hiện tại.',
          code: 'VALIDATION_ERROR',
          statusCode: 400,
        ),
      );
      final bool updated = await vm.updateTeam(
        teamId: _teamId,
        competitionId: _compId,
        name: 'Đội Alpha',
        maxSize: 1,
      );
      expect(updated, isFalse);
      expect(vm.hasError, isFalse);
      expect(vm.teams, hasLength(1));
      expect(vm.actionError, contains('nhỏ hơn số thành viên'));

      api.reply(
        ApiEndpoints.withdrawJoinRequest('req_1'),
        const ServerFailure(
          message: 'Không thể rút yêu cầu đã xử lý.',
          statusCode: 409,
        ),
      );
      final bool withdrawn = await vm.withdrawJoinRequest(
        requestId: 'req_1',
        teamId: _teamId,
        competitionId: _compId,
      );
      expect(withdrawn, isFalse);
      expect(vm.hasError, isFalse);
      expect(vm.actionError, 'Không thể rút yêu cầu đã xử lý.');

      api.reply(
        ApiEndpoints.leaveTeam(_teamId),
        const ServerFailure(
          message: 'Bạn không phải thành viên của đội thi này.',
          statusCode: 403,
        ),
      );
      final bool left = await vm.leaveTeam(_teamId, _compId);
      expect(left, isFalse);
      expect(vm.hasError, isFalse);
      expect(vm.actionError, 'Bạn không phải thành viên của đội thi này.');

      api.reply(
        ApiEndpoints.teamDetail(_teamId),
        const ServerFailure(
          message: 'Không thể giải tán đội đang nộp hồ sơ.',
          statusCode: 409,
        ),
      );
      final bool deleted = await vm.deleteTeam(_teamId, _compId);
      expect(deleted, isFalse);
      expect(vm.hasError, isFalse);
      expect(vm.teams, hasLength(1));
      expect(vm.actionError, 'Không thể giải tán đội đang nộp hồ sơ.');
    });
  });

  group('TeamViewModel.reviewJoinRequest (FE-09 & 409 conflict refresh)', () {
    late _DelayableApiClient api;
    late InMemorySecureStorage storage;
    late TeamViewModel vm;

    setUp(() {
      api = _DelayableApiClient();
      storage = InMemorySecureStorage()..userId = _leaderId;
      api.reply(
        ApiEndpoints.competitionTeams(_compId),
        <Map<String, dynamic>>[_teamJson()],
      );
      api.reply(ApiEndpoints.myTeams, <Map<String, dynamic>>[_teamJson()]);
      api.reply(ApiEndpoints.myJoinRequests, <dynamic>[]);
      api.reply(
        ApiEndpoints.teamJoinRequests(_teamId),
        <Map<String, dynamic>>[_joinRequestJson()],
      );
      vm = TeamViewModel(
        repository: TeamRepository(api),
        secureStorage: storage,
      );
    });

    test('tracks processing state while in flight and rejects duplicate review',
        () async {
      await vm.loadTeams(_compId);
      final String reviewPath = ApiEndpoints.reviewJoinRequest(_teamId, 'req_1');
      final Completer<void> gate = Completer<void>();
      api.postGates[reviewPath] = gate;
      api.reply(reviewPath, <String, dynamic>{});

      final Future<bool> first = vm.reviewJoinRequest(
        teamId: _teamId,
        requestId: 'req_1',
        decision: 'ACCEPT',
        competitionId: _compId,
      );

      expect(vm.isRequestProcessing('req_1'), isTrue);
      final bool duplicate = await vm.reviewJoinRequest(
        teamId: _teamId,
        requestId: 'req_1',
        decision: 'ACCEPT',
        competitionId: _compId,
      );
      expect(duplicate, isFalse);

      gate.complete();
      expect(await first, isTrue);
      expect(vm.isRequestProcessing('req_1'), isFalse);
      expect(vm.actionFeedback, 'Đã duyệt thành viên vào đội!');
      expect(api.callsTo(reviewPath), hasLength(1));
    });

    test('409 STATE_CONFLICT preserves server message and refreshes team & requests',
        () async {
      await vm.loadTeams(_compId);
      final int teamsCallsBefore =
          api.callsTo(ApiEndpoints.competitionTeams(_compId)).length;
      final int requestsCallsBefore =
          api.callsTo(ApiEndpoints.teamJoinRequests(_teamId)).length;

      const String conflictMsg =
          'Đội thi vừa được cập nhật bởi thao tác khác. Vui lòng tải lại trang.';
      api.reply(
        ApiEndpoints.reviewJoinRequest(_teamId, 'req_1'),
        const ServerFailure(
          message: conflictMsg,
          code: 'STATE_CONFLICT',
          statusCode: 409,
        ),
      );

      final bool ok = await vm.reviewJoinRequest(
        teamId: _teamId,
        requestId: 'req_1',
        decision: 'ACCEPT',
        competitionId: _compId,
      );
      // Let unawaited refresh calls run.
      await Future<void>.delayed(Duration.zero);

      expect(ok, isFalse);
      expect(vm.actionError, conflictMsg);
      expect(
        api.callsTo(ApiEndpoints.competitionTeams(_compId)).length,
        greaterThan(teamsCallsBefore),
      );
      expect(
        api.callsTo(ApiEndpoints.teamJoinRequests(_teamId)).length,
        greaterThan(requestsCallsBefore),
      );
    });

    test('409 SLOT_FULL refreshes team & requests', () async {
      await vm.loadTeams(_compId);
      final int teamsCallsBefore =
          api.callsTo(ApiEndpoints.competitionTeams(_compId)).length;
      final int requestsCallsBefore =
          api.callsTo(ApiEndpoints.teamJoinRequests(_teamId)).length;

      api.reply(
        ApiEndpoints.reviewJoinRequest(_teamId, 'req_1'),
        const ServerFailure(
          message: 'Đội thi đã đủ số lượng thành viên.',
          code: 'SLOT_FULL',
          statusCode: 409,
        ),
      );

      final bool ok = await vm.reviewJoinRequest(
        teamId: _teamId,
        requestId: 'req_1',
        decision: 'ACCEPT',
        competitionId: _compId,
      );
      await Future<void>.delayed(Duration.zero);

      expect(ok, isFalse);
      expect(vm.actionError, contains('đủ số lượng'));
      expect(
        api.callsTo(ApiEndpoints.competitionTeams(_compId)).length,
        greaterThan(teamsCallsBefore),
      );
      expect(
        api.callsTo(ApiEndpoints.teamJoinRequests(_teamId)).length,
        greaterThan(requestsCallsBefore),
      );
    });
  });
}
