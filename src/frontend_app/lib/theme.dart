import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'format.dart';
import 'models.dart';

class AppColors {
  static const paper = Color(0xFF070B14);
  static const paperDim = Color(0xFF121A2C);
  static const bgGlow = Color(0xFF16213B);
  static const ink = Color(0xFFEDEFF5);
  static const inkFade = Color(0xFF8C96B3);
  static const hairline = Color(0xFF232C44);

  /// Status colors. Keep them for meaning: good, nearly at the limit, over.
  static const moss = Color(0xFF4FD1A5);
  static const gold = Color(0xFFF2C14E);
  static const rust = Color(0xFFFF6B5B);

  /// Decoration only (avatars and icons), never status.
  static const sky = Color(0xFF6CA8FF);
  static const violet = Color(0xFFA48BFA);
  static const pink = Color(0xFFF27EB8);
  static const teal = Color(0xFF5ED3E0);

  static const avatarColors = [sky, violet, moss, pink, teal];
}

/// One spacing scale for the whole app. Stick to these instead of one-off numbers.
class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Left and right edge of every page, card, and header.
  static const double page = 16;
}

/// The widest the content gets. On a desktop browser everything sits in a centered column.
const double maxContentWidth = 680;

const _fontFamily = 'Inter';

Color spendColor(double spent, double limit) {
  if (limit <= 0) return AppColors.moss;
  if (spent > limit) return AppColors.rust;
  if (spent >= limit * 0.9) return AppColors.gold;
  return AppColors.moss;
}

ThemeData buildTheme() {
  final radius12 = BorderRadius.circular(12);
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: _fontFamily,
    scaffoldBackgroundColor: AppColors.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.moss,
      brightness: Brightness.dark,
      primary: AppColors.moss,
      surface: AppColors.paperDim,
      error: AppColors.rust,
    ),
    dividerColor: AppColors.hairline,
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink, fontFamily: _fontFamily)
        .copyWith(
          headlineSmall: const TextStyle(
            fontFamily: _fontFamily,
            fontWeight: FontWeight.w700,
            fontSize: 26,
            letterSpacing: -0.6,
            color: AppColors.ink,
          ),
          titleLarge: const TextStyle(
            fontFamily: _fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 19,
            letterSpacing: -0.3,
            color: AppColors.ink,
          ),
          titleMedium: const TextStyle(
            fontFamily: _fontFamily,
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: -0.1,
            color: AppColors.ink,
          ),
          bodyMedium: const TextStyle(fontFamily: _fontFamily, fontSize: 14, height: 1.4, color: AppColors.inkFade),
          labelSmall: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
            color: AppColors.inkFade,
          ),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: _fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: AppColors.ink,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.paperDim,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
      ),
      titleTextStyle: const TextStyle(
        fontFamily: _fontFamily,
        fontSize: 19,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: AppColors.ink,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.04),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: const TextStyle(color: AppColors.inkFade),
      floatingLabelStyle: const TextStyle(color: AppColors.moss),
      hintStyle: TextStyle(color: AppColors.inkFade.withValues(alpha: 0.6)),
      border: OutlineInputBorder(borderRadius: radius12, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius12,
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius12,
        borderSide: const BorderSide(color: AppColors.moss, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius12,
        borderSide: const BorderSide(color: AppColors.rust),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.moss,
        foregroundColor: AppColors.paper,
        minimumSize: const Size(64, 44),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: radius12),
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.moss,
        shape: RoundedRectangleBorder(borderRadius: radius12),
        textStyle: const TextStyle(fontFamily: _fontFamily, fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white.withValues(alpha: 0.05),
      selectedColor: AppColors.moss.withValues(alpha: 0.18),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(fontFamily: _fontFamily, fontSize: 13, color: AppColors.ink),
      showCheckmark: false,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.paperDim,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      textStyle: const TextStyle(fontFamily: _fontFamily, fontSize: 14, color: AppColors.ink),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.paperDim,
      contentTextStyle: const TextStyle(fontFamily: _fontFamily, color: AppColors.ink),
      shape: RoundedRectangleBorder(borderRadius: radius12),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.moss),
    dividerTheme: const DividerThemeData(color: AppColors.hairline, thickness: 1, space: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.paper,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.moss.withValues(alpha: 0.16),
      indicatorShape: const StadiumBorder(),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? AppColors.moss : AppColors.inkFade, size: 22);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: _fontFamily,
          fontSize: 12,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? AppColors.ink : AppColors.inkFade,
        );
      }),
    ),
  );
}

/// Money and other numbers. Tabular figures keep columns of amounts lined up.
TextStyle ledgerNumber({
  double size = 15,
  FontWeight weight = FontWeight.w600,
  Color color = AppColors.ink,
}) {
  return TextStyle(
    fontFamily: _fontFamily,
    fontFeatures: const [FontFeature.tabularFigures()],
    fontSize: size,
    fontWeight: weight,
    letterSpacing: size >= 24 ? -1.0 : -0.2,
    height: size >= 24 ? 1.1 : null,
    color: color,
  );
}

// ---------------------------------------------------------------------------
// Background and page frame
// ---------------------------------------------------------------------------

class _Starfield extends StatelessWidget {
  const _Starfield();

  static final math.Random _rand = math.Random(7);
  static final List<Offset> _positions = List.generate(90, (_) => Offset(_rand.nextDouble(), _rand.nextDouble()));
  static final List<double> _radii = List.generate(90, (_) => _rand.nextDouble() * 1.3 + 0.4);
  static final List<double> _opacities = List.generate(90, (_) => _rand.nextDouble() * 0.5 + 0.15);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _StarfieldPainter(_positions, _radii, _opacities),
      size: Size.infinite,
    );
  }
}

class _StarfieldPainter extends CustomPainter {
  final List<Offset> positions;
  final List<double> radii;
  final List<double> opacities;

  _StarfieldPainter(this.positions, this.radii, this.opacities);

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < positions.length; i++) {
      final paint = Paint()..color = Colors.white.withValues(alpha: opacities[i]);
      canvas.drawCircle(
        Offset(positions[i].dx * size.width, positions[i].dy * size.height),
        radii[i],
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StarfieldPainter oldDelegate) => false;
}

/// The space background behind every screen. Also keeps the content in a centered
/// column no wider than [maxWidth], so it doesn't stretch across a desktop monitor.
class SpaceBackground extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const SpaceBackground({super.key, required this.child, this.maxWidth = maxContentWidth});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.7, -0.9),
                radius: 1.3,
                colors: [AppColors.bgGlow, AppColors.paper],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: IgnorePointer(child: _Starfield())),
        Positioned.fill(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

/// Big title at the top of a tab, with an optional line under it and buttons on the right.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page + 4, Space.xl, Space.page, Space.s),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: const TextStyle(color: AppColors.inkFade, fontSize: 13)),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// A round button with a soft tinted background, for "add" and other header actions.
class CircleAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color color;

  const CircleAction({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.color = AppColors.moss,
  });

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: color.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, size: 20, color: color),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? trailing;
  final VoidCallback? onAdd;
  final Key? addKey;

  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.onAdd,
    this.addKey,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page + 4, Space.xl, Space.page, Space.s),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(right: Space.s),
                child: Text(trailing!, style: ledgerNumber(size: 13, color: AppColors.inkFade)),
              ),
            if (onAdd != null) CircleAction(key: addKey, icon: Icons.add, onTap: onAdd!, tooltip: 'Add'),
          ],
        ),
      ),
    );
  }
}

class Hairline extends StatelessWidget {
  final double indent;

  const Hairline({super.key, this.indent = 0});

  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, thickness: 1, indent: indent, color: Colors.white.withValues(alpha: 0.06));
  }
}

// ---------------------------------------------------------------------------
// Cards and rows
// ---------------------------------------------------------------------------

/// Translucent card. Neutral by default; pass [tint] only when the card's color means something
/// (over the limit, a goal reached).
class GlassCard extends StatelessWidget {
  final Widget child;
  final Color? tint;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  const GlassCard({
    super.key,
    required this.child,
    this.tint,
    this.onTap,
    this.margin = const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.xs),
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    final tint = this.tint;
    final fill = tint == null ? Colors.white.withValues(alpha: 0.045) : tint.withValues(alpha: 0.08);
    final border = tint == null ? Colors.white.withValues(alpha: 0.08) : tint.withValues(alpha: 0.28);
    return Padding(
      padding: margin,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, child: child),
      ),
    );
  }
}

/// One card holding a list of rows with thin lines between them, instead of a card per row.
class GroupCard extends StatelessWidget {
  final List<Widget> children;
  final Color? tint;

  /// Where the lines between rows start, so they line up with the text and not the icons.
  final double dividerIndent;

  const GroupCard({super.key, required this.children, this.tint, this.dividerIndent = 68});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Hairline(indent: dividerIndent));
      rows.add(children[i]);
    }
    return GlassCard(
      tint: tint,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }
}

/// A list row: icon on the left, title and detail in the middle, amount on the right.
class ListRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final Widget? below;
  final VoidCallback? onTap;

  const ListRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.below,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: Space.m)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.ink),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: subtitleColor ?? AppColors.inkFade),
                  ),
                ],
                if (below != null) ...[const SizedBox(height: Space.s), below!],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: Space.m), trailing!],
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(onTap: onTap, child: content);
  }
}

/// An amount on the right of a row, with an optional small line under it.
class AmountText extends StatelessWidget {
  final String amount;
  final String? detail;
  final Color color;

  const AmountText(this.amount, {super.key, this.detail, this.color = AppColors.ink});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(amount, style: ledgerNumber(size: 15, color: color)),
        if (detail != null) ...[
          const SizedBox(height: 2),
          Text(detail!, style: ledgerNumber(size: 12, weight: FontWeight.w500, color: AppColors.inkFade)),
        ],
      ],
    );
  }
}

/// Rounded square with an icon, for the left side of a row.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const IconBadge({super.key, required this.icon, required this.color, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// Rounded square with a letter or initials, for stores and people.
class LetterBadge extends StatelessWidget {
  final String name;
  final double size;
  final bool circle;

  const LetterBadge({super.key, required this.name, this.size = 40, this.circle = false});

  @override
  Widget build(BuildContext context) {
    final color = colorFor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: circle ? null : BorderRadius.circular(size * 0.3),
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
      ),
      child: Text(
        initials(name),
        style: TextStyle(fontSize: size * 0.38, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

/// Overlapping circles with people's initials, like the avatars on a shared doc.
class AvatarStack extends StatelessWidget {
  final List<String> names;
  final double size;
  final int maxShown;

  const AvatarStack({super.key, required this.names, this.size = 26, this.maxShown = 4});

  @override
  Widget build(BuildContext context) {
    final shown = names.length > maxShown ? names.sublist(0, maxShown) : names;
    final extra = names.length - shown.length;
    final step = size * 0.7;
    final count = shown.length + (extra > 0 ? 1 : 0);
    if (count == 0) return const SizedBox.shrink();
    return SizedBox(
      height: size,
      width: step * (count - 1) + size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: _ringed(LetterBadge(name: shown[i], size: size - 4, circle: true)),
            ),
          if (extra > 0)
            Positioned(
              left: step * shown.length,
              child: _ringed(
                Container(
                  width: size - 4,
                  height: size - 4,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.hairline, shape: BoxShape.circle),
                  child: Text('+$extra', style: TextStyle(fontSize: size * 0.34, color: AppColors.ink)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A dark ring around each circle so overlapping ones stay readable.
  Widget _ringed(Widget child) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.paperDim),
      child: child,
    );
  }
}

/// "JS" for "Josh Spencer", "W" for "Wal-Mart".
String initials(String name) {
  final words = <String>[];
  for (final word in name.trim().split(RegExp(r'\s+'))) {
    if (word.isNotEmpty) words.add(word);
  }
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return (words.first.substring(0, 1) + words.last.substring(0, 1)).toUpperCase();
}

/// The same name always gets the same color.
Color colorFor(String name) {
  var hash = 0;
  for (final unit in name.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return AppColors.avatarColors[hash % AppColors.avatarColors.length];
}

/// A guess at an icon from the category's name. Falls back to a generic icon.
IconData categoryIcon(String name, CategoryKind kind) {
  final lower = name.toLowerCase();
  for (final entry in _categoryIconRules) {
    if (entry.pattern.hasMatch(lower)) return entry.icon;
  }
  switch (kind) {
    case CategoryKind.goal:
      return Icons.savings_outlined;
    case CategoryKind.temporary:
      return Icons.event_outlined;
    case CategoryKind.recurring:
      return Icons.category_outlined;
  }
}

class _IconRule {
  final RegExp pattern;
  final IconData icon;

  _IconRule(String pattern, this.icon) : pattern = RegExp(pattern);
}

final _categoryIconRules = [
  _IconRule(r'grocer|supermarket', Icons.shopping_cart_outlined),
  _IconRule(r'coffee|cafe', Icons.local_cafe_outlined),
  _IconRule(r'food|dining|restaurant|eat|takeout|lunch|dinner', Icons.restaurant_outlined),
  _IconRule(r'rent|mortgage|house|home|hoa', Icons.home_outlined),
  _IconRule(r'gas\b|fuel', Icons.local_gas_station_outlined),
  _IconRule(r'\bcars?\b|auto|vehicle|truck', Icons.directions_car_outlined),
  _IconRule(r'electric|utilit|power', Icons.bolt_outlined),
  _IconRule(r'water', Icons.water_drop_outlined),
  _IconRule(r'internet|wifi', Icons.wifi),
  _IconRule(r'phone|mobile|cell', Icons.smartphone_outlined),
  _IconRule(r'insur', Icons.shield_outlined),
  _IconRule(r'health|medic|doctor|pharm|dental', Icons.medical_services_outlined),
  _IconRule(r'gym|fitness', Icons.fitness_center),
  _IconRule(r'\bpets?\b|\bdogs?\b|\bcats?\b|\bvet\b', Icons.pets),
  _IconRule(r'school|tuition|college|class', Icons.school_outlined),
  _IconRule(r'\bkids?\b|child|baby|daycare', Icons.child_care_outlined),
  _IconRule(r'travel|vacation|trip|flight', Icons.flight_outlined),
  _IconRule(r'gift|christmas|birthday|holiday', Icons.card_giftcard_outlined),
  _IconRule(r'cloth|apparel', Icons.checkroom_outlined),
  _IconRule(r'subscri|stream|netflix|spotify', Icons.subscriptions_outlined),
  _IconRule(r'game|gaming', Icons.sports_esports_outlined),
  _IconRule(r'entertain|fun|movie', Icons.movie_outlined),
  _IconRule(r'debt|loan|credit', Icons.credit_card_outlined),
  _IconRule(r'invest|retire|401k|\bira\b', Icons.show_chart),
  _IconRule(r'saving|emergency|fund', Icons.savings_outlined),
  _IconRule(r'church|tith|giving|donat|charity', Icons.volunteer_activism_outlined),
  _IconRule(r'hair|beauty|salon', Icons.content_cut),
  _IconRule(r'shop|amazon', Icons.shopping_bag_outlined),
];

/// The colored icon for a category row: a goal in violet, a limit in its status color, and a category
/// that is not running (upcoming or ended) dimmed.
Widget categoryBadge(BudgetCategory category, {double size = 40}) {
  final isGoal = category.kind == CategoryKind.goal;
  final Color color;
  if (!category.isActive) {
    color = AppColors.inkFade;
  } else {
    color = isGoal ? AppColors.violet : spendColor(category.current, category.target);
  }
  return IconBadge(icon: categoryIcon(category.name, category.kind), color: color, size: size);
}

/// The icon for an expense row: the store's letter when there is a store, otherwise the category's icon.
Widget expenseBadge(Expense expense, {BudgetCategory? category, double size = 40}) {
  final merchant = expense.merchant;
  if (merchant != null) return LetterBadge(name: merchant, size: size);
  if (category != null) {
    return IconBadge(icon: categoryIcon(category.name, category.kind), color: colorFor(category.name), size: size);
  }
  return IconBadge(icon: Icons.receipt_long_outlined, color: AppColors.sky, size: size);
}

// ---------------------------------------------------------------------------
// Progress
// ---------------------------------------------------------------------------

class FillBar extends StatelessWidget {
  final double fraction;
  final Color color;
  final double height;

  const FillBar({super.key, required this.fraction, required this.color, this.height = 6});

  @override
  Widget build(BuildContext context) {
    final clamped = fraction.clamp(0.0, 1.0).toDouble();
    final radius = BorderRadius.circular(height);
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        width: double.infinity, // the track always spans the full width, the fill covers part of it
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: Colors.white.withValues(alpha: 0.07))),
            FractionallySizedBox(
              widthFactor: clamped,
              heightFactor: 1,
              child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: radius)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A circle that fills up clockwise from the top. [child] sits in the middle.
class ProgressRing extends StatelessWidget {
  final double fraction;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  const ProgressRing({
    super.key,
    required this.fraction,
    required this.color,
    this.size = 96,
    this.stroke = 9,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(fraction.clamp(0.0, 1.0).toDouble(), color, stroke),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final double stroke;

  _RingPainter(this.fraction, this.color, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final track = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (fraction <= 0) return;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * fraction, false, fill);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.fraction != fraction || oldDelegate.color != color || oldDelegate.stroke != stroke;
  }
}

// ---------------------------------------------------------------------------
// Small pieces
// ---------------------------------------------------------------------------

class RoleBadge extends StatelessWidget {
  final BudgetRole role;

  const RoleBadge({super.key, required this.role});

  Color get _color {
    switch (role) {
      case BudgetRole.owner:
        return AppColors.moss;
      case BudgetRole.editor:
        return AppColors.sky;
      case BudgetRole.viewer:
        return AppColors.inkFade;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        role.label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _color),
      ),
    );
  }
}

class RowAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final String? tooltip;

  const RowAction({super.key, required this.icon, required this.onTap, this.color, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 18, color: color ?? AppColors.inkFade),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

/// A short gray note under a header or between sections.
class EmptyNote extends StatelessWidget {
  final String text;

  const EmptyNote(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page + 4, Space.xs, Space.page + 4, 0),
      child: Text(text, style: const TextStyle(color: AppColors.inkFade, fontSize: 13.5, height: 1.45)),
    );
  }
}

/// A friendly "nothing here yet" card with an icon, a line of text, and an optional button.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.l),
        child: Column(
          children: [
            IconBadge(icon: icon, color: AppColors.inkFade, size: 44),
            const SizedBox(height: Space.m),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.inkFade, fontSize: 13.5, height: 1.45),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Space.s),
              TextButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add, size: 18),
                label: Text(actionLabel!),
              ),
            ] else
              const SizedBox(height: Space.s),
          ],
        ),
      ),
    );
  }
}

/// Small gray helper text in forms.
class HelperText extends StatelessWidget {
  final String text;
  final Color color;

  const HelperText(this.text, {super.key, this.color = AppColors.inkFade});

  @override
  Widget build(BuildContext context) {
    return Text(text, style: TextStyle(fontSize: 12, height: 1.4, color: color));
  }
}

/// A date that looks like the other form fields and opens a picker when tapped.
class DateField extends StatelessWidget {
  final String label;
  final DateTime date;
  final VoidCallback onTap;

  const DateField({super.key, required this.label, required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.inkFade),
        ),
        child: Text('${dateShort(date)}, ${date.year}', style: const TextStyle(color: AppColors.ink)),
      ),
    );
  }
}

/// A small label above a hero number, like "LEFT THIS MONTH".
class Overline extends StatelessWidget {
  final String text;

  const Overline(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(), style: Theme.of(context).textTheme.labelSmall);
  }
}

/// One of the small numbers under a hero card: a label, a value, and a gray detail line.
/// Sized to share a Row with others.
class StatBlock extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final Color color;

  const StatBlock({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
    this.color = AppColors.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Overline(label),
          const SizedBox(height: Space.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: ledgerNumber(size: 17, color: color)),
          ),
          const SizedBox(height: 2),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: AppColors.inkFade),
          ),
        ],
      ),
    );
  }
}

/// The app's mark and name, for the sign in and setup screens.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.moss, AppColors.sky],
            ),
          ),
          child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.paper, size: 24),
        ),
        const SizedBox(width: Space.m),
        const Text(
          'Budget+',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: AppColors.ink),
        ),
      ],
    );
  }
}
