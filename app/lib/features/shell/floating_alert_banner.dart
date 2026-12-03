import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../../l10n/l10n.dart';

/// Floating matte capsule alert banner with entrance slide/fade and swipe-to-dismiss.
class FloatingAlertBanner extends StatefulWidget {
  const FloatingAlertBanner({
    super.key,
    required this.alert,
    required this.spaceName,
    required this.onTap,
    required this.onDismiss,
  });

  final FfiAlertEvent alert;
  final String spaceName;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  State<FloatingAlertBanner> createState() => _FloatingAlertBannerState();
}

class _FloatingAlertBannerState extends State<FloatingAlertBanner> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isBlocked = widget.alert.kind == FfiAlertKind.blocked;
    final tailColor = isBlocked ? tokens.signalNeedsYou : tokens.signalDone;
    final tailText = isBlocked
        ? context.l10n.statusNeedsYou.toLowerCase()
        : context.l10n.statusDone.toLowerCase();
    final duration = AnywhereMotion.resolve(context, AnywhereMotion.banner);

    return AnimatedSlide(
      duration: duration,
      curve: AnywhereMotion.enterCurve,
      offset: _visible || duration == Duration.zero
          ? Offset.zero
          : const Offset(0, -0.35),
      child: AnimatedOpacity(
        duration: duration,
        opacity: _visible || duration == Duration.zero ? 1.0 : 0.0,
        child: Dismissible(
          key: ValueKey<String>(
            'alert-${widget.alert.qualifiedTerminal}-${widget.alert.timestampMs}',
          ),
          onDismissed: (_) => widget.onDismiss(),
          child: HerdrMattePill(
            borderRadius: BorderRadius.circular(14),
            backgroundColor: tokens.bgSurfaceRaised,
            elevated: true,
            padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                key: const Key('floating-alert-banner'),
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Row(
                    children: <Widget>[
                      StatusGlyph(
                        bucket: isBlocked
                            ? FfiInboxBucket.needsYou
                            : FfiInboxBucket.done,
                        size: 16,
                        unread: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              widget.alert.title,
                              style: AnywhereTypography.cardPrimary(
                                tokens,
                              ).copyWith(fontSize: 14),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text.rich(
                              TextSpan(
                                children: <InlineSpan>[
                                  TextSpan(text: '${widget.spaceName} · '),
                                  TextSpan(
                                    text: tailText,
                                    style: TextStyle(color: tailColor),
                                  ),
                                ],
                              ),
                              style: AnywhereTypography.microMeta(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.x,
                        tooltip: context.l10n.alertDismiss,
                        onPressed: widget.onDismiss,
                        iconSize: 15,
                        iconColor: tokens.fgMuted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
