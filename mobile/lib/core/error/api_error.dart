/// Типизированная ошибка API по контракту docs/tz/50-api.md и backend/pkg/apierr.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.fields = const {},
    this.requestId,
    this.statusCode,
  });

  final String code;
  final String message;
  final Map<String, String> fields;
  final String? requestId;
  final int? statusCode;

  factory ApiException.fromJson(Map<String, dynamic> json, {int? statusCode}) {
    final errObj = json['error'];
    final map = errObj is Map<String, dynamic> ? errObj : json;
    final rawFields = map['fields'];
    final parsedFields = <String, String>{};
    if (rawFields is Map) {
      for (final entry in rawFields.entries) {
        parsedFields[entry.key.toString()] = entry.value.toString();
      }
    }
    return ApiException(
      code: (map['code'] ?? 'INTERNAL').toString(),
      message: (map['message'] ?? 'Ошибка запроса').toString(),
      fields: parsedFields,
      requestId: map['requestId']?.toString(),
      statusCode: statusCode,
    );
  }

  String? fieldError(String key) => fields[key];

  @override
  String toString() => '$code: $message';
}
