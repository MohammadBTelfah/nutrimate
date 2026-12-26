import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../tracking/domain/tracking.dart';
import '../../tracking/presentation/tracking_providers.dart';
import '../data/assistant_repository.dart';
import '../domain/assistant.dart';

/// Chat with the nutrition assistant. The conversation lives only in this screen.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key});

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  static const _maxTurns = 20;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final t = AppLocalizations.of(context);
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    final lang = Localizations.localeOf(context).languageCode == 'ar' ? 'ar' : 'en';
    final now = ref.read(clockProvider)();
    setState(() {
      _messages.add(ChatMessage(true, text.length > 2000 ? text.substring(0, 2000) : text));
      _input.clear();
      _busy = true;
      _error = null;
    });
    _toEnd();
    try {
      final history = _messages.length > _maxTurns ? _messages.sublist(_messages.length - _maxTurns) : _messages;
      // The server needs the history to start with a user turn.
      final start = history.indexWhere((m) => m.fromUser);
      final reply = await ref
          .read(assistantRepositoryProvider)
          .chat(history.sublist(start), date: localDay(now), time: localTime(now), lang: lang);
      if (!mounted) return;
      setState(() => _messages.add(ChatMessage(false, reply)));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final failed = _messages.removeLast();
        _input.text = failed.text;
        _error = failureMessage(t, e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
      _toEnd();
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t.assistantTitle), actions: const [LanguageToggle()]),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: context.softSurface, borderRadius: BorderRadius.circular(12)),
                    child: Text('${t.assistantIntro}\n${t.assistantNotSaved}', key: const Key('assistantIntro'), style: text.bodySmall),
                  ),
                  const SizedBox(height: 12),
                  if (_messages.isEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (i, s) in [t.suggest1, t.suggest2, t.suggest3].indexed)
                          ActionChip(key: Key('suggest$i'), label: Text(s), onPressed: () => _send(s)),
                      ],
                    ),
                  for (final (i, m) in _messages.indexed) _Bubble(key: Key('msg$i'), message: m),
                  if (_busy)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        const SizedBox(width: 8),
                        Text(t.thinking, style: text.bodySmall),
                      ]),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_error!, key: const Key('chatError'), style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('chatInput'),
                      controller: _input,
                      maxLength: 2000,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(hintText: t.askHint, counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('chatSend'),
                    tooltip: t.send,
                    onPressed: _busy ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The assistant marks key words as **bold**; everything else stays as written.
List<TextSpan> boldSpans(String s) {
  final spans = <TextSpan>[];
  s.splitMapJoin(
    RegExp(r'\*\*(.+?)\*\*'),
    onMatch: (m) {
      spans.add(TextSpan(text: m[1], style: const TextStyle(fontWeight: FontWeight.bold)));
      return '';
    },
    onNonMatch: (t) {
      if (t.isNotEmpty) spans.add(TextSpan(text: t));
      return '';
    },
  );
  return spans;
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromUser;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
        decoration: BoxDecoration(
          color: mine ? AppColors.green700 : context.card,
          borderRadius: BorderRadius.circular(16),
          border: mine ? null : Border.all(color: context.softSurface),
        ),
        child: SelectableText.rich(
          TextSpan(children: mine ? [TextSpan(text: message.text)] : boldSpans(message.text)),
          style: TextStyle(color: mine ? Colors.white : null, height: 1.4),
        ),
      ),
    );
  }
}
