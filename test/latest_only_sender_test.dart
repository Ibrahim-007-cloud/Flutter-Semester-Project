import 'dart:async';

import 'package:flutter_projects/services/latest_only_sender.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('skips stale values and always delivers the newest one', () async {
    final sent = <int>[];
    final gates = <Completer<void>>[];
    final sender = LatestOnlySender<int>((value) {
      sent.add(value);
      gates.add(Completer<void>());
      return gates.last.future;
    }, maxInFlight: 2);

    for (var i = 1; i <= 20; i++) {
      sender.add(i);
    }
    expect(sent, [1, 2]);

    gates[0].complete();
    await pumpEventQueue();
    expect(sent, [1, 2, 20]);

    gates[1].complete();
    gates[2].complete();
    await pumpEventQueue();
    expect(sent, [1, 2, 20]);
  });

  test('keeps sending after a failure', () async {
    final sent = <int>[];
    final sender = LatestOnlySender<int>((value) async {
      sent.add(value);
      if (value == 1) throw StateError('offline');
    }, maxInFlight: 1);

    sender.add(1);
    sender.add(2);
    await pumpEventQueue();
    expect(sent, [1, 2]);
  });
}
