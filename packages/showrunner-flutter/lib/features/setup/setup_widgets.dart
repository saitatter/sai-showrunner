part of 'workspace.dart';

abstract final class _SetupPalette {
  static const canvas = Color(0xff14161c);
  static const panel = Color(0xff1b1f29);
  static const panelBorder = Color(0xff343a4d);
  static const itemSurface = Color(0xff232836);
  static const itemBorder = Color(0xff3c4358);
  static const controlBorder = Color(0xff525b75);
  static const trackInactive = Color(0xff474f66);
  static const stepInactiveSurface = Color(0xff282d3d);
  static const stepInactiveBorder = Color(0xff59627d);
  static const disabledSurface = Color(0xff2a2f3d);
  static const disabledText = Color(0xff8c95ad);
  static const textPrimary = Color(0xfff4f6fb);
  static const textSecondary = Color(0xffb5bdd2);
  static const infoSurface = Color(0xff1f2536);
  static const infoBorder = Color(0xff424c6b);
  static const infoIcon = Color(0xff93c5fd);
  static const success = Color(0xff34d399);
  static const successSurface = Color(0xff142c24);
}

class _SetupStatusBanner extends StatelessWidget {
  const _SetupStatusBanner({
    required this.ready,
    required this.title,
    required this.subtitle,
  });

  final bool ready;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: ready ? _SetupPalette.successSurface : _SetupPalette.infoSurface,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(
        color: ready
            ? _SetupPalette.success.withValues(alpha: 0.45)
            : _SetupPalette.infoBorder,
      ),
    ),
    child: Row(
      children: [
        Icon(
          ready ? Icons.check_circle : Icons.info_outline,
          color: ready ? _SetupPalette.success : _SetupPalette.infoIcon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: ready
                      ? _SetupPalette.success
                      : _SetupPalette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  color: _SetupPalette.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.current});

  static const _labels = <String>['Twitch', 'YouTube', 'OBS Studio', 'Done'];

  final int current;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _labels.length; index++) ...[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: index < current
                      ? _SetupPalette.success
                      : index == current
                      ? primary
                      : _SetupPalette.stepInactiveSurface,
                  border: Border.all(
                    color: index < current
                        ? _SetupPalette.success
                        : index == current
                        ? primary
                        : _SetupPalette.stepInactiveBorder,
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: index < current
                    ? const Icon(
                        Icons.check,
                        size: 18,
                        color: Color(0xff0b1f17),
                      )
                    : Text(
                        '${index + 1}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: index == current
                              ? onPrimary
                              : _SetupPalette.textPrimary,
                        ),
                      ),
              ),
              const SizedBox(height: 6),
              Text(
                _labels[index],
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: index == current
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: index <= current
                      ? _SetupPalette.textPrimary
                      : _SetupPalette.textSecondary,
                ),
              ),
            ],
          ),
          if (index < _labels.length - 1)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 15, left: 8, right: 8),
                child: Container(
                  height: 3,
                  decoration: BoxDecoration(
                    color: index < current
                        ? _SetupPalette.success
                        : _SetupPalette.trackInactive,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.onOpenPlugins, this.onCompleted});

  final VoidCallback onOpenPlugins;
  final VoidCallback? onCompleted;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _SetupPalette.panel,
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: _SetupPalette.panelBorder),
    ),
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(
            Icons.check_circle,
            color: _SetupPalette.success,
            size: 52,
          ),
          const SizedBox(height: 12),
          Text(
            'Setup complete',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: _SetupPalette.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Provider settings are saved. Open Plugins to authorize Twitch or YouTube and verify each connection.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _SetupPalette.textSecondary),
          ),
          const SizedBox(height: 22),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _SetupPalette.textPrimary,
                  side: const BorderSide(color: _SetupPalette.controlBorder),
                ),
                onPressed: onOpenPlugins,
                icon: const Icon(Icons.extension_outlined),
                label: const Text('Open Plugins'),
              ),
              if (onCompleted != null)
                FilledButton.icon(
                  onPressed: onCompleted,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Get started'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
