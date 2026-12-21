import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:web/web.dart' as web;

/// The Fetch API, which streams a response as it arrives, so a pull's
/// progress shows in a browser as on desktop.
HttpClientAdapter streamingAdapter() => FetchAdapter();

/// Whether the user refused this page access to local addresses: Chrome's
/// Local Network Access permission, named `loopback-network` for 127.0.0.1
/// since Chrome 145 and `local-network-access` before. False when the browser
/// knows neither name.
Future<bool> localNetworkDenied() async {
  for (final name in const ['loopback-network', 'local-network-access']) {
    try {
      final status = await web.window.navigator.permissions.query({'name': name}.jsify()! as JSObject).toDart;
      return status.state == 'denied';
    } catch (_) {
      // Not a permission this browser knows.
    }
  }
  return false;
}

/// A dio adapter over `fetch`: the body is read chunk by chunk from the
/// response's stream, and cancelling (the request's cancel token, or the
/// subscription to the body) aborts the request.
class FetchAdapter implements HttpClientAdapter {
  final _open = <web.AbortController>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final abort = web.AbortController();
    _open.add(abort);
    var cancelled = false;
    unawaited(
      cancelFuture?.whenComplete(() {
        cancelled = true;
        abort.abort();
      }),
    );

    Uint8List? body;
    if (requestStream != null) {
      final b = BytesBuilder(copy: false);
      await for (final chunk in requestStream) {
        b.add(chunk);
      }
      body = b.takeBytes();
    }
    final headers = web.Headers();
    options.headers.forEach((key, value) {
      if (value != null) headers.append(key, '$value');
    });

    // As on desktop, receiveTimeout bounds the wait for the response.
    // connectTimeout cannot apply: fetch resolves only once the answer's
    // headers arrive, so it would also cut off a slow answer, such as the
    // smoke test of a large model, which loads it first (step B8). A refused
    // connection to this computer fails at once anyway.
    final receiveTimeout = options.receiveTimeout;
    var timedOut = false;
    final timer = receiveTimeout == null || receiveTimeout <= Duration.zero
        ? null
        : Timer(receiveTimeout, () {
            timedOut = true;
            abort.abort();
          });

    final web.Response response;
    try {
      response = await web.window
          .fetch(
            options.uri.toString().toJS,
            web.RequestInit(method: options.method, headers: headers, body: body?.toJS, signal: abort.signal),
          )
          .toDart;
    } catch (e) {
      _open.remove(abort);
      if (timedOut) {
        throw DioException.receiveTimeout(timeout: receiveTimeout!, requestOptions: options, error: e);
      }
      if (cancelled) throw DioException.requestCancelled(requestOptions: options, reason: 'Cancelled');
      // A refused connection, a CORS refusal and a Local Network Access
      // refusal all look the same to the page: a TypeError.
      throw DioException.connectionError(requestOptions: options, reason: '$e', error: e);
    } finally {
      timer?.cancel();
    }

    final responseHeaders = <String, List<String>>{
      for (final name in const ['content-type', 'content-length'])
        if (response.headers.get(name) case final value?) name: [value],
    };
    return ResponseBody(
      _read(response, abort),
      response.status,
      statusMessage: response.statusText,
      headers: responseHeaders,
    );
  }

  Stream<Uint8List> _read(web.Response response, web.AbortController abort) {
    final stream = response.body;
    if (stream == null) {
      _open.remove(abort);
      return const Stream.empty();
    }
    final reader = stream.getReader() as web.ReadableStreamDefaultReader;
    var done = false;
    late final StreamController<Uint8List> controller;
    Future<void> pump() async {
      try {
        while (!done) {
          final result = await reader.read().toDart;
          if (result.done) break;
          controller.add((result.value! as JSUint8Array).toDart);
        }
      } catch (e) {
        if (!done) controller.addError(e);
      } finally {
        done = true;
        _open.remove(abort);
        unawaited(controller.close());
      }
    }

    controller = StreamController<Uint8List>(
      onListen: pump,
      onCancel: () {
        if (done) return;
        done = true;
        abort.abort();
      },
    );
    return controller.stream;
  }

  @override
  void close({bool force = false}) {
    if (!force) return;
    for (final abort in _open.toList()) {
      abort.abort();
    }
    _open.clear();
  }
}
