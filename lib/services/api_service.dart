import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/expense.dart';
import '../models/recurring.dart';
import 'auth_service.dart';

/// Result of probing a backend: reachable and accepts this user's sign-in,
/// reachable but rejects it (signed out / session expired), or not reachable.
enum ApiTestResult { ok, unauthorized, unreachable }

class ApiService {
  static final ApiService instance = ApiService._();
  ApiService._();

  final http.Client _client = ReportingClient(http.Client());

  /// Errors used to vanish in `catch (_) {}` here: a server bug looked
  /// exactly like being offline, so no one would ever hear about it. Being
  /// offline is normal for a phone and stays silent; anything else (a
  /// response the app can't parse, a bug in this file) goes to Sentry. A
  /// no-op unless the build was given a SENTRY_DSN.
  static void _reportUnexpected(Object e, StackTrace st) {
    if (_isOffline(e)) return;
    // A FormatException quotes the text it failed on — here, an API response
    // that may hold transactions. Report only that parsing failed.
    final safe = e is FormatException
        ? const FormatException('Unparseable API response')
        : e;
    Sentry.captureException(safe, stackTrace: st);
  }

  static bool _isOffline(Object e) =>
      e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is http.ClientException;

  static const _prefsKey = 'backend_url';
  // Legacy: the single-tenant API took an X-API-Key. The multi-tenant API
  // authenticates with the Supabase JWT alone, so the key is no longer sent;
  // init() deletes any value an older build saved.
  static const _prefsKeyApiKey = 'api_key';

  // Production cloud API (multi-tenant, Supabase-backed). Overridable in
  // Settings for local dev (http://localhost:8000 with `adb reverse`, or a LAN IP).
  static const String defaultUrl = 'https://klaro-api.vercel.app';

  String _baseUrl = defaultUrl;
  String get baseUrl => _baseUrl;

  /// Sent on every request: the signed-in user's Supabase JWT.
  Map<String, String> get _headers {
    final token = AuthService.instance.accessToken;
    return {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Load the saved backend URL. Call once at startup.
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (saved != null && saved.trim().isNotEmpty) {
      _baseUrl = saved.trim();
    }
    await prefs.remove(_prefsKeyApiKey);
  }

  /// Persist and apply a new backend URL.
  Future<void> setBaseUrl(String url) async {
    _baseUrl = _normalize(url);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, _baseUrl);
  }

  static String _normalize(String url) {
    var u = url.trim();
    // No scheme typed: assume HTTPS (release builds block plain HTTP to
    // anything but localhost), except for localhost itself where a dev
    // server through `adb reverse` speaks plain HTTP.
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      final local = u.startsWith('localhost') || u.startsWith('127.0.0.1');
      u = local ? 'http://$u' : 'https://$u';
    }
    // strip trailing slash
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    return u;
  }

  /// Probe a backend: /health checks reachability (never needs auth), then a
  /// tiny request with the user's real auth headers checks that the server
  /// accepts this sign-in. Pass [url] to test an address before saving it.
  ///
  /// This used to send only the legacy X-API-Key, never the JWT, so against
  /// the multi-tenant API it always got a 401 and reported a rejected key —
  /// the button could never succeed in production.
  Future<ApiTestResult> testConnection({String? url}) async {
    final target =
        (url == null || url.trim().isEmpty) ? _baseUrl : _normalize(url);
    try {
      final res = await _client
          .get(Uri.parse('$target/health'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return ApiTestResult.unreachable;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['status'] != 'healthy') return ApiTestResult.unreachable;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return ApiTestResult.unreachable;
    }
    try {
      final res = await _client
          .get(Uri.parse('$target/expenses?limit=1'), headers: _headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 401 || res.statusCode == 403) {
        return ApiTestResult.unauthorized;
      }
      return ApiTestResult.ok;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return ApiTestResult.unreachable;
    }
  }

  Future<Expense?> createExpense(Expense expense) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_baseUrl/expenses'),
            headers: _headers,
            // Cleaned payload only — never the raw SMS / UPI id / balance.
            body: jsonEncode(expense.toSyncJson()),
          )
          .timeout(const Duration(seconds: 10));

      // 201 = created, 200 = server-side dedupe matched an existing row
      // (retry/re-import) — either way the returned row is authoritative.
      if (res.statusCode == 201 || res.statusCode == 200) {
        return Expense.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      }
    } catch (e, st) {
      _reportUnexpected(e, st);
      // Backend not available — caller falls back to local storage
    }
    return null;
  }

  /// Delete an expense on the backend. Treats 404 as success (already gone).
  Future<bool> deleteExpense(int id) async {
    try {
      final res = await _client
          .delete(Uri.parse('$_baseUrl/expenses/$id'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 204 || res.statusCode == 404;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  /// The server's page-size cap for GET /expenses.
  static const int maxPage = 1000;

  /// Every expense on the account, fetched in pages of [maxPage]. Null if any
  /// page fails — a partial history must never be mistaken for the whole one.
  Future<List<Expense>?> fetchAllExpenses() async {
    final all = <Expense>[];
    for (var skip = 0; ; skip += maxPage) {
      final page = await fetchExpenses(limit: maxPage, skip: skip);
      if (page == null) return null;
      all.addAll(page);
      if (page.length < maxPage) return all;
    }
  }

  /// Backend expenses, optionally for one month (YYYY-MM, IST-bucketed).
  /// Null when unreachable — callers must NOT treat that as "no expenses"
  /// (the pull-reconciler would otherwise delete everything locally).
  Future<List<Expense>?> fetchExpenses({
    String? month,
    int limit = 500,
    int skip = 0,
  }) async {
    try {
      final params = <String, String>{
        'limit': '${limit.clamp(1, maxPage)}',
        if (skip > 0) 'skip': '$skip',
      };
      if (month != null) params['month'] = month;
      final uri = Uri.parse(
        '$_baseUrl/expenses',
      ).replace(queryParameters: params);
      final res = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 10));

      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return list
            .map((e) => Expense.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e, st) {
      _reportUnexpected(e, st);
    }
    return null;
  }

  /// All budgets as {category|'overall': monthly limit}. Null when unreachable
  /// (distinct from an empty map, which means "no budgets set").
  Future<Map<String, double>?> fetchBudgets() async {
    try {
      final res = await _client
          .get(Uri.parse('$_baseUrl/budgets'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List<dynamic>;
        return {
          for (final b in list)
            (b['category'] as String): ((b['amount'] as num).toDouble()),
        };
      }
    } catch (e, st) {
      _reportUnexpected(e, st);
    }
    return null;
  }

  Future<bool> putBudget(String category, double amount) async {
    try {
      final res = await _client
          .put(
            Uri.parse('$_baseUrl/budgets/$category'),
            headers: _headers,
            body: jsonEncode({'amount': amount}),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  /// Treats 404 as success (already gone), same as expense deletes.
  Future<bool> deleteBudget(String category) async {
    try {
      final res = await _client
          .delete(Uri.parse('$_baseUrl/budgets/$category'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 204 || res.statusCode == 404;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  /// Detected recurring payments (subscriptions / EMIs / bills) with predicted
  /// next-due dates, computed server-side. Null when unreachable (distinct from
  /// an empty list, which means "nothing detected yet").
  Future<RecurringSummary?> fetchRecurring() async {
    try {
      final res = await _client
          .get(Uri.parse('$_baseUrl/recurring'), headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        return RecurringSummary.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
      }
    } catch (e, st) {
      _reportUnexpected(e, st);
    }
    return null;
  }

  /// Stop a detected recurring payment from showing in upcoming ("I cancelled
  /// this subscription"). Keyed server-side on the normalized merchant.
  Future<bool> dismissRecurring(String merchant) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_baseUrl/recurring/dismiss'),
            headers: _headers,
            body: jsonEncode({'merchant': merchant}),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  /// Undo a dismissal — the payment can be re-detected again.
  Future<bool> restoreRecurring(String merchant) async {
    try {
      final res = await _client
          .delete(
            Uri.parse(
              '$_baseUrl/recurring/dismiss/${Uri.encodeComponent(merchant)}',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 204;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  /// Permanently delete the signed-in user's account and ALL their data on the
  /// backend (every table + the Supabase auth record). Irreversible — the caller
  /// confirms with the user first. Returns true on success (HTTP 200).
  Future<bool> deleteAccount() async {
    try {
      final res = await _client
          .delete(Uri.parse('$_baseUrl/account'), headers: _headers)
          .timeout(const Duration(seconds: 20));
      return res.statusCode == 200;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }

  Future<bool> updateExpenseLabel({
    required int id,
    required String merchant,
    required String category,
    bool? inBudget,
    bool? budgetReview,
  }) async {
    try {
      final res = await _client
          .patch(
            Uri.parse('$_baseUrl/expenses/$id'),
            headers: _headers,
            body: jsonEncode({
              'merchant': merchant,
              'category': category,
              'is_labeled': true,
              // Only sent when a budget decision is being synced, so plain label
              // edits never disturb a payment's budget inclusion.
              if (inBudget != null) 'in_budget': inBudget,
              if (budgetReview != null) 'budget_review': budgetReview,
            }),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (e, st) {
      _reportUnexpected(e, st);
      return false;
    }
  }
}

/// Reports server errors (HTTP 5xx) to Sentry without changing behaviour:
/// callers still see the response and fall back as before. Only the method
/// and a scrubbed path are sent — ids become {id} and the query string is
/// dropped — never headers, bodies or amounts.
class ReportingClient extends http.BaseClient {
  ReportingClient(this._inner);
  final http.Client _inner;

  static const _routeWords = {'dismiss', 'status'};

  /// The route with everything user-specific removed: only the first segment
  /// and fixed route words survive; ids, categories and merchant names in the
  /// path ("/recurring/dismiss/Netflix") become {x}; the query is dropped.
  static String scrubPath(Uri url) {
    final route = url.pathSegments
        .asMap()
        .entries
        .map((e) =>
            e.key == 0 || _routeWords.contains(e.value) ? e.value : '{x}')
        .join('/');
    return '/$route';
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final res = await _inner.send(request);
    if (res.statusCode >= 500) {
      Sentry.captureMessage(
        'API ${res.statusCode} on ${request.method} ${scrubPath(request.url)}',
        level: SentryLevel.error,
      );
    }
    return res;
  }
}
