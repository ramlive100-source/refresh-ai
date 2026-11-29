import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:refresh_ai_flutter/core/network/api_client.dart';

class SseEvent {
  const SseEvent({required this.event, required this.data});

  final String event;
  final Map<String, dynamic> data;
}

class SseCancelToken {
  http.Client? _client;
  void Function()? _onCancel;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void attach(http.Client client, {void Function()? onCancel}) {
    _onCancel = onCancel;
    if (_cancelled) {
      client.close();
      onCancel?.call();
    } else {
      _client = client;
    }
  }

  void cancel() {
    _cancelled = true;
    _onCancel?.call();
    _onCancel = null;
    _client?.close();
    _client = null;
  }
}

Stream<SseEvent> streamSsePost({
  required ApiClient apiClient,
  required String path,
  required Map<String, dynamic> body,
  required SseCancelToken cancelToken,
}) {
  final out = StreamController<SseEvent>();
  final streamClient = apiClient.createStreamClient();
  StreamSubscription<String>? lineSub;
  var closed = false;

  Future<void> finish() async {
    if (closed) return;
    closed = true;
    final sub = lineSub;
    lineSub = null;
    if (!out.isClosed) {
      unawaited(out.close());
    }
    streamClient.close();
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  cancelToken.attach(streamClient, onCancel: () {
    unawaited(finish());
  });

  out.onCancel = () {
    cancelToken.cancel();
  };

  unawaited(() async {
    try {
      final response = await apiClient.openStream(
        path: path,
        body: body,
        streamClient: streamClient,
      );
      if (cancelToken.isCancelled || closed) {
        await finish();
        return;
      }

      String currentEvent = 'message';
      final dataBuffer = StringBuffer();
      final done = Completer<void>();

      void emitBufferedIfReady() {
        if (dataBuffer.isEmpty || out.isClosed) return;
        final rawData = dataBuffer.toString().trim();
        dataBuffer.clear();
        var decoded = <String, dynamic>{};
        try {
          final parsed = jsonDecode(rawData);
          if (parsed is Map<String, dynamic>) {
            decoded = parsed;
          }
        } catch (_) {}
        out.add(SseEvent(event: currentEvent, data: decoded));
        currentEvent = 'message';
      }

      lineSub = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (cancelToken.isCancelled || closed) return;
              if (line.isEmpty) {
                emitBufferedIfReady();
                return;
              }
              if (line.startsWith('event:')) {
                currentEvent = line.substring(6).trim();
              } else if (line.startsWith('data:')) {
                if (dataBuffer.isNotEmpty) dataBuffer.write('\n');
                dataBuffer.write(line.substring(5).trim());
              }
            },
            onError: (Object err, StackTrace st) {
              if (!cancelToken.isCancelled && !out.isClosed) {
                final mapped = err is ApiException
                    ? err
                    : ApiException(
                        statusCode: 0,
                        code: 'stream_interrupted',
                        message: 'Streaming connection interrupted ($err).',
                      );
                out.addError(mapped, st);
              }
              if (!done.isCompleted) done.complete();
            },
            onDone: () {
              if (!cancelToken.isCancelled) {
                emitBufferedIfReady();
              }
              if (!done.isCompleted) done.complete();
            },
            cancelOnError: true,
          );

      await done.future;
    } catch (err, st) {
      if (!cancelToken.isCancelled && !out.isClosed) {
        out.addError(err, st);
      }
    } finally {
      await finish();
    }
  }());

  return out.stream;
}

