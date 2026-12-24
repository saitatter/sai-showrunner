import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design_system/tokens/tokens.dart';

enum ShowRunnerFeedbackSeverity { info, success, warning, error }

/// The application-level layer used for transient feedback.
///
/// Toasts are rendered in a [Stack] above the application content, so showing
/// a notification never changes the layout height or pushes the current
/// workspace down.
class ShowRunnerToastHost extends StatefulWidget {
  const ShowRunnerToastHost({super.key, required this.child});

  final Widget child;

  @override
  State<ShowRunnerToastHost> createState() => _ShowRunnerToastHostState();
}

class _ShowRunnerToastHostState extends State<ShowRunnerToastHost> {
  _ShowRunnerToast? _toast;
  Timer? _dismissTimer;
  int _toastGeneration = 0;

  void showToast(
    String message, {
    ShowRunnerFeedbackSeverity severity = ShowRunnerFeedbackSeverity.info,
    String? title,
  }) {
    _dismissTimer?.cancel();
    final generation = ++_toastGeneration;
    if (mounted) {
      setState(() {
        _toast = _ShowRunnerToast(
          message: message,
          severity: severity,
          title: title,
        );
      });
    }
    _dismissTimer = Timer(_toastDuration(severity), () {
      if (!mounted || generation != _toastGeneration) return;
      setState(() => _toast = null);
    });
  }

  void dismissToast() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    _toastGeneration++;
    if (mounted) setState(() => _toast = null);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final toast = _toast;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (toast != null)
          _ToastPosition(
            child: _ShowRunnerToastCard(toast: toast, onDismiss: dismissToast),
          ),
      ],
    );
  }
}

class _ShowRunnerToast {
  const _ShowRunnerToast({
    required this.message,
    required this.severity,
    this.title,
  });

  final String message;
  final ShowRunnerFeedbackSeverity severity;
  final String? title;
}

Duration _toastDuration(ShowRunnerFeedbackSeverity severity) =>
    switch (severity) {
      ShowRunnerFeedbackSeverity.error => const Duration(seconds: 8),
      ShowRunnerFeedbackSeverity.warning => const Duration(seconds: 6),
      _ => const Duration(seconds: 4),
    };

({Color color, IconData icon}) _toastStyle(
  ShowRunnerFeedbackSeverity severity,
) => switch (severity) {
  ShowRunnerFeedbackSeverity.success => (
    color: const Color(0xff34d399),
    icon: Icons.check_circle_outline,
  ),
  ShowRunnerFeedbackSeverity.warning => (
    color: const Color(0xffffb74d),
    icon: Icons.warning_amber_outlined,
  ),
  ShowRunnerFeedbackSeverity.error => (
    color: const Color(0xffff6b6b),
    icon: Icons.error_outline,
  ),
  ShowRunnerFeedbackSeverity.info => (
    color: const Color(0xff81c7ff),
    icon: Icons.info_outline,
  ),
};

/// Bottom centre, clear of the toolbars and of the graph's minimap and status.
class _ToastPosition extends StatelessWidget {
  const _ToastPosition({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 20,
    right: 20,
    bottom: 56,
    child: Center(heightFactor: 1, child: child),
  );
}

class _ShowRunnerToastCard extends StatelessWidget {
  const _ShowRunnerToastCard({required this.toast, required this.onDismiss});

  final _ShowRunnerToast toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final style = _toastStyle(toast.severity);
    final title = toast.title;
    return Semantics(
      key: const ValueKey('showrunner-toast'),
      container: true,
      liveRegion: true,
      label: title == null ? toast.message : '$title: ${toast.message}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Material(
          color: const Color(0xff1f2430),
          elevation: 12,
          shadowColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xff3a4157)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(style.icon, color: style.color, size: 20),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Text(
                          title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      Text(
                        toast.message,
                        style: const TextStyle(
                          color: ShowRunnerColors.text,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Semantics(
                  button: true,
                  label: 'Dismiss',
                  child: IconButton(
                    key: const ValueKey('showrunner-toast-dismiss'),
                    onPressed: onDismiss,
                    iconSize: 16,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.close),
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

/// Displays transient app feedback as an overlayed toast.
///
/// The public call stays context-based so existing feature actions can report
/// feedback without owning a notification controller. The application frame
/// installs [ShowRunnerToastHost], while the small fallback keeps the helper
/// safe for isolated widgets and tests that do not use the full application.
void showShowRunnerFeedback(
  BuildContext context,
  String message, {
  ShowRunnerFeedbackSeverity severity = ShowRunnerFeedbackSeverity.info,
  String? title,
}) {
  final host = context.findAncestorStateOfType<_ShowRunnerToastHostState>();
  if (host != null) {
    host.showToast(message, severity: severity, title: title);
    return;
  }

  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _showFallbackToast(overlay, message, severity: severity, title: title);
}

OverlayEntry? _fallbackToastEntry;

void _showFallbackToast(
  OverlayState overlay,
  String message, {
  required ShowRunnerFeedbackSeverity severity,
  String? title,
}) {
  _fallbackToastEntry?.remove();
  final entry = OverlayEntry(
    builder: (context) => _ToastPosition(
      child: _ShowRunnerToastCard(
        toast: _ShowRunnerToast(
          message: message,
          severity: severity,
          title: title,
        ),
        onDismiss: () {
          _fallbackToastEntry?.remove();
          _fallbackToastEntry = null;
        },
      ),
    ),
  );
  _fallbackToastEntry = entry;
  overlay.insert(entry);
}
