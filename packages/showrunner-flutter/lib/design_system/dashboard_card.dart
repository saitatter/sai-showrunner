import 'package:material_ui/material_ui.dart';

class DashboardScroll extends StatelessWidget {
  const DashboardScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(14), children: children);
}

class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.title,
    required this.child,
    this.icon,
    this.iconWidget,
  });

  final String title;
  final Widget child;
  final IconData? icon;
  final Widget? iconWidget;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff14161c),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(4),
      side: const BorderSide(color: Color(0xff242834)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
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
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: const Color(0xffdce1ee),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Padding(padding: const EdgeInsets.all(12), child: child),
      ],
    ),
  );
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
