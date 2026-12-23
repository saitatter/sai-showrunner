import 'package:material_ui/material_ui.dart';

import '../../services/update_check_service.dart';
import 'external_url.dart';

class AboutWorkspace extends StatelessWidget {
  const AboutWorkspace({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/app_icon.png',
                      width: 56,
                      height: 56,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 56,
                        height: 56,
                        color: const Color(0xff1e222e),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.live_tv_outlined,
                          size: 28,
                          color: Color(0xff8275f5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'About ShowRunner',
                              style: textTheme.headlineSmall?.copyWith(
                                color: const Color(0xfff4f6fb),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x286b5ce7),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(0x668275f5),
                                ),
                              ),
                              child: Text(
                                'v$showRunnerFlutterVersion',
                                style: const TextStyle(
                                  color: Color(0xffc9c2ff),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'All-in-one live production workspace for streamers — visual automation graphs, unified Twitch/YouTube/Kick chat, OBS overlays & shaders, Stream Plans, and local SQLite storage.',
                          style: TextStyle(
                            color: Color(0xffb5bdd2),
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(height: 1),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.gavel_outlined,
                      size: 18,
                      color: Color(0xff9aa8ff),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LICENSE',
                            style: TextStyle(
                              color: Color(0xff7f88a0),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'GNU Affero General Public License v3.0 (AGPL-3.0)',
                            style: TextStyle(color: Color(0xffe4e8f2)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 20),
              const Text(
                'LINKS',
                style: TextStyle(
                  color: Color(0xff7f88a0),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              _AboutLinkRow(
                icon: Icons.code_outlined,
                label: 'ShowRunner GitHub',
                subtitle: 'Source code, releases, and issue tracker',
                url: Uri.parse('https://github.com/saitatter/sai-showrunner'),
              ),
              const Divider(height: 1),
              _AboutLinkRow(
                icon: Icons.fork_right_outlined,
                label: 'Upstream Project',
                subtitle: 'Originally forked from CastMate',
                url: Uri.parse('https://github.com/LordTocs/CastMate'),
              ),
              const Divider(height: 1),
              _AboutLinkRow(
                icon: Icons.description_outlined,
                label: 'License',
                subtitle: 'Read the full GNU AGPL-3.0 license text',
                url: Uri.parse(
                  'https://github.com/saitatter/sai-showrunner/blob/main/LICENSE.md',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AboutLinkRow extends StatefulWidget {
  const _AboutLinkRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.url,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Uri url;

  @override
  State<_AboutLinkRow> createState() => _AboutLinkRowState();
}

class _AboutLinkRowState extends State<_AboutLinkRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: GestureDetector(
      onTap: () => openSupportExternalUrl(widget.url),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: _hovered ? const Color(0xff1e222e) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            Icon(
              widget.icon,
              size: 19,
              color: _hovered
                  ? const Color(0xffa99eff)
                  : const Color(0xff9aa3ba),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.label,
                    style: const TextStyle(
                      color: Color(0xfff4f6fb),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.subtitle,
                    style: const TextStyle(
                      color: Color(0xff9ea7be),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.open_in_new,
              size: 15,
              color: _hovered
                  ? const Color(0xfff4f6fb)
                  : const Color(0xff7f88a0),
            ),
          ],
        ),
      ),
    ),
  );
}
