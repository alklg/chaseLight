import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/supabase_service.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../theme/chase_style.dart';
import '../utils/error_text.dart';
import '../widgets/solar_icon.dart';

/// 登录 / 注册。
///
/// 视觉语言对齐官网：手绘星轨 + kicker + 衬线大标题 + 细边框输入框。
/// 顶部装饰在登录/注册之间平滑插值；配色跟随 App 主题（浅色纸张 / 暗色纸张）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.forced = false, this.onSuccess});

  final bool forced;
  final VoidCallback? onSuccess;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  /// 0 = 登录，1 = 注册。装饰图形跟着这个值插值。
  late final _deco = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _pwdFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool _signUp = false;
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _deco.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _pwdFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final t = L.of(context)!;
    final email = _email.text.trim();
    final pwd = _password.text;

    // 比「包含 @」严得多：挡掉 a@b、@@@ 这类
    final emailRe = RegExp(r'^[\w.+\-]+@[\w\-]+\.[\w.]{2,}$');
    if (!emailRe.hasMatch(email)) {
      setState(() => _error = t.errEmail);
      return;
    }
    if (pwd.length < 6) {
      setState(() => _error = t.errPasswordShort);
      return;
    }
    if (_signUp && pwd != _confirm.text) {
      setState(() => _error = t.errPasswordMismatch);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    HapticFeedback.lightImpact();

    try {
      if (_signUp) {
        final loggedIn = await SupabaseService.signUp(email, pwd);
        if (!loggedIn) {
          // 邮箱验证开着：账号建好了但没 session，得先去点确认链接
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = t.errNeedVerify;
          });
          return;
        }
      } else {
        await SupabaseService.signIn(email, pwd);
      }
      if (!mounted) return;
      if (widget.forced) {
        widget.onSuccess?.call();
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = authErrText(e, L.of(context)!);
      });
    }
  }

  /// 忘记密码：拿邮箱发一封重置链接，点开走深链回到 App
  Future<void> _forgotPassword() async {
    final t = L.of(context)!;
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _ResetEmailDialog(initial: _email.text.trim()),
    );
    if (email == null || email.isEmpty) return;
    try {
      await SupabaseService.sendResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.resetSent)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrText(e, L.of(context)!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final decoHeight = (screenHeight * 0.26).clamp(160.0, 220.0);

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      behavior: HitTestBehavior.translucent,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 非强制入口时保留极简返回按钮，强制登录时仅留顶部呼吸空间
                if (!widget.forced)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: IconButton(
                      onPressed: () => Navigator.maybePop(context),
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 8),

                // 官网 hero 的手绘星轨。注册态把四芒星放大一点、弧线轻轻转一下。
                SizedBox(
                  height: decoHeight,
                  width: double.infinity,
                  child: AnimatedBuilder(
                    animation: _deco,
                    builder: (context, _) {
                      final v = Curves.easeInOutCubic.transform(_deco.value);
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Opacity(opacity: 0.95 - v * 0.15, child: const ChaseOrbit()),
                          Transform.rotate(
                            angle: v * 0.32,
                            child: Transform.scale(
                              scale: 1 + v * 0.22,
                              child: ChaseStar(size: 34 + v * 8),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 14),

                      // 左对齐衬线大标题 + 丝滑切换动画
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 240),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.14),
                              end: Offset.zero,
                            ).animate(anim),
                            child: child,
                          ),
                        ),
                        layoutBuilder: (currentChild, previousChildren) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        ),
                        child: ChaseTitle(
                          _signUp ? t.loginCreate : t.loginWelcome,
                          key: ValueKey(_signUp),
                        ),
                      ),

                      const SizedBox(height: 10),

                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        layoutBuilder: (currentChild, previousChildren) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            ...previousChildren,
                            ?currentChild,
                          ],
                        ),
                        child: Text(
                          _signUp ? t.signupSub : t.loginSub,
                          key: ValueKey(_signUp),
                          style: ChaseStyle.bodyText(AppColors.textSecondary),
                        ),
                      ),

                      const SizedBox(height: 32),

                      // 表单：两行圆角描边输入框
                      ChaseField(
                        controller: _email,
                        hint: t.hintEmail,
                        iconName: 'mail',
                        keyboard: TextInputType.emailAddress,
                        onNext: () => _pwdFocus.requestFocus(),
                      ),
                      const SizedBox(height: 12),
                      ChaseField(
                        controller: _password,
                        hint: t.hintPassword,
                        iconName: 'lock',
                        obscure: _obscure,
                        focusNode: _pwdFocus,
                        submit: true,
                        onNext: _submit,
                        trailing: GestureDetector(
                          onTap: () => setState(() => _obscure = !_obscure),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              left: 10,
                              top: 10,
                              bottom: 10,
                              right: 14,
                            ),
                            child: SolarIcon(
                              _obscure ? 'eye_closed' : 'eye',
                              size: 18,
                              color: _obscure
                                  ? AppColors.textTertiary
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ),

                      if (!_signUp)
                        Align(
                          alignment: Alignment.centerRight,
                          child: GestureDetector(
                            onTap: _forgotPassword,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: 10,
                                bottom: 2,
                              ),
                              child: Text(
                                t.forgotPassword,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),

                      // 注册时才出现的确认框
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: !_signUp
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: ChaseField(
                                  controller: _confirm,
                                  hint: t.hintConfirm,
                                  iconName: 'lock',
                                  obscure: _obscure,
                                  focusNode: _confirmFocus,
                                  submit: true,
                                  onNext: _submit,
                                ),
                              ),
                      ),

                      // 错误提示：表单与按钮之间平滑展开
                      AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topLeft,
                        child: _error == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      size: 15,
                                      color: AppColors.danger,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        _error!,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          height: 1.4,
                                          color: AppColors.danger,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),

                      const SizedBox(height: 28),

                      ChaseButton(
                        label: _signUp ? t.signup : t.login,
                        onPressed: _submit,
                        busy: _busy,
                      ),

                      const SizedBox(height: 20),

                      // 底部切换登录 / 注册
                      Center(
                        child: GestureDetector(
                          onTap: _busy
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _signUp = !_signUp;
                                    _error = null;
                                    _confirm.clear();
                                  });
                                  _signUp ? _deco.forward() : _deco.reverse();
                                },
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text.rich(
                              TextSpan(
                                style: const TextStyle(fontSize: 13),
                                children: [
                                  TextSpan(
                                    text: _signUp ? t.haveAccount : t.noAccount,
                                    style: TextStyle(
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: _signUp
                                        ? ' ${t.toLogin}'
                                        : ' ${t.toSignup}',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
      ),
    );
  }
}

/// 忘记密码的邮箱弹窗。控制器跟着弹窗一起释放，
/// 在 await showDialog 之后手动 dispose 会撞上关闭动画里的断言。
class _ResetEmailDialog extends StatefulWidget {
  const _ResetEmailDialog({required this.initial});

  final String initial;

  @override
  State<_ResetEmailDialog> createState() => _ResetEmailDialogState();
}

class _ResetEmailDialogState extends State<_ResetEmailDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context)!;
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(t.resetTitle, style: ChaseStyle.titleText(AppColors.textPrimary).copyWith(fontSize: 22)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.resetHint,
            style: ChaseStyle.bodyText(AppColors.textSecondary).copyWith(fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          ChaseField(
            controller: _controller,
            hint: t.hintEmail,
            iconName: 'mail',
            keyboard: TextInputType.emailAddress,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(t.send),
        ),
      ],
    );
  }
}
