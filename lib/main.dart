import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

void main() {
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const App());
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// THEME
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class T {
  static const bg = Color(0xFF050508);
  static const surface = Color(0xFF0A0A10);
  static const card = Color(0xFF0F0F18);
  static const sidebar = Color(0xFF080810);
  static const inputBg = Color(0xFF0C0C14);
  static const divider = Color(0xFF1A1A2E);
  static const cyan = Color(0xFF00F5E4);
  static const cyanDim = Color(0xFF00BFB3);
  static const cyanFaint = Color(0x0D00F5E4);
  static const cyanGlow = Color(0x2200F5E4);
  static const blue = Color(0xFF0088FF);
  static const blueFaint = Color(0x0D0088FF);
  static const textPri = Color(0xFFE8F4F8);
  static const textSec = Color(0xFF6B7F8A);
  static const textHint = Color(0xFF2D3A42);
  static const userBg = Color(0xFF070D1A);
  static const botBg = Color(0xFF06090E);
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MODELS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class Message {
  String content;
  final bool isUser;
  final DateTime time;
  bool isLoading;

  Message({required this.content, required this.isUser, this.isLoading = false})
    : time = DateTime.now();
}

class Conversation {
  final String id;
  String title;
  final List<Message> messages;
  final List<Map<String, String>> history;
  final DateTime createdAt;

  Conversation({required this.title})
    : id = DateTime.now().microsecondsSinceEpoch.toString(),
      messages = [],
      history = [],
      createdAt = DateTime.now();
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// OLLAMA SERVICE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class OllamaService {
  String baseUrl;
  String model;

  OllamaService({
    this.baseUrl = 'http://192.168.0.111:11434',
    this.model = 'llama3.2',
  });

  Stream<String> send(
    String userMessage,
    List<Map<String, String>> history,
  ) async* {
    history.add({'role': 'user', 'content': userMessage});

    final request = http.Request('POST', Uri.parse('$baseUrl/api/chat'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({
        'model': model,
        'messages': history,
        'stream': true,
      });

    final client = http.Client();
    final buffer = StringBuffer();

    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));

      await for (final chunk in response.stream.transform(utf8.decoder)) {
        for (final line in chunk.split('\n')) {
          if (line.trim().isEmpty) continue;
          try {
            final json = jsonDecode(line);
            final token = (json['message']?['content'] as String?) ?? '';
            if (token.isNotEmpty) {
              buffer.write(token);
              yield token;
            }
            if (json['done'] == true) {
              history.add({'role': 'assistant', 'content': buffer.toString()});
              return;
            }
          } catch (_) {}
        }
      }
    } finally {
      client.close();
    }
  }

  Future<List<String>> fetchModels() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/api/tags'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return (data['models'] as List<dynamic>)
            .map((m) => m['name'] as String)
            .toList();
      }
    } catch (_) {}
    return [];
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// APP ROOT
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Neural Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: T.bg,
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: T.cyan,
          selectionColor: T.cyanGlow,
          selectionHandleColor: T.cyan,
        ),
      ),
      home: const ChatPage(),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CHAT PAGE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class ChatPage extends StatefulWidget {
  const ChatPage({super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with TickerProviderStateMixin {
  // Conversations
  final List<Conversation> _convos = [];
  Conversation? _active;

  // Input
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();

  // Ollama
  late OllamaService _ollama;
  bool _busy = false;
  String _selectedModel = 'llama3.2';
  String _baseUrl = 'http://192.168.0.111:11434';
  List<String> _models = ['llama3.2'];

  // Sidebar
  bool _sidebarOpen = true;

  // Pulse for cyan accent
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _ollama = OllamaService(baseUrl: _baseUrl, model: _selectedModel);
    _inputCtrl.addListener(() => setState(() {}));
    _focusNode.addListener(() => setState(() {}));
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _fetchModels();
    _newConversation();
  }

  Future<void> _fetchModels() async {
    final list = await _ollama.fetchModels();
    if (list.isNotEmpty && mounted) {
      setState(() {
        _models = list;
        if (!list.contains(_selectedModel)) _selectedModel = list.first;
      });
    }
  }

  void _newConversation() {
    final convo = Conversation(title: 'New Chat');
    setState(() {
      _convos.insert(0, convo);
      _active = convo;
    });
  }

  void _switchConversation(Conversation convo) {
    setState(() => _active = convo);
    _scrollToBottom();
  }

  void _deleteConversation(Conversation convo) {
    setState(() {
      _convos.remove(convo);
      if (_active == convo) {
        _active = _convos.isNotEmpty ? _convos.first : null;
        if (_active == null) _newConversation();
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _busy || _active == null) return;

    // Auto-title the conversation from first message
    if (_active!.messages.isEmpty) {
      setState(() {
        _active!.title = text.length > 36 ? '${text.substring(0, 36)}…' : text;
      });
    }

    _inputCtrl.clear();

    final botMsg = Message(content: '', isUser: false, isLoading: true);
    setState(() {
      _active!.messages.add(Message(content: text, isUser: true));
      _active!.messages.add(botMsg);
      _busy = true;
    });
    _scrollToBottom();

    final buffer = StringBuffer();
    try {
      await for (final token in _ollama.send(text, _active!.history)) {
        buffer.write(token);
        setState(() {
          botMsg.content = buffer.toString();
          botMsg.isLoading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      setState(() {
        botMsg.content =
            'Error: ${e.toString()}\n\nMake sure Ollama is running on $_baseUrl';
        botMsg.isLoading = false;
      });
    } finally {
      setState(() => _busy = false);
      _scrollToBottom();
      _focusNode.requestFocus();
    }
  }

  void _showSettings() {
    final urlCtrl = TextEditingController(text: _baseUrl);
    String draftModel = _selectedModel;

    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, si) => Dialog(
          backgroundColor: Colors.transparent,
          child: SizedBox(
            width: 500,
            height: 420,
            child: Container(
              decoration: BoxDecoration(
                color: T.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: T.cyan.withOpacity(0.25)),
                boxShadow: [BoxShadow(color: T.cyanGlow, blurRadius: 32)],
              ),
              child: Column(
                children: [
                  // Header bar
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: T.cyanFaint,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                      border: Border(bottom: BorderSide(color: T.divider)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: T.cyan,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'SETTINGS',
                          style: TextStyle(
                            color: T.cyan,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 3,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: const Icon(
                            Icons.close_rounded,
                            color: T.textSec,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SettingLabel('OLLAMA ENDPOINT'),
                          const SizedBox(height: 8),
                          _SettingField(
                            controller: urlCtrl,
                            hint: 'http://192.168.0.111:11434',
                          ),
                          const SizedBox(height: 22),
                          _SettingLabel('MODEL'),
                          const SizedBox(height: 8),
                          _SettingDropdown(
                            value: draftModel,
                            models: _models,
                            onChanged: (v) => si(() => draftModel = v!),
                          ),
                          const SizedBox(height: 22),
                          _SettingLabel('STATUS'),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: T.inputBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: T.divider),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF22C55E),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF22C55E,
                                        ).withOpacity(0.5),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                const Text(
                                  'Ollama running',
                                  style: TextStyle(
                                    color: T.textSec,
                                    fontSize: 13,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${_convos.length} conversation${_convos.length == 1 ? '' : 's'}',
                                  style: const TextStyle(
                                    color: T.textHint,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Footer buttons
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Row(
                      children: [
                        Expanded(
                          child: _DlgBtn(
                            label: 'Cancel',
                            primary: false,
                            onTap: () => Navigator.pop(ctx),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _DlgBtn(
                            label: 'Save',
                            primary: true,
                            onTap: () {
                              setState(() {
                                _baseUrl = urlCtrl.text.trim();
                                _selectedModel = draftModel;
                                _ollama = OllamaService(
                                  baseUrl: _baseUrl,
                                  model: _selectedModel,
                                );
                              });
                              Navigator.pop(ctx);
                              _fetchModels();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── Build ─────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.bg,
      body: SafeArea(
        child: Row(
          children: [
            // Sidebar
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              width: _sidebarOpen ? 240 : 0,
              child: _sidebarOpen
                  ? _Sidebar(
                      convos: _convos,
                      active: _active,
                      onNew: _newConversation,
                      onSelect: _switchConversation,
                      onDelete: _deleteConversation,
                      model: _selectedModel,
                      pulseCtrl: _pulseCtrl,
                    )
                  : const SizedBox.shrink(),
            ),

            // Vertical divider
            if (_sidebarOpen) Container(width: 1, color: T.divider),

            // Main chat area
            Expanded(
              child: Column(
                children: [
                  _buildHeader(),
                  Container(height: 1, color: T.divider),
                  Expanded(child: _buildMessageList()),
                  Container(height: 1, color: T.divider),
                  _buildInputArea(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: T.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Toggle sidebar
          _HBtn(
            icon: _sidebarOpen ? Icons.menu_open_rounded : Icons.menu_rounded,
            onTap: () => setState(() => _sidebarOpen = !_sidebarOpen),
            tooltip: _sidebarOpen ? 'Hide sidebar' : 'Show sidebar',
          ),
          const SizedBox(width: 12),

          // Logo
          AnimatedBuilder(
            animation: _pulseCtrl,
            builder: (_, __) => Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: T.cyanFaint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: T.cyan.withOpacity(0.4 + _pulseCtrl.value * 0.4),
                ),
              ),
              child: const Icon(Icons.memory_rounded, color: T.cyan, size: 16),
            ),
          ),
          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Neural Chat',
                  style: TextStyle(
                    color: T.textPri,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (_, __) => Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: T.cyan,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: T.cyan.withOpacity(
                                0.5 + _pulseCtrl.value * 0.5,
                              ),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$_selectedModel · offline',
                      style: const TextStyle(color: T.textSec, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),

          _HBtn(
            icon: Icons.settings_outlined,
            onTap: _showSettings,
            tooltip: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    final msgs = _active?.messages ?? [];

    if (msgs.isEmpty) {
      return _EmptyState(
        onTap: () => _focusNode.requestFocus(),
        pulseCtrl: _pulseCtrl,
      );
    }

    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      itemCount: msgs.length,
      itemBuilder: (_, i) => _MessageRow(message: msgs[i]),
    );
  }

  Widget _buildInputArea() {
    final canSend = _inputCtrl.text.trim().isNotEmpty && !_busy;

    return Container(
      color: T.surface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, child) => Container(
                decoration: BoxDecoration(
                  color: T.inputBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _focusNode.hasFocus
                        ? T.cyan.withOpacity(0.4 + _pulseCtrl.value * 0.25)
                        : T.divider,
                  ),
                  boxShadow: _focusNode.hasFocus
                      ? [BoxShadow(color: T.cyanGlow, blurRadius: 12)]
                      : null,
                ),
                child: child!,
              ),
              child: TextField(
                controller: _inputCtrl,
                focusNode: _focusNode,
                maxLines: 6,
                minLines: 1,
                style: const TextStyle(
                  color: T.textPri,
                  fontSize: 14,
                  height: 1.55,
                ),
                decoration: const InputDecoration(
                  hintText: 'Message...',
                  hintStyle: TextStyle(color: T.textHint, fontSize: 14),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
                onSubmitted: (_) => _sendMessage(),
                textInputAction: TextInputAction.send,
              ),
            ),
          ),
          const SizedBox(width: 10),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: canSend ? T.cyanFaint : T.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: canSend ? T.cyan.withOpacity(0.5) : T.divider,
              ),
              boxShadow: canSend
                  ? [BoxShadow(color: T.cyanGlow, blurRadius: 14)]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: canSend ? _sendMessage : null,
                child: Center(
                  child: _busy
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            valueColor: const AlwaysStoppedAnimation(T.cyan),
                          ),
                        )
                      : Icon(
                          Icons.arrow_upward_rounded,
                          color: canSend ? T.cyan : T.textHint,
                          size: 20,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SIDEBAR
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _Sidebar extends StatelessWidget {
  final List<Conversation> convos;
  final Conversation? active;
  final VoidCallback onNew;
  final ValueChanged<Conversation> onSelect;
  final ValueChanged<Conversation> onDelete;
  final String model;
  final AnimationController pulseCtrl;

  const _Sidebar({
    required this.convos,
    required this.active,
    required this.onNew,
    required this.onSelect,
    required this.onDelete,
    required this.model,
    required this.pulseCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: T.sidebar,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 8),
            child: Row(
              children: [
                const Text(
                  'Chats',
                  style: TextStyle(
                    color: T.textSec,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: onNew,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: T.cyanFaint,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: T.cyan.withOpacity(0.3)),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      color: T.cyan,
                      size: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Conversation list
          Expanded(
            child: convos.isEmpty
                ? const Center(
                    child: Text(
                      'No conversations',
                      style: TextStyle(color: T.textHint, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    itemCount: convos.length,
                    itemBuilder: (_, i) {
                      final convo = convos[i];
                      final isActive = convo == active;
                      return _ConvoTile(
                        convo: convo,
                        isActive: isActive,
                        onTap: () => onSelect(convo),
                        onDelete: () => onDelete(convo),
                      );
                    },
                  ),
          ),

          // Footer — model badge
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: T.divider)),
            ),
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: pulseCtrl,
                  builder: (_, __) => Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: T.cyan,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: T.cyan.withOpacity(
                            0.4 + pulseCtrl.value * 0.4,
                          ),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    model,
                    style: const TextStyle(color: T.textSec, fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// CONVERSATION TILE
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _ConvoTile extends StatefulWidget {
  final Conversation convo;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ConvoTile({
    required this.convo,
    required this.isActive,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_ConvoTile> createState() => _ConvoTileState();
}

class _ConvoTileState extends State<_ConvoTile> {
  bool _hovered = false;

  String _formatDate(DateTime d) {
    final now = DateTime.now();
    final diff = now.difference(d);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: widget.isActive
                ? T.cyanFaint
                : _hovered
                ? T.card
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.isActive
                  ? T.cyan.withOpacity(0.2)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.convo.title,
                      style: TextStyle(
                        color: widget.isActive ? T.textPri : T.textSec,
                        fontSize: 12.5,
                        fontWeight: widget.isActive
                            ? FontWeight.w500
                            : FontWeight.normal,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.convo.messages.length ~/ 2} messages · ${_formatDate(widget.convo.createdAt)}',
                      style: const TextStyle(color: T.textHint, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              if (_hovered || widget.isActive)
                GestureDetector(
                  onTap: widget.onDelete,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: T.textHint,
                      size: 14,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// MESSAGE ROW
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _MessageRow extends StatelessWidget {
  final Message message;
  const _MessageRow({required this.message});

  String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    final apm = t.hour < 12 ? 'AM' : 'PM';
    return '$h:$m $apm';
  }

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isUser
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[_Av(isUser: false), const SizedBox(width: 10)],
          Flexible(
            child: Column(
              crossAxisAlignment: isUser
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: isUser ? T.userBg : T.botBg,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(14),
                      topRight: const Radius.circular(14),
                      bottomLeft: Radius.circular(isUser ? 14 : 3),
                      bottomRight: Radius.circular(isUser ? 3 : 14),
                    ),
                    border: Border.all(
                      color: isUser
                          ? T.blue.withOpacity(0.2)
                          : T.cyan.withOpacity(0.1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isUser
                            ? T.blue.withOpacity(0.08)
                            : T.cyan.withOpacity(0.05),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: message.isLoading
                      ? const _TypingDots()
                      : SelectableText(
                          message.content,
                          style: TextStyle(
                            color: isUser ? T.textPri : T.textPri,
                            fontSize: 14,
                            height: 1.65,
                          ),
                        ),
                ),
                const SizedBox(height: 4),
                Text(
                  _time(message.time),
                  style: const TextStyle(color: T.textHint, fontSize: 10.5),
                ),
              ],
            ),
          ),
          if (isUser) ...[const SizedBox(width: 10), _Av(isUser: true)],
        ],
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SHARED SMALL WIDGETS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _Av extends StatelessWidget {
  final bool isUser;
  const _Av({required this.isUser});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: isUser ? T.blueFaint : T.cyanFaint,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: isUser ? T.blue.withOpacity(0.25) : T.cyan.withOpacity(0.2),
        ),
      ),
      child: Icon(
        isUser ? Icons.person_outline_rounded : Icons.memory_rounded,
        size: 14,
        color: isUser ? T.blue : T.cyan,
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots>
    with TickerProviderStateMixin {
  late final List<AnimationController> _ctrls;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(3, (i) {
      final c = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 480),
      );
      Future.delayed(Duration(milliseconds: i * 155), () {
        if (mounted) c.repeat(reverse: true);
      });
      return c;
    });
  }

  @override
  void dispose() {
    for (final c in _ctrls) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          return AnimatedBuilder(
            animation: _ctrls[i],
            builder: (_, __) => Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              child: Transform.translate(
                offset: Offset(0, -4 * _ctrls[i].value),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: T.cyanDim.withOpacity(0.4 + 0.6 * _ctrls[i].value),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onTap;
  final AnimationController pulseCtrl;
  const _EmptyState({required this.onTap, required this.pulseCtrl});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: pulseCtrl,
            builder: (_, __) => Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: T.cyanFaint,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: T.cyan.withOpacity(0.2 + pulseCtrl.value * 0.2),
                ),
                boxShadow: [
                  BoxShadow(
                    color: T.cyan.withOpacity(0.06 + pulseCtrl.value * 0.04),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: const Icon(Icons.memory_rounded, color: T.cyan, size: 26),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'How can I help you?',
            style: TextStyle(
              color: T.textPri,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Running locally · private & free',
            style: TextStyle(color: T.textSec, fontSize: 12.5),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: T.cyanFaint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: T.cyan.withOpacity(0.3)),
              ),
              child: const Text(
                'Start typing',
                style: TextStyle(
                  color: T.cyan,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _HBtn({required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(7)),
          child: Icon(icon, color: T.textSec, size: 18),
        ),
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// SETTINGS DIALOG HELPERS
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _SettingLabel extends StatelessWidget {
  final String text;
  const _SettingLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: T.textSec,
        fontSize: 10,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.5,
      ),
    );
  }
}

class _SettingField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  const _SettingField({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: T.inputBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: T.divider),
      ),
      child: TextField(
        controller: controller,
        style: const TextStyle(color: T.textPri, fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: T.textHint, fontSize: 13),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
      ),
    );
  }
}

class _SettingDropdown extends StatelessWidget {
  final String value;
  final List<String> models;
  final ValueChanged<String?> onChanged;
  const _SettingDropdown({
    required this.value,
    required this.models,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safe = models.contains(value)
        ? value
        : (models.isNotEmpty ? models.first : null);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: T.inputBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: T.divider),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safe,
          isExpanded: true,
          dropdownColor: T.card,
          style: const TextStyle(color: T.textPri, fontSize: 13),
          iconEnabledColor: T.textSec,
          items: models
              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _DlgBtn extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback onTap;
  const _DlgBtn({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? T.cyanFaint : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: primary ? T.cyan.withOpacity(0.4) : T.divider,
            ),
            boxShadow: primary
                ? [BoxShadow(color: T.cyanGlow, blurRadius: 12)]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: primary ? T.cyan : T.textSec,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
