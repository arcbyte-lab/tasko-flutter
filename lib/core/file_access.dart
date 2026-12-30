import 'dart:convert';

import 'package:http/http.dart' as http;

/// The API's address and the viewer's token, set at sign-in. Files are loaded
/// outside `HttpTasksApi`, by the image widgets and by other apps, and Tasko
/// checks who asks for them (v2-A79).
({String baseUrl, String token})? fileAccess;

/// What loading [url] must send: the token for a file Tasko keeps, and
/// nothing for any other address.
Map<String, String> fileHeaders(String url) {
  final access = fileAccess;
  return access != null && url.startsWith('${access.baseUrl}/media/files/')
      ? {'authorization': 'Bearer ${access.token}'}
      : const {};
}

/// The address another app can open. It can't show a login, so a file Tasko
/// keeps gets a link that lasts a minute. Throws when Tasko refuses.
Future<Uri> addressForOtherApps(String url, {http.Client? client}) async {
  final headers = fileHeaders(url);
  if (headers.isEmpty) return Uri.parse(url);
  final ask = Uri.parse('$url/link');
  final res =
      await (client?.post(ask, headers: headers) ??
          http.post(ask, headers: headers));
  if (res.statusCode != 200) throw Exception('link ${res.statusCode}');
  return Uri.parse((jsonDecode(res.body) as Map)['url'] as String);
}
