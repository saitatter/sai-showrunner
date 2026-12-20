enum ChatQuickAction {
  deleteMessage,
  timeout,
  ban,
  unban,
  pinMessage,
  unpinMessage,
  warnUser,
  addVip,
  removeVip,
  addModerator,
  removeModerator;

  String get label => switch (this) {
    deleteMessage => 'Delete message',
    timeout => 'Timeout for 60 seconds',
    ban => 'Ban user',
    unban => 'Unban user',
    pinMessage => 'Pin message',
    unpinMessage => 'Unpin message',
    warnUser => 'Warn user',
    addVip => 'Add VIP',
    removeVip => 'Remove VIP',
    addModerator => 'Add moderator',
    removeModerator => 'Remove moderator',
  };
}
