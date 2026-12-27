import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../core/app_lock.dart';

/// Invite-only email/password account (step 8.2, R-018, R-039).
///
/// Registration is enforced server-side (auth hook + trigger on
/// auth.users checking the invites table); this client only talks to
/// the Supabase Auth REST API. The publishable (anon) key is safe to
/// ship with RLS and is injected at build time, never committed:
///
///   flutter build apk \
///     --dart-define=SUPABASE_URL=https://REF.supabase.co \
///     --dart-define=SUPABASE_PUBLISHABLE_KEY=PUBLISHABLE_KEY
///
/// The service-role key must never enter the app. Without the defines
/// the account page honestly reports that sync is not configured in
/// this build, and the app keeps working fully offline (R-006).
///
/// The session (access + refresh token) lives only in platform secure
/// storage. The account password is never stored; it is sent once over
/// HTTPS to sign in / register and then dropped. Step 8.3 derives the
/// data-encryption key from it at that moment.
class AuthConfig {
  const AuthConfig({required this.url, required this.publishableKey});

  static const fromEnvironment = AuthConfig(
    url: String.fromEnvironment('SUPABASE_URL'),
    publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String url;
  final String publishableKey;

  /// Step 8.6: only an HTTPS endpoint counts as configured (an
  /// http:// URL would send the account password and session in
  /// clear), and a secret/service-role key is refused outright --
  /// the app must only ever carry the publishable key.
  bool get isConfigured =>
      url.startsWith('https://') &&
      publishableKey.isNotEmpty &&
      !publishableKey.startsWith('sb_secret_') &&
      _jwtRole(publishableKey) != 'service_role';

  static String? _jwtRole(String key) {
    final parts = key.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is Map && payload['role'] is String) {
        return payload['role'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

class AuthSession {
  const AuthSession({
    required this.userId,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.sessionId,
  });

  final String userId;
  final String email;
  final String accessToken;
  final String refreshToken;

  /// Unix seconds when the access token expires.
  final int expiresAt;

  /// GoTrue session id (the access token's session_id claim).
  /// Step 8.5 binds the registered device row to it, so revoking
  /// the device blocks exactly this session server-side. Null for
  /// tokens without the claim.
  final String? sessionId;

  bool isExpiredAt(DateTime now) =>
      now.millisecondsSinceEpoch ~/ 1000 >= expiresAt - 30;

  Map<String, Object?> toJson() => {
    'userId': userId,
    'email': email,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt,
    'sessionId': sessionId,
  };

  static AuthSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final userId = raw['userId'];
    final email = raw['email'];
    final access = raw['accessToken'];
    final refresh = raw['refreshToken'];
    final expires = raw['expiresAt'];
    final sessionId = raw['sessionId'];
    if (userId is! String ||
        email is! String ||
        access is! String ||
        refresh is! String ||
        expires is! int) {
      return null;
    }
    return AuthSession(
      userId: userId,
      email: email,
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires,
      sessionId: sessionId is String ? sessionId : sessionIdFromToken(access),
    );
  }
}

/// Failure kinds the UI maps to Persian messages. Server messages are
/// never shown raw (they can echo the email) and never logged.
enum AuthFailure {
  notConfigured,
  inviteRequired,
  emailNotConfirmed,
  invalidCredentials,
  weakPassword,
  emailTaken,
  rateLimited,
  deviceRevoked,
  offline,
  server,
  unknown,
}

class AuthException implements Exception {
  const AuthException(this.failure);
  final AuthFailure failure;
  @override
  String toString() => 'AuthException($failure)';
}

class AuthHttpResponse {
  const AuthHttpResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;
}

/// Injectable transport so tests never touch the network.
typedef AuthTransport = Future<AuthHttpResponse> Function(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
);

/// Real HTTP transport. Visible for tests so a loopback server
/// can prove the exact bytes on the wire (audit R-096, L-03).
@visibleForTesting
Future<AuthHttpResponse> ioAuthTransport(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
) async {
  // Step 10.2: one shared client so per-minute sync requests
  // reuse the TLS connection instead of handshaking each time.
  final client = _sharedClient;
  // R-097 M8: one overall deadline for connect + send + body,
  // so a slow-drip server cannot hold a sync run (and the app
  // lock quiesce) forever. Per-phase timeouts alone left the
  // body read unbounded.
  final deadline = Stopwatch()..start();
  Duration remaining() {
    final left = const Duration(seconds: 60) - deadline.elapsed;
    if (left <= Duration.zero) throw TimeoutException('http deadline');
    return left;
  }

  try {
    final request = await client
        .openUrl(method, uri)
        .timeout(const Duration(seconds: 15));
    headers.forEach(request.headers.set);
    // L-03: request.write() encodes with latin1 when the
    // content type carries no charset -- a Persian password
    // threw (with the password inside the exception message)
    // and a latin1-range password reached the server corrupted.
    // Always send explicit UTF-8 bytes.
    if (body != null) request.add(utf8.encode(body));
    final response = await request.close().timeout(remaining());
    // Step 8.6: cap the response body so a hostile/broken server
    // cannot OOM the app with an unbounded payload. R-097 H2:
    // pull pages are byte-budgeted client-side, so the largest
    // legitimate body is one oversize record (~4 MiB ciphertext)
    // or one budgeted page; 32 MiB is generous headroom.
    const maxBodyBytes = 32 * 1024 * 1024;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      remaining();
      builder.add(chunk);
      if (builder.length > maxBodyBytes) {
        throw const HttpException('response too large');
      }
    }
    return AuthHttpResponse(
      response.statusCode,
      utf8.decode(builder.takeBytes()),
    );
  } catch (_) {
    // A poisoned pooled connection must not fail every later
    // request: drop the client so the next call reconnects.
    _sharedClient.close(force: true);
    _sharedClient = _newClient();
    rethrow;
  }
}

HttpClient _newClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..idleTimeout = const Duration(minutes: 2);

HttpClient _sharedClient = _newClient();

/// Test hook: drop the pooled client so the next transport
/// call creates a fresh one (flutter_test's mock HttpClient
/// would otherwise stay pooled from an earlier access).
@visibleForTesting
void resetIoAuthTransportForTest() {
  _sharedClient.close(force: true);
  _sharedClient = _newClient();
}

class AuthService {
  AuthService({
    this._config = AuthConfig.fromEnvironment,
    SecureKeyValueStore? store,
    AuthTransport? transport,
    DateTime Function()? clock,
  }) : _store = store ?? PlatformSecureStore(),
       _transport = transport ?? ioAuthTransport,
       _clock = clock ?? DateTime.now;

  static const _sessionKey = 'locket.auth.session.v1';

  /// Step 8.6: refresh is single-flight across every AuthService
  /// instance (shell, account page, devices page each build their
  /// own over one secure store). Parallel refreshes would present
  /// the same rotating refresh token twice, which GoTrue reuse
  /// detection can treat as theft and revoke the session family.
  /// The generation counter stops a refresh that was in flight
  /// during sign-out from resurrecting the deleted session.
  static Future<AuthSession?>? _refreshInFlight;
  static String? _refreshTokenInFlight;
  static int _generation = 0;

  /// R-097 H5: centralized sign-out cleanup. Every sign-out path
  /// (More, account page, devices, revocation) goes through
  /// [signOut]/[signOutEverywhere], so cleanup registered here
  /// (the cached sync data key, via SyncKeyService) can no longer
  /// be forgotten by one screen. Keyed by owner object (the
  /// database) so re-registering replaces, never accumulates.
  // Keyed by secure store: several AuthService instances share
  // one store in the app (shell/account/devices/More), so hooks
  // must run across instances -- but never for a different
  // store/account (two devices in one process, tests).
  static final Expando<Map<Object, Future<void> Function(String? userId)>>
  _signOutHooksByStore = Expando();

  Map<Object, Future<void> Function(String? userId)> get _signOutHooks =>
      _signOutHooksByStore[_store] ??= {};

  void registerSignOutHook(
    Object key,
    Future<void> Function(String? userId) hook,
  ) {
    _signOutHooks[key] = hook;
    while (_signOutHooks.length > 4) {
      _signOutHooks.remove(_signOutHooks.keys.first);
    }
  }

  @visibleForTesting
  void clearSignOutHooksForTest() => _signOutHooks.clear();

  Future<void> _runSignOutHooks(String? userId) async {
    for (final hook in List.of(_signOutHooks.values)) {
      try {
        await hook(userId);
      } catch (_) {
        // Cleanup is best-effort per hook; sign-out itself must
        // still complete (a closed database must not trap the
        // owner in a signed-in session).
      }
    }
  }

  final AuthConfig _config;
  final SecureKeyValueStore _store;
  final AuthTransport _transport;
  final DateTime Function() _clock;

  bool get isConfigured => _config.isConfigured;

  /// Register an account (R-073). The very first account ever
  /// becomes the main admin and needs no invite (server-enforced
  /// bootstrap, atomic); everyone after needs an invited email +
  /// invite code, so [inviteToken] is optional here and the
  /// server decides. When email confirmation is off server-side
  /// the sign-up response already carries a session, which is
  /// saved and returned so onboarding continues without a second
  /// sign-in; otherwise null means "confirm, then sign in".
  Future<AuthSession?> register(
    String email,
    String password, {
    String inviteToken = '',
  }) async {
    final response = await _call('POST', '/auth/v1/signup', {
      'email': email.trim().toLowerCase(),
      'password': password,
      if (inviteToken.trim().isNotEmpty)
        'data': {'invite_token': inviteToken.trim()},
    });
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
    try {
      final session = _sessionFrom(response, fallbackEmail: email.trim());
      _generation++;
      await _save(session);
      await _ensureProfile(session);
      return session;
    } on AuthException {
      // No session in the response: email confirmation pending.
      return null;
    }
  }

  /// Account role from the profile row ('admin' for the first
  /// account, R-073; 'member' otherwise). Null when it cannot be
  /// read (offline / older server): the UI then hides admin
  /// tools instead of guessing.
  Future<String?> fetchRole(AuthSession session) async {
    try {
      final response = await rest(
        'GET',
        '/rest/v1/profiles?select=role&id=eq.${session.userId}',
        session,
      );
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is List && decoded.isNotEmpty) {
        final role = (decoded.first as Map?)?['role'];
        if (role is String && role.isNotEmpty) return role;
      }
    } catch (_) {
      // Role is a UI hint; the server enforces admin actions.
    }
    return null;
  }

  /// Admin only (R-073): create a single-use invite for [email]
  /// and return the code to hand over. The server stores only
  /// the code hash, expires it in 30 days, and rejects calls
  /// from non-admins; the code is shown once in the UI.
  Future<String> createInvite(AuthSession session, String email) async {
    final response = await rest(
      'POST',
      '/rest/v1/rpc/create_invite',
      session,
      body: {'email': email.trim().toLowerCase()},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(_mapFailure(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is String && decoded.isNotEmpty) return decoded;
    if (decoded is Map) {
      for (final key in ['code', 'invite_code', 'create_invite']) {
        final value = decoded[key];
        if (value is String && value.isNotEmpty) return value;
      }
    }
    if (decoded is List && decoded.isNotEmpty) {
      final first = decoded.first;
      if (first is String && first.isNotEmpty) return first;
      if (first is Map) {
        for (final key in ['code', 'invite_code', 'create_invite']) {
          final value = first[key];
          if (value is String && value.isNotEmpty) return value;
        }
      }
    }
    throw const AuthException(AuthFailure.unknown);
  }

  Future<AuthSession> signIn(String email, String password) async {
    final response = await _call('POST', '/auth/v1/token?grant_type=password', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    final session = _sessionFrom(response);
    _generation++;
    await _save(session);
    await _ensureProfile(session);
    return session;
  }

  /// Check an email/password pair against the server without
  /// disturbing the stored session (step 8.6: the password used
  /// to wrap the sync data key must be the real account password,
  /// or a typo silently makes the wrap unopenable on a new
  /// device). The throwaway session is logged out immediately.
  Future<bool> verifyPassword(String email, String password) async {
    final response = await _call('POST', '/auth/v1/token?grant_type=password', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    if (response.statusCode != 200) {
      // L-27: only a genuine credential rejection means "wrong
      // password". Rate limits and server errors must surface as
      // themselves, not send the owner retyping a correct
      // password (or, worse, minting wraps against it).
      final failure = _mapFailure(response);
      if (failure == AuthFailure.invalidCredentials) return false;
      throw AuthException(failure);
    }
    try {
      final session = _sessionFrom(response);
      await _call(
        'POST',
        '/auth/v1/logout?scope=local',
        null,
        bearer: session.accessToken,
      );
    } catch (_) {
      // The password proved itself; the throwaway session expires
      // on its own if the logout call could not land.
    }
    return true;
  }

  /// Send the password-reset email. The server answers the same way
  /// whether or not the account exists, and so does this client.
  /// L-19: no custom SMTP is configured on the live project, so
  /// this mail does not reach users yet; the UI must not offer it
  /// until SMTP exists. Kept for that day, unused by the UI now.
  Future<void> requestPasswordReset(String email) async {
    final response = await _call('POST', '/auth/v1/recover', {
      'email': email.trim().toLowerCase(),
    });
    if (response.statusCode == 200) return;
    throw AuthException(_mapFailure(response));
  }

  /// Resend the sign-up confirmation email. Same anti-enumeration
  /// answer as reset. L-19: email confirmation is off server-side
  /// (autoconfirm) and no custom SMTP exists, so the UI no longer
  /// offers this; kept unused for a future SMTP setup.
  Future<void> resendConfirmation(String email) async {
    final response = await _call('POST', '/auth/v1/resend', {
      'type': 'signup',
      'email': email.trim().toLowerCase(),
    });
    if (response.statusCode == 200) return;
    throw AuthException(_mapFailure(response));
  }

  /// Restore the stored session at app start. An expired access token
  /// is refreshed when online; offline the stored session is kept so
  /// the app stays usable and sync can retry later (R-006). A refresh
  /// the server rejects (revoked/rotated) clears the session.
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async {
    final raw = await _store.read(_sessionKey);
    if (raw == null) return null;
    AuthSession? session;
    try {
      session = AuthSession.fromJson(jsonDecode(raw));
    } on FormatException {
      session = null;
    }
    if (session == null) {
      await _store.delete(_sessionKey);
      return null;
    }
    if ((!session.isExpiredAt(_clock()) && !forceRefresh) ||
        !_config.isConfigured) {
      return session;
    }
    final inFlight = _refreshInFlight;
    if (inFlight != null && _refreshTokenInFlight == session.refreshToken) {
      return inFlight;
    }
    final generation = _generation;
    final current = session;
    late final Future<AuthSession?> future;
    future = () async {
      try {
        final response = await _call(
          'POST',
          '/auth/v1/token?grant_type=refresh_token',
          {'refresh_token': current.refreshToken},
        );
        final refreshed = _sessionFrom(response, fallbackEmail: current.email);
        if (generation != _generation) {
          // Signed out (or into another account) mid-refresh: do
          // not resurrect the old session.
          return null;
        }
        await _save(refreshed);
        return refreshed;
      } on AuthException catch (e) {
        if (e.failure == AuthFailure.offline ||
            e.failure == AuthFailure.rateLimited ||
            e.failure == AuthFailure.server) {
          // Transient: keep the stored session for a later retry
          // instead of signing the owner out (phase-8 audit).
          return current;
        }
        if (generation == _generation) {
          await _store.delete(_sessionKey);
        }
        return null;
      } finally {
        if (identical(_refreshInFlight, future)) {
          _refreshInFlight = null;
          _refreshTokenInFlight = null;
        }
      }
    }();
    _refreshInFlight = future;
    _refreshTokenInFlight = session.refreshToken;
    return future;
  }

  /// Sign out on this device only (scope=local; GoTrue's default
  /// scope is global, which would sign out every device). The
  /// local session is always cleared, even offline; the server
  /// call is best-effort revocation of this session's refresh
  /// token.
  Future<void> signOut() async {
    _generation++;
    // Refresh first when the access token already expired, so the
    // server logout can actually revoke the refresh token instead
    // of 401ing and leaving it valid (step 8.6).
    await restoreSession();
    _generation++;
    final raw = await _store.read(_sessionKey);
    await _store.delete(_sessionKey);
    AuthSession? session;
    if (raw != null) {
      try {
        session = AuthSession.fromJson(jsonDecode(raw));
      } on FormatException {
        session = null;
      }
    }
    // R-097 H5: cached-key cleanup runs on every path, even
    // offline / unconfigured / corrupt-session.
    await _runSignOutHooks(session?.userId);
    if (session == null || !_config.isConfigured) return;
    try {
      await _call(
        'POST',
        '/auth/v1/logout?scope=local',
        null,
        bearer: session.accessToken,
      );
    } catch (_) {
      // Offline or already revoked: local sign-out already happened.
    }
  }

  /// Sign out everywhere (step 8.5): revoke every session's
  /// refresh token server-side (scope=global), then clear the
  /// local session. Unlike [signOut] this must reach the server,
  /// so failures throw and the local session is kept for retry.
  /// Already-issued access tokens stay valid until they expire,
  /// which is why the device service also revokes every device
  /// row first: RLS then blocks sync immediately (D-022).
  Future<void> signOutEverywhere(AuthSession session) async {
    // A stale (expired) access token must not strand the retry
    // after devices were already revoked (phase-8 audit).
    final fresh = await restoreSession();
    final token = fresh?.userId == session.userId
        ? fresh!.accessToken
        : session.accessToken;
    final response = await _call(
      'POST',
      '/auth/v1/logout?scope=global',
      null,
      bearer: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(_mapFailure(response));
    }
    _generation++;
    await _store.delete(_sessionKey);
    await _runSignOutHooks(session.userId);
  }

  /// Change the account password (step 8.3 re-wraps the sync data
  /// key under the new password right after this succeeds).
  Future<void> updatePassword(AuthSession session, String newPassword) async {
    final fresh = await restoreSession();
    final token = fresh?.userId == session.userId
        ? fresh!.accessToken
        : session.accessToken;
    final response = await _call('PUT', '/auth/v1/user', {
      'password': newPassword,
    }, bearer: token);
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
  }

  /// Authenticated PostgREST call for the sync key service
  /// (step 8.3 key_wraps; step 8.4 sync records). Same transport
  /// and error mapping as the auth calls; the caller interprets
  /// non-2xx statuses for REST semantics.
  Future<AuthHttpResponse> rest(
    String method,
    String path,
    AuthSession session, {
    Object? body,
    Map<String, String> extraHeaders = const {},
  }) async {
    final response = await _call(
      method,
      path,
      body,
      bearer: session.accessToken,
      extraHeaders: extraHeaders,
    );
    if (response.statusCode != 401) return response;
    // Step 8.6: a mid-run token expiry is not a device revocation.
    // Refresh once and retry before the caller concludes anything.
    final refreshed = await restoreSession(forceRefresh: true);
    if (refreshed == null || refreshed.userId != session.userId) {
      return response;
    }
    return _call(
      method,
      path,
      body,
      bearer: refreshed.accessToken,
      extraHeaders: extraHeaders,
    );
  }

  /// Project URL + publishable key for the realtime socket
  /// (step 8.4). The publishable key is safe to ship with RLS;
  /// the session access token still gates every row.
  String get projectUrl => _config.url;
  String get publishableKey => _config.publishableKey;

  Future<void> _save(AuthSession session) =>
      _store.write(_sessionKey, jsonEncode(session.toJson()));

  /// Profile row is created by a server trigger at sign-up; this
  /// upsert is a belt-and-braces no-op for accounts created before it.
  Future<void> _ensureProfile(AuthSession session) async {
    try {
      await _call(
        'POST',
        '/rest/v1/profiles',
        {'id': session.userId},
        bearer: session.accessToken,
        extraHeaders: const {'Prefer': 'resolution=ignore-duplicates'},
      );
    } catch (_) {
      // Sign-in must not fail because the profile upsert did.
    }
  }

  AuthSession _sessionFrom(
    AuthHttpResponse response, {
    String fallbackEmail = '',
  }) {
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (decoded is Map) {
      final access = decoded['access_token'];
      final refresh = decoded['refresh_token'];
      final expiresAt = decoded['expires_at'];
      final user = decoded['user'];
      if (access is String && refresh is String && user is Map) {
        final id = user['id'];
        final email = user['email'];
        if (id is String) {
          return AuthSession(
            userId: id,
            email: email is String ? email : fallbackEmail,
            accessToken: access,
            refreshToken: refresh,
            expiresAt: expiresAt is int
                ? expiresAt
                : _clock().millisecondsSinceEpoch ~/ 1000 + 3600,
            sessionId: sessionIdFromToken(access),
          );
        }
      }
    }
    throw const AuthException(AuthFailure.unknown);
  }

  AuthFailure _mapFailure(AuthHttpResponse response) {
    var message = '';
    var code = '';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        message =
            '${decoded['msg'] ?? decoded['message'] ?? decoded['error_description'] ?? ''}';
        code = '${decoded['error_code'] ?? decoded['code'] ?? ''}';
      }
    } on FormatException {
      // Non-JSON error body: fall through to status mapping.
    }
    final text = '$code $message'.toLowerCase();
    if (text.contains('invite_required')) return AuthFailure.inviteRequired;
    if (text.contains('email_not_confirmed') ||
        text.contains('email not confirmed')) {
      return AuthFailure.emailNotConfirmed;
    }
    if (text.contains('invalid_credentials') ||
        text.contains('invalid login credentials')) {
      return AuthFailure.invalidCredentials;
    }
    // L-27: only the server's weak_password code means weak.
    // Any other message merely mentioning "password" (expired,
    // reuse, policy, ...) must not be reported as weakness.
    if (code.toLowerCase() == 'weak_password') {
      return AuthFailure.weakPassword;
    }
    if (text.contains('user_already_exists') ||
        text.contains('already registered')) {
      return AuthFailure.emailTaken;
    }
    if (response.statusCode == 429 ||
        text.contains('rate limit') ||
        text.contains('rate_limit')) {
      return AuthFailure.rateLimited;
    }
    if (response.statusCode >= 500) return AuthFailure.server;
    return AuthFailure.unknown;
  }

  Future<AuthHttpResponse> _call(
    String method,
    String path,
    Object? body, {
    String? bearer,
    Map<String, String> extraHeaders = const {},
  }) async {
    if (!_config.isConfigured) {
      throw const AuthException(AuthFailure.notConfigured);
    }
    try {
      return await _transport(method, Uri.parse('${_config.url}$path'), {
        'apikey': _config.publishableKey,
        'Authorization': 'Bearer ${bearer ?? _config.publishableKey}',
        'Content-Type': 'application/json; charset=utf-8',
        ...extraHeaders,
      }, body == null ? null : jsonEncode(body)).timeout(
        // R-097 M8: hard ceiling even for injected transports.
        const Duration(seconds: 90),
      );
    } on AuthException {
      rethrow;
    } on SocketException {
      throw const AuthException(AuthFailure.offline);
    } on TimeoutException {
      throw const AuthException(AuthFailure.offline);
    } on HttpException {
      throw const AuthException(AuthFailure.offline);
    } catch (_) {
      // L-03: never let a raw transport exception escape -- its
      // message can embed the request body (the password). The
      // UI gets a plain, secret-free failure instead.
      throw const AuthException(AuthFailure.unknown);
    }
  }
}

/// Read the session_id claim from a JWT access token without
/// verifying it (the server verifies; the client only needs the
/// value to register its device row, step 8.5). Returns null for
/// non-JWT tokens.
String? sessionIdFromToken(String accessToken) {
  final parts = accessToken.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final decoded = jsonDecode(payload);
    if (decoded is Map) {
      final sessionId = decoded['session_id'];
      if (sessionId is String && sessionId.isNotEmpty) return sessionId;
    }
  } on FormatException {
    // Not a JWT payload: no session binding.
  }
  return null;
}
