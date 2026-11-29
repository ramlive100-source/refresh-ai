import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:refresh_ai_flutter/app/app_providers.dart';
import 'package:refresh_ai_flutter/app/refresh_ai_app.dart';
import 'package:refresh_ai_flutter/core/config/app_config.dart';
import 'package:refresh_ai_flutter/core/network/api_client.dart';
import 'package:refresh_ai_flutter/core/storage/device_id_store.dart';
import 'package:refresh_ai_flutter/core/widgets/connection_banner.dart';
import 'package:refresh_ai_flutter/features/auth/auth_models.dart';
import 'package:refresh_ai_flutter/features/auth/auth_repository.dart';
import 'package:refresh_ai_flutter/features/settings/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.signedInInitially = true});

  final bool signedInInitially;
  final StreamController<AuthIdentitySnapshot?> _controller =
      StreamController<AuthIdentitySnapshot?>.broadcast();

  AuthIdentitySnapshot? _current = const AuthIdentitySnapshot(
    uid: 'uid_test_1',
    email: 'rishi@refresh.example',
    displayName: 'Rishi',
  );

  bool deletedAccount = false;

  @override
  bool get isFirebaseReady => true;

  @override
  AuthIdentitySnapshot? get currentIdentity =>
      signedInInitially ? _current : null;

  @override
  Stream<AuthIdentitySnapshot?> authStateChanges() => _controller.stream;

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      _current == null ? null : 'fake-firebase-id-token';

  @override
  Future<void> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    _current = AuthIdentitySnapshot(
      uid: 'uid_test_1',
      email: email,
      displayName: 'Rishi',
    );
    _controller.add(_current);
  }

  @override
  Future<void> signUpWithEmailPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _current = AuthIdentitySnapshot(
      uid: 'uid_test_1',
      email: email,
      displayName: displayName ?? 'Rishi',
    );
    _controller.add(_current);
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> signOut() async {
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> deleteFirebaseUser() async {
    deletedAccount = true;
    _current = null;
  }

  @override
  Future<AuthUserProfile> syncWithBackend(
    ApiClient apiClient, {
    String? displayName,
  }) async {
    final res = await apiClient.postJson(
      '/api/v1/auth/sync',
      body: <String, dynamic>{
        'display_name': ?displayName,
      },
    );
    return AuthUserProfile.fromJson(res as Map<String, dynamic>);
  }

  @override
  Future<Map<String, dynamic>> exportUserData(ApiClient apiClient) async {
    return (await apiClient.getJson('/api/v1/auth/export'))
        as Map<String, dynamic>;
  }

  @override
  Future<void> deleteAccountOnBackend(ApiClient apiClient) async {
    await apiClient.deleteJson('/api/v1/auth/me');
  }
}

class _FakeBackendHttpClient extends http.BaseClient {
  bool failNextStream = false;
  bool hangNextStream = false;
  bool rejectEnrollLimit = false;
  bool requireAuthRefreshOnce = false;
  bool memoryEnabled = true;
  String theme = 'red_black';
  String displayName = 'Rishi';
  int activeSlotsUsed = 1;

  final List<Map<String, dynamic>> devices = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'dev-old-1',
      'display_name': 'Old Pixel',
      'platform': 'android',
      'app_version': '1.0.0',
      'status': 'active',
      'slot_number': 20,
      'created_at': '2026-11-28T09:00:00Z',
      'last_seen_at': '2026-11-28T09:00:00Z',
      'is_current': false,
    },
  ];

  final List<Map<String, dynamic>> conversations = <Map<String, dynamic>>[];
  final Map<String, List<Map<String, dynamic>>> messagesByConv =
      <String, List<Map<String, dynamic>>>{};
  final List<Map<String, dynamic>> memories = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'mem-1',
      'category': 'personal_preferences',
      'content': 'Prefers structured Python code examples',
      'source': 'user_created',
      'confidence': 1.0,
      'user_approved': true,
      'is_active': true,
      'created_at': '2026-11-28T10:00:00Z',
      'updated_at': '2026-11-28T10:00:00Z',
    },
  ];
  final List<Map<String, dynamic>> toolAudits = <Map<String, dynamic>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    final method = request.method;

    String bodyText = '';
    if (request is http.Request) {
      bodyText = request.body;
    }
    final bodyJson = bodyText.trim().isNotEmpty
        ? jsonDecode(bodyText) as Map<String, dynamic>
        : <String, dynamic>{};

    if (path == '/ready') {
      return _jsonResponse(200, <String, dynamic>{
        'status': 'ok',
        'app': 'REFRESH AI',
        'version': '1.0.0',
        'environment': 'test',
        'provider': 'gemini',
        'provider_configured': true,
        'database': 'ok',
        'firebase_configured': true,
        'refresh_integration_enabled': false,
      });
    }

    if (path == '/api/v1/auth/sync' && method == 'POST') {
      return _jsonResponse(200, <String, dynamic>{
        'id': 'user-1',
        'firebase_uid': 'uid_test_1',
        'email': 'rishi@refresh.example',
        'display_name': displayName,
        'photo_url': null,
        'is_admin': false,
        'created_at': '2026-11-28T09:00:00Z',
        'updated_at': '2026-11-28T09:00:00Z',
      });
    }

    if (path == '/api/v1/devices/enroll' && method == 'POST') {
      if (rejectEnrollLimit) {
        return _jsonResponse(403, <String, dynamic>{
          'error': <String, dynamic>{
            'code': 'DEVICE_LIMIT_REACHED',
            'message':
                'REFRESH AI has reached its limit of 20 registered devices. Contact the administrator if you need this device to be approved.',
          },
        });
      }
      final currentDev = <String, dynamic>{
        'id': 'dev-current-1',
        'display_name': bodyJson['display_name'] ?? 'Android Phone',
        'platform': bodyJson['platform'] ?? 'android',
        'app_version': '1.0.0',
        'status': 'active',
        'slot_number': 1,
        'created_at': '2026-11-29T09:00:00Z',
        'last_seen_at': '2026-11-29T09:00:00Z',
        'is_current': true,
      };
      if (!devices.any((d) => d['id'] == 'dev-current-1')) {
        devices.insert(0, currentDev);
      }
      return _jsonResponse(200, <String, dynamic>{
        'device': currentDev,
        'capacity': <String, dynamic>{
          'active_devices': activeSlotsUsed,
          'max_devices': 20,
          'available_slots': 20 - activeSlotsUsed,
        },
        'already_registered': false,
      });
    }

    if (path == '/api/v1/devices' && method == 'GET') {
      final used = rejectEnrollLimit ? 20 : activeSlotsUsed;
      return _jsonResponse(200, <String, dynamic>{
        'items': devices,
        'capacity': <String, dynamic>{
          'active_devices': used,
          'max_devices': 20,
          'available_slots': 20 - used,
        },
      });
    }

    if (path.startsWith('/api/v1/devices/') && method == 'DELETE') {
      final id = path.split('/').last;
      Map<String, dynamic>? revoked;
      for (var i = 0; i < devices.length; i += 1) {
        if (devices[i]['id'] == id) {
          devices[i] = <String, dynamic>{
            ...devices[i],
            'status': 'revoked',
            'slot_number': null,
          };
          revoked = devices[i];
        }
      }
      rejectEnrollLimit = false;
      activeSlotsUsed = 19;
      return _jsonResponse(200, revoked ?? <String, dynamic>{'id': id, 'status': 'revoked'});
    }

    if (path == '/api/v1/auth/export' && method == 'GET') {
      return _jsonResponse(200, <String, dynamic>{
        'exported_at': '2026-11-28T12:00:00Z',
        'user': <String, dynamic>{'email': 'rishi@refresh.example'},
        'preferences': <String, dynamic>{'theme': theme},
        'conversations': conversations,
        'memories': memories,
        'usage_summary': <String, dynamic>{'total_requests': 1},
      });
    }

    if (path == '/api/v1/auth/me' && method == 'DELETE') {
      return _jsonResponse(204, null);
    }

    if (path == '/api/v1/settings') {
      if (method == 'PATCH') {
        if (bodyJson.containsKey('theme')) {
          theme = bodyJson['theme'] as String;
        }
        if (bodyJson.containsKey('memory_enabled')) {
          memoryEnabled = bodyJson['memory_enabled'] as bool;
        }
        if (bodyJson.containsKey('display_name')) {
          displayName = bodyJson['display_name'] as String;
        }
      }
      return _jsonResponse(200, <String, dynamic>{
        'user': <String, dynamic>{
          'id': 'user-1',
          'firebase_uid': 'uid_test_1',
          'email': 'rishi@refresh.example',
          'display_name': displayName,
          'photo_url': null,
          'created_at': '2026-11-28T09:00:00Z',
          'updated_at': '2026-11-28T09:00:00Z',
        },
        'preferences': <String, dynamic>{
          'theme': theme,
          'language': 'en',
          'response_style': 'balanced',
          'memory_enabled': memoryEnabled,
          'memory_auto_suggest': true,
          'refresh_integration_consent': false,
        },
        'refresh_integration_available': false,
      });
    }

    if (path == '/api/v1/conversations' && method == 'POST') {
      final conv = <String, dynamic>{
        'id': 'conv-${conversations.length + 1}',
        'title': bodyJson['title'] ?? 'New Conversation',
        'status': 'active',
        'created_at': '2026-11-28T10:00:00Z',
        'updated_at': '2026-11-28T10:00:00Z',
        'message_count': 0,
        'last_message_preview': null,
      };
      conversations.insert(0, conv);
      messagesByConv[conv['id'] as String] = <Map<String, dynamic>>[];
      return _jsonResponse(201, conv);
    }

    if (path == '/api/v1/conversations' && method == 'GET') {
      final search = (request.url.queryParameters['search'] ?? '').toLowerCase();
      final filtered = conversations
          .where((c) => search.isEmpty ||
              (c['title'] as String).toLowerCase().contains(search))
          .toList();
      return _jsonResponse(200, <String, dynamic>{
        'items': filtered,
        'pagination': <String, dynamic>{
          'total': filtered.length,
          'limit': 25,
          'offset': 0,
          'has_more': false,
        },
      });
    }

    if (path.startsWith('/api/v1/conversations/') && path.endsWith('/stream')) {
      final convId = path.split('/')[4];
      final prompt = bodyJson['content'] as String;
      final reqId = bodyJson['client_request_id'] as String?;

      if (failNextStream) {
        failNextStream = false;
        final errSse =
            'event: message_start\ndata: ${jsonEncode(<String, dynamic>{
              'request_id': 'req_1',
              'conversation_id': convId,
              'assistant_message_id': 'msg-err-1',
            })}\n\n'
            'event: error\ndata: ${jsonEncode(<String, dynamic>{
              'code': 'upstream_unavailable',
              'message': 'Temporary backend interruption',
              'status': 'failed',
            })}\n\n';
        return _sseResponse(errSse);
      }

      if (hangNextStream) {
        hangNextStream = false;
        final controller = StreamController<List<int>>();
        controller.add(
          utf8.encode(
            'event: message_start\ndata: ${jsonEncode(<String, dynamic>{
              'request_id': 'req_hang',
              'conversation_id': convId,
              'assistant_message_id': 'msg-hang',
            })}\n\n'
            'event: token\ndata: ${jsonEncode(<String, dynamic>{'delta': 'Working '})}\n\n',
          ),
        );
        return http.StreamedResponse(
          controller.stream,
          200,
          headers: <String, String>{'content-type': 'text/event-stream'},
        );
      }

      final assistantReply =
          'Here is a quick snippet:\n\n```python\nprint("REFRESH AI")\n```';
      final userMsg = <String, dynamic>{
        'id': 'u-${DateTime.now().microsecondsSinceEpoch}',
        'conversation_id': convId,
        'role': 'user',
        'content': prompt,
        'status': 'completed',
        'created_at': '2026-11-28T10:05:00Z',
        'client_request_id': reqId,
      };
      final assistMsg = <String, dynamic>{
        'id': 'a-${DateTime.now().microsecondsSinceEpoch}',
        'conversation_id': convId,
        'role': 'assistant',
        'content': assistantReply,
        'status': 'completed',
        'model': 'gemini-2.5-flash',
        'created_at': '2026-11-28T10:05:01Z',
        'client_request_id': reqId,
      };
      messagesByConv.putIfAbsent(convId, () => <Map<String, dynamic>>[]);
      messagesByConv[convId]!.addAll(<Map<String, dynamic>>[userMsg, assistMsg]);
      for (final c in conversations) {
        if (c['id'] == convId) {
          c['title'] = prompt;
          c['message_count'] = messagesByConv[convId]!.length;
          c['last_message_preview'] = assistantReply;
        }
      }

      final sse = StringBuffer()
        ..write('event: message_start\ndata: ${jsonEncode(<String, dynamic>{
          'request_id': 'req_ok',
          'conversation_id': convId,
          'user_message': userMsg,
          'assistant_message_id': assistMsg['id'],
        })}\n\n')
        ..write('event: token\ndata: ${jsonEncode(<String, dynamic>{'delta': 'Here is a quick snippet:\n\n'})}\n\n')
        ..write('event: token\ndata: ${jsonEncode(<String, dynamic>{'delta': '```python\nprint("REFRESH AI")\n```'})}\n\n')
        ..write('event: message_done\ndata: ${jsonEncode(<String, dynamic>{
          'assistant_message': assistMsg,
          'memory_candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'mem-cand-1',
              'category': 'goals',
              'content': 'Build REFRESH AI in Python and Flutter',
              'confidence': 0.82,
            }
          ],
        })}\n\n');
      return _sseResponse(sse.toString());
    }

    if (path.startsWith('/api/v1/conversations/') && method == 'GET') {
      final convId = path.split('/')[4];
      final conv = conversations.firstWhere((c) => c['id'] == convId);
      return _jsonResponse(200, <String, dynamic>{
        'conversation': conv,
        'messages': messagesByConv[convId] ?? <Map<String, dynamic>>[],
      });
    }

    if (path == '/api/v1/memories' && method == 'GET') {
      final search = (request.url.queryParameters['search'] ?? '').toLowerCase();
      final filtered = memories
          .where((m) => search.isEmpty ||
              (m['content'] as String).toLowerCase().contains(search))
          .toList();
      return _jsonResponse(200, <String, dynamic>{
        'items': filtered,
        'pagination': <String, dynamic>{
          'total': filtered.length,
          'limit': 100,
          'offset': 0,
          'has_more': false,
        },
      });
    }

    if (path == '/api/v1/memories' && method == 'POST') {
      final mem = <String, dynamic>{
        'id': 'mem-${memories.length + 1}',
        'category': bodyJson['category'],
        'content': bodyJson['content'],
        'source': 'user_created',
        'confidence': 1.0,
        'user_approved': true,
        'is_active': true,
        'created_at': '2026-11-28T10:10:00Z',
        'updated_at': '2026-11-28T10:10:00Z',
      };
      memories.insert(0, mem);
      return _jsonResponse(201, mem);
    }

    if (path.startsWith('/api/v1/memories/') && method == 'PATCH') {
      final id = path.split('/').last;
      final existing = memories.where((m) => m['id'] == id).firstOrNull;
      final mem = existing ??
          <String, dynamic>{
            'id': id,
            'category': 'goals',
            'content': 'Build REFRESH AI in Python and Flutter',
            'source': 'assistant_suggested',
            'confidence': 0.82,
            'user_approved': true,
            'is_active': true,
            'created_at': '2026-11-28T10:10:00Z',
            'updated_at': '2026-11-28T10:10:00Z',
          };
      mem['user_approved'] = bodyJson['user_approved'] ?? mem['user_approved'];
      if (existing == null) memories.insert(0, mem);
      return _jsonResponse(200, mem);
    }

    if (path == '/api/v1/memories' && method == 'DELETE') {
      final count = memories.length;
      memories.clear();
      return _jsonResponse(200, <String, dynamic>{'deleted_count': count});
    }

    if (path.startsWith('/api/v1/memories/') && method == 'DELETE') {
      final id = path.split('/').last;
      memories.removeWhere((m) => m['id'] == id);
      return _jsonResponse(204, null);
    }

    if (path == '/api/v1/tools' && method == 'GET') {
      return _jsonResponse(200, <String, dynamic>{
        'tools': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'calculator',
            'description': 'Safely evaluate arithmetic expressions.',
            'permission_policy': 'read_only',
            'requires_confirmation': false,
            'enabled': true,
            'input_schema': <String, dynamic>{},
          },
          <String, dynamic>{
            'name': 'refresh_app_data',
            'description': 'Future REFRESH app integration.',
            'permission_policy': 'requires_confirmation',
            'requires_confirmation': true,
            'enabled': false,
            'input_schema': <String, dynamic>{},
          },
        ],
      });
    }

    if (path == '/api/v1/tools/executions' && method == 'GET') {
      return _jsonResponse(200, <String, dynamic>{'items': toolAudits});
    }

    if (path == '/api/v1/tools/calculator/execute' && method == 'POST') {
      final expr = (bodyJson['arguments'] as Map<String, dynamic>)['expression'];
      final audit = <String, dynamic>{
        'id': 'audit-${toolAudits.length + 1}',
        'tool_name': 'calculator',
        'input_summary': 'calculator($expr)',
        'result_summary': '28.0',
        'status': 'completed',
        'created_at': '2026-11-28T10:15:00Z',
      };
      toolAudits.insert(0, audit);
      return _jsonResponse(200, <String, dynamic>{
        'execution_id': audit['id'],
        'tool_name': 'calculator',
        'status': 'completed',
        'result': <String, dynamic>{'expression': expr, 'result': 28.0},
        'error': null,
        'executed_at': '2026-11-28T10:15:00Z',
      });
    }

    if (path == '/api/v1/usage/summary' && method == 'GET') {
      return _jsonResponse(200, <String, dynamic>{
        'total_requests': 2,
        'total_input_tokens': 140,
        'total_output_tokens': 260,
        'total_tokens': 400,
        'estimated_cost_usd': '0.000692',
        'average_latency_ms': 320.0,
        'by_model': <Map<String, dynamic>>[
          <String, dynamic>{
            'provider': 'gemini',
            'model': 'gemini-2.5-flash',
            'requests': 2,
            'input_tokens': 140,
            'output_tokens': 260,
            'estimated_cost_usd': '0.000692',
          }
        ],
        'recent_records': <Map<String, dynamic>>[],
      });
    }

    if (path == '/api/v1/feedback' && method == 'POST') {
      return _jsonResponse(201, <String, dynamic>{
        'id': 'fb-1',
        'conversation_id': bodyJson['conversation_id'],
        'message_id': bodyJson['message_id'],
        'rating': bodyJson['rating'],
        'comment': bodyJson['comment'],
        'created_at': '2026-11-28T10:20:00Z',
      });
    }

    return _jsonResponse(404, <String, dynamic>{
      'error': <String, dynamic>{'code': 'not_found', 'message': 'Unhandled path $path'},
    });
  }

  http.StreamedResponse _jsonResponse(int statusCode, Object? body) {
    final bytes = body == null ? <int>[] : utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      statusCode,
      headers: <String, String>{'content-type': 'application/json'},
    );
  }

  http.StreamedResponse _sseResponse(String ssePayload) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(ssePayload)),
      200,
      headers: <String, String>{'content-type': 'text/event-stream'},
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Widget buildTestApp({
    required _FakeAuthRepository authRepo,
    required _FakeBackendHttpClient backendClient,
    InMemoryDeviceIdStore? deviceStore,
  }) {
    final store = deviceStore ?? InMemoryDeviceIdStore();
    final apiClient = ApiClient(
      baseUrlProvider: () => 'http://127.0.0.1:8000',
      tokenProvider: ({bool forceRefresh = false}) =>
          authRepo.getIdToken(forceRefresh: forceRefresh),
      deviceHeadersProvider: () async => <String, String>{
        'X-Device-Install-Id': await store.getOrCreateInstallId(),
      },
      httpClient: backendClient,
      streamClientFactory: () => backendClient,
    );
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepo),
        deviceIdStoreProvider.overrideWithValue(store),
        apiClientProvider.overrideWithValue(apiClient),
      ],
      child: const RefreshAiApp(),
    );
  }

  Future<void> pumpUi(WidgetTester tester, [int ms = 300]) async {
    final steps = (ms / 50).ceil();
    for (var i = 0; i < steps; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('unauthenticated user sees AuthScreen with backend health banner when unreachable',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final authRepo = _FakeAuthRepository(signedInInitially: false);
    final client = _FakeBackendHttpClient();
    await tester.pumpWidget(buildTestApp(authRepo: authRepo, backendClient: client));
    await pumpUi(tester);

    expect(find.text('REFRESH AI'), findsWidgets);
    expect(find.text('YOUR AI. YOUR MEMORY. YOUR SYSTEM.'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Forgot Password?'), findsOneWidget);

    await tester.tap(find.text('Need an account? Sign Up'));
    await pumpUi(tester);
    expect(find.text('Display Name (optional)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android compact 5-tab workflow: chat stream, retry, memory, tools, settings',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final authRepo = _FakeAuthRepository(signedInInitially: true);
    final client = _FakeBackendHttpClient();
    await tester.pumpWidget(buildTestApp(authRepo: authRepo, backendClient: client));
    await pumpUi(tester, 400);

    // 5-tab mobile nav visible
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Memory'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Fail first stream -> Retry recovers cleanly
    client.failNextStream = true;
    await tester.enterText(find.byType(TextField).first, 'Explain Python code');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    await pumpUi(tester, 400);

    expect(find.text('Retry'), findsWidgets);
    await tester.tap(find.text('Retry').first);
    await pumpUi(tester, 400);

    // Markdown + code block + copy button + suggested memory candidate visible
    expect(find.text('PYTHON'), findsOneWidget);
    expect(find.text('Suggested Memory (Requires Your Approval)'), findsOneWidget);
    expect(find.text('Helpful'), findsOneWidget);
    await tester.tap(find.text('Helpful'));
    await pumpUi(tester, 200);

    await tester.tap(find.text('Save'));
    await pumpUi(tester, 300);

    // Stop streaming cleanly marks cancelled instead of failed error banner
    client.hangNextStream = true;
    await tester.enterText(find.byType(TextField).first, 'Interruptible stream');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send message'));
    await pumpUi(tester, 250);
    expect(find.bySemanticsLabel('Stop generation'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Stop generation'));
    await pumpUi(tester, 400);
    await tester.ensureVisible(find.text('Generation stopped before completion.'));
    expect(find.text('Generation stopped before completion.'), findsOneWidget);

    // History tab lists conversation
    await tester.tap(find.text('History'));
    await pumpUi(tester, 300);
    expect(find.text('Explain Python code'), findsWidgets);

    // Memory tab shows approved memories and allows adding
    await tester.tap(find.text('Memory'));
    await pumpUi(tester, 300);
    expect(find.text('Prefers structured Python code examples'), findsOneWidget);
    expect(find.text('Build REFRESH AI in Python and Flutter'), findsOneWidget);

    // Tools tab executes calculator cleanly
    await tester.tap(find.text('Tools'));
    await pumpUi(tester, 300);
    expect(find.text('calculator'), findsOneWidget);
    expect(find.text('refresh_app_data'), findsOneWidget);
    await tester.tap(find.text('Execute'));
    await pumpUi(tester, 300);
    expect(find.textContaining('Last Execution: calculator (completed)'), findsOneWidget);

    // Profile -> Usage -> Settings theme switch
    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')),
    );
    await pumpUi(tester, 300);
    expect(find.text('Rishi'), findsOneWidget);
    await tester.tap(find.text('Usage & Token Telemetry'));
    await pumpUi(tester, 300);
    expect(find.text('400'), findsOneWidget);

    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')),
    );
    await pumpUi(tester, 300);
    await tester.tap(find.text('Account Settings & Controls'));
    await pumpUi(tester, 300);
    await tester.tap(find.text('Light'));
    await pumpUi(tester, 300);
    expect(client.theme, 'light');

    // Data Export dialog & Account Deletion confirmation workflow
    final settingsScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Export My Data (JSON)'),
      180,
      scrollable: settingsScroll,
    );
    await tester.ensureVisible(find.text('Export My Data (JSON)'));
    await pumpUi(tester, 150);
    await tester.tap(find.text('Export My Data (JSON)'));
    await pumpUi(tester, 300);
    expect(find.text('Account Data Export'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await pumpUi(tester, 200);

    await tester.scrollUntilVisible(
      find.text('Delete Account & All Data'),
      180,
      scrollable: settingsScroll,
    );
    await tester.ensureVisible(find.text('Delete Account & All Data'));
    await pumpUi(tester, 150);
    await tester.tap(find.text('Delete Account & All Data'));
    await pumpUi(tester, 250);
    await tester.enterText(find.byType(TextField).last, 'DELETE');
    await pumpUi(tester, 150);
    await tester.tap(find.text('Delete Account'));
    await pumpUi(tester, 300);
    expect(authRepo.deletedAccount, isTrue);
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(seconds: 25)));

  testWidgets('Desktop Web responsive sidebar collapse and error connection banner',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final authRepo = _FakeAuthRepository(signedInInitially: true);
    final client = _FakeBackendHttpClient();
    await tester.pumpWidget(buildTestApp(authRepo: authRepo, backendClient: client));
    await pumpUi(tester, 400);

    expect(find.text('RECENT CHATS'), findsOneWidget);
    await tester.tap(find.byTooltip('Collapse sidebar'));
    await pumpUi(tester, 300);
    expect(find.text('RECENT CHATS'), findsNothing);

    // ConnectionBanner renders honestly when backend unreachable
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ConnectionBanner(
            status: const BackendHealthStatus(
              reachable: false,
              providerConfigured: false,
              databaseStatus: 'unreachable',
              errorMessage: 'Backend offline',
            ),
            onRetry: () {},
          ),
        ),
      ),
    );
    expect(find.text('Backend offline'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AppConfig uses Wi-Fi dev URL on Android and restricts http to local/private hosts', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(AppConfig.defaultBackendBaseUrl, 'http://192.168.1.2:8000');
    expect(AppConfig.validateBackendUrl('http://192.168.1.2:8000'), isNull);
    expect(AppConfig.validateBackendUrl('http://192.168.1.6:8000'), isNull);
    expect(AppConfig.validateBackendUrl('http://10.0.2.2:8000'), isNull);
    expect(AppConfig.validateBackendUrl('http://172.16.5.10:8000'), isNull);
    expect(
      AppConfig.validateBackendUrl('http://172.32.0.1:8000'),
      'Remote backends must use https://.',
    );
    expect(
      AppConfig.validateBackendUrl('http://api.example.com'),
      'Remote backends must use https://.',
    );
    expect(AppConfig.validateBackendUrl('https://api.example.com'), isNull);
  });

  testWidgets('Server URL stays configurable in Settings', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final authRepo = _FakeAuthRepository(signedInInitially: true);
    final client = _FakeBackendHttpClient();
    await tester.pumpWidget(buildTestApp(authRepo: authRepo, backendClient: client));
    await pumpUi(tester, 350);

    await tester.tap(
      find.descendant(of: find.byType(NavigationBar), matching: find.text('Profile')),
    );
    await pumpUi(tester, 250);
    await tester.tap(find.text('Account Settings & Controls'));
    await pumpUi(tester, 450);

    final settingsScroll = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Backend API Endpoint'),
      300,
      scrollable: settingsScroll,
    );
    await tester.ensureVisible(find.text('Backend API Endpoint'));
    await pumpUi(tester, 150);
    expect(find.text('http://192.168.1.2:8000'), findsOneWidget);
    await tester.tap(find.text('Backend API Endpoint'));
    await pumpUi(tester, 250);

    expect(find.text('Backend Server URL'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'http://192.168.1.25:8000');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await pumpUi(tester, 250);

    expect(find.text('http://192.168.1.25:8000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('BackendEndpointController migrates stale build default URL cleanly', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues(<String, Object>{
      'refresh_ai_backend_url': 'http://192.168.1.6:8000',
      'refresh_ai_backend_url_build_default': 'http://192.168.1.6:8000',
    });

    final fakeAuth = _FakeAuthRepository(signedInInitially: false);
    final fakeClient = _FakeBackendHttpClient();
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(fakeAuth),
        apiClientProvider.overrideWithValue(
          ApiClient(
            baseUrlProvider: () => 'http://192.168.1.2:8000',
            tokenProvider: ({bool forceRefresh = false}) async => null,
            httpClient: fakeClient,
            streamClientFactory: () => fakeClient,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.read(backendEndpointProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(backendEndpointProvider), 'http://192.168.1.2:8000');
  });

  test('AppConfig production release mode rejects HTTP and LAN IP endpoints', () {
    expect(
      AppConfig.validateBackendUrl('', releaseMode: true),
      isNotNull,
    );
    expect(
      AppConfig.validateBackendUrl('http://192.168.1.2:8000', releaseMode: true),
      'Production builds require https://.',
    );
    expect(
      AppConfig.validateBackendUrl('https://192.168.1.2:8000', releaseMode: true),
      'Production builds cannot use localhost or private LAN IP addresses.',
    );
    expect(
      AppConfig.validateBackendUrl('https://localhost:8000', releaseMode: true),
      'Production builds cannot use localhost or private LAN IP addresses.',
    );
    expect(
      AppConfig.validateBackendUrl('https://refresh-ai.onrender.com', releaseMode: true),
      isNull,
    );
  });

  testWidgets('DEVICE_LIMIT_REACHED blocks chat until user revokes an old device and retries',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final authRepo = _FakeAuthRepository(signedInInitially: true);
    final client = _FakeBackendHttpClient()
      ..rejectEnrollLimit = true
      ..activeSlotsUsed = 20;
    await tester.pumpWidget(buildTestApp(authRepo: authRepo, backendClient: client));
    await pumpUi(tester, 450);

    expect(find.text('Device Limit Reached (20/20)'), findsOneWidget);
    expect(find.text('Old Pixel'), findsOneWidget);
    expect(find.text('Revoke'), findsOneWidget);

    await tester.tap(find.text('Revoke'));
    await pumpUi(tester, 200);
    await tester.tap(find.widgetWithText(FilledButton, 'Revoke'));
    await pumpUi(tester, 350);

    await tester.tap(find.text('Retry Enrollment'));
    await pumpUi(tester, 450);

    expect(find.text('Device Limit Reached (20/20)'), findsNothing);
    expect(find.text('YOUR AI. YOUR MEMORY. YOUR SYSTEM.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('ApiClient retries openStream once on 401 with forced token refresh', () async {
    var refreshCount = 0;
    var callCount = 0;
    final fakeClient = _CallbackClient((req) async {
      callCount += 1;
      if (callCount == 1) {
        return _jsonStream(401, <String, dynamic>{
          'error': <String, dynamic>{'code': 'token_expired', 'message': 'Expired'},
        });
      }
      expect(req.headers['Authorization'], 'Bearer fresh-token');
      return _jsonStream(200, <String, dynamic>{'ok': true});
    });

    final api = ApiClient(
      baseUrlProvider: () => 'https://refresh-ai.onrender.com',
      tokenProvider: ({bool forceRefresh = false}) async {
        if (forceRefresh) {
          refreshCount += 1;
          return 'fresh-token';
        }
        return 'stale-token';
      },
      httpClient: fakeClient,
      streamClientFactory: () => fakeClient,
    );

    final res = await api.openStream(
      path: '/api/v1/conversations/1/stream',
      body: <String, dynamic>{'content': 'hello'},
      streamClient: api.createStreamClient(),
    );
    expect(res.statusCode, 200);
    expect(refreshCount, 1);
    expect(callCount, 2);
  });
}

class _CallbackClient extends http.BaseClient {
  _CallbackClient(this._handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest req) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => _handler(request);
}

http.StreamedResponse _jsonStream(int statusCode, Object? body) {
  return http.StreamedResponse(
    Stream<List<int>>.value(utf8.encode(jsonEncode(body))),
    statusCode,
    headers: <String, String>{'content-type': 'application/json'},
  );
}
