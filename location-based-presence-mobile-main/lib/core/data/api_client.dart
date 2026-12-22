part of '../../main.dart';

class ApiClient {
  ApiClient({required String baseUrl, this.token})
    : baseUrl = normalisasiBaseApiMobile(baseUrl);

  final String baseUrl;
  final String? token;

  Future<dynamic> get(String path) => _send('GET', path);

  Future<dynamic> post(String path, {Map<String, dynamic>? body}) =>
      _send('POST', path, body: body);

  Future<dynamic> put(String path, {Map<String, dynamic>? body}) =>
      _send('PUT', path, body: body);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final client = http.Client();
    try {
      final request = http.Request(method, _uri(path))
        ..headers['Accept'] = 'application/json';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }

      final response = await http.Response.fromStream(
        await client.send(request).timeout(const Duration(seconds: 30)),
      );
      final payload = _decode(response.body);
      if (response.statusCode >= 400) {
        throw ApiException.fromPayload(
          payload,
          statusCode: response.statusCode,
        );
      }
      return payload;
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet.',
      );
    } on TimeoutException {
      throw ApiException('Server tidak merespons. Coba lagi beberapa saat.');
    } on FormatException {
      throw ApiException('Respons server tidak dapat dibaca. Coba lagi nanti.');
    } finally {
      client.close();
    }
  }

  Future<dynamic> multipartLeave(
    Map<String, String> fields,
    PickedDocument? document,
  ) async {
    final client = http.Client();
    try {
      final request = http.MultipartRequest('POST', _uri('/pengajuan-izin'))
        ..headers['Accept'] = 'application/json';
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      request.fields.addAll(fields);
      if (document != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'dokumen',
            document.bytes,
            filename: document.name,
          ),
        );
      }

      final response = await http.Response.fromStream(
        await client.send(request).timeout(const Duration(seconds: 30)),
      );
      final payload = _decode(response.body);
      if (response.statusCode >= 400) {
        throw ApiException.fromPayload(
          payload,
          statusCode: response.statusCode,
        );
      }
      return payload;
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw ApiException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet.',
      );
    } on TimeoutException {
      throw ApiException('Server tidak merespons. Coba lagi beberapa saat.');
    } on FormatException {
      throw ApiException('Respons server tidak dapat dibaca. Coba lagi nanti.');
    } finally {
      client.close();
    }
  }

  dynamic _decode(String body) =>
      body.isEmpty ? <String, dynamic>{} : jsonDecode(body);

  Uri _uri(String path) {
    final root = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$root$path');
  }
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  factory ApiException.fromPayload(dynamic payload, {int? statusCode}) {
    if (payload is Map) {
      final errors = payload['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final first = errors.values.first;
        if (first is List && first.isNotEmpty) {
          return ApiException(first.first.toString(), statusCode: statusCode);
        }
      }
      return ApiException(
        payload['pesan']?.toString() ??
            payload['message']?.toString() ??
            'Permintaan gagal.',
        statusCode: statusCode,
      );
    }
    return ApiException('Permintaan gagal.', statusCode: statusCode);
  }

  @override
  String toString() => message;
}
