import 'dart:io';

/// Maps explicitly allowed provider origins onto an isolated loopback server.
/// Unexpected external requests fail instead of reaching a real service.
class ProviderHttpFixture extends HttpOverrides {
  ProviderHttpFixture({required this.port, required this.hosts});
  final int port;
  final Set<String> hosts;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _FixtureClient(super.createHttpClient(context), port, hosts);
}

class _FixtureClient implements HttpClient {
  _FixtureClient(this.delegate, this.port, this.hosts);
  final HttpClient delegate;
  final int port;
  final Set<String> hosts;
  @override
  set connectionTimeout(Duration? value) => delegate.connectionTimeout = value;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    if (hosts.contains(url.host)) {
      url = url.replace(scheme: 'http', host: '127.0.0.1', port: port);
    } else if (url.host != '127.0.0.1' && url.host != 'localhost') {
      throw StateError('Unexpected external provider fixture request.');
    }
    return delegate.openUrl(method, url);
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  void close({bool force = false}) => delegate.close(force: force);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
