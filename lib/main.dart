import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

// ==========================================
// НАСТРОЙКИ
// ==========================================
const String apiUrl = 'http://f000000.xsph.ru/api.php'; // ЗАМЕНИТЕ НА ВАШ РЕАЛЬНЫЙ URL

// ==========================================
// МЕНЕДЖЕР API И СЕССИЙ
// ==========================================
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  String? _sessionId;

  Future<Map<String, dynamic>> request(
    String action, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? queryParams,
  }) async {
    final uri = Uri.parse(apiUrl).replace(
      queryParameters: {'action': action, ...?queryParams},
    );

    final headers = {'Content-Type': 'application/json'};
    if (_sessionId != null) {
      headers['Cookie'] = 'PHPSESSID=$_sessionId';
    }

    http.Response response;
    if (method == 'POST') {
      response = await http.post(uri, headers: headers, body: jsonEncode(body));
    } else {
      response = await http.get(uri, headers: headers);
    }

    // Сохраняем сессию из заголовков ответа
    if (response.headers.containsKey('set-cookie')) {
      final cookies = response.headers['set-cookie']!.split(';');
      for (var cookie in cookies) {
        if (cookie.trim().startsWith('PHPSESSID=')) {
          _sessionId = cookie.trim().split('=')[1];
          break;
        }
      }
    }

    if (response.statusCode >= 500) {
      throw Exception('Ошибка сервера: ${response.statusCode}');
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  void clearSession() {
    _sessionId = null;
  }
}

// ==========================================
// УТИЛИТЫ
// ==========================================
Color getAvatarColor(String name) {
  final colors = [
    const Color(0xFFE6B6FF),
    const Color(0xFFB6D4FF),
    const Color(0xFFB6FFD4),
    const Color(0xFFFFD4B6),
    const Color(0xFFFFB6C8),
    const Color(0xFFC8B6FF),
  ];
  int hash = 0;
  for (int i = 0; i < name.length; i++) {
    hash = name.codeUnitAt(i) + ((hash << 5) - hash);
  }
  return colors[hash.abs() % colors.length];
}

String getInitials(String name) => name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';

String formatTime(String dateStr) {
  try {
    final d = DateTime.parse(dateStr.replaceAll(' ', 'T'));
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  } catch (e) {
    return '';
  }
}

// ==========================================
// ГЛАВНОЕ ПРИЛОЖЕНИЕ
// ==========================================
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Мяу чат',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFD0BCFF),
          onPrimary: Color(0xFF381E72),
          primaryContainer: Color(0xFF4F378B),
          onPrimaryContainer: Color(0xFFEADDFF),
          surface: Color(0xFF141218),
          surfaceContainer: Color(0xFF1D1B20),
          surfaceContainerHigh: Color(0xFF2B2930),
          surfaceContainerHighest: Color(0xFF36343B),
          onSurface: Color(0xFFE6E0E9),
          onSurfaceVariant: Color(0xFFCAC4D0),
          outline: Color(0xFF938F99),
          outlineVariant: Color(0xFF49454F),
          error: Color(0xFFF2B8B5),
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: Color(0xFF1D1B20),
        ),
      ),
      home: const AuthWrapper(),
    );
  }
}

// ==========================================
// ОБЕРТКА АВТОРИЗАЦИИ
// ==========================================
class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _isLoading = true;
  Map<String, dynamic>? _user;

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    try {
      final res = await ApiClient().request('check');
      if (res['ok'] == true && res['logged_in'] == true) {
        setState(() {
          _user = res['user'];
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF141218),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_user != null) {
      return MainScreen(user: _user!);
    }
    return const AuthScreen();
  }
}

// ==========================================
// ЭКРАН АВТОРИЗАЦИИ
// ==========================================
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _loginFormKey = GlobalKey<FormState>();
  final _regFormKey = GlobalKey<FormState>();

  final _loginUsernameCtrl = TextEditingController();
  final _loginPassCtrl = TextEditingController();
  final _regUsernameCtrl = TextEditingController();
  final _regPassCtrl = TextEditingController();
  final _regPassConfirmCtrl = TextEditingController();

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _loginUsernameCtrl.dispose();
    _loginPassCtrl.dispose();
    _regUsernameCtrl.dispose();
    _regPassCtrl.dispose();
    _regPassConfirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      final res = await ApiClient().request('login', method: 'POST', body: {
        'username': _loginUsernameCtrl.text.trim(),
        'password': _loginPassCtrl.text,
      });
      if (res['ok'] == true) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MainScreen(user: res['user'])));
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Ошибка входа'), backgroundColor: Theme.of(context).colorScheme.error));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ошибка сети'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitRegister() async {
    if (!_regFormKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      final res = await ApiClient().request('register', method: 'POST', body: {
        'username': _regUsernameCtrl.text.trim(),
        'password': _regPassCtrl.text,
      });
      if (res['ok'] == true) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MainScreen(user: res['user'])));
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Ошибка регистрации'), backgroundColor: Theme.of(context).colorScheme.error));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ошибка сети'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Card(
              color: cs.surfaceContainer,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64, height: 64,
                      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.pets_rounded, size: 32, color: Colors.white),
                    ),
                    const SizedBox(height: 16),
                    Text('Мяу чат', style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 24),
                    TabBar(
                      controller: _tabController,
                      indicatorColor: cs.primary,
                      labelColor: cs.primary,
                      unselectedLabelColor: cs.onSurfaceVariant,
                      tabs: const [Tab(text: 'Вход'), Tab(text: 'Регистрация')],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 280,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          // Форма входа
                          Form(
                            key: _loginFormKey,
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _loginUsernameCtrl,
                                  decoration: const InputDecoration(labelText: 'Имя пользователя', border: OutlineInputBorder()),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'Введите имя' : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _loginPassCtrl,
                                  obscureText: true,
                                  decoration: const InputDecoration(labelText: 'Пароль', border: OutlineInputBorder()),
                                  validator: (v) => v == null || v.isEmpty ? 'Введите пароль' : null,
                                ),
                              ],
                            ),
                          ),
                          // Форма регистрации
                          Form(
                            key: _regFormKey,
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _regUsernameCtrl,
                                  decoration: const InputDecoration(labelText: 'Придумайте имя', border: OutlineInputBorder()),
                                  validator: (v) => (v == null || v.trim().length < 3) ? 'Минимум 3 символа' : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _regPassCtrl,
                                  obscureText: true,
                                  decoration: const InputDecoration(labelText: 'Придумайте пароль', border: OutlineInputBorder()),
                                  validator: (v) => (v == null || v.length < 6) ? 'Минимум 6 символов' : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _regPassConfirmCtrl,
                                  obscureText: true,
                                  decoration: const InputDecoration(labelText: 'Повторите пароль', border: OutlineInputBorder()),
                                  validator: (v) => v != _regPassCtrl.text ? 'Пароли не совпадают' : null,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _isSubmitting ? null : (_tabController.index == 0 ? _submitLogin : _submitRegister),
                        child: _isSubmitting 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(_tabController.index == 0 ? 'Войти' : 'Создать аккаунт'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// ГЛАВНЫЙ ЭКРАН С НАВИГАЦИЕЙ
// ==========================================
class MainScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const MainScreen({super.key, required this.user});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final screens = [
      ChatsTab(key: const ValueKey('chats'), onNavigateToPeople: () => setState(() => _currentIndex = 1)),
      PeopleTab(key: const ValueKey('people')),
      ProfileTab(key: const ValueKey('profile'), user: widget.user),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_rounded), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.group_rounded), label: 'Люди'),
          NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Профиль'),
        ],
      ),
    );
  }
}

// ==========================================
// ВКЛАДКА "ЧАТЫ"
// ==========================================
class ChatsTab extends StatefulWidget {
  final VoidCallback onNavigateToPeople;
  const ChatsTab({super.key, required this.onNavigateToPeople});

  @override
  State<ChatsTab> createState() => _ChatsTabState();
}

class _ChatsTabState extends State<ChatsTab> {
  List<dynamic> _dialogs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDialogs();
  }

  Future<void> _loadDialogs() async {
    try {
      final res = await ApiClient().request('dialogs');
      if (res['ok'] == true && mounted) {
        setState(() {
          _dialogs = res['dialogs'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Мяу чат')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _dialogs.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.chat_bubble_rounded, size: 64, color: cs.onSurfaceVariant.withOpacity(0.5)),
                      const SizedBox(height: 16),
                      Text('Нет диалогов', style: Theme.of(context).textTheme.bodyLarge),
                      Text('Найдите пользователя через поиск', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: _dialogs.length,
                  itemBuilder: (context, index) {
                    final d = _dialogs[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: getAvatarColor(d['username']),
                        child: Text(getInitials(d['username']), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                      ),
                      title: Text(d['username'], style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(d['last_message'] ?? 'Нет сообщений', maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text(formatTime(d['last_time'] ?? ''), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                      onTap: () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peer: d)));
                      },
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.onNavigateToPeople,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('Написать'),
      ),
    );
  }
}

// ==========================================
// ВКЛАДКА "ЛЮДИ"
// ==========================================
class PeopleTab extends StatefulWidget {
  const PeopleTab({super.key});

  @override
  State<PeopleTab> createState() => _PeopleTabState();
}

class _PeopleTabState extends State<PeopleTab> {
  final _searchCtrl = TextEditingController();
  List<dynamic> _users = [];
  bool _isLoading = false;
  Timer? _debounce;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _fetchUsers(query.trim());
    });
  }

  Future<void> _fetchUsers(String query) async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiClient().request('users', queryParams: query.isEmpty ? null : {'q': query});
      if (res['ok'] == true && mounted) {
        setState(() {
          _users = res['users'] ?? [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Поиск людей')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Введите ник...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: cs.surfaceContainerHigh,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    itemCount: _users.length,
                    itemBuilder: (context, index) {
                      final u = _users[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: getAvatarColor(u['username']),
                          child: Text(getInitials(u['username']), style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                        ),
                        title: Text(u['username']),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peer: u)));
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// ВКЛАДКА "ПРОФИЛЬ"
// ==========================================
class ProfileTab extends StatelessWidget {
  final Map<String, dynamic> user;
  const ProfileTab({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              CircleAvatar(
                radius: 48,
                backgroundColor: getAvatarColor(user['username']),
                child: Text(getInitials(user['username']), style: const TextStyle(fontSize: 32, color: Colors.black, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 24),
              Text(user['username'], style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 48),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    await ApiClient().request('logout', method: 'POST');
                    ApiClient().clearSession();
                    if (context.mounted) {
                      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const AuthWrapper()), (route) => false);
                    }
                  },
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Выйти из аккаунта'),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                    padding: const EdgeInsets.symmetric(vertical: 16),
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

// ==========================================
// ЭКРАН ЛИЧНОЙ ПЕРЕПИСКИ
// ==========================================
class ChatScreen extends StatefulWidget {
  final Map<String, dynamic> peer;
  const ChatScreen({super.key, required this.peer});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<dynamic> _messages = [];
  Timer? _timer;
  bool _isSending = false;
  int? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
    _loadMessages();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _loadMessages());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _messageCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUser() async {
    try {
      final res = await ApiClient().request('check');
      if (res['ok'] == true && res['logged_in'] == true) {
        setState(() => _currentUserId = res['user']['id']);
      }
    } catch (e) {}
  }

  Future<void> _loadMessages() async {
    try {
      final res = await ApiClient().request('messages', queryParams: {'peer_id': widget.peer['id'].toString()});
      if (res['ok'] == true && mounted) {
        final newMessages = res['messages'] as List;
        // Простая проверка на новые сообщения для предотвращения лишней перерисовки
        if (_messages.length != newMessages.length || (_messages.isNotEmpty && newMessages.isNotEmpty && _messages.last['id'] != newMessages.last['id'])) {
          setState(() => _messages = newMessages);
          _scrollToBottom();
        }
      }
    } catch (e) {}
  }

  void _scrollToBottom() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      final res = await ApiClient().request('send', method: 'POST', body: {
        'receiver_id': widget.peer['id'],
        'message': text,
      });
      if (res['ok'] == true) {
        _messageCtrl.clear();
        _loadMessages();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['error'] ?? 'Ошибка отправки')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ошибка сети')));
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isMe = (int? msgSenderId) => msgSenderId == _currentUserId;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: getAvatarColor(widget.peer['username']),
              child: Text(getInitials(widget.peer['username']), style: const TextStyle(fontSize: 14, color: Colors.black, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            Text(widget.peer['username'], style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  final mine = isMe(msg['sender_id']);
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                      child: Container(
                        margin: EdgeInsets.only(bottom: 8, left: mine ? 40 : 0, right: mine ? 0 : 40),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? cs.primaryContainer : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(mine ? 20 : 4),
                            bottomRight: Radius.circular(mine ? 4 : 20),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(msg['message'], style: TextStyle(color: mine ? cs.onPrimaryContainer : cs.onSurface)),
                            const SizedBox(height: 4),
                            Text(formatTime(msg['created_at']), style: TextStyle(fontSize: 11, color: mine ? cs.onPrimaryContainer.withOpacity(0.7) : cs.onSurfaceVariant)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                border: Border(top: BorderSide(color: cs.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageCtrl,
                        maxLines: 5,
                        minLines: 1,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendMessage(),
                        decoration: InputDecoration(
                          hintText: 'Сообщение',
                          filled: true,
                          fillColor: cs.surfaceContainerHigh,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: FilledButton(
                        onPressed: _isSending ? null : _sendMessage,
                        style: FilledButton.styleFrom(shape: const CircleBorder(), padding: EdgeInsets.zero),
                        child: _isSending 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
