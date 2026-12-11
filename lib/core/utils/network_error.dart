import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

String friendlyNetworkError(Object e) {
  if (e is SocketException ||
      e is TimeoutException ||
      e is http.ClientException ||
      e.toString().contains('Failed host lookup') ||
      e.toString().contains('SocketException')) {
    return 'No internet connection. Please check your network and try again.';
  }
  return 'Something went wrong. Please try again.';
}
