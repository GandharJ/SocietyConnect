import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// All calls to the backend go through this class.
class Api {
  Api(this.baseUrl);

  final String baseUrl;
  String? _token;

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    request.headers['Content-Type'] = 'application/json';
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      final streamed = await request.send().timeout(const Duration(seconds: 10));
      response = await http.Response.fromStream(streamed);
    } catch (_) {
      throw ApiException('Cannot reach the server at $baseUrl');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.body.isEmpty ? null : jsonDecode(response.body);
    }
    if (response.statusCode == 401) {
      throw ApiException(_token == null
          ? 'Wrong phone number or password'
          : 'Session expired. Please log in again.');
    }
    if (response.statusCode == 429) {
      throw ApiException('Too many attempts. Wait a minute.');
    }
    String message = 'Request failed (${response.statusCode})';
    try {
      message = jsonDecode(response.body)['error'] ?? message;
    } catch (_) {}
    throw ApiException(message);
  }

  /// Logs in and returns the user's name and role.
  Future<Map<String, dynamic>> login(String phone, String password) async {
    _token = null;
    final result = await _send(
        'POST', '/auth/login', {'phone': phone, 'password': password});
    _token = result['accessToken'];
    return await _send('GET', '/me');
  }

  Future<void> changePassword(String current, String next) => _send(
      'POST', '/me/password',
      {'currentPassword': current, 'newPassword': next});

  // ---- Admin ----
  Future<List<dynamic>> adminFlats() async => await _send('GET', '/admin/flats');

  Future<void> addFlat(String number) =>
      _send('POST', '/admin/flats', {'number': number});

  Future<List<dynamic>> residents() async =>
      await _send('GET', '/admin/residents');

  Future<void> addResident(
          String name, String phone, int flatId, String password) =>
      _send('POST', '/admin/residents', {
        'name': name,
        'phone': phone,
        'flatId': flatId,
        'password': password
      });

  Future<void> setResidentActive(int id, bool active) =>
      _send('POST', '/admin/residents/$id/${active ? 'activate' : 'deactivate'}');

  // ---- Notices ----
  Future<List<dynamic>> notices() async => await _send('GET', '/notices');

  Future<void> addNotice(String title, String body) =>
      _send('POST', '/admin/notices', {'title': title, 'body': body});

  Future<void> deleteNotice(int id) => _send('DELETE', '/admin/notices/$id');

  // ---- Complaints ----
  Future<List<dynamic>> complaints() async => await _send('GET', '/complaints');

  Future<Map<String, dynamic>> complaint(int id) async =>
      await _send('GET', '/complaints/$id');

  Future<void> addComplaint(String category, String title, String description) =>
      _send('POST', '/complaints',
          {'category': category, 'title': title, 'description': description});

  Future<void> addComment(int id, String text) =>
      _send('POST', '/complaints/$id/comments', {'text': text});

  Future<void> setComplaintStatus(int id, String status) =>
      _send('POST', '/admin/complaints/$id/status', {'status': status});

  // ---- Maintenance bills ----
  Future<List<dynamic>> myBills() async => await _send('GET', '/bills');

  Future<Map<String, dynamic>> billingSettings() async =>
      await _send('GET', '/admin/billing/settings');

  Future<void> setMonthlyAmount(num amount) =>
      _send('PUT', '/admin/billing/settings', {'amount': amount});

  Future<Map<String, dynamic>> generateBills(int year, int month) async =>
      await _send('POST', '/admin/bills/generate', {'year': year, 'month': month});

  Future<List<dynamic>> adminBills(int year, int month, bool unpaidOnly) async =>
      await _send('GET',
          '/admin/bills?year=$year&month=$month${unpaidOnly ? '&unpaid=true' : ''}');

  /// paidOn is yyyy-MM-dd, or null for today.
  Future<void> payBill(int id, String method, String? paidOn) => _send(
      'POST', '/admin/bills/$id/pay', {'method': method, 'paidOn': paidOn});

  Future<void> setBillAmount(int id, num amount) =>
      _send('POST', '/admin/bills/$id/amount', {'amount': amount});

  // ---- Visitor passes ----
  Future<List<dynamic>> myPasses() async => await _send('GET', '/passes');

  Future<Map<String, dynamic>> createPass(String guestName, String phone,
          String validFrom, String validTo, int maxUses) async =>
      await _send('POST', '/passes', {
        'guestName': guestName,
        'phone': phone,
        'validFrom': validFrom,
        'validTo': validTo,
        'maxUses': maxUses,
      });

  Future<void> cancelPass(int id) => _send('POST', '/passes/$id/cancel');

  Future<Map<String, dynamic>> lookupPass(String code) async =>
      await _send('GET', '/passes/lookup/$code');

  Future<void> redeemPass(String code) =>
      _send('POST', '/passes/redeem', {'code': code});

  Future<List<dynamic>> visitors() async => await _send('GET', '/visitors');

  Future<List<dynamic>> flats() async => await _send('GET', '/flats');

  Future<void> addVisitor(
          int flatId, String name, String phone, String purpose) =>
      _send('POST', '/visitors',
          {'flatId': flatId, 'name': name, 'phone': phone, 'purpose': purpose});

  /// action is approve, reject, checkin or checkout.
  Future<void> act(int visitorId, String action) =>
      _send('POST', '/visitors/$visitorId/$action');
}
