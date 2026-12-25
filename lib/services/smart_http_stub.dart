import 'dart:convert';

import 'package:http/http.dart' as http;

class SmartHttpResponse {
  const SmartHttpResponse({
    required this.statusCode,
    required this.headers,
    required this.body,
  });

  final int statusCode;
  final Map<String, String> headers;
  final String body;
}

Future<SmartHttpResponse> smartGetResponseImpl(
  Uri uri, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 12),
  int httpProxyPort = 10809,
}) async {
  final res = await http.get(uri, headers: headers).timeout(timeout);
  return SmartHttpResponse(
    statusCode: res.statusCode,
    headers: res.headers,
    body: utf8.decode(res.bodyBytes, allowMalformed: true),
  );
}

Future<SmartHttpResponse> smartPostResponseImpl(
  Uri uri, {
  Map<String, String> headers = const {},
  required String body,
  Duration timeout = const Duration(seconds: 7),
  int httpProxyPort = 10809,
}) async {
  final res = await http.post(uri, headers: headers, body: body).timeout(timeout);
  return SmartHttpResponse(
    statusCode: res.statusCode,
    headers: res.headers,
    body: utf8.decode(res.bodyBytes, allowMalformed: true),
  );
}

Future<String?> smartGetStringImpl(
  String url, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 8),
  int httpProxyPort = 10809,
}) async {
  return null;
}
