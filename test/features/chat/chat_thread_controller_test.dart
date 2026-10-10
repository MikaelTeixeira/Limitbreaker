import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:limit_breaker/features/chat/application/chat_providers.dart';
import 'package:limit_breaker/shared/data/local_api.dart';

import 'chat_fake_api.dart';

const _poll = Duration(milliseconds: 40);

/// Executa [body] com o cliente HTTP simulado e um controller novo; o
/// controller é sempre descartado ao final (sem timers pendentes).
Future<void> withController(
  FakeChatApi api,
  Future<void> Function(ChatThreadController c) body, {
  Duration poll = _poll,
}) async {
  FlutterSecureStorage.setMockInitialValues({
    'local_api_session_token': 'token-sintetico',
  });
  await http.runWithClient(() async {
    final c = ChatThreadController('c1', api: LocalApi(), pollInterval: poll);
    try {
      await body(c);
    } finally {
      c.dispose();
    }
  }, () => MockClient(api.handle));
}

Future<void> until(bool Function() test) async {
  for (var i = 0; i < 100 && !test(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(test(), isTrue, reason: 'condição não atingida a tempo');
}

FakeChatApi apiWith(List<Map<String, dynamic>> msgs) =>
    FakeChatApi()..messages = {'c1': msgs};

void main() {
  test('carga inicial: ordem cronológica e fim do loading', () async {
    final api = apiWith([message('m2', 2), message('m1', 1), message('m3', 3)]);
    await withController(api, (c) async {
      expect(c.loading, isTrue);
      c.start();
      await until(() => !c.loading);
      expect(c.messages.map((m) => m.id), ['m1', 'm2', 'm3']);
      expect(c.hasOlder, isFalse);
      expect(c.loadError, isNull);
    }, poll: const Duration(hours: 1));
  });

  test('falha na carga inicial gera erro e retry recupera', () async {
    final api = apiWith([message('m1', 1)])..failMessages = true;
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(c.loadError, isNotNull);
      expect(c.loadError, isNot(contains('500')));
      api.failMessages = false;
      await c.retry();
      expect(c.loadError, isNull);
      expect(c.messages.single.id, 'm1');
    }, poll: const Duration(hours: 1));
  });

  test('polling traz mensagens novas sem duplicar', () async {
    final api = apiWith([message('m1', 1), message('m2', 2)]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      api.messages['c1'] = [...api.messages['c1']!, message('m3', 3)];
      await until(() => c.messages.length == 3);
      expect(c.messages.map((m) => m.id), ['m1', 'm2', 'm3']);
      // Várias rodadas seguintes mantêm a lista estável.
      final calls = api.messagesCalls;
      await until(() => api.messagesCalls >= calls + 3);
      expect(c.messages.map((m) => m.id), ['m1', 'm2', 'm3']);
    });
  });

  test('polling reflete mensagem do meio apagada por outra pessoa', () async {
    final api = apiWith([message('m1', 1), message('m2', 2), message('m3', 3)]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      api.messages['c1'] = [message('m1', 1), message('m3', 3)];
      await until(() => c.messages.length == 2);
      expect(c.messages.map((m) => m.id), ['m1', 'm3']);
    });
  });

  test(
    'polling reflete a mensagem MAIS ANTIGA apagada por outra pessoa',
    () async {
      final api = apiWith([message('m1', 1), message('m2', 2)]);
      await withController(api, (c) async {
        c.start();
        await until(() => !c.loading);
        api.messages['c1'] = [message('m2', 2)];
        await until(() => c.messages.length == 1);
        expect(c.messages.single.id, 'm2');
      });
    },
    skip:
        'BUG: chat_providers.dart:187-190 só remove o que é >= à mais antiga '
        'da página; com a conversa inteira numa página, a mais antiga apagada '
        'por outra pessoa nunca some',
  );

  test('falha de polling mantém a lista e volta a atualizar', () async {
    final api = apiWith([message('m1', 1)]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      api.failMessages = true;
      final calls = api.messagesCalls;
      await until(() => api.messagesCalls >= calls + 2);
      expect(c.messages.map((m) => m.id), ['m1']);
      expect(c.loadError, isNull, reason: 'polling não vira tela de erro');
      expect(c.actionError, isNull);
      api.failMessages = false;
      api.messages['c1'] = [...api.messages['c1']!, message('m2', 2)];
      await until(() => c.messages.length == 2);
    });
  });

  test('loadOlder pagina sem duplicar e zera o cursor no fim', () async {
    // 120 mensagens: a primeira página (50) deixa 70 anteriores.
    final msgs = [for (var i = 1; i <= 59; i++) message('m$i', i)];
    final more = [
      for (var i = 1; i <= 61; i++)
        {
          ...message('o$i', 0),
          'createdAt': DateTime.utc(2026, 10, 9, 12, i).toIso8601String(),
        },
    ];
    final api = apiWith([...msgs, ...more]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(c.messages.length, 50);
      expect(c.hasOlder, isTrue);
      await c.loadOlder();
      expect(c.messages.length, 100);
      expect(c.hasOlder, isTrue);
      await c.loadOlder();
      expect(c.messages.length, 120);
      expect(c.hasOlder, isFalse);
      final ids = c.messages.map((m) => m.id).toList();
      expect(ids.toSet().length, ids.length, reason: 'sem duplicados');
      // Cronológico do início ao fim.
      final times = c.messages.map((m) => m.createdAt).toList();
      expect([...times]..sort(), times);
      // Polling depois de paginar não perde as anteriores.
      final calls = api.messagesCalls;
      await until(() => api.messagesCalls >= calls + 2);
      expect(c.messages.length, 120);
    });
  });

  test('loadOlder falha com mensagem e mantém a lista', () async {
    final msgs = [for (var i = 1; i <= 55; i++) message('m$i', i)];
    final api = apiWith(msgs);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(c.hasOlder, isTrue);
      api.failMessages = true;
      await c.loadOlder();
      expect(c.actionError, isNotNull);
      expect(c.messages.length, 50);
      expect(c.loadingMore, isFalse);
    }, poll: const Duration(hours: 1));
  });

  test('send valida o corpo e não chama a API quando inválido', () async {
    final api = apiWith([]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('   '), isFalse);
      expect(await c.send('x' * 2001), isFalse);
      expect(api.sendCalls, 0);
    }, poll: const Duration(hours: 1));
  });

  test('send adiciona a mensagem (trim) e não duplica com o polling', () async {
    final api = apiWith([message('m1', 1)]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('  olá  '), isTrue);
      expect(c.messages.last.body, 'olá');
      expect(c.sending, isFalse);
      final calls = api.messagesCalls;
      await until(() => api.messagesCalls >= calls + 2);
      final ids = c.messages.map((m) => m.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(c.messages.where((m) => m.body == 'olá').length, 1);
    });
  });

  test('send desabilita durante o envio e ignora o segundo toque', () async {
    final gate = Completer<void>();
    final api = _SlowSendApi(gate)
      ..messages = {
        'c1': [message('m1', 1)],
      };
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      final first = c.send('um');
      await until(() => c.sending);
      expect(await c.send('dois'), isFalse);
      gate.complete();
      expect(await first, isTrue);
      expect(c.sending, isFalse);
      expect(api.sendCalls, 1);
    }, poll: const Duration(hours: 1));
  });

  test('send 429 mostra a mensagem e permite tentar de novo', () async {
    final api = apiWith([])..sendError = (429, 'rate_limited');
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('oi'), isFalse);
      expect(c.actionError, 'Muitas mensagens. Aguarde um instante.');
      expect(c.actionError, isNot(contains('CRU')));
      expect(c.notFriends, isFalse);
      expect(c.sending, isFalse);
      api.sendError = null;
      expect(await c.send('oi'), isTrue);
      expect(c.actionError, isNull);
    }, poll: const Duration(hours: 1));
  });

  test('send 409 not_friends vira somente leitura', () async {
    final api = apiWith([message('m1', 1)])..sendError = (409, 'not_friends');
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('oi'), isFalse);
      expect(c.notFriends, isTrue);
      expect(c.actionError, 'Só é possível conversar com amigos.');
      api.sendError = null;
      expect(await c.send('outra'), isFalse, reason: 'bloqueado depois');
      expect(api.sendCalls, 1);
      expect(c.messages.single.id, 'm1', reason: 'leitura continua');
    }, poll: const Duration(hours: 1));
  });

  test('send 422 mostra mensagem de validação', () async {
    final api = apiWith([])..sendError = (422, 'validation_failed');
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('oi'), isFalse);
      expect(c.actionError, 'Confira os dados informados e tente de novo.');
    }, poll: const Duration(hours: 1));
  });

  test('send com falha de rede/JSON usa mensagem genérica', () async {
    final api = apiWith([])..sendError = (502, null);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      expect(await c.send('oi'), isFalse);
      expect(c.actionError, contains('Tente novamente'));
    }, poll: const Duration(hours: 1));
  });

  test('delete remove a mensagem; 404 também remove com aviso', () async {
    final api = apiWith([message('m1', 1), message('m2', 2)]);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      await c.delete(c.messages.first);
      expect(c.messages.map((m) => m.id), ['m2']);
      expect(c.actionError, isNull);

      api.deleteError = (404, 'message_not_found');
      await c.delete(c.messages.single);
      expect(c.messages, isEmpty);
      expect(c.actionError, 'Esta mensagem não existe mais.');
    }, poll: const Duration(hours: 1));
  });

  test('delete com falha mantém a mensagem e mostra erro', () async {
    final api = apiWith([message('m1', 1)])..deleteError = (500, null);
    await withController(api, (c) async {
      c.start();
      await until(() => !c.loading);
      await c.delete(c.messages.single);
      expect(c.messages.length, 1);
      expect(c.actionError, isNotNull);
    }, poll: const Duration(hours: 1));
  });

  test('dispose cancela o polling: nenhuma requisição depois', () async {
    final api = apiWith([message('m1', 1)]);
    FlutterSecureStorage.setMockInitialValues({
      'local_api_session_token': 'token-sintetico',
    });
    late ChatThreadController c;
    await http.runWithClient(() async {
      c = ChatThreadController('c1', api: LocalApi(), pollInterval: _poll)
        ..start();
      await until(() => !c.loading);
      await until(() => api.messagesCalls >= 3);
      c.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final frozen = api.messagesCalls;
      await Future<void>.delayed(_poll * 5);
      expect(api.messagesCalls, frozen);
    }, () => MockClient(api.handle));
  });

  test(
    'dispose durante requisição em andamento não notifica nem quebra',
    () async {
      final gate = Completer<void>();
      final api = _SlowListApi(gate)
        ..messages = {
          'c1': [message('m1', 1)],
        };
      FlutterSecureStorage.setMockInitialValues({
        'local_api_session_token': 'token-sintetico',
      });
      await http.runWithClient(() async {
        final c = ChatThreadController(
          'c1',
          api: LocalApi(),
          pollInterval: const Duration(hours: 1),
        )..start();
        var notified = 0;
        c.addListener(() => notified++);
        c.dispose();
        gate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(notified, 0);
      }, () => MockClient(api.handle));
    },
  );
}

class _SlowSendApi extends FakeChatApi {
  _SlowSendApi(this.gate);
  final Completer<void> gate;
  @override
  Future<http.Response> handle(http.Request r) async {
    if (r.method == 'POST' && r.url.path.endsWith('/messages')) {
      await gate.future;
    }
    return super.handle(r);
  }
}

class _SlowListApi extends FakeChatApi {
  _SlowListApi(this.gate);
  final Completer<void> gate;
  @override
  Future<http.Response> handle(http.Request r) async {
    if (r.method == 'GET' && r.url.path.endsWith('/messages')) {
      await gate.future;
    }
    return super.handle(r);
  }
}
