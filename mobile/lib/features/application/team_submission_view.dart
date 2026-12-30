import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../auth/widgets/auth_widgets.dart';
import '../team/team_model.dart';
import 'application_model.dart';
import 'team_submission_model.dart';
import 'team_submission_viewmodel.dart';
import 'widgets/application_widgets.dart';

/// Team submission (APP-05, F37): one screen for the leader and the members.
class TeamSubmissionView extends StatefulWidget {
  final TeamSubmissionViewModel viewModel;

  /// Opens the team Application detail (F28) once the team has submitted.
  final void Function(String applicationId, {required bool justSubmitted})
      onOpenApplication;

  /// FR-PROF-05: opens a teammate's profile (PUBLIC + TEAMMATES fields).
  final void Function(String studentId)? onOpenMemberProfile;

  const TeamSubmissionView({
    super.key,
    required this.viewModel,
    required this.onOpenApplication,
    this.onOpenMemberProfile,
  });

  @override
  State<TeamSubmissionView> createState() => _TeamSubmissionViewState();
}

class _TeamSubmissionViewState extends State<TeamSubmissionView> {
  TeamSubmissionViewModel get vm => widget.viewModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => vm.load());
    vm.addListener(_onChange);
  }

  /// The leader's commit succeeded: go straight to the team Application.
  void _onChange() {
    final String? committed = vm.takeCommittedApplicationId();
    if (committed != null) {
      widget.onOpenApplication(committed, justSubmitted: true);
    }
  }

  @override
  void dispose() {
    vm.removeListener(_onChange);
    vm.dispose();
    super.dispose();
  }

  Future<void> _confirmStart() async {
    final bool restart = vm.isLeaseOver;
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title:
            Text(restart ? 'Bắt đầu lại phiên nộp?' : 'Bắt đầu nộp hồ sơ đội?'),
        content: const Text(
          'Đội sẽ bị khoá 10 phút: không ai được vào hoặc rời đội. Trong thời gian này mọi thành viên, '
          'kể cả bạn, cần mở Scholink để xem lại và đồng ý với hồ sơ của mình.',
          style: TextStyle(height: 1.4),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Để sau')),
          TextButton(
            key: const Key('team_start_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(restart ? 'Bắt đầu lại' : 'Bắt đầu'),
          ),
        ],
      ),
    );
    if (ok == true) await vm.startSubmission();
  }

  Future<void> _confirmCancel() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Huỷ phiên nộp?'),
        content: const Text(
            'Đội được mở khoá và các đồng ý đã thu thập sẽ không còn dùng được.'),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Tiếp tục nộp')),
          TextButton(
            key: const Key('team_cancel_confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Huỷ phiên'),
          ),
        ],
      ),
    );
    if (ok == true) await vm.cancelSubmission();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (BuildContext context, Widget? child) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('Nộp hồ sơ đội'),
              Text(
                vm.competitionTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textSecondary),
              ),
            ],
          ),
          shape: const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        bottomNavigationBar: vm.status == null ? null : _buildLeaderBar(),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (vm.isLoading && vm.status == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final TeamSubmissionStatus? s = vm.status;
    if (s == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(vm.errorMessage ?? 'Không tải được thông tin nộp hồ sơ đội.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: vm.load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: vm.refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _buildTeamCard(s),
          const SizedBox(height: 12),
          if (vm.actionError != null) ...<Widget>[
            AuthMessageBanner(
                key: const Key('team_action_error'), message: vm.actionError!),
            const SizedBox(height: 12),
          ],
          if (vm.isLeader &&
              vm.hasUnconfirmedAttempt &&
              !vm.canRetrySubmit) ...<Widget>[
            _buildUnconfirmed(),
            const SizedBox(height: 12),
          ],
          ..._buildState(s),
        ],
      ),
    );
  }

  Widget _buildTeamCard(TeamSubmissionStatus s) {
    final int memberCount =
        s.members.isNotEmpty ? s.members.length : (vm.team?.memberCount ?? 0);
    final int minSize = vm.team?.minSize ?? 1;
    final int maxSize = vm.team?.maxSize ?? 5;
    final bool sizeValid = memberCount >= minSize && memberCount <= maxSize;
    final int rosterVer = s.rosterVersion > 0 ? s.rosterVersion : 1;

    return SectionCard(
      icon: Icons.groups_outlined,
      title: vm.team?.name ?? 'Đội của bạn',
      trailing: Pill(
          text: vm.isLeader ? 'Trưởng đội' : 'Thành viên',
          color: AppColors.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '$memberCount thành viên (Min: $minSize, Max: $maxSize) · Roster v$rosterVer · ${_teamStatusLabel(s)}',
            style:
                const TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          if (!sizeValid) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              memberCount < minSize
                  ? '⚠️ Đội chưa đủ số lượng tối thiểu ($minSize thành viên).'
                  : '⚠️ Đội vượt quá số lượng tối đa ($maxSize thành viên).',
              style: const TextStyle(fontSize: 12, color: AppColors.error),
            ),
          ],
        ],
      ),
    );
  }

  String _teamStatusLabel(TeamSubmissionStatus s) {
    if (s.isSubmitted) return 'Đã nộp hồ sơ (COMMITTED)';
    if (vm.canRetrySubmit || vm.hasUnconfirmedAttempt) {
      return 'Đang chờ máy chủ (PENDING ACK)';
    }
    if (vm.busy) return 'Đang xử lý (SUBMITTING)';
    if (vm.isLeaseOver) return 'Phiên nộp đã hết hạn';
    if (vm.isSessionOpen) return 'Đang thu thập đồng ý';
    return 'Chưa bắt đầu nộp';
  }

  List<Widget> _buildState(TeamSubmissionStatus s) {
    if (s.isSubmitted) {
      return <Widget>[
        const AuthMessageBanner(
            message: 'Đội đã nộp hồ sơ cho cuộc thi này.',
            tone: AuthBannerTone.success),
        const SizedBox(height: 12),
        if (vm.applicationId != null)
          AuthPrimaryButton(
            key: const Key('team_open_application'),
            label: 'Xem hồ sơ đội',
            icon: Icons.visibility_outlined,
            onPressed: () => widget.onOpenApplication(vm.applicationId!,
                justSubmitted: false),
          ),
      ];
    }
    if (!s.active) {
      return <Widget>[
        if (vm.isLeader) ...<Widget>[
          _buildReadiness(),
          const SizedBox(height: 12),
          const AuthMessageBanner(
            message:
                'Khi bắt đầu, đội bị khoá 10 phút để mọi thành viên xem lại và đồng ý với hồ sơ của mình. '
                'Hãy báo cả đội trước khi bấm "Bắt đầu nộp".',
            tone: AuthBannerTone.info,
          ),
        ] else
          const AuthMessageBanner(
            key: Key('team_waiting_leader'),
            message:
                'Trưởng đội chưa bắt đầu phiên nộp. Khi trưởng đội bắt đầu, bạn sẽ thấy phần đồng ý ở đây '
                '(kéo xuống để cập nhật).',
            tone: AuthBannerTone.info,
          ),
      ];
    }
    if (vm.isLeaseOver) {
      return <Widget>[
        AuthMessageBanner(
          key: const Key('team_lease_over'),
          message: vm.isLeader
              ? 'Phiên nộp đã hết hạn 10 phút. Bấm "Bắt đầu lại" để mở phiên mới; mọi thành viên cần đồng ý lại.'
              : 'Phiên nộp đã hết hạn. Chờ trưởng đội bắt đầu lại rồi đồng ý lần nữa.',
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.cardInfoBackground,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.shield_outlined, size: 16, color: AppColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cơ chế bảo vệ: Đội KHÔNG tự động mở khoá khi timeout trên máy khách cho đến khi máy chủ xác minh để ngăn ngừa xung đột dữ liệu (split-brain).',
                  style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      height: 1.3),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildMembers(s),
      ];
    }
    return <Widget>[
      _buildCountdown(),
      const SizedBox(height: 12),
      _buildMembers(s),
      if (vm.isLeader) ...<Widget>[
        const SizedBox(height: 12),
        _buildLeaderSummary(s),
      ],
      const SizedBox(height: 12),
      _buildMyPart(),
    ];
  }

  Widget _buildReadiness() {
    final ReadinessResult? r = vm.readiness;
    if (r == null) return const SizedBox.shrink();
    return SectionCard(
      icon: Icons.fact_check_outlined,
      title: 'Passport của bạn',
      trailing: ScreeningPill(r.screening),
      child: r.canProceed
          ? const Text('Passport của bạn đáp ứng điều kiện của cuộc thi.',
              style: TextStyle(fontSize: 13))
          : Text(
              r.missingFields.isEmpty
                  ? 'Passport của bạn chưa đáp ứng điều kiện của cuộc thi.'
                  : 'Passport còn thiếu: ${r.missingFields.map(missingFieldLabel).join(', ')}',
              style: const TextStyle(fontSize: 13, color: AppColors.error),
            ),
    );
  }

  Widget _buildCountdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
          color: AppColors.cardInfoBackground,
          borderRadius: BorderRadius.circular(6)),
      child: Row(
        children: <Widget>[
          const Icon(Icons.lock_clock_outlined,
              size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Đội đang được khoá để nộp',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text('Không thể thay đổi đội hình trong phiên',
                    style: TextStyle(
                        fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(
            formatCountdown(vm.leaseSecondsLeft),
            key: const Key('team_countdown'),
            style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  String _memberName(String studentId) {
    if (studentId == vm.userId) return 'Bạn';
    final List<TeamMemberModel> members =
        vm.team?.members ?? const <TeamMemberModel>[];
    for (final TeamMemberModel member in members) {
      if (member.studentId == studentId) {
        final String? name = member.fullName?.trim();
        if (name != null && name.isNotEmpty) return name;
        break;
      }
    }
    return 'Thành viên';
  }

  Widget _buildMembers(TeamSubmissionStatus s) {
    final DateTime now = vm.now;
    final int ready = s.members
        .where((String m) => s.stateOf(m, now) == MemberConsentState.given)
        .length;
    return SectionCard(
      icon: Icons.how_to_reg_outlined,
      title: 'Đồng thuận nhóm',
      trailing:
          Pill(text: '$ready/${s.members.length}', color: AppColors.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Cần ${s.members.length}/${s.members.length} thành viên xác nhận để nộp',
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          for (final String m in s.members) ...<Widget>[
            Builder(
              builder: (BuildContext context) {
                final MemberConsentState state = s.stateOf(m, now);
                final bool isMe = m == vm.userId;
                final bool isLeader = m == s.leaderId;
                final String actionNeeded = switch (state) {
                  MemberConsentState.given => 'Đã hoàn tất xác nhận',
                  MemberConsentState.missing => isMe
                      ? '👉 Bạn cần xem trước và bấm đồng ý bên dưới'
                      : '👉 Cần thành viên mở app xem snapshot và đồng ý',
                  MemberConsentState.needsRenewal => isMe
                      ? '👉 Hồ sơ đổi phiên bản hoặc hết hạn 10 phút. Bấm xem lại bên dưới'
                      : '👉 Cần thành viên ký lại do đổi phiên bản hồ sơ hoặc hết hạn',
                };

                return InkWell(
                  key: Key('team_member_$m'),
                  onTap: isMe || widget.onOpenMemberProfile == null
                      ? null
                      : () => widget.onOpenMemberProfile!(m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(
                              color: AppColors.borderLight, width: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                <String>[
                                  _memberName(m),
                                  if (isLeader) '(trưởng đội)',
                                ].join(' '),
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            _consentPill(state),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                actionNeeded,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: state == MemberConsentState.given
                                      ? AppColors.textSecondary
                                      : AppColors.warning,
                                ),
                              ),
                            ),
                            if (!isMe && widget.onOpenMemberProfile != null)
                              const Text(
                                'Xem hồ sơ chia sẻ ›',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w500),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.cardInfoBackground,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.privacy_tip_outlined,
                    size: 15, color: AppColors.textSecondary),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Quyền riêng tư (FR-PROF-05): Trưởng đội chỉ xem hồ sơ chia sẻ công khai/nội bộ đội. Bản snapshot đầy đủ chỉ thành viên sở hữu mới có quyền xem trước và ký xác nhận.',
                    style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        height: 1.3),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderSummary(TeamSubmissionStatus s) {
    final DateTime now = vm.now;
    final bool allReady = s.allReady(now);
    return SectionCard(
      icon: Icons.checklist_rtl_rounded,
      title: 'Tổng hợp hồ sơ nộp đội',
      trailing: Pill(
        text: allReady ? 'SẴN SÀNG NỘP' : 'CHỜ THÀNH VIÊN',
        color: allReady ? AppColors.success : AppColors.warning,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _summaryRow('Quy mô đội:',
              '${s.members.length} người (Min: ${vm.team?.minSize ?? 1}, Max: ${vm.team?.maxSize ?? 5})'),
          const Divider(height: 16),
          const Text(
            'Trạng thái xác nhận thành viên:',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary),
          ),
          const SizedBox(height: 6),
          for (final String m in s.members) ...<Widget>[
            Builder(
              builder: (BuildContext context) {
                final TeamMemberConsentInfo? c = s.consentOf(m);
                final bool isReady = c != null && c.isUsableAt(now);
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isReady
                        ? AppColors.surface
                        : AppColors.cardInfoBackground,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                        color: isReady
                            ? AppColors.borderLight
                            : AppColors.warning.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                          isReady
                              ? Icons.check_circle_outline
                              : Icons.pending_outlined,
                          size: 15,
                          color:
                              isReady ? AppColors.success : AppColors.warning),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _memberName(m),
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Text(
                        isReady
                            ? 'Hồ sơ v${c.profileVersion}'
                            : 'Chưa xác nhận',
                        style: const TextStyle(
                            fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          if (!allReady) ...<Widget>[
            const SizedBox(height: 4),
            const Text(
              '⚠️ Chưa thể nộp hồ sơ do còn thành viên chưa ký hoặc consent hết hạn. Nút nộp sẽ tự động mở khi tất cả thành viên hoàn tất.',
              style: TextStyle(
                  fontSize: 12, color: AppColors.warning, height: 1.3),
            ),
          ],
          // The card paints its own background, which would hide the tile's tap ripple.
          Material(
            type: MaterialType.transparency,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const Key('team_technical_details'),
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'Chi tiết kỹ thuật',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                children: <Widget>[
                  _summaryRow(
                    'Mã giữ chỗ (Reservation):',
                    s.reservationId.isNotEmpty ? s.reservationId : 'Chưa cấp',
                  ),
                  const SizedBox(height: 4),
                  _summaryRow('Fencing Token:', '#${s.fencingToken}'),
                  const SizedBox(height: 4),
                  _summaryRow('Phiên bản đội hình:', 'v${s.rosterVersion}'),
                  for (final String m in s.members)
                    if (s.consentOf(m) != null &&
                        s.consentOf(m)!.isUsableAt(now)) ...<Widget>[
                      const Divider(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _memberName(m),
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '• Consent ID: ${s.consentOf(m)!.identityConsentId}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: AppColors.textSecondary),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '• Preview ID: ${s.consentOf(m)!.previewId}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: AppColors.textSecondary),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '• Hash: ${s.consentOf(m)!.payloadHash.length > 16 ? '${s.consentOf(m)!.payloadHash.substring(0, 16)}...' : s.consentOf(m)!.payloadHash}',
                          style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Row(
      children: <Widget>[
        Text(label,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _consentPill(MemberConsentState state) => switch (state) {
        MemberConsentState.given =>
          const Pill(text: 'Đã đồng ý', color: AppColors.success),
        MemberConsentState.missing =>
          const Pill(text: 'Chưa đồng ý', color: AppColors.textMuted),
        MemberConsentState.needsRenewal =>
          const Pill(text: 'Cần đồng ý lại', color: AppColors.warning),
      };

  Widget _buildMyPart() {
    if (vm.myConsentState == MemberConsentState.given) {
      return AuthMessageBanner(
        key: const Key('team_my_consent_done'),
        message: vm.isLeader
            ? 'Bạn đã đồng ý. Khi mọi thành viên đồng ý, bấm "Nộp hồ sơ đội".'
            : 'Bạn đã đồng ý. Chờ trưởng đội nộp hồ sơ.',
        tone: AuthBannerTone.success,
      );
    }
    final ApplicationPreview? p = vm.myPreview;
    if (p == null) {
      return SectionCard(
        icon: Icons.badge_outlined,
        title: 'Phần của bạn',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              vm.myConsentState == MemberConsentState.needsRenewal
                  ? 'Đồng ý trước của bạn đã hết hiệu lực. Hãy xem lại và đồng ý lần nữa.'
                  : 'Xem lại bản Passport sẽ được gửi cùng hồ sơ đội rồi xác nhận đồng ý.',
              style:
                  const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('team_my_preview'),
              onPressed: vm.busy ? null : vm.createMyPreview,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('Xem trước hồ sơ của tôi'),
            ),
          ],
        ),
      );
    }
    return SectionCard(
      icon: Icons.badge_outlined,
      title: 'Hồ sơ của bạn sẽ được gửi',
      trailing: ScreeningPill(p.screening),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PassportSnapshotFields(p.snapshot),
          const SizedBox(height: 8),
          MergeSemantics(
              child: InkWell(
            onTap: vm.busy ? null : () => vm.setConsent(!vm.consentChecked),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Checkbox(
                  key: const Key('team_my_consent_check'),
                  value: vm.consentChecked,
                  onChanged:
                      vm.busy ? null : (bool? v) => vm.setConsent(v ?? false),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      'Tôi đồng ý chia sẻ bản hồ sơ trên cho đơn vị tổ chức để đội tham gia "${vm.competitionTitle}".',
                      style: const TextStyle(fontSize: 13, height: 1.4),
                    ),
                  ),
                ),
              ],
            ),
          )),
          const SizedBox(height: 8),
          AuthPrimaryButton(
            key: const Key('team_my_consent_submit'),
            label: 'Đồng ý tham gia nộp',
            icon: Icons.check_rounded,
            isLoading: vm.busy,
            onPressed: vm.consentChecked && !vm.busy ? vm.giveMyConsent : null,
          ),
        ],
      ),
    );
  }

  Widget _buildUnconfirmed() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'Lần nộp hồ sơ đội trước chưa nhận được xác nhận (có thể do mất mạng hoặc ứng dụng bị đóng).',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('team_resume'),
            onPressed: vm.busy ? null : vm.retrySubmit,
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Kiểm tra và gửi lại lần nộp đó'),
          ),
        ],
      ),
    );
  }

  /// Leader actions (Q14). Members act inside the page, so they get no bar.
  Widget? _buildLeaderBar() {
    final TeamSubmissionStatus s = vm.status!;
    if (!vm.isLeader || s.isSubmitted) return null;
    final List<Widget> row;
    if (vm.canRetrySubmit) {
      row = <Widget>[
        Expanded(
          child: AuthPrimaryButton(
            key: const Key('team_retry'),
            label: 'Thử lại',
            icon: Icons.replay_rounded,
            isLoading: vm.busy,
            onPressed: vm.busy ? null : vm.retrySubmit,
          ),
        ),
      ];
    } else if (!s.active || vm.isLeaseOver) {
      row = <Widget>[
        Expanded(
          child: AuthPrimaryButton(
            key: const Key('team_start'),
            label: vm.isLeaseOver ? 'Bắt đầu lại' : 'Bắt đầu nộp',
            icon: Icons.lock_outline_rounded,
            isLoading: vm.busy,
            onPressed: vm.busy ||
                    (!vm.isLeaseOver && vm.readiness?.canProceed == false)
                ? null
                : _confirmStart,
          ),
        ),
      ];
    } else {
      row = <Widget>[
        OutlinedButton(
          key: const Key('team_cancel'),
          onPressed: vm.busy ? null : _confirmCancel,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.error),
            minimumSize: const Size(0, 48),
          ),
          child: const Text('Huỷ phiên'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AuthPrimaryButton(
            key: const Key('team_submit'),
            label: 'Nộp hồ sơ đội',
            icon: Icons.send_rounded,
            isLoading: vm.busy,
            onPressed: vm.canSubmit ? vm.submit : null,
          ),
        ),
      ];
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.borderLight)),
      ),
      child: SafeArea(top: false, child: Row(children: row)),
    );
  }
}
