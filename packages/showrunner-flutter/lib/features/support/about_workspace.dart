import 'package:flutter/material.dart';

import '../../services/update_check_service.dart';
import 'external_url.dart';

class AboutWorkspace extends StatelessWidget {
  const AboutWorkspace({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        'About ShowRunner',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text('v$showRunnerFlutterVersion'),
      const SizedBox(height: 4),
      Text(
        'GNU Affero General Public License v3.0 (AGPL-3.0)',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 16),
      _AboutLink(
        label: 'ShowRunner GitHub',
        url: Uri.parse('https://github.com/saitatter/sai-showrunner'),
      ),
      _AboutLink(
        label: 'Upstream Project',
        url: Uri.parse('https://github.com/LordTocs/CastMate'),
      ),
      _AboutLink(
        label: 'License',
        url: Uri.parse(
          'https://github.com/saitatter/sai-showrunner/blob/main/LICENSE.md',
        ),
      ),
    ],
  );
}

class _AboutLink extends StatelessWidget {
  const _AboutLink({required this.label, required this.url});

  final String label;
  final Uri url;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: () => openSupportExternalUrl(url),
      child: Text(label),
    ),
  );
}
