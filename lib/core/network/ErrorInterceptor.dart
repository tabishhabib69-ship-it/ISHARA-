import 'package:dio/dio.dart';

class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final code = err.response?.statusCode;

    if (err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.receiveTimeout) {
      handler.next(err);
      return;
    }

    if (err.type == DioExceptionType.connectionError) {
      handler.next(err);
      return;
    }

    switch (code) {
      case 400:
      case 403:
      case 404:
      case 429:
      case 500:
      case 503:
        handler.next(err);
        break;
      default:
        handler.next(err);
    }
  }
}