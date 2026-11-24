import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_theme.dart';

/// 官网 `website/index.html` 的排版配方在 Flutter 侧的唯一落点。
///
/// 配色不用这里定义：AppPalette 已经和官网 CSS tokens 逐值对齐（bg #F1F3F8 /
/// ink #17171C / clay #1D5AD9 / ink-2 #5E5F68 / ink-3 #9B9CA5）。
/// 这里只负责官网那套「衬线标题 + kicker + 克制按钮/输入框」的视觉语言。
///
/// 新增页面要贴官网风格时，复用这里的组件，不要另写字面量。
class ChaseStyle {
  ChaseStyle._();

  /// 官网 --serif: Newsreader / Noto Serif SC。
  /// Georgia 负责西文，中文按系统顺序回落到宋体；Android 上落到 Noto Serif CJK。
  static const serifFamily = 'Georgia';
  static const serifFallback = [
    'Songti SC',
    'STSong',
    'Noto Serif CJK SC',
    'Noto Serif SC',
  ];

  /// kicker：官网 11px / letter-spacing .2em / 前置 18px 短线。
  static const kickerSize = 11.0;
  static const kickerSpacing = 2.2;
  static const kickerRuleWidth = 18.0;

  /// 官网 display 标题是 clamp(32,4.2vw,50)，手机端取下限。
  static const titleSize = 32.0;
  static const titleHeight = 1.18;

  static const bodySize = 13.0;
  static const fieldHeight = 52.0;
  static const buttonHeight = 50.0;

  /// 官网 --radius: btn 10px / 卡片 11px。
  static const buttonRadius = 10.0;
  static const fieldRadius = 12.0;
  static const cardRadius = 11.0;

  static TextStyle kickerText(Color color) => TextStyle(
    fontSize: kickerSize,
    fontWeight: FontWeight.w500,
    letterSpacing: kickerSpacing,
    height: 1.4,
    color: color,
  );

  static TextStyle titleText(Color color) => TextStyle(
    fontFamily: serifFamily,
    fontFamilyFallback: serifFallback,
    fontSize: titleSize,
    fontWeight: FontWeight.w500,
    height: titleHeight,
    letterSpacing: 0,
    color: color,
  );

  static TextStyle bodyText(Color color) => TextStyle(
    fontSize: bodySize,
    height: 1.7,
    color: color,
  );
}

/// 官网 `.kicker`：一条 18px 短线 + 大字距小标。
class ChaseKicker extends StatelessWidget {
  const ChaseKicker(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textTertiary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: ChaseStyle.kickerRuleWidth,
          height: 1,
          color: c.withValues(alpha: 0.55),
        ),
        const SizedBox(width: 10),
        Text(text.toUpperCase(), style: ChaseStyle.kickerText(c)),
      ],
    );
  }
}

/// 官网 `.display` / `.stage-title` 那一档衬线大标题。
class ChaseTitle extends StatelessWidget {
  const ChaseTitle(this.text, {super.key, this.fontSize});

  final String text;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final base = ChaseStyle.titleText(AppColors.textPrimary);
    return Text(
      text,
      style: fontSize == null ? base : base.copyWith(fontSize: fontSize),
    );
  }
}

/// 官网 `.btn-solid`：浅色纸面上是墨色底白字；深色底改用主色底白字。
class ChaseButton extends StatelessWidget {
  const ChaseButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    return SizedBox(
      width: double.infinity,
      height: ChaseStyle.buttonHeight,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: dark ? AppColors.primary : AppColors.textPrimary,
          foregroundColor: dark ? Colors.white : const Color(0xFFF7F9FD),
          disabledBackgroundColor: (dark ? AppColors.primary : AppColors.textPrimary)
              .withValues(alpha: 0.45),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ChaseStyle.buttonRadius),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.6,
          ),
        ),
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: dark ? Colors.white : const Color(0xFFF7F9FD),
                ),
              )
            : Text(label),
      ),
    );
  }
}

/// 圆角描边输入框。官网没有登录表单，这里沿用它的细边框 + 克制圆角，
/// 取代原来那条下划线 —— 下划线在 macOS 宽窗口里会显得很空。
class ChaseField extends StatefulWidget {
  const ChaseField({
    super.key,
    required this.controller,
    required this.hint,
    required this.iconName,
    this.keyboard,
    this.obscure = false,
    this.submit = false,
    this.focusNode,
    this.onNext,
    this.trailing,
  });

  final TextEditingController controller;
  final String hint;
  final String iconName;
  final TextInputType? keyboard;
  final bool obscure;
  final bool submit;
  final FocusNode? focusNode;
  final VoidCallback? onNext;
  final Widget? trailing;

  @override
  State<ChaseField> createState() => _ChaseFieldState();
}

class _ChaseFieldState extends State<ChaseField> {
  FocusNode? _ownNode;
  bool _focused = false;

  FocusNode get _effectiveNode => widget.focusNode ?? (_ownNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _effectiveNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant ChaseField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownNode)?.removeListener(_handleFocus);
      _effectiveNode.addListener(_handleFocus);
      _focused = _effectiveNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _effectiveNode.removeListener(_handleFocus);
    _ownNode?.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (mounted && _focused != _effectiveNode.hasFocus) {
      setState(() => _focused = _effectiveNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark;
    final fill = dark ? AppColors.surfaceHigh : Colors.white;
    final border = _focused
        ? AppColors.primary
        : (dark
            ? Colors.white.withValues(alpha: 0.10)
            : AppColors.divider);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      height: ChaseStyle.fieldHeight,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(ChaseStyle.fieldRadius),
        border: Border.all(
          color: border,
          width: _focused ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            child: SvgPicture.asset(
              'assets/icons/${widget.iconName}.svg',
              width: 18,
              height: 18,
              colorFilter: ColorFilter.mode(
                _focused ? AppColors.primary : AppColors.textTertiary,
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _effectiveNode,
              keyboardType: widget.keyboard,
              obscureText: widget.obscure,
              textInputAction: widget.submit
                  ? TextInputAction.done
                  : TextInputAction.next,
              onSubmitted: (_) => widget.onNext?.call(),
              cursorColor: AppColors.primary,
              cursorWidth: 1.6,
              style: TextStyle(
                fontSize: 15,
                height: 1.2,
                color: AppColors.textPrimary,
                letterSpacing: widget.obscure ? 1.2 : 0.1,
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: TextStyle(
                  fontSize: 14.5,
                  color: AppColors.textTertiary,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (widget.trailing != null) widget.trailing!,
        ],
      ),
    );
  }
}

/// 官网 hero 的手绘星轨底纹。两根虚线弧 + 一颗四芒星 + 微尘，
/// 颜色按主题映射：浅色用官网的 #1D5AD9 / #8A8980，深色换成 AppColors 的对应色。
class ChaseOrbit extends StatelessWidget {
  const ChaseOrbit({super.key, this.maxWidth = 460.0});

  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width.clamp(0.0, maxWidth);
    return Center(
      child: SizedBox(
        width: width,
        child: SvgPicture.asset(
          'assets/icons/hd_orbit.svg',
          fit: BoxFit.contain,
          colorMapper: _OrbitMapper(
            primary: AppColors.primary,
            muted: AppColors.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// 只换颜色、保留 SVG 里的 opacity 层次。
class _OrbitMapper extends ColorMapper {
  const _OrbitMapper({required this.primary, required this.muted});

  final Color primary;
  final Color muted;

  @override
  Color substitute(String? id, String elementName, String attributeName, Color color) {
    if (color.toARGB32() == 0xFF1D5AD9) return primary;
    if (color.toARGB32() == 0xFF8A8980) return muted;
    return color;
  }
}

/// 官网 `.hero-badge` 里的四芒星，可跟随主题色。
class ChaseStar extends StatelessWidget {
  const ChaseStar({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/hd_star.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? AppColors.primary,
        BlendMode.srcIn,
      ),
    );
  }
}
