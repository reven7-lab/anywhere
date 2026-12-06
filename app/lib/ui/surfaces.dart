import 'package:material_ui/material_ui.dart';

import '../theme/anywhere_theme.dart';

/// Quiet grouped panel: a flat surface fill with inset hairlines between rows,
/// no border and no shadow. `urgent` adds an amber edge on the leading side.
///
/// Pass either [child] for a single-body panel or [children] (via default or
/// [HerdrGroupCard.list]) for a grouped list separated by inset hairlines.
class HerdrGroupCard extends StatelessWidget {
  const HerdrGroupCard({
    super.key,
    this.child,
    this.children,
    this.padding,
    this.dividerIndent = 16,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
    this.urgent = false,
    this.elevated = false,
  }) : assert(
         (child != null) ^ (children != null),
         'Provide exactly one of child or children',
       );

  const HerdrGroupCard.list({
    super.key,
    required List<Widget> this.children,
    this.dividerIndent = 16,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
    this.urgent = false,
    this.elevated = false,
  }) : child = null,
       padding = null;

  final Widget? child;
  final List<Widget>? children;
  final EdgeInsetsGeometry? padding;
  final double dividerIndent;
  final BorderRadius borderRadius;

  /// Draws a hairline outline, for panels that sit on a matching fill.
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final bool urgent;

  /// Floating panels (menus, docked bars) get a soft shadow.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final Widget content;
    if (children != null) {
      final items = children!;
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: dividerIndent,
                color: tokens.borderHairline,
              ),
            items[i],
          ],
        ],
      );
    } else {
      content = padding != null
          ? Padding(padding: padding!, child: child!)
          : child!;
    }

    final effectiveBorderColor =
        borderColor ?? (tokens.isLight ? tokens.borderHairline : null);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: elevated ? instrumentFloatShadow(tokens) : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: Material(
          color: backgroundColor ?? tokens.bgSurface,
          shape: effectiveBorderColor != null
              ? RoundedRectangleBorder(
                  borderRadius: borderRadius,
                  side: BorderSide(
                    color: effectiveBorderColor,
                    width: borderWidth,
                  ),
                )
              : null,
          child: urgent
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: tokens.signalNeedsYou, width: 2),
                    ),
                  ),
                  child: content,
                )
              : content,
        ),
      ),
    );
  }
}

/// Soft shadow for the few surfaces that float above content.
List<BoxShadow> instrumentFloatShadow(AnywhereTokens tokens) => <BoxShadow>[
  BoxShadow(
    color: Colors.black.withValues(alpha: tokens.isLight ? 0.08 : 0.5),
    blurRadius: 24,
    offset: const Offset(0, 8),
  ),
];

/// Rounded pill container: flat fill, hairline edge, optional float shadow.
class HerdrMattePill extends StatelessWidget {
  const HerdrMattePill({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.backgroundColor,
    this.borderColor,
    this.padding,
    this.elevated = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final body = padding != null
        ? Padding(padding: padding!, child: child)
        : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.bgSurface,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor ?? tokens.borderHairline),
        boxShadow: elevated ? instrumentFloatShadow(tokens) : null,
      ),
      child: ClipRRect(borderRadius: borderRadius, child: body),
    );
  }
}
