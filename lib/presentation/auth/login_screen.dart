import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/theme/festival_theme.dart';
import '../../core/theme/responsive.dart';
import '../../services/subscription_service.dart';
import '../../services/theme_service.dart';
import '../../state/auth_provider.dart';
import '../../state/auth_state.dart';

/// POS Login Screen with official branding, username, password, login, and Forgot Password.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignIn() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    String usernameOrEmail = _emailController.text.trim();
    if (usernameOrEmail.toLowerCase() == 'superadmin@freshcane' ||
        usernameOrEmail.toLowerCase() == 'superadmin') {
      usernameOrEmail = 'superadmin@freshcane.com';
    } else if (!usernameOrEmail.contains('@')) {
      usernameOrEmail = '$usernameOrEmail@freshcane.com';
    }
    final password = _passwordController.text;

    await ref.read(authProvider.notifier).signInEmployee(
          email: usernameOrEmail,
          password: password,
        );
  }

  void _showForgotPasswordDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppColors.radiusLarge),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: AppColors.primaryGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Forgot Password?',
                style: AppTextStyles.h2.copyWith(
                  color: AppColors.primaryDark,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Staff passwords (Cashier & Server) are controlled by your Store Administrator.',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How to get your password reset:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      '1. Contact your Store Administrator or Manager.\n'
                      '2. The Admin will open Staff & Access and set your new password instantly.\n'
                      '3. You will be able to log in immediately.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.black87,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(
                'OK, Got It',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  InputDecoration _inputDecoration({
    required FestivalThemeConfig festival,
    required String hintText,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    final focusColor =
        festival.isDefault ? const Color(0xFF52B788) : festival.accent;

    return InputDecoration(
      filled: true,
      fillColor: festival.primaryDark.withValues(alpha: 0.92),
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Color(0xFF7E9A87),
        fontSize: 13.5,
      ),
      errorStyle: const TextStyle(
        color: Color(0xFFFCA5A5),
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
      prefixIcon: Icon(
        prefixIcon,
        size: 19,
        color: festival.accent.withValues(alpha: 0.9),
      ),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: festival.loginBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: festival.loginBorder.withValues(alpha: 0.95),
          width: 1.1,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: focusColor, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.redAccent.shade100,
          width: 1.1,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: Colors.redAccent.shade200,
          width: 1.5,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final festival = ref.watch(activeFestivalThemeProvider);
    final isLoading = authState.isLoading;

    final linkAccent =
        festival.isDefault ? const Color(0xFF74C69D) : festival.accent;

    // Listen for authenticated state to navigate to the appropriate role screen
    ref.listen<AuthState>(authProvider, (_, next) async {
      if (next.status == AuthStatus.authenticated && next.userProfile != null) {
        final profile = next.userProfile!;

        // 1. Master SuperAdmin -> /super-admin console (always accessible)
        if (profile.isMasterSuperAdminUser) {
          if (context.mounted) {
            Navigator.of(context).pushReplacementNamed('/super-admin');
          }
          return;
        }

        // 2. Check if software is frozen -> /software-frozen
        final isFrozen =
            await ref.read(softwareFrozenProvider.notifier).checkFreezeStatus();
        if (isFrozen && context.mounted) {
          Navigator.of(context).pushReplacementNamed('/software-frozen');
          return;
        }

        if (!context.mounted) return;

        if (profile.role == AppConstants.roleCashier || profile.isCashier) {
          Navigator.of(context).pushReplacementNamed('/cashier');
        } else if (profile.role == AppConstants.roleServer || profile.isServer) {
          Navigator.of(context).pushReplacementNamed('/server');
        } else if (profile.role == AppConstants.roleSuperAdmin ||
            profile.isSuperAdmin) {
          Navigator.of(context).pushReplacementNamed('/admin');
        } else {
          Navigator.of(context).pushReplacementNamed('/server');
        }
      }
    });

    final cardWidth = Responsive.value(
      context,
      mobile: 400.0,
      tablet: 430.0,
    );

    return Scaffold(
      backgroundColor: festival.loginBg,
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // Soft tonal depth gradient preserving the exact brand/festival palette
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 1.05,
                  colors: [
                    Color.lerp(festival.loginBg, festival.primary, 0.28)!,
                    festival.loginBg,
                  ],
                ),
              ),
            ),
          ),

          // Subtle, refined food line-art emblems (burger, pizza, sandwich, juice, shake)
          Positioned.fill(
            child: IgnorePointer(
              child: _CafeAmbientBackground(festival: festival),
            ),
          ),

          // Main Login Card
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal:
                      Responsive.value(context, mobile: 20.0, tablet: 28.0),
                  vertical:
                      Responsive.value(context, mobile: 24.0, tablet: 32.0),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: cardWidth),
                      child: Container(
                        decoration: BoxDecoration(
                          color: festival.loginCard.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: festival.loginBorder.withValues(alpha: 0.85),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.42),
                              blurRadius: 36,
                              offset: const Offset(0, 16),
                            ),
                            BoxShadow(
                              color: festival.primary.withValues(alpha: 0.16),
                              blurRadius: 28,
                              spreadRadius: -4,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Refined thin brand accent strip along the top edge
                              Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      festival.primary.withValues(alpha: 0.2),
                                      festival.accent.withValues(alpha: 0.9),
                                      festival.primary.withValues(alpha: 0.2),
                                    ],
                                  ),
                                ),
                              ),

                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  Responsive.value(context,
                                      mobile: 24.0, tablet: 32.0),
                                  Responsive.value(context,
                                      mobile: 28.0, tablet: 32.0),
                                  Responsive.value(context,
                                      mobile: 24.0, tablet: 32.0),
                                  Responsive.value(context,
                                      mobile: 26.0, tablet: 30.0),
                                ),
                                child: Form(
                                  key: _formKey,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // Brand Header
                                      Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: festival.accent
                                                  .withValues(alpha: 0.45),
                                              width: 1.5,
                                            ),
                                            color: festival.primaryDark
                                                .withValues(alpha: 0.7),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.25),
                                                blurRadius: 14,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                          ),
                                          child: ClipOval(
                                            child: Image.asset(
                                              festival.iconAssetPath,
                                              width: Responsive.value(context,
                                                  mobile: 66.0, tablet: 74.0),
                                              height: Responsive.value(context,
                                                  mobile: 66.0, tablet: 74.0),
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  Image.asset(
                                                'assets/images/fresh_cane_logo.png',
                                                width: Responsive.value(context,
                                                    mobile: 66.0, tablet: 74.0),
                                                height: Responsive.value(
                                                    context,
                                                    mobile: 66.0,
                                                    tablet: 74.0),
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),

                                      const Center(
                                        child: Text(
                                          'Fresh Cane',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 25,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            letterSpacing: 0.4,
                                            height: 1.15,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Center(
                                        child: Text(
                                          'GOOD FOOD  •  FRESH VIBES',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: festival.accent
                                                .withValues(alpha: 0.92),
                                            letterSpacing: 1.6,
                                          ),
                                        ),
                                      ),

                                      if (festival.greeting.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        Center(
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: festival.accent
                                                  .withValues(alpha: 0.16),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                color: festival.accent
                                                    .withValues(alpha: 0.5),
                                              ),
                                            ),
                                            child: Text(
                                              festival.greeting,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                                letterSpacing: 0.2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],

                                      const SizedBox(height: 20),
                                      Divider(
                                        color: festival.loginBorder
                                            .withValues(alpha: 0.65),
                                        height: 1,
                                      ),
                                      const SizedBox(height: 20),

                                      // Sign-in heading
                                      const Text(
                                        'Welcome Back',
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Sign in to continue to your account.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Color(0xFFB4C8BA),
                                          height: 1.35,
                                        ),
                                      ),
                                      const SizedBox(height: 20),

                                      // Error Banner if present
                                      if (authState.errorMessage != null &&
                                          authState
                                              .errorMessage!.isNotEmpty) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF3B1515),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            border: Border.all(
                                              color: Colors.redAccent.shade200
                                                  .withValues(alpha: 0.8),
                                            ),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Icon(
                                                Icons.error_outline_rounded,
                                                color: Colors.redAccent,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  authState.errorMessage!,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    height: 1.3,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                      ],

                                      // Username or Email Field
                                      const Text(
                                        'Username or Email',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFD1E0D7),
                                          letterSpacing: 0.15,
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      TextFormField(
                                        key: const ValueKey('login_email_field'),
                                        controller: _emailController,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        enabled: !isLoading,
                                        cursorColor: linkAccent,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                        decoration: _inputDecoration(
                                          festival: festival,
                                          hintText: 'Enter username or email',
                                          prefixIcon:
                                              Icons.person_outline_rounded,
                                        ),
                                        validator: (value) {
                                          if (value == null ||
                                              value.trim().isEmpty) {
                                            return 'Please enter username or email';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 16),

                                      // Password Label + Inline Forgot Password
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            'Password',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFFD1E0D7),
                                              letterSpacing: 0.15,
                                            ),
                                          ),
                                          TextButton(
                                            key: const ValueKey(
                                                'forgot_password_button'),
                                            onPressed: isLoading
                                                ? null
                                                : _showForgotPasswordDialog,
                                            style: TextButton.styleFrom(
                                              padding: EdgeInsets.zero,
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            child: Text(
                                              'Forgot Password?',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: linkAccent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 7),
                                      TextFormField(
                                        key: const ValueKey(
                                            'login_password_field'),
                                        controller: _passwordController,
                                        obscureText: _obscurePassword,
                                        textInputAction: TextInputAction.done,
                                        enabled: !isLoading,
                                        cursorColor: linkAccent,
                                        onFieldSubmitted: (_) =>
                                            FocusScope.of(context).unfocus(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                        decoration: _inputDecoration(
                                          festival: festival,
                                          hintText: '••••••••',
                                          prefixIcon:
                                              Icons.lock_outline_rounded,
                                          suffixIcon: IconButton(
                                            tooltip: _obscurePassword
                                                ? 'Show password'
                                                : 'Hide password',
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              size: 19,
                                              color: const Color(0xFF7E9A87),
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _obscurePassword =
                                                    !_obscurePassword;
                                              });
                                            },
                                          ),
                                        ),
                                        validator: (value) {
                                          if (value == null || value.isEmpty) {
                                            return 'Please enter your password';
                                          }
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 24),

                                      // Login Action Button
                                      SizedBox(
                                        height: 50,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            gradient: LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [
                                                festival.primary,
                                                festival.primaryMedium,
                                              ],
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: festival.primary
                                                    .withValues(alpha: 0.42),
                                                blurRadius: 14,
                                                offset: const Offset(0, 6),
                                              ),
                                            ],
                                          ),
                                          child: ElevatedButton(
                                            key: const ValueKey(
                                                'sign_in_button'),
                                            onPressed: isLoading
                                                ? null
                                                : _handleSignIn,
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.transparent,
                                              disabledBackgroundColor:
                                                  Colors.transparent,
                                              shadowColor: Colors.transparent,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            child: isLoading
                                                ? const SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2.4,
                                                    ),
                                                  )
                                                : const Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        'Login',
                                                        style: TextStyle(
                                                          fontSize: 15.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: Colors.white,
                                                          letterSpacing: 0.4,
                                                        ),
                                                      ),
                                                      SizedBox(width: 8),
                                                      Icon(
                                                        Icons
                                                            .arrow_forward_rounded,
                                                        size: 18,
                                                        color: Colors.white,
                                                      ),
                                                    ],
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Clean minimal footer outside the card
                    Text(
                      'Fresh Cane POS  •  v${AppConfig.appVersion}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFB4C8BA).withValues(alpha: 0.65),
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// SUBTLE TONAL CAFE FOOD BACKGROUND
// Minimal line-art emblems (burger, pizza, sandwich, fresh juice, milkshake)
// styled softly in the exact app/festival color palette so the user is never
// distracted from signing in.
// =============================================================================

enum _FoodEmblemType { burger, pizza, sandwich, juice, shake }

class _FoodPlacement {
  final _FoodEmblemType type;
  final double x; // Relative horizontal center (0.0 to 1.0)
  final double y; // Relative vertical center (0.0 to 1.0)
  final double size;
  final double rotation; // Gentle tilt in radians
  final bool wideOnly;
  final bool ultraWideOnly;

  const _FoodPlacement({
    required this.type,
    required this.x,
    required this.y,
    this.size = 54,
    this.rotation = 0.0,
    this.wideOnly = false,
    this.ultraWideOnly = false,
  });
}

class _CafeAmbientBackground extends StatelessWidget {
  final FestivalThemeConfig festival;

  const _CafeAmbientBackground({required this.festival});

  static const List<_FoodPlacement> _placements = [
    // Mobile + Tablet: balanced top band (never touches the card)
    _FoodPlacement(
      type: _FoodEmblemType.burger,
      x: 0.13,
      y: 0.075,
      size: 56,
      rotation: -0.10,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.juice,
      x: 0.50,
      y: 0.052,
      size: 50,
      rotation: -0.04,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.pizza,
      x: 0.87,
      y: 0.075,
      size: 56,
      rotation: 0.12,
    ),

    // Mobile + Tablet: balanced bottom band (never touches the card)
    _FoodPlacement(
      type: _FoodEmblemType.sandwich,
      x: 0.14,
      y: 0.925,
      size: 56,
      rotation: -0.08,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.shake,
      x: 0.86,
      y: 0.925,
      size: 56,
      rotation: 0.09,
    ),

    // Tablet & Landscape side flanks
    _FoodPlacement(
      type: _FoodEmblemType.juice,
      x: 0.085,
      y: 0.32,
      size: 58,
      rotation: -0.08,
      wideOnly: true,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.sandwich,
      x: 0.915,
      y: 0.32,
      size: 58,
      rotation: 0.08,
      wideOnly: true,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.shake,
      x: 0.085,
      y: 0.68,
      size: 58,
      rotation: 0.07,
      wideOnly: true,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.burger,
      x: 0.915,
      y: 0.68,
      size: 58,
      rotation: -0.07,
      wideOnly: true,
    ),

    // Wide desktop / large tablet extra gentle framing
    _FoodPlacement(
      type: _FoodEmblemType.pizza,
      x: 0.17,
      y: 0.50,
      size: 56,
      rotation: 0.10,
      ultraWideOnly: true,
    ),
    _FoodPlacement(
      type: _FoodEmblemType.juice,
      x: 0.83,
      y: 0.50,
      size: 56,
      rotation: -0.09,
      ultraWideOnly: true,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final strokeColor = Color.lerp(
      Colors.white,
      festival.accent,
      0.38,
    )!
        .withValues(alpha: 0.30);
    final ringColor = festival.accent.withValues(alpha: 0.14);
    final fillColor = festival.primary.withValues(alpha: 0.12);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        if (w <= 0 || h <= 0) return const SizedBox.shrink();

        final isWide = w >= 660;
        final isUltraWide = w >= 1000;
        final scale = (w / 430).clamp(0.84, 1.15);

        return ClipRect(
          child: Stack(
            children: [
              // Ultra-subtle decorative corner arcs for calm visual depth
              Positioned.fill(
                child: CustomPaint(
                  painter: _SubtleCornerArcsPainter(
                    color: festival.accent.withValues(alpha: 0.055),
                  ),
                ),
              ),
              for (final p in _placements)
                if ((!p.wideOnly || isWide) &&
                    (!p.ultraWideOnly || isUltraWide))
                  Positioned(
                    left: (p.x * w) - (p.size * scale / 2),
                    top: (p.y * h) - (p.size * scale / 2),
                    child: Transform.rotate(
                      angle: p.rotation,
                      child: Container(
                        width: p.size * scale,
                        height: p.size * scale,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: fillColor,
                          border: Border.all(color: ringColor, width: 1.0),
                        ),
                        padding: EdgeInsets.all(p.size * scale * 0.22),
                        child: CustomPaint(
                          painter: _FoodLineArtPainter(
                            type: p.type,
                            color: strokeColor,
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _SubtleCornerArcsPainter extends CustomPainter {
  final Color color;

  const _SubtleCornerArcsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    canvas.drawCircle(
      Offset(-size.width * 0.08, -size.height * 0.04),
      size.shortestSide * 0.42,
      paint,
    );
    canvas.drawCircle(
      Offset(size.width * 1.08, size.height * 1.04),
      size.shortestSide * 0.46,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SubtleCornerArcsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _FoodLineArtPainter extends CustomPainter {
  final _FoodEmblemType type;
  final Color color;

  const _FoodLineArtPainter({
    required this.type,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = (size.shortestSide * 0.068).clamp(1.3, 2.2);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color.withValues(alpha: color.a * 0.65)
      ..style = PaintingStyle.fill;

    switch (type) {
      case _FoodEmblemType.burger:
        _drawBurger(canvas, size, stroke, fill);
      case _FoodEmblemType.pizza:
        _drawPizza(canvas, size, stroke, fill);
      case _FoodEmblemType.sandwich:
        _drawSandwich(canvas, size, stroke, fill);
      case _FoodEmblemType.juice:
        _drawJuice(canvas, size, stroke, fill);
      case _FoodEmblemType.shake:
        _drawShake(canvas, size, stroke, fill);
    }
  }

  void _drawBurger(Canvas canvas, Size s, Paint stroke, Paint fill) {
    final w = s.width;
    final h = s.height;

    // Top dome bun
    final topBun = Path()
      ..moveTo(w * 0.14, h * 0.44)
      ..quadraticBezierTo(w * 0.16, h * 0.14, w * 0.50, h * 0.14)
      ..quadraticBezierTo(w * 0.84, h * 0.14, w * 0.86, h * 0.44)
      ..close();
    canvas.drawPath(topBun, stroke);

    // Sesame seeds
    final seedR = w * 0.025;
    canvas.drawCircle(Offset(w * 0.36, h * 0.28), seedR, fill);
    canvas.drawCircle(Offset(w * 0.50, h * 0.23), seedR, fill);
    canvas.drawCircle(Offset(w * 0.64, h * 0.28), seedR, fill);

    // Wavy lettuce
    final lettuce = Path()
      ..moveTo(w * 0.12, h * 0.53)
      ..quadraticBezierTo(w * 0.23, h * 0.47, w * 0.34, h * 0.53)
      ..quadraticBezierTo(w * 0.45, h * 0.59, w * 0.56, h * 0.53)
      ..quadraticBezierTo(w * 0.67, h * 0.47, w * 0.78, h * 0.53)
      ..quadraticBezierTo(w * 0.84, h * 0.56, w * 0.88, h * 0.53);
    canvas.drawPath(lettuce, stroke);

    // Patty
    final patty = RRect.fromRectAndRadius(
      Rect.fromLTRB(w * 0.14, h * 0.61, w * 0.86, h * 0.71),
      Radius.circular(h * 0.05),
    );
    canvas.drawRRect(patty, stroke);

    // Bottom bun
    final bottomBun = Path()
      ..moveTo(w * 0.16, h * 0.77)
      ..lineTo(w * 0.84, h * 0.77)
      ..quadraticBezierTo(w * 0.84, h * 0.88, w * 0.72, h * 0.88)
      ..lineTo(w * 0.28, h * 0.88)
      ..quadraticBezierTo(w * 0.16, h * 0.88, w * 0.16, h * 0.77);
    canvas.drawPath(bottomBun, stroke);
  }

  void _drawPizza(Canvas canvas, Size s, Paint stroke, Paint fill) {
    final w = s.width;
    final h = s.height;

    // Pizza slice triangle with curved crust
    final slice = Path()
      ..moveTo(w * 0.50, h * 0.90)
      ..lineTo(w * 0.15, h * 0.26)
      ..quadraticBezierTo(w * 0.50, h * 0.10, w * 0.85, h * 0.26)
      ..close();
    canvas.drawPath(slice, stroke);

    // Inner crust arc
    final crust = Path()
      ..moveTo(w * 0.21, h * 0.36)
      ..quadraticBezierTo(w * 0.50, h * 0.22, w * 0.79, h * 0.36);
    canvas.drawPath(crust, stroke);

    // Subtle pepperoni circles
    canvas.drawCircle(Offset(w * 0.39, h * 0.45), w * 0.055, stroke);
    canvas.drawCircle(Offset(w * 0.60, h * 0.49), w * 0.05, stroke);
    canvas.drawCircle(Offset(w * 0.50, h * 0.67), w * 0.045, fill);
  }

  void _drawSandwich(Canvas canvas, Size s, Paint stroke, Paint fill) {
    final w = s.width;
    final h = s.height;

    // Outer club sandwich triangle
    final outer = Path()
      ..moveTo(w * 0.12, h * 0.78)
      ..lineTo(w * 0.50, h * 0.22)
      ..lineTo(w * 0.88, h * 0.78)
      ..close();
    canvas.drawPath(outer, stroke);

    // Bread layer divider
    canvas.drawLine(
      Offset(w * 0.21, h * 0.65),
      Offset(w * 0.79, h * 0.65),
      stroke,
    );

    // Lettuce wave inside
    final wave = Path()
      ..moveTo(w * 0.28, h * 0.56)
      ..quadraticBezierTo(w * 0.38, h * 0.50, w * 0.48, h * 0.56)
      ..quadraticBezierTo(w * 0.58, h * 0.62, w * 0.70, h * 0.55);
    canvas.drawPath(wave, stroke);

    // Cocktail pick + olive on top
    canvas.drawLine(
      Offset(w * 0.50, h * 0.22),
      Offset(w * 0.50, h * 0.13),
      stroke,
    );
    canvas.drawCircle(Offset(w * 0.50, h * 0.11), w * 0.038, fill);
  }

  void _drawJuice(Canvas canvas, Size s, Paint stroke, Paint fill) {
    final w = s.width;
    final h = s.height;

    // Tapered juice glass
    final glass = Path()
      ..moveTo(w * 0.25, h * 0.32)
      ..lineTo(w * 0.33, h * 0.88)
      ..lineTo(w * 0.67, h * 0.88)
      ..lineTo(w * 0.75, h * 0.32)
      ..close();
    canvas.drawPath(glass, stroke);

    // Liquid level line
    canvas.drawLine(
      Offset(w * 0.275, h * 0.47),
      Offset(w * 0.725, h * 0.47),
      stroke,
    );

    // Diagonal straw
    final straw = Path()
      ..moveTo(w * 0.53, h * 0.47)
      ..lineTo(w * 0.63, h * 0.14)
      ..lineTo(w * 0.73, h * 0.11);
    canvas.drawPath(straw, stroke);

    // Citrus slice on left rim
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w * 0.26, h * 0.30), radius: w * 0.13),
      math.pi * 0.75,
      math.pi * 1.15,
      false,
      stroke,
    );

    // Minimal ice cube dots
    canvas.drawCircle(Offset(w * 0.44, h * 0.64), w * 0.038, fill);
    canvas.drawCircle(Offset(w * 0.57, h * 0.73), w * 0.032, fill);
  }

  void _drawShake(Canvas canvas, Size s, Paint stroke, Paint fill) {
    final w = s.width;
    final h = s.height;

    // Flared milkshake glass
    final cup = Path()
      ..moveTo(w * 0.28, h * 0.42)
      ..lineTo(w * 0.36, h * 0.78)
      ..lineTo(w * 0.64, h * 0.78)
      ..lineTo(w * 0.72, h * 0.42);
    canvas.drawPath(cup, stroke);

    // Glass rim
    canvas.drawLine(
      Offset(w * 0.24, h * 0.42),
      Offset(w * 0.76, h * 0.42),
      stroke,
    );

    // Pedestal base
    canvas.drawLine(
      Offset(w * 0.50, h * 0.78),
      Offset(w * 0.50, h * 0.88),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.34, h * 0.88),
      Offset(w * 0.66, h * 0.88),
      stroke,
    );

    // Whipped cream dome swirl
    final cream = Path()
      ..moveTo(w * 0.29, h * 0.42)
      ..quadraticBezierTo(w * 0.27, h * 0.27, w * 0.42, h * 0.26)
      ..quadraticBezierTo(w * 0.50, h * 0.16, w * 0.58, h * 0.26)
      ..quadraticBezierTo(w * 0.73, h * 0.27, w * 0.71, h * 0.42);
    canvas.drawPath(cream, stroke);

    // Cherry on top + straw
    canvas.drawCircle(Offset(w * 0.47, h * 0.18), w * 0.04, fill);
    final straw = Path()
      ..moveTo(w * 0.58, h * 0.26)
      ..lineTo(w * 0.67, h * 0.10);
    canvas.drawPath(straw, stroke);
  }

  @override
  bool shouldRepaint(covariant _FoodLineArtPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
