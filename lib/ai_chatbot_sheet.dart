import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai_chatbot_service.dart';
import 'ai_eval_sheet.dart';
import 'app_localization.dart';
import 'app_theme.dart';
import 'group_sync_service.dart';

class _ChatBubble {
  const _ChatBubble({
    required this.isUser,
    required this.text,
    this.usedTools = const <String>[],
    this.retrievedSources = const <String>[],
    this.sourceLabel = '',
    this.suggestedAction = ChatbotSuggestedAction.none,
    this.feedbackVote,
  });

  final bool isUser;
  final String text;
  final List<String> usedTools;
  final List<String> retrievedSources;
  final String sourceLabel;
  final ChatbotSuggestedAction suggestedAction;
  final bool? feedbackVote;

  _ChatBubble copyWith({bool? feedbackVote}) => _ChatBubble(
    isUser: isUser,
    text: text,
    usedTools: usedTools,
    retrievedSources: retrievedSources,
    sourceLabel: sourceLabel,
    suggestedAction: suggestedAction,
    feedbackVote: feedbackVote,
  );
}

Future<void> showAiChatbotSheet(
  BuildContext context, {
  required ChatbotContextData contextData,
  String geminiApiKey = '',
  VoidCallback? onConfigureApiKey,
  int Function()? onBalanceTurns,
  AiChatbotService? service,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => _AiChatbotSheet(
      contextData: contextData,
      geminiApiKey: geminiApiKey,
      onConfigureApiKey: onConfigureApiKey,
      onBalanceTurns: onBalanceTurns,
      service: service ?? AiChatbotService(),
    ),
  );
}

class _AiChatbotSheet extends StatefulWidget {
  const _AiChatbotSheet({
    required this.contextData,
    required this.geminiApiKey,
    required this.service,
    this.onConfigureApiKey,
    this.onBalanceTurns,
  });

  final ChatbotContextData contextData;
  final String geminiApiKey;
  final VoidCallback? onConfigureApiKey;
  final int Function()? onBalanceTurns;
  final AiChatbotService service;

  @override
  State<_AiChatbotSheet> createState() => _AiChatbotSheetState();
}

class _AiChatbotSheetState extends State<_AiChatbotSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<_ChatBubble> _messages = <_ChatBubble>[];
  bool _sending = false;

  static const List<String> _quickPrompts = <String>[
    'Bu hafta en çok eforu kim harcadı?',
    'Haftalık adil plan çıkar',
    'Kuyrukta dengesizlik var mı?',
    'En yüksek performans puanı kimde?',
    'Fırın temizliği kime düşmeli?',
    'Proje için en uygun kişi kim?',
  ];

  String get _effectiveApiKey {
    final live = GroupSyncService.geminiApiKey.value.trim();
    if (live.isNotEmpty) return live;
    return widget.geminiApiKey.trim();
  }

  @override
  void initState() {
    super.initState();
    GroupSyncService.geminiApiKey.addListener(_onApiKeyChanged);
    _addWelcomeMessage();
  }

  void _onApiKeyChanged() {
    if (mounted) setState(() {});
  }

  void _addWelcomeMessage() {
    _messages.add(
      _ChatBubble(
        isUser: false,
        text: 'Merhaba! Görev sırası, efor dengesi veya ekip hakkında ne sormak istersin?',
        sourceLabel: _effectiveApiKey.isNotEmpty
            ? 'Gemini Canlı'
            : 'Yerel Asistan',
      ),
    );
  }

  void _clearChat() {
    setState(() {
      _messages.clear();
      _addWelcomeMessage();
    });
  }

  @override
  void dispose() {
    GroupSyncService.geminiApiKey.removeListener(_onApiKeyChanged);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _sending) return;
    _inputCtrl.clear();

    final historyTurns = _messages
        .skip(1)
        .map((m) => ChatTurn(isUser: m.isUser, text: m.text))
        .toList();

    setState(() {
      _sending = true;
      _messages.add(_ChatBubble(isUser: true, text: text));
    });
    _scrollToBottom();

    try {
      final reply = await widget.service.ask(
        question: text,
        contextData: widget.contextData,
        conversationHistory: historyTurns,
        apiKey: _effectiveApiKey,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatBubble(
            isUser: false,
            text: reply.text,
            usedTools: reply.usedTools,
            retrievedSources: reply.retrievedSources,
            sourceLabel: reply.sourceLabel,
            suggestedAction: reply.suggestedAction,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  void _applyBalanceTurns() {
    final fn = widget.onBalanceTurns;
    if (fn == null) return;
    final changed = fn();
    if (!mounted) return;
    setState(() {
      _messages.add(
        _ChatBubble(
          isUser: false,
          text: changed > 0
              ? 'Tamamdır! $changed görevin sırası en düşük efor yüküne göre adil şekilde güncellendi.'
              : 'Görev sıraları zaten en dengeli durumda.',
          usedTools: const ['plan_weekly_schedule'],
          sourceLabel: 'Uygulama Aksiyonu',
        ),
      );
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 140,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final height = MediaQuery.of(context).size.height * 0.86;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: height,
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        gradient: AppColors.violetGradient,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.forum_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('AI Adalet Asistanı'),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: AppColors.ink(context),
                            ),
                          ),
                          Text(
                            _effectiveApiKey.isNotEmpty
                                ? '${widget.contextData.workspaceName} · Gemini Canlı'
                                : '${widget.contextData.workspaceName} · Yerel Mod',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('ai-eval-btn'),
                      tooltip: context.tr('AI Eval (30 Soru)'),
                      onPressed: () => showAiEvalSheet(context),
                      icon: const Icon(Icons.fact_check_outlined, size: 20),
                    ),
                    IconButton(
                      tooltip: context.tr('Sohbeti Temizle'),
                      onPressed: _sending ? null : _clearChat,
                      icon: const Icon(Icons.delete_sweep_rounded, size: 21),
                    ),
                    if (widget.onConfigureApiKey != null)
                      IconButton(
                        tooltip: context.tr('Gemini API Anahtarı'),
                        onPressed: widget.onConfigureApiKey,
                        icon: Icon(
                          Icons.key_rounded,
                          color: _effectiveApiKey.isNotEmpty
                              ? AppColors.secondary
                              : AppColors.inkMuted(context),
                        ),
                      ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: _quickPrompts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) {
                    final prompt = _quickPrompts[index];
                    return ActionChip(
                      label: Text(
                        prompt,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: _sending ? null : () => _send(prompt),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: _messages.length,
                  itemBuilder: (_, index) => _buildBubble(index, _messages[index]),
                ),
              ),
              if (_sending)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                  child: LinearProgressIndicator(minHeight: 2.5),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ai-chatbot-input'),
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: context.tr(
                            'Haftalık plan, kişi analizi, efor veya kural sor...',
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('ai-chatbot-send'),
                      onPressed: _sending
                          ? null
                          : () => _send(_inputCtrl.text),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                      ),
                      child: const Icon(Icons.send_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _voteFeedback(int index, bool helpful) {
    if (index <= 0 || index >= _messages.length) return;
    setState(() {
      _messages[index] = _messages[index].copyWith(feedbackVote: helpful);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          helpful
              ? context.tr('Geri bildirim kaydedildi: Adil ve faydalı.')
              : context.tr('Geri bildirim kaydedildi: P3 iyileştirmesi için not alındı.'),
        ),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  List<String> _followUpsFor(_ChatBubble msg) {
    if (msg.usedTools.contains('get_workload_summary')) {
      return const ['Haftalık adil plan çıkar', 'En az yük kimde?'];
    }
    if (msg.usedTools.contains('suggest_next_assignee')) {
      return const ['Peki ikinci sırada kim var?', 'Grup denge skoru kaç?'];
    }
    if (msg.usedTools.contains('plan_weekly_schedule')) {
      return const ['Kuyrukta dengesizlik var mı?', 'Şüpheli spam puan var mı?'];
    }
    if (msg.usedTools.contains('check_rating_bias')) {
      return const ['24 saat puanlanmayan görev nasıl işlenir?', 'En yüksek performans puanı kimde?'];
    }
    return const <String>[];
  }

  Widget _buildBubble(int index, _ChatBubble msg) {
    final isUser = msg.isUser;
    final isLatestBot = !isUser && index > 0 && index == _messages.length - 1;
    final followUps = isLatestBot ? _followUpsFor(msg) : const <String>[];
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        decoration: BoxDecoration(
          color: isUser ? AppColors.primary : AppColors.muted(context),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser &&
                (msg.usedTools.isNotEmpty ||
                    msg.retrievedSources.isNotEmpty)) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final tool in msg.usedTools)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primarySurface(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.build_outlined,
                            size: 11,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            tool,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final src in msg.retrievedSources)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.secondarySurface(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.menu_book_outlined,
                            size: 11,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            src,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            Text(
              msg.text,
              style: TextStyle(
                color: isUser ? Colors.white : AppColors.ink(context),
                fontSize: 13.5,
                height: 1.35,
              ),
            ),
            if (!isUser &&
                msg.suggestedAction == ChatbotSuggestedAction.balanceTurns &&
                widget.onBalanceTurns != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _applyBalanceTurns,
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: Text(context.tr('Sıraları Adil Dengele')),
              ),
            ],
            if (!isUser && msg.sourceLabel.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Expanded(
                    child: Text(
                      msg.sourceLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkMuted(context),
                      ),
                    ),
                  ),
                  if (index > 0) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _voteFeedback(index, true),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(
                          msg.feedbackVote == true
                              ? Icons.thumb_up_rounded
                              : Icons.thumb_up_outlined,
                          size: 14,
                          color: msg.feedbackVote == true
                              ? AppColors.secondary
                              : AppColors.inkMuted(context),
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _voteFeedback(index, false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Icon(
                          msg.feedbackVote == false
                              ? Icons.thumb_down_rounded
                              : Icons.thumb_down_outlined,
                          size: 14,
                          color: msg.feedbackVote == false
                              ? AppColors.danger
                              : AppColors.inkMuted(context),
                        ),
                      ),
                    ),
                  ],
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(context.tr('Yanıt kopyalandı')),
                          duration: const Duration(seconds: 1),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: AppColors.inkMuted(context),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (followUps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final q in followUps)
                    ActionChip(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      label: Text(q, style: const TextStyle(fontSize: 11.5)),
                      onPressed: _sending ? null : () => _send(q),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
