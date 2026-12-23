part of 'twitch_workspace.dart';

extension _TwitchWorkspaceSections on _TwitchWorkspaceState {
  Widget _buildChannelPointRewards(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Text(
            'Channel point rewards',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Refresh channel point rewards',
            onPressed: _busy ? null : _reloadRewards,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Create channel point reward',
            onPressed: _busy ? null : _createReward,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      const Text(
        'Manage rewards through Twitch. Existing ShowRunner resource files remain available in Resources.',
      ),
      const SizedBox(height: 8),
      FutureBuilder<List<TwitchChannelPointReward>>(
        future: _rewardsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (snapshot.hasError) {
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.warning_amber),
              title: const Text('Rewards unavailable'),
              subtitle: Text('${snapshot.error}'),
            );
          }
          final rewards = snapshot.data ?? const [];
          if (rewards.isEmpty) {
            return const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.card_giftcard_outlined),
              title: Text('No channel point rewards found'),
            );
          }
          return Column(
            children: [
              for (final reward in rewards)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    reward.isEnabled
                        ? Icons.card_giftcard
                        : Icons.card_giftcard_outlined,
                    color: reward.isEnabled ? Colors.green : null,
                  ),
                  title: Text(reward.title),
                  subtitle: Text(
                    '${reward.cost} points${reward.prompt.isEmpty ? '' : ' · ${reward.prompt}'}',
                  ),
                  trailing: Wrap(
                    spacing: 0,
                    children: [
                      IconButton(
                        tooltip: 'Edit reward',
                        onPressed: _busy ? null : () => _editReward(reward),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Delete reward',
                        onPressed: _busy ? null : () => _deleteReward(reward),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _buildChannelSnapshot(BuildContext context) {
    final snapshot = _channelSnapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Channel and stream',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Refresh channel info',
              onPressed: _channelInfoLoading ? null : _refreshChannelInfo,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_channelInfoLoading)
          const LinearProgressIndicator()
        else if (snapshot == null)
          Text('Unavailable: ${_channelInfoError ?? 'not configured'}')
        else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              snapshot.isLive ? Icons.circle : Icons.circle_outlined,
              color: snapshot.isLive ? Colors.red : null,
            ),
            title: Text(
              snapshot.broadcasterName.isEmpty
                  ? snapshot.broadcasterId
                  : snapshot.broadcasterName,
            ),
            subtitle: Text(
              snapshot.isLive
                  ? '${snapshot.channelTitle.isEmpty ? 'Live' : snapshot.channelTitle} · ${snapshot.viewerCount ?? 0} viewers'
                  : 'Offline${snapshot.channelTitle.isEmpty ? '' : ' · ${snapshot.channelTitle}'}',
            ),
          ),
          if (snapshot.categoryName.isNotEmpty || snapshot.tags.isNotEmpty)
            Text(
              [
                if (snapshot.categoryName.isNotEmpty) snapshot.categoryName,
                if (snapshot.tags.isNotEmpty) snapshot.tags.join(', '),
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ],
    );
  }

  Widget _buildAccountSection(BuildContext context) =>
      FutureBuilder<List<ResourceData?>>(
        future: _accountsFuture,
        builder: (context, snapshot) {
          final accounts = snapshot.data ?? const <ResourceData?>[null, null];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_accountError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Account sign-in error: $_accountError'),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _accountCard(
                      context,
                      accountId: 'channel',
                      title: 'Channel Account',
                      description: 'Sign into your main channel account here.',
                      icon: Icons.live_tv,
                      account: accounts.isNotEmpty ? accounts[0] : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _accountCard(
                      context,
                      accountId: 'bot',
                      title: 'Bot Account',
                      description:
                          'This account is used to send chat messages.',
                      icon: Icons.smart_toy_outlined,
                      account: accounts.length > 1 ? accounts[1] : null,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );

  Widget _accountCard(
    BuildContext context, {
    required String accountId,
    required String title,
    required String description,
    required IconData icon,
    required ResourceData? account,
  }) {
    final config = account?.config ?? const <String, dynamic>{};
    final authenticated =
        (config['accessToken']?.toString().isNotEmpty ?? false) &&
        (config['twitchId']?.toString().isNotEmpty ?? false);
    final label = authenticated
        ? (config['name']?.toString().trim().isNotEmpty == true
              ? config['name'].toString()
              : config['twitchId'].toString())
        : 'Not connected';
    final busy = _accountBusy == accountId;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                icon,
                color: authenticated ? Colors.green : Colors.amber,
              ),
              title: Text(title),
              subtitle: Text(label),
            ),
            Text(description),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _signInAccount(accountId),
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(authenticated ? 'Sign in again' : 'Sign in'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
