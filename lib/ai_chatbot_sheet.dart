import 'package:flutter/material.dart';

import 'ai_chatbot_service.dart';
import 'app_localization.dart';
import 'app_theme.dart';

class _ChatBubble {
  const _ChatBubble({
    required this.isUser,
    required this.text,
    this.usedTools = const <String>[],
    this.retrievedSources = const <String>[],
    this.sourceLabel = '',
  });

  final bool isUser;
  final String text;
  final List<String> usedTools;
  final List<String> retrievedSources;
  final String sourceLabel;
}

Future<void> showAiChatbotSheet(
  BuildContext context, {
  required ChatbotContextData contextData,
  String geminiApiKey = '',
  VoidCallback? onConfigureApiKey,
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
  });

  final ChatbotContextData contextData;
  final String geminiApiKey;
  final VoidCallback? onConfigureApiKey;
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
    'Fırın temizliği sıradaki kime düşmeli?',
    'En yüksek performans puanı kimde?',
    'Proje için en uygun ekip arkadaşı kim?',
    'Şüpheli spam puan var mı?',
    'KVKK gizlilik kuralı nasıl çalışıyor?',
  ];

  @override
  void initState() {
    super.initState();
    _messages.add(
      _ChatBubble(
        isUser: false,
        text:
            'Merhaba! Ben Whose Turn AI Asistanı. Ekip efor yükünü, sıradaki adil görevi, performans puanlarını ve kuralları araçlar (Tool-Calling & RAG) ile anlık analiz edebilirim.',
        sourceLabel: widget.geminiApiKey.trim().isNotEmpty
            ? 'Gemini Tool-Calling Hazır'
            : 'Yerel Tool-Calling + RAG',
      ),
    );
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _sending) return;
    _inputCtrl.clear();
    setState(() {
      _sending = true;
      _messages.add(_ChatBubble(isUser: true, text: text));
    });
    _scrollToBottom();

    try {
      final reply = await widget.service.ask(
        question: text,
        contextData: widget.contextData,
        apiKey: widget.geminiApiKey,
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

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final height = MediaQuery.of(context).size.height * 0.84;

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
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        gradient: AppColors.violetGradient,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.smart_toy_rounded,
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
                            '${widget.contextData.workspaceName} · Tool-Calling + RAG',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onConfigureApiKey != null)
                      IconButton(
                        tooltip: context.tr('Gemini API Anahtarı'),
                        onPressed: widget.onConfigureApiKey,
                        icon: Icon(
                          Icons.key_rounded,
                          color: widget.geminiApiKey.trim().isNotEmpty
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
                  itemBuilder: (_, index) => _buildBubble(_messages[index]),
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
                            'Efor, sıra, performans veya kural sor...',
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

  Widget _buildBubble(_ChatBubble msg) {
    final isUser = msg.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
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
                      child: Text(
                        '⚙ $tool',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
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
                      child: Text(
                        '📚 $src',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: AppColors.secondary,
                        ),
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
            if (!isUser && msg.sourceLabel.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                msg.sourceLabel,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkMuted(context),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
