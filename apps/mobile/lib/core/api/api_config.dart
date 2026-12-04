/// Host only: OpenAPI paths already include `/v1` (servers: https://{apiDomain}).
/// Local: `--dart-define=API_BASE_URL=http://localhost:8080`.
const apiBaseUrl =
    String.fromEnvironment('API_BASE_URL', defaultValue: 'https://api.sheasy.az');

/// Debug builds only (see buildApiDio); ignored in release.
const useMocks = bool.fromEnvironment('USE_MOCKS');

/// Public web host for legal pages (D-47): `https://$webDomain/{locale}/legal/terms`.
const webDomain = String.fromEnvironment('WEB_DOMAIN', defaultValue: 'sheasy.az');
