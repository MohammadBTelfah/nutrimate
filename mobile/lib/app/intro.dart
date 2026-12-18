import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How long the opening logo screen stays up at least (zero in tests).
final introDurationProvider = Provider<Duration>((_) => const Duration(milliseconds: 2600));

/// False until the opening screen has been shown for [introDurationProvider].
final introDoneProvider = NotifierProvider<IntroDone, bool>(IntroDone.new);

class IntroDone extends Notifier<bool> {
  @override
  bool build() {
    final d = ref.watch(introDurationProvider);
    if (d == Duration.zero) return true;
    final timer = Timer(d, () => state = true);
    ref.onDispose(timer.cancel);
    return false;
  }
}
