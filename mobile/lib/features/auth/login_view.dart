import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/constants/api_endpoints.dart';
import '../../core/constants/app_colors.dart';
import '../../core/di/service_locator.dart';
import '../../core/network/server_locator.dart';
import 'login_viewmodel.dart';
import 'social_sign_in.dart';

/// Flutter Login View faithfully implementing Figma Screen 202:5517 (Chào mừng bạn trở lại!)
/// following Clean Architecture & MVVM with Defensive Null-Safety.
class LoginView extends StatefulWidget {
  final LoginViewModel viewModel;
  final VoidCallback onLoginSuccess;

  /// Correct credentials on an account whose email is not verified yet (FR-AUTH-02).
  /// [password] is empty when the account signed in with Google/Facebook.
  final void Function(String email, String password) onEmailNotVerified;
  final VoidCallback? onNavigateToRegister;
  final VoidCallback? onNavigateToGuest;
  final VoidCallback? onForgotPassword;

  const LoginView({
    super.key,
    required this.viewModel,
    required this.onLoginSuccess,
    required this.onEmailNotVerified,
    this.onNavigateToRegister,
    this.onNavigateToGuest,
    this.onForgotPassword,
  });

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _showDemoQuickFill = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (widget.viewModel.isLoading) return;
    final String email = _emailController.text.trim();
    final String password = _passwordController.text;

    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập email của bạn'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập mật khẩu'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final bool success = await widget.viewModel.login(email, password);
    if (!success || !mounted) return;
    if (widget.viewModel.currentUser?.isPendingVerification == true) {
      widget.onEmailNotVerified(email, password);
    } else {
      widget.onLoginSuccess();
    }
  }

  Future<void> _handleSocialLogin(SocialProvider provider) async {
    final bool success = await widget.viewModel.loginWithSocial(provider);
    if (!mounted) return;
    final AccountLinkRequired? link = widget.viewModel.linkRequired;
    if (link != null) {
      if (await _confirmLink(provider, link) && mounted) {
        await _handleSocialLogin(link.existingProvider);
      }
      return;
    }
    if (!success) return;
    final String email = widget.viewModel.currentUser?.email ?? '';
    if (widget.viewModel.currentUser?.isPendingVerification == true) {
      widget.onEmailNotVerified(email, '');
    } else {
      widget.onLoginSuccess();
    }
  }

  /// FR-AUTH-02: one Scholink account per email, whichever provider the user picks.
  Future<bool> _confirmLink(SocialProvider tried, AccountLinkRequired link) async {
    final String existing = _providerName(link.existingProvider);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Liên kết tài khoản'),
        content: Text(
          '${link.email} đã đăng nhập Scholink bằng $existing. '
          'Tiếp tục với $existing một lần để liên kết ${_providerName(tried)}; '
          'lần sau bạn đăng nhập bằng cách nào cũng vào cùng một tài khoản.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Tiếp tục với $existing'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  static String _providerName(SocialProvider p) =>
      p == SocialProvider.google ? 'Google' : 'Facebook';

  void _fillPersona(String email, String password) {
    setState(() {
      _emailController.text = email;
      _passwordController.text = password;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Figma Node 202:5518 - Header
            _buildHeader(),

            // Figma Node 202:5527 - Login Content Scrollable
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                    horizontal: 16.0, vertical: 24.0),
                child: ListenableBuilder(
                  listenable: widget.viewModel,
                  builder: (BuildContext context, Widget? child) {
                    final bool isLoading = widget.viewModel.isLoading;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        // Figma Node 202:5528 - Welcome Section
                        _buildWelcomeSection(),
                        const SizedBox(height: 20),

                        // Figma Node 202:5531 - Product Benefit Card
                        _buildBenefitCard(),
                        const SizedBox(height: 24),

                        // Figma Node 202:5535 - Login Form
                        _buildLoginForm(isLoading),
                        const SizedBox(height: 24),

                        // Figma Node 202:5556 - Alternative Sign-in (Google OAuth)
                        _buildAlternativeSignIn(isLoading),
                        const SizedBox(height: 24),

                        // Figma Node 202:5561 - Registration Entry
                        _buildRegistrationEntry(),
                        const SizedBox(height: 16),

                        // SRS AUTH-01: Guest Mode CTA
                        _buildGuestModeCTA(),

                        if (kDebugMode) ...<Widget>[
                          const SizedBox(height: 16),
                          // Discreet Developer/Testing Helper
                          _buildDemoAccountsSection(),
                          _buildServerRow(),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Figma Node 202:5518 - Top Header with Scholink brand and action bell
  Widget _buildHeader() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: AppColors.borderLight, width: 1.0),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          // Scholink Brand (Logo + Name + Tagline)
          Row(
            children: <Widget>[
              // Scholink Logo
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/images/scholink_logo.png',
                  fit: BoxFit.contain,
                  errorBuilder:
                      (BuildContext context, Object error, StackTrace? stack) {
                    return Container(
                      color: AppColors.primaryLight,
                      child: const Icon(
                        Icons.school_rounded,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              // Brand information
              const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Scholink',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                      height: 1.2,
                    ),
                  ),
                  Text(
                    'Cơ hội cho sinh viên',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textSecondary,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Figma Node 202:5528 - Welcome Title & Subtitle
  Widget _buildWelcomeSection() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Chào mừng bạn trở lại!',
          style: TextStyle(
            fontSize: 18.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
            height: 1.25,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Tiếp tục hành trình chinh phục học bổng cùng Scholink.',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w400,
            color: AppColors.textSecondary,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  /// Figma Node 202:5531 - Product Benefit Info Card
  Widget _buildBenefitCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 11.0),
      decoration: BoxDecoration(
        color: AppColors.cardInfoBackground,
        borderRadius: BorderRadius.circular(10.0),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 0.6),
      ),
      child: const Row(
        children: <Widget>[
          Icon(
            Icons.school_outlined,
            size: 22,
            color: AppColors.primary,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Một hồ sơ sinh viên. Nhiều cơ hội hơn. Hạn chót luôn trong tầm tay.',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w400,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Figma Node 202:5535 - Login Form Fields & Action
  Widget _buildLoginForm(bool isLoading) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Email Field
        const Text(
          'Email',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textPrimary,
          ),
          decoration: const InputDecoration(
            hintText: 'an.nguyen@uet.vnu.edu.vn',
            prefixIcon: Icon(
              Icons.mail_outline_rounded,
              color: AppColors.textMuted,
              size: 18,
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Password Field
        const Text(
          'Mật khẩu',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 5),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.done,
          onSubmitted: isLoading ? null : (_) => _handleLogin(),
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textPrimary,
          ),
          decoration: InputDecoration(
            hintText: '••••••••••••',
            prefixIcon: const Icon(
              Icons.lock_outline_rounded,
              color: AppColors.textMuted,
              size: 18,
            ),
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: AppColors.textMuted,
                size: 18,
              ),
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Forgot Password
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: widget.onForgotPassword ??
                () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Tính năng khôi phục mật khẩu qua OTP (FR-AUTH-03)'),
                    ),
                  );
                },
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 6.0, horizontal: 4.0),
              child: Text(
                'Quên mật khẩu?',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ),

        // Error message banner if any
        if (widget.viewModel.hasError) ...<Widget>[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.25), width: 0.8),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.error_outline_rounded,
                    color: AppColors.error, size: 16),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    widget.viewModel.errorMessage ??
                        'Đăng nhập không thành công',
                    style: const TextStyle(
                      color: AppColors.error,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 18),

        // Figma Node 202:5553 - Primary Login Button
        ElevatedButton(
          onPressed: isLoading ? null : _handleLogin,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            minimumSize: const Size.fromHeight(42),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.arrow_forward_rounded,
                        size: 16, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      'Đăng nhập',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  /// Figma Node 202:5556 - Alternative Sign-in (Google / Facebook via Firebase, FR-AUTH-02)
  Widget _buildAlternativeSignIn(bool isLoading) {
    return Column(
      children: <Widget>[
        const Text(
          'hoặc đăng nhập bằng',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 10),
        _socialButton(
          label: 'Tiếp tục với Google',
          icon: const Text(
            'G',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          onTap: isLoading ? null : () => _handleSocialLogin(SocialProvider.google),
        ),
        const SizedBox(height: 8),
        _socialButton(
          label: 'Tiếp tục với Facebook',
          icon: const Icon(Icons.facebook, size: 18, color: Color(0xFF1877F2)),
          onTap:
              isLoading ? null : () => _handleSocialLogin(SocialProvider.facebook),
        ),
      ],
    );
  }

  Widget _socialButton(
      {required String label, required Widget icon, VoidCallback? onTap}) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.googleButtonBackground,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0), width: 0.6),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              icon,
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Figma Node 202:5561 - Registration entry
  Widget _buildRegistrationEntry() {
    return Center(
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: widget.onNavigateToRegister ??
            () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Chuyển hướng đến màn hình Đăng ký tài khoản (Bắt đầu cùng Scholink)'),
                ),
              );
            },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 8.0),
          child: RichText(
            text: const TextSpan(
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
              children: <InlineSpan>[
                TextSpan(text: 'Chưa có tài khoản? '),
                TextSpan(
                  text: 'Đăng ký ngay',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// SRS AUTH-01: Guest Mode Entry Button
  Widget _buildGuestModeCTA() {
    return OutlinedButton.icon(
      onPressed: widget.onNavigateToGuest ??
          () {
            widget.onLoginSuccess();
          },
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.primary, width: 1.0),
        minimumSize: const Size.fromHeight(42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      icon: const Icon(Icons.explore_outlined, size: 16),
      label: const Text(
        'Khám phá trước, đăng nhập sau',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Helper section for quickly selecting test accounts during grading/demo
  /// Debug builds find the backend on the Wi-Fi by themselves; typing it in is the way out on
  /// networks too large to search, or with several backends around.
  Widget _buildServerRow() {
    return ValueListenableBuilder<String?>(
      valueListenable: ApiEndpoints.locatedBaseUrl,
      builder: (BuildContext context, String? url, Widget? child) => TextButton(
        onPressed: _changeServer,
        child: Text(
          'Máy chủ: ${url ?? 'chưa tìm thấy'} · Đổi',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
      ),
    );
  }

  Future<void> _changeServer() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    String typed = '';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Địa chỉ máy chủ'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'IP của máy tính chạy backend',
            hintText: '192.168.1.22',
          ),
          onChanged: (String value) => typed = value,
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kết nối'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final bool ok = await sl<ServerLocator>().use(typed);
    messenger.showSnackBar(SnackBar(
      content: Text(ok
          ? 'Đã kết nối máy chủ $typed.'
          : 'Không tìm thấy máy chủ Scholink tại "$typed".'),
    ));
  }

  Widget _buildDemoAccountsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InkWell(
          onTap: () {
            setState(() {
              _showDemoQuickFill = !_showDemoQuickFill;
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(
                  child: Text(
                    _showDemoQuickFill
                        ? 'Ẩn tài khoản Demo'
                        : 'Hiển thị tài khoản Demo (Kiểm thử nhanh)',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
                Icon(
                  _showDemoQuickFill
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 16,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_showDemoQuickFill) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Chọn tài khoản persona kiểm thử:',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    ActionChip(
                      label:
                          const Text('Student', style: TextStyle(fontSize: 11)),
                      onPressed: () => _fillPersona(
                        'student@scholink.edu.vn',
                        'Student@2026',
                      ),
                    ),
                    ActionChip(
                      label: const Text('Applicant 1',
                          style: TextStyle(fontSize: 11)),
                      onPressed: () => _fillPersona(
                        'applicant1@scholink.edu.vn',
                        'Student@2026',
                      ),
                    ),
                    ActionChip(
                      label: const Text('Applicant 2',
                          style: TextStyle(fontSize: 11)),
                      onPressed: () => _fillPersona(
                        'applicant2@scholink.edu.vn',
                        'Student@2026',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
