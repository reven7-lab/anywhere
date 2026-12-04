import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../machines/auth_prompt_dialog.dart';
import '../machines/host_key_prompt_dialog.dart';

/// Shows pending host-key and sign-in prompts above every route, so a
/// connection started from any screen can be answered where the user is.
class ConnectionPrompts extends StatelessWidget {
  const ConnectionPrompts({
    super.key,
    required this.controller,
    required this.child,
  });

  final AnywhereController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        child,
        Positioned.fill(
          // Its own Overlay, so text fields in the prompts get selection
          // handles even though they sit above the Navigator.
          child: Overlay(
            initialEntries: <OverlayEntry>[
              OverlayEntry(builder: (context) => _PromptLayer(controller)),
            ],
          ),
        ),
      ],
    );
  }
}

class _PromptLayer extends StatelessWidget {
  const _PromptLayer(this.controller);

  final AnywhereController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        controller.hostKeyPromptListenable,
        controller.authPromptListenable,
      ]),
      builder: (context, _) {
        final hostKeyPrompt = controller.hostKeyPromptListenable.value;
        if (hostKeyPrompt != null) {
          return _PromptScrim(
            child: HostKeyPromptDialog(
              key: ValueKey<String>(hostKeyPrompt.requestId),
              controller: controller,
              prompt: hostKeyPrompt,
              popOnResolve: false,
            ),
          );
        }
        final authPrompt = controller.authPromptListenable.value;
        if (authPrompt != null) {
          return _PromptScrim(
            child: AuthPromptDialog(
              key: ValueKey<String>(authPrompt.requestId),
              controller: controller,
              prompt: authPrompt,
              popOnResolve: false,
            ),
          );
        }
        return const IgnorePointer(child: SizedBox.shrink());
      },
    );
  }
}

class _PromptScrim extends StatelessWidget {
  const _PromptScrim({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ColoredBox(
        color: tokens.bgCanvas.withValues(alpha: 0.72),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
