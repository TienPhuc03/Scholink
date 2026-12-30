import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../auth/widgets/auth_widgets.dart';
import 'passport_model.dart';
import 'passport_validators.dart';
import 'passport_viewmodel.dart';
import 'suggest_field.dart';

/// Passport edit form (F10 / FR-PROF-01). No Figma frame exists yet, so it reuses the
/// input, label and button styles of the Register frame. Pops with `true` after a save.
class PassportEditView extends StatefulWidget {
  final PassportViewModel viewModel;

  /// First login with an incomplete Passport: the form is shown as 3 steps. Education
  /// (school, major, start year, GPA) is required to finish; bio and skills may be left
  /// empty, and the whole flow can be skipped (pops `false`).
  final bool onboarding;

  const PassportEditView(
      {super.key, required this.viewModel, this.onboarding = false});

  @override
  State<PassportEditView> createState() => _PassportEditViewState();
}

class _PassportEditViewState extends State<PassportEditView> {
  late PassportDraft _draft;
  late String _initialSnapshot;

  final TextEditingController _fullName = TextEditingController();
  final TextEditingController _bio = TextEditingController();
  final TextEditingController _region = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _institution = TextEditingController();
  final TextEditingController _major = TextEditingController();
  final TextEditingController _startYear = TextEditingController();
  final TextEditingController _endYear = TextEditingController();
  final TextEditingController _gpa4 = TextEditingController();
  final TextEditingController _gpa10 = TextEditingController();
  final TextEditingController _newSkill = TextEditingController();
  final TextEditingController _newAchievement = TextEditingController();

  /// The scale the GPA is saved on: the field the user typed in last.
  double _gpaScale = 4;

  /// Once the user edits the end year themselves, a new start year no longer overwrites it.
  bool _endYearTouched = false;

  TextEditingController get _gpa => _gpaScale == 4 ? _gpa4 : _gpa10;

  Map<String, String?> _errors = <String, String?>{};

  /// Onboarding step: 0 education (required), 1 basic info, 2 skills (both optional).
  int _step = 0;
  static const List<String> _stepTitles = <String>[
    'Học vấn',
    'Thông tin cơ bản',
    'Kỹ năng'
  ];
  static const List<List<String>> _stepErrorKeys = <List<String>>[
    <String>['institution', 'major', 'startYear', 'endYear', 'gpa'],
    <String>['fullName', 'bio', 'region', 'phone'],
    <String>['skill'],
  ];

  @override
  void initState() {
    super.initState();
    _loadFrom(widget.viewModel.passport!);
  }

  void _loadFrom(PassportModel p) {
    _draft = PassportDraft.fromPassport(p);
    _fullName.text = _draft.fullName;
    _bio.text = _draft.bio;
    _region.text = _draft.regionCode;
    _phone.text = _draft.phone;
    final EducationModel? edu = _draft.education;
    _institution.text = edu?.institution ?? '';
    _major.text = edu?.major ?? '';
    _startYear.text = edu != null ? '${edu.startYear}' : '';
    _endYear.text = edu?.endYear?.toString() ?? '';
    // A saved end year that is not the default (or a saved "still studying") is the user's choice.
    _endYearTouched = edu != null &&
        _endYear.text != PassportValidators.defaultEndYear(_startYear.text);
    _gpaScale = edu?.gpaScale == 10 ? 10 : 4;
    final String gpa =
        edu?.gpa != null ? PassportValidators.formatGpa(edu!.gpa!) : '';
    _gpa.text = gpa;
    _syncGpa(gpa);
    _syncDraftFromFields();
    _initialSnapshot = _snapshot();
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _fullName,
      _bio,
      _region,
      _phone,
      _institution,
      _major,
      _startYear,
      _endYear,
      _gpa4,
      _gpa10,
      _newSkill,
      _newAchievement,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Copies text fields into the draft; education is only set when the block is filled in.
  void _syncDraftFromFields() {
    _draft
      ..fullName = _fullName.text
      ..bio = _bio.text
      ..regionCode = _region.text
      ..phone = _phone.text;
    final bool hasEducation =
        _institution.text.trim().isNotEmpty || _major.text.trim().isNotEmpty;
    _draft.education = hasEducation
        ? EducationModel(
            institution: _institution.text.trim(),
            major: _major.text.trim(),
            startYear: int.tryParse(_startYear.text.trim()) ?? 0,
            endYear: int.tryParse(_endYear.text.trim()),
            gpa: double.tryParse(_gpa.text.trim().replaceAll(',', '.')),
            gpaScale: _gpaScale,
          )
        : null;
  }

  /// Writes the converted value into the other GPA field. Setting `.text` does not fire
  /// `onChanged`, so the two fields never update each other in a loop.
  void _syncGpa(String text) {
    final TextEditingController other = _gpaScale == 4 ? _gpa10 : _gpa4;
    other.text = PassportValidators.convertGpa(text, from: _gpaScale) ?? '';
  }

  void _onGpaChanged(double scale, String text) {
    setState(() {
      _gpaScale = scale;
      _errors['gpa'] = null;
      _syncGpa(text);
    });
  }

  void _onStartYearChanged(String text) {
    if (_endYearTouched) return;
    final String? end = PassportValidators.defaultEndYear(text);
    if (end != null) _endYear.text = end;
  }

  String _snapshot() => jsonEncode(<String, dynamic>{
        ..._draft.toUpdateJson(expectedVersion: 0),
        ..._draft.toPrivacyJson(),
      });

  bool get _isDirty {
    _syncDraftFromFields();
    return _snapshot() != _initialSnapshot;
  }

  bool _validate() {
    final ({
      String? institution,
      String? major,
      String? startYear,
      String? endYear,
      String? gpa
    }) edu = PassportValidators.education(
      institution: _institution.text,
      major: _major.text,
      startYear: _startYear.text,
      endYear: _endYear.text,
      gpa: _gpa.text,
      gpaScale: _gpaScale,
    );
    setState(() {
      _errors = <String, String?>{
        'fullName': PassportValidators.fullName(_fullName.text),
        'bio': PassportValidators.bio(_bio.text),
        'region': PassportValidators.regionCode(_region.text),
        'phone': PassportValidators.phone(_phone.text),
        'institution': edu.institution,
        'major': edu.major,
        'startYear': edu.startYear,
        'endYear': edu.endYear,
        'gpa': edu.gpa,
      };
    });
    return _errors.values.every((String? e) => e == null);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_validate()) {
      _showSnack('Vui lòng kiểm tra lại các trường được đánh dấu.',
          isError: true);
      return;
    }
    _syncDraftFromFields();
    final bool ok = await widget.viewModel.save(_draft);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else if (widget.viewModel.hadVersionConflict &&
        widget.viewModel.passport != null) {
      // Server data changed: keep the user's typed values for fields they touched is risky
      // across versions, so reload the fresh copy and let them re-apply edits.
      setState(() => _loadFrom(widget.viewModel.passport!));
    }
  }

  /// Onboarding: validates only the current step; school, major, start year and GPA are
  /// required here (the server needs the start year for any education entry).
  Future<void> _next() async {
    FocusScope.of(context).unfocus();
    _validate();
    if (_step == 0) {
      if (_institution.text.trim().isEmpty) {
        _errors['institution'] = 'Nhập tên trường.';
      }
      if (_major.text.trim().isEmpty) {
        _errors['major'] = 'Nhập chuyên ngành.';
      }
      if (_startYear.text.trim().isEmpty) {
        _errors['startYear'] = 'Nhập năm bắt đầu.';
      }
      if (_gpa.text.trim().isEmpty) {
        _errors['gpa'] = 'Nhập GPA.';
      }
    }
    if (_stepErrorKeys[_step].any((String k) => _errors[k] != null)) {
      setState(() {});
      return;
    }
    if (_step < _stepTitles.length - 1) {
      setState(() => _step++);
      return;
    }
    await _save();
  }

  Future<bool> _confirmDiscard() async {
    if (!_isDirty) return true;
    final bool? discard = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Bỏ thay đổi?'),
        content: const Text('Các thay đổi chưa lưu sẽ bị mất.'),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Tiếp tục sửa')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Bỏ thay đổi'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(msg),
          backgroundColor: isError ? AppColors.error : null),
    );
  }

  bool _readingCv = false;

  /// Reads the CV, lets the student pick and correct the skills, then adds them to the form.
  Future<void> _fillSkillsFromCv() async {
    setState(() => _readingCv = true);
    final Result<CvSkills, Failure> r =
        await widget.viewModel.suggestSkillsFromCv();
    if (!mounted) return;
    setState(() => _readingCv = false);
    final CvSkills? found = r.dataOrNull;
    if (found == null) {
      _showSnack(r.errorOrNull?.message ?? 'Không đọc được CV.', isError: true);
      return;
    }
    if (found.skills.isEmpty) {
      _showSnack(
          found.viaOcr
              ? 'Không tìm thấy kỹ năng trong bản scan CV. Bạn hãy nhập tay nhé.'
              : 'Không tìm thấy kỹ năng trong CV. Bạn hãy nhập tay nhé.',
          isError: true);
      return;
    }
    final List<String>? picked = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (BuildContext ctx) =>
          _CvSkillsSheet(found: found, existing: _draft.skills),
    );
    if (picked == null || !mounted) return;
    int added = 0;
    setState(() {
      for (final String s in picked) {
        if (PassportValidators.newSkill(s, _draft.skills) == null) {
          _draft.skills.add(s.trim());
          added++;
        }
      }
    });
    _showSnack(added > 0
        ? 'Đã thêm $added kỹ năng từ CV. Kiểm tra lại rồi bấm Lưu.'
        : 'Không có kỹ năng mới để thêm.');
  }

  void _addSkill() {
    final String? err =
        PassportValidators.newSkill(_newSkill.text, _draft.skills);
    if (err != null) {
      setState(() => _errors['skill'] = err);
      return;
    }
    setState(() {
      _draft.skills.add(_newSkill.text.trim());
      _newSkill.clear();
      _errors['skill'] = null;
    });
  }

  void _addAchievement() {
    final String? err = PassportValidators.newAchievement(
        _newAchievement.text, _draft.achievements);
    if (err != null) {
      setState(() => _errors['achievement'] = err);
      return;
    }
    setState(() {
      _draft.achievements.add(_newAchievement.text.trim());
      _newAchievement.clear();
      _errors['achievement'] = null;
    });
  }

  Future<void> _editCertificate([int? index]) async {
    if (index == null &&
        _draft.certificates.length >= PassportValidators.maxCertificates) {
      _showSnack('Tối đa ${PassportValidators.maxCertificates} chứng chỉ.',
          isError: true);
      return;
    }
    final CertificateModel? result =
        await showModalBottomSheet<CertificateModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (BuildContext ctx) => _CertificateSheet(
          initial: index != null ? _draft.certificates[index] : null,
          uploadProof: widget.viewModel.uploadCertificateProof),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (index != null) {
        _draft.certificates[index] = result;
      } else {
        _draft.certificates.add(result);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onboarding) return _buildOnboarding();
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, bool? result) async {
        if (didPop) return;
        if (widget.viewModel.isSaving) return;
        final NavigatorState nav = Navigator.of(context);
        if (await _confirmDiscard() && mounted) nav.pop(false);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Chỉnh sửa Passport'),
          shape: const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        body: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (BuildContext context, Widget? child) {
            final PassportViewModel vm = widget.viewModel;
            return Column(
              children: <Widget>[
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: <Widget>[
                      _buildBasic(),
                      const SizedBox(height: 16),
                      _buildEducation(),
                      const SizedBox(height: 16),
                      _buildSkills(),
                      const SizedBox(height: 16),
                      _buildAchievements(),
                      const SizedBox(height: 16),
                      _buildCertificates(),
                      const SizedBox(height: 16),
                      _buildPreferences(),
                      const SizedBox(height: 16),
                      _buildPrivacy(),
                    ],
                  ),
                ),
                _buildSaveBar(vm),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildOnboarding() {
    final int total = _stepTitles.length;
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, Widget? child) {
        return PopScope<bool>(
          canPop: false,
          onPopInvokedWithResult: (bool didPop, bool? result) {
            if (didPop || widget.viewModel.isSaving) return;
            if (_step > 0) {
              setState(() => _step--);
            } else {
              Navigator.of(context).pop(false);
            }
          },
          child: Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              automaticallyImplyLeading: false,
              leading: _step > 0
                  ? IconButton(
                      tooltip: 'Quay lại bước trước',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: widget.viewModel.isSaving
                          ? null
                          : () => setState(() => _step--),
                    )
                  : null,
              title: Text('Hoàn thiện hồ sơ (${_step + 1}/$total)'),
              actions: <Widget>[
                TextButton(
                  key: const Key('onboarding_skip'),
                  onPressed: widget.viewModel.isSaving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('Bỏ qua'),
                ),
              ],
              shape: const Border(
                  bottom: BorderSide(color: AppColors.borderLight)),
            ),
            body: Column(
              children: <Widget>[
                LinearProgressIndicator(
                  value: (_step + 1) / total,
                  minHeight: 3,
                  color: AppColors.primary,
                  backgroundColor: AppColors.borderLight,
                ),
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: <Widget>[
                      Text(
                        _step == 0
                            ? 'Cho Scholink biết bạn đang học ở đâu để gợi ý học bổng và cuộc thi phù hợp.'
                            : 'Bước này không bắt buộc, có thể để trống và nhấn Tiếp tục.',
                        style: const TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Bạn có thể bổ sung khi nộp hồ sơ cho học bổng hoặc các cuộc thi.',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontStyle: FontStyle.italic,
                            color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 16),
                      <Widget>[
                        _buildEducation(),
                        _buildBasic(),
                        _buildSkills(),
                      ][_step],
                    ],
                  ),
                ),
                _buildSaveBar(widget.viewModel),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSaveBar(PassportViewModel vm) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.borderLight)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (vm.saveError != null) ...<Widget>[
              AuthMessageBanner(message: vm.saveError!),
              const SizedBox(height: 10),
            ],
            AuthPrimaryButton(
              key: const Key('passport_save'),
              label: !widget.onboarding
                  ? 'Lưu hồ sơ'
                  : _step < _stepTitles.length - 1
                      ? 'Tiếp tục'
                      : 'Hoàn tất',
              icon: widget.onboarding && _step < _stepTitles.length - 1
                  ? Icons.arrow_forward
                  : Icons.save_outlined,
              isLoading: vm.isSaving,
              onPressed: widget.onboarding ? _next : _save,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasic() {
    return _Section(
      title: 'Thông tin cơ bản',
      icon: Icons.badge_outlined,
      children: <Widget>[
        AuthTextField(
          label: 'Họ và tên',
          hint: 'Nhập họ và tên của bạn',
          icon: Icons.person_outline_rounded,
          controller: _fullName,
          errorText: _errors['fullName'],
        ),
        AuthTextField(
          label: 'Giới thiệu bản thân',
          hint: 'Mục tiêu, lĩnh vực quan tâm, điểm mạnh...',
          controller: _bio,
          maxLines: 4,
          maxLength: PassportValidators.maxBio,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          errorText: _errors['bio'],
        ),
        SuggestField(
          key: const Key('passport_region'),
          label: 'Khu vực',
          hint: 'Nhập tỉnh/thành, VD: Hà Nội',
          icon: Icons.place_outlined,
          controller: _region,
          maxLength: 20,
          errorText: _errors['region'],
          load: (String q) => widget.viewModel.suggest('region', q),
        ),
        AuthTextField(
          key: const Key('passport_phone'),
          label: 'Số điện thoại',
          hint: 'VD: 0901 234 567',
          icon: Icons.phone_outlined,
          controller: _phone,
          keyboardType: TextInputType.phone,
          errorText: _errors['phone'],
        ),
      ],
    );
  }

  Widget _buildEducation() {
    final List<TextInputFormatter> yearOnly = <TextInputFormatter>[
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ];
    return _Section(
      title: 'Học vấn',
      icon: Icons.school_outlined,
      subtitle: widget.onboarding
          ? 'Bắt buộc: trường, ngành, năm bắt đầu và GPA.'
          : 'Không bắt buộc. Đã nhập thì cần đủ trường, ngành và năm bắt đầu.',
      children: <Widget>[
        SuggestField(
          key: const Key('passport_institution'),
          label: 'Trường',
          hint: 'Nhập tên hoặc viết tắt, VD: UIT',
          icon: Icons.account_balance_outlined,
          controller: _institution,
          errorText: _errors['institution'],
          load: (String q) => widget.viewModel.suggest('institution', q),
        ),
        SuggestField(
          key: const Key('passport_major'),
          label: 'Chuyên ngành',
          hint: 'VD: Khoa học máy tính',
          icon: Icons.menu_book_outlined,
          controller: _major,
          errorText: _errors['major'],
          suggestWhenEmpty: true,
          load: (String q) => widget.viewModel
              .suggest('major', q, institution: _institution.text),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: AuthTextField(
                label: 'Năm bắt đầu',
                hint: '2023',
                controller: _startYear,
                keyboardType: TextInputType.number,
                inputFormatters: yearOnly,
                errorText: _errors['startYear'],
                onChanged: _onStartYearChanged,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AuthTextField(
                label: 'Năm kết thúc',
                hint: 'Đang học',
                controller: _endYear,
                keyboardType: TextInputType.number,
                inputFormatters: yearOnly,
                errorText: _errors['endYear'],
                onChanged: (_) => _endYearTouched = true,
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: _gpaField(4, _gpa4, 'VD: 3.5')),
            const SizedBox(width: 12),
            Expanded(child: _gpaField(10, _gpa10, 'VD: 8.75')),
          ],
        ),
        Text(
          'Nhập một hệ, hệ kia tự quy đổi (hệ 10 = hệ 4 × 2,5). '
          'GPA được lưu theo hệ bạn nhập (đang dùng hệ ${_gpaScale.toStringAsFixed(0)}).',
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ],
    );
  }

  Widget _gpaField(
          double scale, TextEditingController controller, String hint) =>
      AuthTextField(
        key: Key('passport_gpa_${scale.toStringAsFixed(0)}'),
        label:
            'GPA hệ ${scale.toStringAsFixed(0)}${_gpaScale == scale ? ' (đang dùng)' : ''}',
        hint: hint,
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          LengthLimitingTextInputFormatter(5),
        ],
        errorText: _gpaScale == scale ? _errors['gpa'] : null,
        onChanged: (String v) => _onGpaChanged(scale, v),
      );

  Widget _buildSkills() {
    return _Section(
      title: 'Kỹ năng',
      icon: Icons.psychology_outlined,
      subtitle: 'Tối đa ${PassportValidators.maxSkills} kỹ năng.',
      children: <Widget>[
        if (_draft.skills.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (int i = 0; i < _draft.skills.length; i++)
                InputChip(
                  label: Text(_draft.skills[i],
                      style: const TextStyle(fontSize: 12)),
                  backgroundColor: AppColors.primaryLight,
                  side: BorderSide.none,
                  deleteIconColor: AppColors.textSecondary,
                  onDeleted: () => setState(() => _draft.skills.removeAt(i)),
                ),
            ],
          ),
        _AddRow(
          controller: _newSkill,
          hint: 'VD: Python, Thuyết trình',
          errorText: _errors['skill'],
          onAdd: _addSkill,
          onChanged: () => setState(() => _errors['skill'] = null),
        ),
        const SizedBox(height: 8),
        if (widget.viewModel.hasCv)
          OutlinedButton.icon(
            key: const Key('skills_from_cv'),
            onPressed: _readingCv ? null : _fillSkillsFromCv,
            icon: _readingCv
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.document_scanner_outlined),
            label: Text(_readingCv
                ? 'Đang đọc CV (bản scan mất vài giây)...'
                : 'Tự điền kỹ năng từ CV'),
          )
        else
          const Text('Tải CV (PDF) lên Passport để tự điền kỹ năng từ CV.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
      ],
    );
  }

  Widget _buildAchievements() {
    return _Section(
      title: 'Thành tích',
      icon: Icons.emoji_events_outlined,
      subtitle: 'Giải thưởng, học bổng đã nhận, hoạt động nổi bật.',
      children: <Widget>[
        for (int i = 0; i < _draft.achievements.length; i++)
          _ListEntry(
            text: _draft.achievements[i],
            onDelete: () => setState(() => _draft.achievements.removeAt(i)),
          ),
        _AddRow(
          controller: _newAchievement,
          hint: 'VD: Giải Nhì Olympic Tin học 2024',
          errorText: _errors['achievement'],
          onAdd: _addAchievement,
          onChanged: () => setState(() => _errors['achievement'] = null),
        ),
      ],
    );
  }

  Widget _buildCertificates() {
    return _Section(
      title: 'Chứng chỉ',
      icon: Icons.workspace_premium_outlined,
      subtitle: 'Chứng chỉ tự khai sẽ ở trạng thái chờ xác minh.',
      children: <Widget>[
        for (int i = 0; i < _draft.certificates.length; i++)
          _ListEntry(
            text: _draft.certificates[i].name,
            detail: <String?>[
              _draft.certificates[i].type,
              _draft.certificates[i].score,
              'Cấp ${_fmtDate(_draft.certificates[i].issuedDate)}',
            ].whereType<String>().join(' · '),
            onTap: () => _editCertificate(i),
            onDelete: () => setState(() => _draft.certificates.removeAt(i)),
          ),
        OutlinedButton.icon(
          onPressed: () => _editCertificate(),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Thêm chứng chỉ'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.border),
            minimumSize: const Size.fromHeight(44),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
        ),
      ],
    );
  }

  Widget _buildPreferences() {
    Widget tile(String title, String subtitle, bool value,
        ValueChanged<bool> onChanged) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary)),
        subtitle: Text(subtitle,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        value: value,
        activeThumbColor: AppColors.primary,
        onChanged: (bool v) => setState(() => onChanged(v)),
      );
    }

    return _Section(
      title: 'Tùy chọn hiển thị',
      icon: Icons.tune_rounded,
      children: <Widget>[
        tile(
            'Đang tìm đồng đội',
            'Cho phép trưởng đội thấy bạn khi ghép đội thi.',
            _draft.isLookingForTeammate,
            (bool v) => _draft.isLookingForTeammate = v),
        tile(
            'Quan tâm học bổng',
            'Ưu tiên gợi ý học bổng phù hợp với hồ sơ.',
            _draft.isOpenForScholarship,
            (bool v) => _draft.isOpenForScholarship = v),
        tile(
            'Sẵn sàng nhận cố vấn',
            'Nhận lời mời từ mentor trong tương lai.',
            _draft.isOpenForMentoring,
            (bool v) => _draft.isOpenForMentoring = v),
      ],
    );
  }

  /// FR-PROF-05: who may see each field. Name and avatar are always visible.
  Widget _buildPrivacy() {
    return _Section(
      title: 'Quyền hiển thị',
      icon: Icons.visibility_outlined,
      subtitle:
          'Họ tên và ảnh đại diện luôn hiển thị. Hồ sơ ứng tuyển chỉ gửi bản bạn đã đồng ý khi nộp.',
      children: <Widget>[
        for (final PrivacyFieldInfo f in privacyFields)
          Row(
            key: Key('privacy_row_${f.key}'),
            children: <Widget>[
              Expanded(
                  child: Text(f.label,
                      style: const TextStyle(
                          fontSize: 14, color: AppColors.textPrimary))),
              DropdownButton<FieldVisibility>(
                key: Key('privacy_${f.key}'),
                value: _draft.fieldPrivacy[f.key] ?? f.byDefault,
                underline: const SizedBox.shrink(),
                style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600),
                items: <DropdownMenuItem<FieldVisibility>>[
                  for (final FieldVisibility v in FieldVisibility.values)
                    DropdownMenuItem<FieldVisibility>(
                        value: v, child: Text(v.label)),
                ],
                onChanged: (FieldVisibility? v) {
                  if (v != null) setState(() => _draft.fieldPrivacy[f.key] = v);
                },
              ),
            ],
          ),
      ],
    );
  }
}

String _fmtDate(DateTime d) {
  final DateTime l = d.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
}

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;
  final List<Widget> children;

  const _Section(
      {required this.title,
      required this.icon,
      this.subtitle,
      required this.children});

  @override
  Widget build(BuildContext context) {
    final List<Widget> spaced = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) spaced.add(const SizedBox(height: 14));
      spaced.add(children[i]);
    }
    // Material (not a coloured Container) so SwitchListTile ink and background stay visible.
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppColors.borderLight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 20, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            if (subtitle != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(subtitle!,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted)),
            ],
            const SizedBox(height: 14),
            ...spaced,
          ],
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final String? errorText;
  final VoidCallback onAdd;
  final VoidCallback onChanged;

  const _AddRow({
    required this.controller,
    required this.hint,
    required this.errorText,
    required this.onAdd,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: c));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => onAdd(),
            onChanged: (_) => onChanged(),
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: hint,
              errorText: errorText,
              isDense: true,
              filled: true,
              fillColor: AppColors.surface,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              border: border(AppColors.border),
              enabledBorder: border(AppColors.border),
              focusedBorder: border(AppColors.primary),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryLight,
              foregroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            child: const Text('Thêm'),
          ),
        ),
      ],
    );
  }
}

class _ListEntry extends StatelessWidget {
  final String text;
  final String? detail;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const _ListEntry(
      {required this.text, this.detail, required this.onDelete, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardInfoBackground,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(text,
                        style: const TextStyle(
                            fontSize: 14, color: AppColors.textPrimary)),
                    if (detail != null && detail!.isNotEmpty)
                      Text(detail!,
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Xóa',
                onPressed: onDelete,
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet to add or edit one self-declared certificate.
class _CertificateSheet extends StatefulWidget {
  final CertificateModel? initial;

  /// Picks and uploads the proof file: (assetId, fileName), or null when cancelled.
  final Future<Result<(String, String), Failure>?> Function() uploadProof;

  const _CertificateSheet({this.initial, required this.uploadProof});

  @override
  State<_CertificateSheet> createState() => _CertificateSheetState();
}

class _CertificateSheetState extends State<_CertificateSheet> {
  static const List<String> _types = <String>[
    'IELTS',
    'TOEIC',
    'TOEFL',
    'VSTEP',
    'JLPT',
    'TIN_HOC',
    'OTHER'
  ];

  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _score =
      TextEditingController(text: widget.initial?.score ?? '');
  late String _type =
      _types.contains(widget.initial?.type) ? widget.initial!.type : 'OTHER';
  late DateTime? _issued = widget.initial?.issuedDate;
  late DateTime? _expiry = widget.initial?.expiryDate;
  String? _nameError;
  String? _dateError;

  /// A certificate must come with a proof file (PDF or photo of it).
  late String? _assetId = widget.initial?.assetId;
  String? _proofName;
  String? _proofError;
  bool _uploadingProof = false;

  Future<void> _attachProof() async {
    setState(() {
      _uploadingProof = true;
      _proofError = null;
    });
    final Result<(String, String), Failure>? r = await widget.uploadProof();
    if (!mounted) return;
    setState(() {
      _uploadingProof = false;
      final (String, String)? ok = r?.dataOrNull;
      if (ok != null) {
        _assetId = ok.$1;
        _proofName = ok.$2;
      } else if (r != null) {
        _proofError = r.errorOrNull?.message;
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _score.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool issued}) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: (issued ? _issued : _expiry) ?? now,
      firstDate: DateTime(1990),
      lastDate: issued ? now : DateTime(now.year + 20),
      helpText: issued ? 'Ngày cấp' : 'Ngày hết hạn',
    );
    if (!mounted || picked == null) return;
    setState(() {
      if (issued) {
        _issued = picked;
      } else {
        _expiry = picked;
      }
      _dateError = null;
    });
  }

  void _submit() {
    setState(() {
      _nameError = PassportValidators.certificateName(_name.text);
      _dateError = PassportValidators.certificateDates(_issued, _expiry);
      if (_assetId == null) {
        _proofError = 'Cần tải lên tệp minh chứng (PDF hoặc ảnh chứng chỉ).';
      }
    });
    if (_nameError != null || _dateError != null || _assetId == null) return;
    final String score = _score.text.trim();
    Navigator.of(context).pop(
      CertificateModel(
        type: _type,
        name: _name.text.trim(),
        score: score.isEmpty ? null : score,
        issuedDate: _issued!,
        expiryDate: _expiry,
        assetId: _assetId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget dateButton(String label, DateTime? value, bool issued) => Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _pickDate(issued: issued),
            icon: const Icon(Icons.event_outlined, size: 18),
            label: Text(value != null ? _fmtDate(value) : label),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.border),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4)),
            ),
          ),
        );

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.initial == null ? 'Thêm chứng chỉ' : 'Sửa chứng chỉ',
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            AuthTextField(
              label: 'Tên chứng chỉ',
              hint: 'VD: IELTS Academic',
              icon: Icons.workspace_premium_outlined,
              controller: _name,
              errorText: _nameError,
              onChanged: (_) => setState(() => _nameError = null),
            ),
            const SizedBox(height: 14),
            const Text('Loại',
                style: TextStyle(fontSize: 12, color: AppColors.textPrimary)),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _type,
              items: _types
                  .map((String t) => DropdownMenuItem<String>(
                      value: t, child: Text(t == 'OTHER' ? 'Khác' : t)))
                  .toList(),
              onChanged: (String? v) => setState(() => _type = v ?? 'OTHER'),
              decoration: InputDecoration(
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 14),
            AuthTextField(
              label: 'Điểm / cấp độ (không bắt buộc)',
              hint: 'VD: 7.5, N2, 850',
              controller: _score,
              maxLength: 50,
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                dateButton('Ngày cấp', _issued, true),
                const SizedBox(width: 12),
                dateButton('Hết hạn (nếu có)', _expiry, false),
              ],
            ),
            if (_dateError != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(_dateError!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error)),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('certificate_proof'),
              onPressed: _uploadingProof ? null : _attachProof,
              icon: _uploadingProof
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(
                      _assetId != null
                          ? Icons.check_circle_rounded
                          : Icons.upload_file_rounded,
                      color: _assetId != null ? AppColors.success : null),
              label: Text(
                _assetId == null
                    ? 'Tải tệp minh chứng (bắt buộc)'
                    : 'Đã đính kèm${_proofName != null ? ': $_proofName' : ''} · Đổi tệp',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('PDF hoặc ảnh chụp chứng chỉ, tối đa 5 MB.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ),
            if (_proofError != null)
              Text(_proofError!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error)),
            const SizedBox(height: 20),
            AuthPrimaryButton(
                label: 'Xong', icon: Icons.check_rounded, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}


/// Review of the skills read from the CV: untick, correct or add before they go into the form.
class _CvSkillsSheet extends StatefulWidget {
  final CvSkills found;
  final List<String> existing;

  const _CvSkillsSheet({required this.found, required this.existing});

  @override
  State<_CvSkillsSheet> createState() => _CvSkillsSheetState();
}

class _CvSkillsSheetState extends State<_CvSkillsSheet> {
  late final List<TextEditingController> _names = <TextEditingController>[
    for (final String s in widget.found.skills) TextEditingController(text: s),
  ];
  late final List<bool> _picked = <bool>[
    for (final String s in widget.found.skills) !_alreadyHave(s),
  ];
  final TextEditingController _extra = TextEditingController();

  bool _alreadyHave(String s) => widget.existing
      .any((String e) => e.toLowerCase() == s.trim().toLowerCase());

  @override
  void dispose() {
    for (final TextEditingController c in _names) {
      c.dispose();
    }
    _extra.dispose();
    super.dispose();
  }

  void _addExtra() {
    final String s = _extra.text.trim();
    if (s.isEmpty) return;
    setState(() {
      _names.add(TextEditingController(text: s));
      _picked.add(true);
      _extra.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final int count = _picked.where((bool p) => p).length;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('Kỹ năng tìm thấy trong CV',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    widget.found.viaOcr
                        ? 'Đọc từ bản scan "${widget.found.cvFileName}" nên có thể sai chính tả. Bỏ chọn, sửa hoặc thêm trước khi đưa vào hồ sơ.'
                        : 'Từ "${widget.found.cvFileName}". Bỏ chọn, sửa hoặc thêm trước khi đưa vào hồ sơ.',
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _names.length,
                itemBuilder: (BuildContext context, int i) {
                  final bool have = _alreadyHave(_names[i].text);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: <Widget>[
                        Checkbox(
                          key: Key('cv_skill_pick_$i'),
                          semanticLabel: 'Thêm kỹ năng ${_names[i].text}',
                          value: _picked[i] && !have,
                          onChanged: have
                              ? null
                              : (bool? v) => setState(() => _picked[i] = v ?? false),
                        ),
                        Expanded(
                          child: TextField(
                            key: Key('cv_skill_name_$i'),
                            controller: _names[i],
                            maxLength: PassportValidators.maxSkillLength,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              isDense: true,
                              counterText: '',
                              helperText: have ? 'Đã có trong hồ sơ' : null,
                              border: const UnderlineInputBorder(),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Xoá',
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => setState(() {
                            _names.removeAt(i).dispose();
                            _picked.removeAt(i);
                          }),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: _AddRow(
                controller: _extra,
                hint: 'Thêm kỹ năng khác',
                errorText: null,
                onAdd: _addExtra,
                onChanged: () {},
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: AuthPrimaryButton(
                label: 'Thêm $count kỹ năng vào hồ sơ',
                icon: Icons.check_rounded,
                onPressed: count == 0
                    ? null
                    : () => Navigator.of(context).pop(<String>[
                          for (int i = 0; i < _names.length; i++)
                            if (_picked[i] &&
                                !_alreadyHave(_names[i].text) &&
                                _names[i].text.trim().isNotEmpty)
                              _names[i].text.trim(),
                        ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
