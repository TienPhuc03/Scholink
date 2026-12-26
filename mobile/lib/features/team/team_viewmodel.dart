import 'dart:async';

import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../core/storage/secure_storage_helper.dart';
import '../../core/viewmodels/base_viewmodel.dart';
import 'team_model.dart';
import 'team_repository.dart';

/// ViewModel managing state and operations for Team Feature in MVVM architecture.
class TeamViewModel extends BaseViewModel {
  final TeamRepository _repository;
  final SecureStorageHelper _secureStorage;

  List<TeamModel> _teams = <TeamModel>[];
  String? _currentUserId;
  String? _actionFeedback;
  String? _actionError;
  String? _loadedCompetitionId;
  String? _requestedCompetitionId;
  bool _isRefreshing = false;
  String? _refreshError;
  String? _myTeamsError;
  bool _isDisposed = false;

  /// Cache of join requests per team (key: teamId, value: list of requests).
  final Map<String, List<JoinRequestModel>> _teamJoinRequests =
      <String, List<JoinRequestModel>>{};

  /// Tracks request IDs currently being reviewed to disable actions and prevent double clicks.
  final Set<String> _pendingReviewActionIds = <String>{};

  /// Tracks my own sent requests (key: teamId, value: JoinRequestModel).
  final Map<String, JoinRequestModel> _mySentRequests =
      <String, JoinRequestModel>{};

  List<TeamModel> get teams => _teams;

  /// My teams in every competition ("Đội của tôi").
  List<TeamModel> _myTeams = <TeamModel>[];
  List<TeamModel> get myTeams => _myTeams;

  /// Pseudo competition id: "Tìm đội" lists the teams of every open competition at once.
  static const String allCompetitionsId = '__all__';

  String? competitionTitleOf(String competitionId) => _competitions
      .where((CompetitionOption c) => c.id == competitionId)
      .firstOrNull
      ?.title;

  /// Competitions a team can be formed for (catalog + my suggestions under review).
  List<CompetitionOption> _competitions = <CompetitionOption>[];
  List<CompetitionOption> get competitions => _competitions;
  bool _competitionsLoaded = false;
  bool get competitionsLoaded => _competitionsLoaded;
  String? _competitionsError;
  String? get competitionsError => _competitionsError;
  String? get currentUserId => _currentUserId;
  String? get actionFeedback => _actionFeedback;
  String? get actionError => _actionError;
  bool get isRefreshing => _isRefreshing;
  String? get refreshError => _refreshError;
  String? get myTeamsError => _myTeamsError;

  bool isRequestProcessing(String requestId) =>
      _pendingReviewActionIds.contains(requestId);

  List<JoinRequestModel> getJoinRequestsForTeam(String teamId) =>
      _teamJoinRequests[teamId] ?? <JoinRequestModel>[];

  JoinRequestModel? getMyRequestForTeam(String teamId) =>
      _mySentRequests[teamId];

  TeamViewModel({
    required TeamRepository repository,
    required SecureStorageHelper secureStorage,
  })  : _repository = repository,
        _secureStorage = secureStorage;

  void _notify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void clearActionStatus() {
    if (_actionFeedback == null && _actionError == null) {
      return;
    }
    _actionFeedback = null;
    _actionError = null;
    _notify();
  }

  Future<void> initUser() async {
    _currentUserId = await _secureStorage.getUserId();
  }

  /// Formats server error codes into clear Vietnamese user messages while preserving
  /// server-provided Vietnamese details (e.g. validation or state conflict messages).
  String _formatFailure(Failure failure) {
    final String rawMessage = failure.message.trim();
    if (failure.code == 'SLOT_FULL' ||
        rawMessage.contains('SLOT_FULL') ||
        rawMessage.contains('đã đủ số lượng')) {
      return rawMessage.isNotEmpty && !rawMessage.contains('SLOT_FULL')
          ? rawMessage
          : 'Đội thi đã đủ số lượng thành viên (SLOT_FULL).';
    }
    if (failure.code == 'STATE_CONFLICT') {
      if (rawMessage.isNotEmpty && rawMessage != 'STATE_CONFLICT') {
        return rawMessage;
      }
      return 'Đội thi vừa được cập nhật bởi thao tác khác. Vui lòng thử lại.';
    }
    if (rawMessage.contains('403') || rawMessage.contains('FORBIDDEN')) {
      return 'Không có quyền thực hiện thao tác này (403 Forbidden).';
    }
    if (rawMessage.contains('STATE_CONFLICT') ||
        rawMessage.contains('đã tham gia')) {
      return 'Xung đột: Bạn đã tham gia một đội thi khác trong cuộc thi này.';
    }
    return rawMessage.isNotEmpty
        ? rawMessage
        : 'Đã xảy ra lỗi. Vui lòng thử lại.';
  }

  Future<void> loadCompetitions() async {
    final Result<List<CompetitionOption>, Failure> result =
        await _repository.getCompetitions();
    if (_isDisposed) {
      return;
    }
    result.fold<void>(
      onSuccess: (List<CompetitionOption> data) {
        _competitions = data;
        _competitionsError = null;
      },
      onFailure: (Failure f) => _competitionsError = _formatFailure(f),
    );
    _competitionsLoaded = true;
    _notify();
  }

  Future<void> loadMyTeams() async {
    if (_currentUserId == null) {
      return;
    }
    final Result<List<TeamModel>, Failure> result =
        await _repository.getMyTeams();
    if (_isDisposed) {
      return;
    }
    result.fold<void>(
      onSuccess: (List<TeamModel> data) {
        _myTeams = data;
        _myTeamsError = null;
        _notify();
      },
      onFailure: (Failure failure) {
        // Keep the last list so already-shown teams stay visible with a refresh banner.
        _myTeamsError = _formatFailure(failure);
        _notify();
      },
    );
  }

  /// Sends a competition that is not in the app for admin review. Returns it (pending, or the
  /// existing one with the same link) so the caller can create the team for it right away.
  Future<CompetitionOption?> suggestCompetition({
    required String sourceUrl,
    required String title,
    required DateTime registerDeadline,
    String? organizerName,
  }) async {
    _actionError = null;
    final Result<CompetitionOption, Failure> result =
        await _repository.suggestCompetition(
      sourceUrl: sourceUrl,
      title: title,
      registerDeadline: registerDeadline,
      organizerName: organizerName,
    );
    if (_isDisposed) {
      return null;
    }
    return result.fold<CompetitionOption?>(
      onSuccess: (CompetitionOption c) {
        _competitions = <CompetitionOption>[
          c,
          ..._competitions.where((CompetitionOption o) => o.id != c.id),
        ];
        _notify();
        return c;
      },
      onFailure: (Failure f) {
        _actionError = _formatFailure(f);
        _notify();
        return null;
      },
    );
  }

  /// [competitionId] empty: no competition chosen yet, only "Đội của tôi" is loaded.
  Future<void> loadTeams(String competitionId) async {
    // Feedback is not cleared here: actions call loadTeams right before the view reads it.
    _requestedCompetitionId = competitionId;
    final bool sameCompetition = _loadedCompetitionId == competitionId;
    if (!sameCompetition) {
      _teams = <TeamModel>[];
      _refreshError = null;
    }
    final bool keepOnScreen = (sameCompetition && _teams.isNotEmpty) ||
        (competitionId.isEmpty && _myTeams.isNotEmpty);
    if (keepOnScreen) {
      _isRefreshing = true;
      _notify();
    } else {
      setLoading();
    }

    await initUser();
    if (_isDisposed) {
      return;
    }
    final Future<void> mine = loadMyTeams();
    if (competitionId.isEmpty) {
      _teams = <TeamModel>[];
      _loadedCompetitionId = '';
      await mine;
      if (_isDisposed || _requestedCompetitionId != competitionId) {
        return;
      }
      _isRefreshing = false;
      _refreshError = null;
      setSuccess();
      return;
    }

    final Result<List<TeamModel>, Failure> result =
        competitionId == allCompetitionsId
            ? await _getAllTeams()
            : await _repository.getTeamsByCompetition(competitionId);
    await mine;
    if (_currentUserId != null) {
      await _loadMyRequests();
    }
    // Another competition was picked while this one was loading.
    if (_isDisposed || _requestedCompetitionId != competitionId) {
      return;
    }

    _isRefreshing = false;
    result.fold<void>(
      onSuccess: (List<TeamModel> data) {
        _teams = data;
        _loadedCompetitionId = competitionId;
        _refreshError = null;
        setSuccess();
        // Automatically fetch join requests for teams where current user is Leader
        if (_currentUserId != null) {
          for (final TeamModel t in <TeamModel>{..._teams, ..._myTeams}) {
            if (t.isLeader(_currentUserId!)) {
              unawaited(loadJoinRequests(t.id));
            }
          }
        }
      },
      onFailure: (Failure failure) {
        final String msg = _formatFailure(failure);
        if (keepOnScreen && _teams.isNotEmpty) {
          _refreshError = msg;
          setSuccess();
        } else {
          _refreshError = null;
          setError(msg);
        }
      },
    );
  }

  /// No "all teams" endpoint: one request per open competition. Fails only if every one fails.
  Future<Result<List<TeamModel>, Failure>> _getAllTeams() async {
    if (!_competitionsLoaded) {
      await loadCompetitions();
    }
    final List<Result<List<TeamModel>, Failure>> all = await Future.wait(
      _competitions
          .where((CompetitionOption c) => !c.isPending)
          .map((CompetitionOption c) => _repository.getTeamsByCompetition(c.id)),
    );
    final Failure? failure = all
        .map((Result<List<TeamModel>, Failure> r) => r.errorOrNull)
        .whereType<Failure>()
        .firstOrNull;
    if (failure != null && all.every((r) => r.errorOrNull != null)) {
      return FailureResult<List<TeamModel>, Failure>(failure);
    }
    return SuccessResult<List<TeamModel>, Failure>(<TeamModel>[
      for (final Result<List<TeamModel>, Failure> r in all) ...?r.dataOrNull,
    ]);
  }

  /// Server copy of my pending requests; replaces the local map (a request the leader
  /// accepted or rejected meanwhile drops out). A failed load keeps what we had.
  Future<void> _loadMyRequests() async {
    final Result<List<JoinRequestModel>, Failure> result =
        await _repository.getMyJoinRequests();
    if (_isDisposed) {
      return;
    }
    result.fold<void>(
      onSuccess: (List<JoinRequestModel> mine) {
        _mySentRequests
          ..clear()
          ..addAll(<String, JoinRequestModel>{
            for (final JoinRequestModel r in mine) r.teamId: r,
          });
      },
      onFailure: (_) {},
    );
  }

  Future<void> loadJoinRequests(String teamId) async {
    final Result<List<JoinRequestModel>, Failure> result =
        await _repository.getJoinRequests(teamId);
    if (_isDisposed) {
      return;
    }

    result.fold<void>(
      onSuccess: (List<JoinRequestModel> requests) {
        _teamJoinRequests[teamId] = requests;
        _notify();
      },
      onFailure: (Failure failure) {
        // Silently capture or log 403 when not leader
      },
    );
  }

  Future<bool> createTeam({
    required String competitionId,
    required String name,
    String? description,
    int minSize = 2,
    int maxSize = 5,
    String? avatarUrl,
    String? bannerImageUrl,
  }) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<TeamModel, Failure> result = await _repository.createTeam(
      competitionId: competitionId,
      name: name,
      description: description,
      minSize: minSize,
      maxSize: maxSize,
      avatarUrl: avatarUrl,
      bannerImageUrl: bannerImageUrl,
    );
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (TeamModel created) {
        if (_loadedCompetitionId == null ||
            _loadedCompetitionId == competitionId ||
            _loadedCompetitionId == allCompetitionsId) {
          _teams = <TeamModel>[
            created,
            ..._teams.where((TeamModel t) => t.id != created.id),
          ];
        }
        _myTeams = <TeamModel>[
          created,
          ..._myTeams.where((TeamModel t) => t.id != created.id),
        ];
        _actionFeedback = 'Tạo đội "${created.name}" thành công!';
        _notify();
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        return false;
      },
    );
  }

  Future<bool> updateTeam({
    required String teamId,
    required String competitionId,
    String? name,
    String? description,
    int? minSize,
    int? maxSize,
    String? avatarUrl,
    String? bannerImageUrl,
  }) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<TeamModel, Failure> result = await _repository.updateTeam(
      teamId,
      name: name,
      description: description,
      minSize: minSize,
      maxSize: maxSize,
      avatarUrl: avatarUrl,
      bannerImageUrl: bannerImageUrl,
    );
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (TeamModel updated) {
        _teams = _teams
            .map((TeamModel t) => t.id == updated.id ? updated : t)
            .toList();
        _myTeams = _myTeams
            .map((TeamModel t) => t.id == updated.id ? updated : t)
            .toList();
        _actionFeedback = 'Cập nhật thông tin đội thành công!';
        _notify();
        unawaited(loadTeams(competitionId));
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        return false;
      },
    );
  }

  /// Sends a JoinRequest with optional message. Updates status and handles SLOT_FULL / Membership conflict.
  Future<bool> sendJoinRequest({
    required String teamId,
    required String competitionId,
    String? message,
  }) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<JoinRequestModel, Failure> result =
        await _repository.sendJoinRequest(
      teamId,
      message: message,
    );
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (JoinRequestModel req) {
        _mySentRequests[teamId] = req;
        _actionFeedback =
            'Đã gửi yêu cầu xin vào đội thành công! Đang chờ trưởng đội xét duyệt.';
        _notify();
        unawaited(loadTeams(competitionId));
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        // E.g. 409 "already pending": reload so the card shows the real request state.
        unawaited(loadTeams(competitionId));
        return false;
      },
    );
  }

  /// Leader reviews (ACCEPT or REJECT) a JoinRequest.
  /// Action is locked during review to prevent duplicate calls.
  Future<bool> reviewJoinRequest({
    required String teamId,
    required String requestId,
    required String decision,
    required String competitionId,
  }) async {
    if (_pendingReviewActionIds.contains(requestId)) {
      return false;
    }

    _pendingReviewActionIds.add(requestId);
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<void, Failure> result = await _repository.reviewJoinRequest(
      teamId: teamId,
      requestId: requestId,
      decision: decision,
    );

    _pendingReviewActionIds.remove(requestId);
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (_) {
        final String actionText = decision == 'ACCEPT'
            ? 'Đã duyệt thành viên vào đội!'
            : 'Đã từ chối yêu cầu gia nhập.';
        _actionFeedback = actionText;
        _notify();
        // Refresh team slot and list
        unawaited(loadTeams(competitionId));
        unawaited(loadJoinRequests(teamId));
        return true;
      },
      onFailure: (Failure failure) {
        final bool isConflict =
            (failure is ServerFailure && failure.statusCode == 409) ||
                failure.code == 'SLOT_FULL' ||
                failure.code == 'STATE_CONFLICT';
        _actionError = _formatFailure(failure);
        _notify();
        if (isConflict) {
          // Refresh requests and team so the leader can tap again against fresh state.
          unawaited(loadTeams(competitionId));
          unawaited(loadJoinRequests(teamId));
        }
        return false;
      },
    );
  }

  /// Applicant withdraws pending request.
  Future<bool> withdrawJoinRequest({
    required String requestId,
    required String teamId,
    required String competitionId,
  }) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<void, Failure> result =
        await _repository.withdrawJoinRequest(requestId);
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (_) {
        _mySentRequests.remove(teamId);
        _actionFeedback = 'Đã rút yêu cầu xin vào đội.';
        _notify();
        unawaited(loadTeams(competitionId));
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        return false;
      },
    );
  }

  Future<bool> leaveTeam(String teamId, String competitionId) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<void, Failure> result = await _repository.leaveTeam(teamId);
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (_) {
        _actionFeedback = 'Đã rời đội thi thành công.';
        _notify();
        unawaited(loadTeams(competitionId));
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        return false;
      },
    );
  }

  /// Leader deletes/dissolves the team.
  Future<bool> deleteTeam(String teamId, String competitionId) async {
    _actionFeedback = null;
    _actionError = null;
    _notify();

    final Result<void, Failure> result = await _repository.deleteTeam(teamId);
    if (_isDisposed) {
      return false;
    }

    return result.fold<bool>(
      onSuccess: (_) {
        _actionFeedback = 'Đã giải tán và xóa đội thi thành công.';
        _notify();
        unawaited(loadTeams(competitionId));
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = _formatFailure(failure);
        _notify();
        return false;
      },
    );
  }
}
