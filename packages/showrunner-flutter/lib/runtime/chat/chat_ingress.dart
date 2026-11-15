import '../../domain/chat/chat_message.dart';
import '../../runtime/expression.dart';
import '../../services/plugin_event_hub.dart';

/// Normalized ingress capabilities; provider adapters own event names and rules.
abstract interface class ChatIngressSink {
  DartPluginEventHub get eventHub;
  Set<String> botIdentities(ChatPlatform platform);
  String channelIdentity(ChatPlatform platform);
  void ingest(ChatMessage message);
  void addProviderFeedEvent(
    ChatPlatform platform,
    String type,
    RuntimeMap values,
  );
  void markDeleted(ChatPlatform platform, String id, {String? channelId});
  void markUserDeleted(
    ChatPlatform platform, {
    String? channelId,
    String? userId,
    DateTime? before,
  });
}
