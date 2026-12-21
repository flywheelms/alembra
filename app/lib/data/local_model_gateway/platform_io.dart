import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// dart:io's client, which streams responses.
HttpClientAdapter streamingAdapter() => IOHttpClientAdapter();

/// Only browsers ask permission to reach a local address.
Future<bool> localNetworkDenied() async => false;
