import 'package:material_ui/material_ui.dart';

import 'fitted_body.dart';

class DashboardScroll extends StatelessWidget {
  const DashboardScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(14), children: children);
}

/// A Home card. Given a fixed height, its content adapts to the space.
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.iconWidget,
    this.grow = false,
    this.fillFrom,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? iconWidget;

  /// Enlarges short content, such as figures, to use a bigger card.
  final bool grow;

  /// Content height from which [child] is given exactly the space there is.
  /// It also sets the height of a card that is free to choose its own.
  final double? fillFrom;

  static const _padding = EdgeInsets.all(12);

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff14161c),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
      side: const BorderSide(color: Color(0xff242834)),
    ),
    clipBehavior: Clip.antiAlias,
    child: LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xff191c24),
              border: Border(bottom: BorderSide(color: Color(0xff242834))),
            ),
            child: Row(
              children: [
                iconWidget ?? Icon(icon, size: 17),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: const Color(0xffdce1ee),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (constraints.hasTightHeight)
            Expanded(child: _fixedHeightBody())
          else
            Padding(
              padding: _padding,
              child: SizedBox(height: fillFrom, child: child),
            ),
        ],
      ),
    ),
  );

  Widget _fixedHeightBody() {
    final minimum = fillFrom;
    if (minimum == null) {
      return FittedBody(
        grow: grow,
        child: Padding(padding: _padding, child: child),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxHeight - _padding.vertical;
        return FittedBody(
          child: Padding(
            padding: _padding,
            child: SizedBox(
              // Just under the room there is, so a card that fits never scrolls.
              height: room < minimum ? minimum : room - 1,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class DashboardStatItem extends StatelessWidget {
  const DashboardStatItem({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.titleMedium),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
