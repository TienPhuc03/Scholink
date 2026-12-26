import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/user_avatar_view.dart';
import '../team_model.dart';
import '../team_viewmodel.dart';

const List<String> kTeamAvatarPresets = <String>[
  'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?auto=format&fit=crop&w=200&q=80',
  'https://images.unsplash.com/photo-1634017839464-5c339ebe3cb4?auto=format&fit=crop&w=200&q=80',
  'https://images.unsplash.com/photo-1620641788421-7a1c342ea42e?auto=format&fit=crop&w=200&q=80',
  'https://images.unsplash.com/photo-1635070041078-e363dbe005cb?auto=format&fit=crop&w=200&q=80',
  'https://images.unsplash.com/photo-1563089145-599997674d42?auto=format&fit=crop&w=200&q=80',
  'https://images.unsplash.com/photo-1550745165-9bc0b252726f?auto=format&fit=crop&w=200&q=80',
];

const List<String> kTeamBannerPresets = <String>[
  'https://images.unsplash.com/photo-1522071820081-009f0129c71c?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1531482615713-2afd69097998?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1523240795612-9a054b0db644?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1517245386807-bb43f82c33c4?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1519389950473-47ba0277781c?auto=format&fit=crop&w=800&q=80',
  'https://images.unsplash.com/photo-1526374965328-7f61d4dc18c5?auto=format&fit=crop&w=800&q=80',
];

/// Callback used by [TeamFormSheet] to pick a custom avatar or cover image.
typedef TeamImagePickerCallback = Future<void> Function({
  required BuildContext context,
  required bool isBanner,
  required void Function(String base64Uri) onPicked,
});

/// Valid API min/max size options and initial values for team create/edit forms.
///
/// The API requires `minSize >= 2`, `maxSize >= 2`, `minSize <= maxSize`, and
/// `maxSize >= memberCount`. Options always include the team's current valid
/// values so dropdowns never fail an assertion when a team has `minSize >= 4`
/// or `maxSize > 5`.
class TeamSizeBounds {
  static const int apiMinSize = 2;
  static const int defaultMaxOption = 5;

  final int initialMin;
  final int initialMax;
  final List<int> minOptions;
  final List<int> maxOptions;

  const TeamSizeBounds({
    required this.initialMin,
    required this.initialMax,
    required this.minOptions,
    required this.maxOptions,
  });

  factory TeamSizeBounds.forNewTeam() {
    const List<int> standard = <int>[2, 3, 4, 5];
    return const TeamSizeBounds(
      initialMin: 2,
      initialMax: 4,
      minOptions: standard,
      maxOptions: standard,
    );
  }

  factory TeamSizeBounds.forTeam(TeamModel team) {
    final int maxFloor =
        team.memberCount > apiMinSize ? team.memberCount : apiMinSize;
    final int initialMax = team.maxSize >= maxFloor ? team.maxSize : maxFloor;
    final int initialMin = team.minSize.clamp(apiMinSize, initialMax);
    final int upper = <int>[
      defaultMaxOption,
      initialMax,
      initialMin,
      maxFloor,
    ].reduce((int a, int b) => a > b ? a : b);

    final List<int> minOptions = _buildOptions(
      floor: apiMinSize,
      upper: upper,
      requiredValues: <int>[initialMin, initialMax],
    );
    final List<int> maxOptions = _buildOptions(
      floor: maxFloor,
      upper: upper,
      requiredValues: <int>[initialMax, maxFloor],
    );

    return TeamSizeBounds(
      initialMin: initialMin,
      initialMax: initialMax,
      minOptions: minOptions,
      maxOptions: maxOptions,
    );
  }

  static List<int> _buildOptions({
    required int floor,
    required int upper,
    required List<int> requiredValues,
  }) {
    final int rangeTop = upper <= 10 ? upper : defaultMaxOption;
    final Set<int> values = <int>{
      for (int i = apiMinSize; i <= rangeTop; i++)
        if (i >= floor) i,
      for (final int v in requiredValues)
        if (v >= floor) v,
    };
    final List<int> sorted = values.toList()..sort();
    return sorted;
  }
}

/// Bottom sheet for creating a new team or editing an existing one.
///
/// Owns its [TextEditingController]s inside [State] so Flutter disposes them
/// only after the closing animation finishes.
class TeamFormSheet extends StatefulWidget {
  final TeamViewModel viewModel;
  final TeamModel? existingTeam;
  final CompetitionOption? initialCompetition;
  final String currentCompetitionId;
  final Future<CompetitionOption?> Function()? onPickCompetition;
  final TeamImagePickerCallback onPickImage;

  const TeamFormSheet({
    super.key,
    required this.viewModel,
    this.existingTeam,
    this.initialCompetition,
    required this.currentCompetitionId,
    this.onPickCompetition,
    required this.onPickImage,
  });

  static Future<CompetitionOption?> showCreate({
    required BuildContext context,
    required TeamViewModel viewModel,
    required String currentCompetitionId,
    CompetitionOption? initialCompetition,
    required Future<CompetitionOption?> Function() onPickCompetition,
    required TeamImagePickerCallback onPickImage,
  }) {
    return showModalBottomSheet<CompetitionOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) => TeamFormSheet(
        viewModel: viewModel,
        initialCompetition: initialCompetition,
        currentCompetitionId: currentCompetitionId,
        onPickCompetition: onPickCompetition,
        onPickImage: onPickImage,
      ),
    );
  }

  static Future<bool?> showEdit({
    required BuildContext context,
    required TeamViewModel viewModel,
    required TeamModel team,
    required String currentCompetitionId,
    required TeamImagePickerCallback onPickImage,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) => TeamFormSheet(
        viewModel: viewModel,
        existingTeam: team,
        currentCompetitionId: currentCompetitionId,
        onPickImage: onPickImage,
      ),
    );
  }

  @override
  State<TeamFormSheet> createState() => _TeamFormSheetState();
}

class _TeamFormSheetState extends State<TeamFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _skillsController;
  final GlobalKey<FormFieldState<int>> _minFieldKey =
      GlobalKey<FormFieldState<int>>();
  final GlobalKey<FormFieldState<int>> _maxFieldKey =
      GlobalKey<FormFieldState<int>>();

  late final TeamSizeBounds _sizeBounds;
  late int _minSize;
  late int _maxSize;
  late String _selectedAvatar;
  late String _selectedBanner;
  CompetitionOption? _competition;
  String? _localError;
  bool _sending = false;

  bool get _isEdit => widget.existingTeam != null;

  @override
  void initState() {
    super.initState();
    final TeamModel? team = widget.existingTeam;
    if (team != null) {
      String baseDesc = team.description ?? '';
      String skills = '';
      if (baseDesc.contains('(Tuyển:')) {
        final List<String> parts = baseDesc.split('(Tuyển:');
        baseDesc = parts.first.trim();
        skills = parts.last.replaceAll(')', '').trim();
      } else if (baseDesc.startsWith('Tuyển:')) {
        skills = baseDesc.replaceFirst('Tuyển:', '').trim();
        baseDesc = '';
      }
      _nameController = TextEditingController(text: team.name);
      _descController = TextEditingController(text: baseDesc);
      _skillsController = TextEditingController(text: skills);
      _sizeBounds = TeamSizeBounds.forTeam(team);
      _selectedAvatar = team.avatarImageUrl;
      _selectedBanner = team.bannerImageUrl;
    } else {
      _nameController = TextEditingController();
      _descController = TextEditingController();
      _skillsController = TextEditingController();
      _sizeBounds = TeamSizeBounds.forNewTeam();
      _selectedAvatar = kTeamAvatarPresets[0];
      _selectedBanner = kTeamBannerPresets[0];
      _competition = widget.initialCompetition;
    }
    _minSize = _sizeBounds.initialMin;
    _maxSize = _sizeBounds.initialMax;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _skillsController.dispose();
    super.dispose();
  }

  Future<void> _pickCompetition() async {
    if (_sending || widget.onPickCompetition == null) {
      return;
    }
    final CompetitionOption? picked = await widget.onPickCompetition!();
    if (!mounted || picked == null) {
      return;
    }
    setState(() {
      _competition = picked;
      _localError = null;
    });
  }

  Future<void> _pickImage({required bool isBanner}) async {
    if (_sending) {
      return;
    }
    await widget.onPickImage(
      context: context,
      isBanner: isBanner,
      onPicked: (String uri) {
        if (!mounted) {
          return;
        }
        setState(() {
          if (isBanner) {
            _selectedBanner = uri;
          } else {
            _selectedAvatar = uri;
          }
        });
      },
    );
  }

  Future<void> _submit() async {
    final String name = _nameController.text.trim();
    final CompetitionOption? chosen = _competition;

    if (!_isEdit && chosen == null) {
      setState(() => _localError = 'Vui lòng chọn cuộc thi cho đội.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _localError = 'Vui lòng nhập tên đội.');
      return;
    }
    if (name.length < 3) {
      setState(() => _localError = 'Tên đội phải có ít nhất 3 ký tự.');
      return;
    }
    if (name.length > 50) {
      setState(() => _localError = 'Tên đội tối đa 50 ký tự.');
      return;
    }

    final String desc = _descController.text.trim();
    final String skills = _skillsController.text.trim();
    final String fullDesc = skills.isNotEmpty
        ? (desc.isNotEmpty ? '$desc (Tuyển: $skills)' : 'Tuyển: $skills')
        : desc;
    if (fullDesc.length > 500) {
      setState(() =>
          _localError = 'Mô tả và kỹ năng cần tuyển tối đa 500 ký tự.');
      return;
    }

    setState(() {
      _sending = true;
      _localError = null;
    });

    final bool ok;
    if (_isEdit) {
      ok = await widget.viewModel.updateTeam(
        teamId: widget.existingTeam!.id,
        competitionId: widget.currentCompetitionId,
        name: name,
        description: fullDesc,
        minSize: _minSize,
        maxSize: _maxSize,
        avatarUrl: _selectedAvatar,
        bannerImageUrl: _selectedBanner,
      );
    } else {
      ok = await widget.viewModel.createTeam(
        competitionId: chosen!.id,
        name: name,
        description: fullDesc,
        minSize: _minSize,
        maxSize: _maxSize,
        avatarUrl: _selectedAvatar,
        bannerImageUrl: _selectedBanner,
      );
    }

    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() {
        _sending = false;
        _localError = widget.viewModel.actionError ??
            (_isEdit
                ? 'Không thể cập nhật đội thi. Vui lòng thử lại.'
                : 'Không thể tạo đội thi. Vui lòng thử lại.');
      });
      return;
    }

    if (_isEdit) {
      Navigator.pop(context, true);
    } else {
      Navigator.pop(context, chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String previewName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : (_isEdit ? widget.existingTeam!.name : 'Tên đội của bạn');

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Drag Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    _isEdit ? 'Chỉnh Sửa Thông Tin Đội' : 'Tạo Đội Thi Mới',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('team_form_close'),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  tooltip: 'Đóng',
                  constraints:
                      const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: _sending ? null : () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (!_isEdit)
              InkWell(
                key: const Key('create_team_competition'),
                borderRadius: BorderRadius.circular(10),
                onTap: _sending ? null : _pickCompetition,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.emoji_events_outlined,
                          color: AppColors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Cuộc thi (*)',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            Text(
                              _competition?.title ?? 'Chọn cuộc thi',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (_competition?.isPending ?? false)
                              const Text(
                                'Chờ admin xác minh: đội chỉ mình bạn thấy cho tới khi được duyệt.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.warning,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Text(
                        'Đổi',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Live Header Preview (Banner + Avatar)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 100,
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: AppNetworkOrBase64Image(
                        src: _selectedBanner,
                        fit: BoxFit.cover,
                        placeholder: Container(color: AppColors.primary),
                      ),
                    ),
                    Container(color: Colors.black.withValues(alpha: 0.3)),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: InkWell(
                        onTap: _sending
                            ? null
                            : () => _pickImage(isBanner: true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.4),
                              width: 1,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.camera_alt_rounded,
                                  size: 13, color: AppColors.textOnPrimary),
                              SizedBox(width: 4),
                              Text(
                                'Đổi ảnh bìa',
                                style: TextStyle(
                                  color: AppColors.textOnPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Row(
                        children: <Widget>[
                          GestureDetector(
                            onTap: _sending
                                ? null
                                : () => _pickImage(isBanner: false),
                            child: Stack(
                              children: <Widget>[
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 46,
                                    height: 46,
                                    child: AppNetworkOrBase64Image(
                                      src: _selectedAvatar,
                                      fit: BoxFit.cover,
                                      placeholder: Container(
                                          color: AppColors.primaryLight),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_rounded,
                                      size: 10,
                                      color: AppColors.textOnPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              previewName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textOnPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                shadows: <Shadow>[
                                  Shadow(blurRadius: 4, color: Colors.black),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('team_form_pick_banner'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          vertical: 9, horizontal: 8),
                      side: const BorderSide(
                          color: AppColors.primary, width: 1.2),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed:
                        _sending ? null : () => _pickImage(isBanner: true),
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: 17, color: AppColors.primary),
                    label: const Text(
                      'Tải ảnh bìa lên',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('team_form_pick_avatar'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          vertical: 9, horizontal: 8),
                      side: const BorderSide(
                          color: AppColors.primary, width: 1.2),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed:
                        _sending ? null : () => _pickImage(isBanner: false),
                    icon: const Icon(Icons.add_a_photo_outlined,
                        size: 17, color: AppColors.primary),
                    label: const Text(
                      'Tải avatar lên',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            const Text(
              'Hoặc chọn từ mẫu ảnh bìa có sẵn:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: kTeamBannerPresets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (BuildContext _, int i) {
                  final String url = kTeamBannerPresets[i];
                  final bool isSel = url == _selectedBanner;
                  return GestureDetector(
                    onTap: _sending
                        ? null
                        : () => setState(() => _selectedBanner = url),
                    child: Container(
                      width: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSel ? AppColors.primary : AppColors.border,
                          width: isSel ? 2.5 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: AppNetworkOrBase64Image(
                            src: url, fit: BoxFit.cover),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            const Text(
              'Hoặc chọn từ mẫu avatar có sẵn:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: kTeamAvatarPresets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (BuildContext _, int i) {
                  final String url = kTeamAvatarPresets[i];
                  final bool isSel = url == _selectedAvatar;
                  return GestureDetector(
                    onTap: _sending
                        ? null
                        : () => setState(() => _selectedAvatar = url),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSel ? AppColors.primary : AppColors.border,
                          width: isSel ? 2.5 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: AppNetworkOrBase64Image(
                            src: url, fit: BoxFit.cover),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

            TextField(
              key: const Key('team_form_name'),
              controller: _nameController,
              enabled: !_sending,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Tên đội thi (*)',
                hintText: _isEdit ? null : 'Nhập tên đội (3-50 ký tự)...',
                border: const OutlineInputBorder(),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            TextField(
              key: const Key('team_form_desc'),
              controller: _descController,
              enabled: !_sending,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Mô tả & Định hướng đề tài',
                hintText:
                    _isEdit ? null : 'Mục tiêu giải thưởng, ý tưởng dự án...',
                border: const OutlineInputBorder(),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            TextField(
              key: const Key('team_form_skills'),
              controller: _skillsController,
              enabled: !_sending,
              decoration: InputDecoration(
                labelText: 'Kỹ năng cần tuyển',
                hintText: _isEdit
                    ? 'VD: OpenCV, Python, UI/UX...'
                    : 'VD: OpenCV, Python, UI/UX, Backend...',
                border: const OutlineInputBorder(),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            Row(
              children: <Widget>[
                Expanded(
                  child: KeyedSubtree(
                    key: const Key('team_form_min_size'),
                    child: DropdownButtonFormField<int>(
                      key: _minFieldKey,
                      initialValue: _minSize,
                      decoration: const InputDecoration(
                        labelText: 'Tối thiểu',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      items: _sizeBounds.minOptions
                          .map((int v) => DropdownMenuItem<int>(
                                value: v,
                                child: Text('$v'),
                              ))
                          .toList(),
                      onChanged: _sending
                          ? null
                          : (int? v) {
                              if (v == null) {
                                return;
                              }
                              setState(() {
                                _minSize = v;
                                if (_maxSize < _minSize) {
                                  _maxSize = _sizeBounds.maxOptions
                                      .firstWhere((int m) => m >= _minSize);
                                  _maxFieldKey.currentState
                                      ?.didChange(_maxSize);
                                }
                              });
                            },
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: KeyedSubtree(
                    key: const Key('team_form_max_size'),
                    child: DropdownButtonFormField<int>(
                      key: _maxFieldKey,
                      initialValue: _maxSize,
                      decoration: const InputDecoration(
                        labelText: 'Tối đa',
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      items: _sizeBounds.maxOptions
                          .map((int v) => DropdownMenuItem<int>(
                                value: v,
                                child: Text('$v'),
                              ))
                          .toList(),
                      onChanged: _sending
                          ? null
                          : (int? v) {
                              if (v == null) {
                                return;
                              }
                              setState(() {
                                _maxSize = v;
                                if (_minSize > _maxSize) {
                                  _minSize = _sizeBounds.minOptions
                                      .lastWhere((int m) => m <= _maxSize);
                                  _minFieldKey.currentState
                                      ?.didChange(_minSize);
                                }
                              });
                            },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_localError != null)
              Container(
                key: const Key('team_form_error'),
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.error_outline,
                        color: AppColors.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _localError!,
                        style: const TextStyle(
                            color: AppColors.error, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),

            ElevatedButton(
              key: const Key('team_form_submit'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textOnPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _sending ? null : _submit,
              child: _sending
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.textOnPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isEdit ? 'Đang lưu...' : 'Đang tạo đội...',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ],
                    )
                  : Text(
                      _isEdit ? 'Lưu Thay Đổi' : 'Tạo Đội Thi',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
