import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

const Color discYouBackground = Color(0xFF0B0814);
const Color discYouSurface = Color(0xFF171126);
const Color discYouPurple = Color(0xFF9B5CFF);
const Color discYouPink = Color(0xFFE45BFF);

bool isValidDiscYouUsername(String username) =>
    RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(username);

bool isValidDiscYouEmail(String email) {
  final value = email.trim();
  final at = value.indexOf('@');
  if (at <= 0 || at != value.lastIndexOf('@') || value.contains(' ')) {
    return false;
  }
  final domain = value.substring(at + 1);
  return domain.contains('.') && !domain.startsWith('.') && !domain.endsWith('.');
}

bool isValidDiscYouMessage(String content) {
  final normalized = content.trim();
  return normalized.isNotEmpty && normalized.length <= 4000;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var configured = false;
  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        anonKey: supabaseAnonKey,
      );
      configured = true;
    } catch (error) {
      debugPrint('Supabase initialization failed: $error');
    }
  }

  runApp(DiscYouApp(configured: configured));
}

class DiscYouApp extends StatelessWidget {
  const DiscYouApp({super.key, required this.configured});

  final bool configured;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DiscYou',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: discYouBackground,
        colorScheme: const ColorScheme.dark(
          primary: discYouPurple,
          secondary: discYouPink,
          surface: discYouSurface,
        ),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: discYouSurface,
          hintStyle: const TextStyle(color: Colors.white38),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: discYouPurple, width: 1.4),
          ),
        ),
      ),
      home: configured
          ? const AuthGate()
          : const SupabaseSetupScreen(),
    );
  }
}

class SupabaseSetupScreen extends StatelessWidget {
  const SupabaseSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _BrandMark(),
                  const SizedBox(height: 24),
                  const Text(
                    'DiscYou почти готов',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Для настоящих аккаунтов нужно подключить проект Supabase. '
                    'Код авторизации уже подготовлен, но адрес проекта и публичный ключ ещё не добавлены.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, height: 1.5),
                  ),
                  const SizedBox(height: 22),
                  const _InfoPanel(
                    title: 'Что потребуется',
                    text: 'SUPABASE_URL и SUPABASE_ANON_KEY. '
                        'Не присылай пароль базы данных или service_role key.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session != null) return const CommunityScreen();
        return const WelcomeScreen();
      },
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 78,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          colors: [discYouPurple, discYouPink],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: discYouPurple.withOpacity(0.32),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      child: const Icon(Icons.forum_rounded, size: 40, color: Colors.white),
    );
  }
}

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();

  bool _isRegister = false;
  bool _awaitingPhoneOtp = false;
  bool _hidePassword = true;
  bool _busy = false;
  String? _phoneBeingVerified;

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _identifierController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  String get _normalizedPhone =>
      _phoneController.text.replaceAll(RegExp(r'[\s()-]'), '');

  String get _normalizedIdentifier =>
      _identifierController.text.trim().replaceAll(RegExp(r'[\s()-]'), '');

  Future<void> _submit() async {
    final password = _passwordController.text;
    if (password.length < 8) {
      _showMessage('Пароль должен содержать минимум 8 символов.');
      return;
    }

    setState(() => _busy = true);
    try {
      if (_isRegister) {
        final displayName = _nameController.text.trim();
        final username = _usernameController.text.trim().replaceFirst('@', '').toLowerCase();
        final email = _emailController.text.trim();
        final phone = _normalizedPhone;

        if (displayName.length < 2) {
          _showMessage('Укажи имя или ник длиной минимум 2 символа.');
          return;
        }
        if (!isValidDiscYouUsername(username)) {
          _showMessage('Username: 3–24 символа, только a-z, 0-9 и _.');
          return;
        }
        if (!isValidDiscYouEmail(email)) {
          _showMessage('Укажи корректный адрес электронной почты.');
          return;
        }
        if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone)) {
          _showMessage('Укажи номер в международном формате, например +4915112345678.');
          return;
        }

        final response = await Supabase.instance.client.auth.signUp(
          email: email,
          password: password,
          data: {
            'username': username,
            'display_name': displayName,
            'pending_phone': phone,
          },
        );

        if (!mounted) return;
        if (response.session != null) {
          await _startPhoneLink(phone);
        } else {
          _showMessage(
            'Аккаунт создан. Подтверди email, затем войди — мы привяжем телефон к этому же аккаунту.',
          );
        }
      } else {
        final identifier = _normalizedIdentifier;
        final isPhone = identifier.startsWith('+');
        if (isPhone && !RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(identifier)) {
          _showMessage('Проверь номер телефона и код страны.');
          return;
        }
        if (!isPhone && !isValidDiscYouEmail(identifier)) {
          _showMessage('Введи email или номер телефона с кодом страны.');
          return;
        }

        if (isPhone) {
          await Supabase.instance.client.auth.signInWithPassword(
            phone: identifier,
            password: password,
          );
        } else {
          await Supabase.instance.client.auth.signInWithPassword(
            email: identifier,
            password: password,
          );
        }

        final user = Supabase.instance.client.auth.currentUser;
        final pendingPhone = user?.userMetadata?['pending_phone'] as String?;
        if (user != null &&
            (user.phone == null || user.phone!.isEmpty) &&
            pendingPhone != null &&
            pendingPhone.isNotEmpty) {
          await _startPhoneLink(pendingPhone);
        }
      }
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (error) {
      if (mounted) _showMessage('Не удалось выполнить запрос. Проверь подключение и настройки: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startPhoneLink(String phone) async {
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(phone: phone),
    );
    if (!mounted) return;
    setState(() {
      _phoneBeingVerified = phone;
      _awaitingPhoneOtp = true;
    });
    _showMessage('SMS отправлено. Введи код, чтобы привязать телефон к этому аккаунту.');
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _phoneBeingVerified;
    final token = _otpController.text.trim();
    if (phone == null || !RegExp(r'^\d{6}$').hasMatch(token)) {
      _showMessage('Введи шестизначный код из SMS.');
      return;
    }

    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.phoneChange,
      );
      if (!mounted) return;
      setState(() {
        _awaitingPhoneOtp = false;
        _phoneBeingVerified = null;
        _otpController.clear();
      });
      _showMessage('Телефон подтверждён и привязан к твоему аккаунту DiscYou.');
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось проверить код. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('already registered') || lower.contains('already exists') ||
        lower.contains('duplicate key')) {
      return 'Этот email, телефон или username уже используется.';
    }
    if (lower.contains('phone') && (lower.contains('disabled') || lower.contains('not enabled'))) {
      return 'Вход по телефону ещё не включён в настройках Supabase.';
    }
    if (lower.contains('sms') || lower.contains('provider')) {
      return 'Не настроена отправка SMS. Подключи SMS-провайдера в Supabase.';
    }
    if (lower.contains('profiles_username')) {
      return 'Этот username уже занят. Выбери другой.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Неверный email/телефон или пароль.';
    }
    if (lower.contains('password')) {
      return 'Пароль должен содержать минимум 8 символов.';
    }
    return message;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    bool obscure = false,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      textCapitalization: capitalization,
      autocorrect: false,
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: const Color(0xFFC7A6FF)),
        hintText: hint,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final registering = _isRegister;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  const Center(child: _BrandMark()),
                  const SizedBox(height: 18),
                  const Text(
                    'DiscYou',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your community. Your vibe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 14),
                  ),
                  const SizedBox(height: 34),
                  Text(
                    registering ? 'Создай свой аккаунт' : 'С возвращением!',
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    registering
                        ? 'Всё необходимое — в одном аккаунте.'
                        : 'Войди по электронной почте или телефону.',
                    style: const TextStyle(color: Colors.white60, height: 1.4),
                  ),
                  const SizedBox(height: 22),
                  if (_awaitingPhoneOtp) ...[
                    const _InfoPanel(
                      title: 'Подтверждение телефона',
                      text: 'Мы отправили SMS-код. После подтверждения номер будет привязан к этому же аккаунту.',
                    ),
                    const SizedBox(height: 16),
                    _field(
                      controller: _otpController,
                      hint: 'Шестизначный код из SMS',
                      icon: Icons.sms_outlined,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _verifyPhoneOtp,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Text('Подтвердить телефон'),
                      ),
                    ),
                  ] else ...[
                    if (registering) ...[
                      _field(
                        controller: _nameController,
                        hint: 'Имя / ник',
                        icon: Icons.person_outline,
                        capitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 13),
                      _field(
                        controller: _usernameController,
                        hint: '@username',
                        icon: Icons.alternate_email,
                      ),
                      const SizedBox(height: 13),
                      _field(
                        controller: _phoneController,
                        hint: 'Номер телефона (+49...)',
                        icon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 13),
                      _field(
                        controller: _emailController,
                        hint: 'Электронная почта',
                        icon: Icons.mail_outline,
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ] else ...[
                      _field(
                        controller: _identifierController,
                        hint: 'Email или номер телефона',
                        icon: Icons.person_outline,
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ],
                    const SizedBox(height: 13),
                    TextField(
                      controller: _passwordController,
                      obscureText: _hidePassword,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFFC7A6FF)),
                        hintText: 'Пароль (минимум 8 символов)',
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hidePassword = !_hidePassword),
                          icon: Icon(_hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (registering)
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: const Color(0xFF191326),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: discYouPurple.withOpacity(0.25)),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.shield_outlined, color: Color(0xFFC7A6FF)),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Один аккаунт — два способа входа. Email и телефон будут привязаны к одному профилю.',
                                style: TextStyle(color: Colors.white70, height: 1.4, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [discYouPurple, discYouPink],
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: discYouPurple.withOpacity(0.22),
                              blurRadius: 18,
                              offset: const Offset(0, 7),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: _busy ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            disabledBackgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _busy
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  registering ? 'Создать аккаунт' : 'Войти',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _isRegister = !_isRegister;
                                _awaitingPhoneOtp = false;
                              }),
                      child: Text(
                        registering
                            ? 'Уже есть аккаунт? Войти'
                            : 'Нет аккаунта? Зарегистрироваться',
                        style: const TextStyle(color: Color(0xFFC7A6FF)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Для подтверждения почты и телефона могут потребоваться код или ссылка.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _selectedIndex = 0;

  String get _username {
    final user = Supabase.instance.client.auth.currentUser;
    final value = user?.userMetadata?['username'];
    if (value is String && value.isNotEmpty) return '@$value';
    return user?.email ?? 'Пользователь DiscYou';
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeTab(),
      const _SimpleTab(
        icon: Icons.explore_outlined,
        title: 'Обзор сообществ',
        subtitle: 'Здесь появится поиск серверов и каналов.',
      ),
      const _SimpleTab(
        icon: Icons.inbox_outlined,
        title: 'Сообщения',
        subtitle: 'Здесь будут личные переписки и друзья.',
      ),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: discYouBackground,
        title: const Text(
          'DiscYou',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: discYouSurface,
        indicatorColor: discYouPurple.withOpacity(0.25),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({required this.username, required this.onSignOut});

  final String username;
  final Future<void> Function() onSignOut;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late String _username;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      final value = profile?['username'];
      if (mounted && value is String && value.isNotEmpty) {
        setState(() => _username = '@$value');
      }
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _editUsername() async {
    final controller = TextEditingController(
      text: _username.replaceFirst('@', ''),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          maxLength: 24,
          decoration: const InputDecoration(
            prefixText: '@',
            hintText: 'username',
            helperText: '3–24 символа: a-z, 0-9 и _',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    final username = controller.text.trim().toLowerCase();
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Username должен содержать 3–24 символа: a-z, 0-9 и _.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'username': username})
          .eq('id', user.id)
          .select('username')
          .single();

      // Keep the auth metadata in sync for places that display the username.
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {'username': username}),
        );
      } catch (error) {
        debugPrint('Username metadata refresh failed: $error');
      }

      if (!mounted) return;
      setState(() => _username = '@$username');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: Color(0xFF39205F),
              child: Icon(Icons.person, size: 42, color: Color(0xFFD8BFFF)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editUsername,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_outlined),
              label: const Text('Изменить username'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : widget.onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Выйти из аккаунта'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  late Future<List<Map<String, dynamic>>> _communities;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final userId = Supabase.instance.client.auth.currentUser!.id;
    final rows = await Supabase.instance.client
        .from('community_members')
        .select('community_id, communities!inner(id, name, description)')
        .eq('user_id', userId)
        .order('joined_at');
    return rows.map<Map<String, dynamic>>((row) {
      final community = row['communities'] as Map<String, dynamic>;
      return community;
    }).toList();
  }

  Future<void> _refresh() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _showCreateCommunity() async {
    _nameController.clear();
    _descriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Новое сообщество'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameController, maxLength: 64,
              decoration: const InputDecoration(hintText: 'Название сообщества')),
            const SizedBox(height: 12),
            TextField(controller: _descriptionController, maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Описание (необязательно)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название должно содержать минимум 2 символа.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final id = await Supabase.instance.client.rpc('create_community', params: {
        'p_name': name,
        'p_description': _descriptionController.text.trim(),
      });
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщество создано!')),
      );
      final rows = await Supabase.instance.client
          .from('communities').select('id,name').eq('id', id).single();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => CommunityDetailScreen(
          communityId: rows['id'] as String,
          communityName: rows['name'] as String,
        ),
      ));
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать сообщество: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFF39205F), Color(0xFF211431)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.35)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(
                  color: Color(0xFFD8BFFF), fontSize: 11,
                  fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                SizedBox(height: 12),
                Text('Найди своих.', style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('Создавай сообщества, общайся и делись тем, что важно.',
                  style: TextStyle(color: Colors.white70, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const Expanded(child: Text('Твои сообщества',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                onPressed: _creating ? null : _showCreateCommunity,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Создать'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return _InfoPanel(title: 'Не удалось загрузить сообщества',
                  text: 'Проверь подключение и обнови экран. ${snapshot.error}');
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Пока здесь пусто',
                  text: 'Создай первое сообщество — для друзей, игр или общих интересов.',
                );
              }
              return Column(
                children: items.map((community) => Card(
                  color: discYouSurface,
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF39205F),
                      child: Icon(Icons.forum_rounded, color: Color(0xFFD8BFFF))),
                    title: Text(community['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((community['description'] as String?)?.isNotEmpty == true
                      ? community['description'] as String : 'Открыть каналы'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => CommunityDetailScreen(
                        communityId: community['id'] as String,
                        communityName: community['name'] as String,
                      ),
                    )),
                  ),
                )).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({
    super.key, required this.communityId, required this.communityName,
  });

  final String communityId;
  final String communityName;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  final _channelNameController = TextEditingController();
  final _channelDescriptionController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _channels;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
  }

  @override
  void dispose() {
    _channelNameController.dispose();
    _channelDescriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadChannels() async {
    final rows = await Supabase.instance.client.from('channels')
      .select('id,name,description')
      .eq('community_id', widget.communityId)
      .order('created_at');
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _showCreateChannelDialog() async {
    _channelNameController.clear();
    _channelDescriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Создать канал'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _channelNameController,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: 'Название: например, news',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _channelDescriptionController,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Описание (необязательно)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final name = _channelNameController.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Название: 2–40 символов, латинские буквы, цифры и дефис.'),
        ),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      await Supabase.instance.client.rpc('create_channel', params: {
        'p_community_id': widget.communityId,
        'p_name': name,
        'p_description': _channelDescriptionController.text.trim(),
      });
      setState(() => _channels = _loadChannels());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Канал создан.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать канал: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.communityName),
        actions: [
          IconButton(
            tooltip: 'Создать канал',
            onPressed: _creating ? null : _showCreateChannelDialog,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _channels,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Ошибка загрузки каналов: ${snapshot.error}'),
            );
          }
          final channels = snapshot.data ?? [];
          if (channels.isEmpty) {
            return const Center(
              child: Text('Каналов пока нет. Нажми +, чтобы создать первый.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'ТЕКСТОВЫЕ КАНАЛЫ',
                style: TextStyle(
                  color: Color(0xFFC7A6FF),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              ...channels.map((channel) => ListTile(
                leading: const Icon(Icons.tag, color: discYouPurple),
                title: Text(channel['name'] as String),
                subtitle: Text((channel['description'] as String?) ?? ''),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChannelChatScreen(
                    channelId: channel['id'] as String,
                    channelName: channel['name'] as String,
                  ),
                )),
              )),
            ],
          );
        },
      ),
    );
  }
}

class ChannelChatScreen extends StatefulWidget {
  const ChannelChatScreen({
    super.key, required this.channelId, required this.channelName,
  });

  final String channelId;
  final String channelName;

  @override
  State<ChannelChatScreen> createState() => _ChannelChatScreenState();
}

class _ChannelChatScreenState extends State<ChannelChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  late final Stream<List<Map<String, dynamic>>> _messageStream;

  @override
  void initState() {
    super.initState();
    _messageStream = Supabase.instance.client.from('messages')
      .stream(primaryKey: ['id'])
      .eq('channel_id', widget.channelId)
      .order('created_at');
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (_sending || text.isEmpty) return;
    if (!isValidDiscYouMessage(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение должно содержать не более 4000 символов.')),
      );
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сессия завершена. Войди снова.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('messages').insert({
        'channel_id': widget.channelId,
        'author_id': user.id,
        'content': text,
      });
      _messageController.clear();
    } catch (error) {
      debugPrint('Message send failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось отправить сообщение. Проверь подключение и доступ к каналу.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('# ${widget.channelName}')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messageStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) return Center(
                  child: Text('Ошибка загрузки сообщений: ${snapshot.error}'));
                if (!snapshot.hasData) return const Center(
                  child: CircularProgressIndicator());
                final messages = snapshot.data!;
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                final ordered = messages.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: ordered.length,
                  itemBuilder: (context, index) {
                    final message = ordered[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFF39205F) : discYouSurface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(message['content'] as String),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(child: TextField(
                    controller: _messageController,
                    minLines: 1, maxLines: 4, maxLength: 4000,
                    decoration: const InputDecoration(
                      hintText: 'Написать сообщение…', counterText: ''),
                    onSubmitted: (_) => _sendMessage(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: discYouSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text(text, style: const TextStyle(color: Colors.white54, height: 1.4)),
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: discYouPurple),
            const SizedBox(height: 18),
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
          ],
        ),
      ),
    );
  }
}
).hasMatch(phone)) {
        _showMessage('Введи номер в международном формате, например +4915112345678.');
        return;
      }
    } else if (!isValidDiscYouEmail(email)) {
      _showMessage('Укажи корректный адрес электронной почты.');
      return;
    }
    if (password.length < 8) {
      _showMessage('Пароль должен содержать минимум 8 символов.');
      return;
    }
    if (_isRegister && !isValidDiscYouUsername(username)) {
      _showMessage('Username: 3–24 символа, только a-z, 0-9 и _.');
      return;
    }

    setState(() => _busy = true);
    try {
      if (_isRegister) {
        final response = _isPhone
            ? await Supabase.instance.client.auth.signUp(
                phone: phone,
                password: password,
                data: {'username': username},
              )
            : await Supabase.instance.client.auth.signUp(
                email: email,
                password: password,
                data: {'username': username},
              );
        if (!mounted) return;
        if (response.session == null) {
          if (_isPhone) {
            setState(() => _awaitingPhoneOtp = true);
            _showMessage('SMS с кодом отправлено. Введи код из сообщения.');
          } else {
            _showMessage('Проверь почту и подтверди регистрацию.');
          }
        }
      } else {
        if (_isPhone) {
          await Supabase.instance.client.auth.signInWithPassword(
            phone: phone,
            password: password,
          );
        } else {
          await Supabase.instance.client.auth.signInWithPassword(
            email: email,
            password: password,
          );
        }
      }
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось выполнить запрос. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _normalizedPhone;
    final token = _otpController.text.trim();
    if (!RegExp(r'^\\d{6}$').hasMatch(token)) {
      _showMessage('Введи шестизначный код из SMS.');
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );
      if (!mounted) return;
      setState(() => _awaitingPhoneOtp = false);
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось проверить код. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('already registered') || lower.contains('already exists')) {
      return _isPhone
          ? 'Этот номер уже зарегистрирован.'
          : 'Этот email уже зарегистрирован.';
    }
    if (lower.contains('phone') && (lower.contains('disabled') || lower.contains('not enabled'))) {
      return 'Вход по телефону ещё не включён в настройках Supabase.';
    }
    if (lower.contains('sms') || lower.contains('provider')) {
      return 'Не настроена отправка SMS. Нужно подключить SMS-провайдера в Supabase.';
    }
    if (lower.contains('database error saving new user') ||
        lower.contains('duplicate key') ||
        lower.contains('profiles_username')) {
      return 'Этот username уже занят. Выбери другой.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Неверный email или пароль.';
    }
    if (lower.contains('password')) {
      return 'Пароль должен содержать минимум 8 символов.';
    }
    return message;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  const Center(child: _BrandMark()),
                  const SizedBox(height: 20),
                  const Text(
                    'DiscYou',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your community. Your vibe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 15),
                  ),
                  const SizedBox(height: 38),
                  Text(
                    _isRegister ? 'Создать аккаунт' : 'С возвращением',
                    style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Общайся, создавай сообщества и находи своих.',
                    style: TextStyle(color: Colors.white54),
                  ),
                  const SizedBox(height: 22),
                  if (_isRegister) ...[
                    TextField(
                      controller: _usernameController,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.alternate_email),
                        hintText: 'Уникальный username',
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Email'), icon: Icon(Icons.mail_outline)),
                      ButtonSegment(value: true, label: Text('Телефон'), icon: Icon(Icons.phone_outlined)),
                    ],
                    selected: {_isPhone},
                    onSelectionChanged: _busy || _awaitingPhoneOtp
                        ? null
                        : (selection) => setState(() => _isPhone = selection.first),
                  ),
                  const SizedBox(height: 14),
                  if (_isPhone)
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.phone_outlined),
                        hintText: 'Номер телефона (+49...)',
                        helperText: 'Укажи код страны, например +49 или +7.',
                      ),
                    )
                  else
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.mail_outline),
                        hintText: 'Электронная почта',
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passwordController,
                    obscureText: _hidePassword,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline),
                      hintText: 'Пароль (минимум 8 символов)',
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(_hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_awaitingPhoneOtp) ...[
                    TextField(
                      controller: _otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.sms_outlined),
                        hintText: 'Код из SMS',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _verifyPhoneOtp,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Text('Подтвердить номер'),
                      ),
                    ),
                  ] else
                  SizedBox(
                    height: 54,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [discYouPurple, discYouPink],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                _isRegister ? 'Создать аккаунт' : 'Войти',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? 'Уже есть аккаунт? Войти'
                          : 'Нет аккаунта? Зарегистрироваться',
                      style: const TextStyle(color: Color(0xFFC7A6FF)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Можно зарегистрироваться и входить через email или номер телефона. '
                    'Для подтверждения телефона нужен SMS-код.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _selectedIndex = 0;

  String get _username {
    final user = Supabase.instance.client.auth.currentUser;
    final value = user?.userMetadata?['username'];
    if (value is String && value.isNotEmpty) return '@$value';
    return user?.email ?? 'Пользователь DiscYou';
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeTab(),
      const _SimpleTab(
        icon: Icons.explore_outlined,
        title: 'Обзор сообществ',
        subtitle: 'Здесь появится поиск серверов и каналов.',
      ),
      const _SimpleTab(
        icon: Icons.inbox_outlined,
        title: 'Сообщения',
        subtitle: 'Здесь будут личные переписки и друзья.',
      ),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: discYouBackground,
        title: const Text(
          'DiscYou',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: discYouSurface,
        indicatorColor: discYouPurple.withOpacity(0.25),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({required this.username, required this.onSignOut});

  final String username;
  final Future<void> Function() onSignOut;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late String _username;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      final value = profile?['username'];
      if (mounted && value is String && value.isNotEmpty) {
        setState(() => _username = '@$value');
      }
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _editUsername() async {
    final controller = TextEditingController(
      text: _username.replaceFirst('@', ''),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          maxLength: 24,
          decoration: const InputDecoration(
            prefixText: '@',
            hintText: 'username',
            helperText: '3–24 символа: a-z, 0-9 и _',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    final username = controller.text.trim().toLowerCase();
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Username должен содержать 3–24 символа: a-z, 0-9 и _.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'username': username})
          .eq('id', user.id)
          .select('username')
          .single();

      // Keep the auth metadata in sync for places that display the username.
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {'username': username}),
        );
      } catch (error) {
        debugPrint('Username metadata refresh failed: $error');
      }

      if (!mounted) return;
      setState(() => _username = '@$username');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: Color(0xFF39205F),
              child: Icon(Icons.person, size: 42, color: Color(0xFFD8BFFF)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editUsername,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_outlined),
              label: const Text('Изменить username'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : widget.onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Выйти из аккаунта'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  late Future<List<Map<String, dynamic>>> _communities;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final userId = Supabase.instance.client.auth.currentUser!.id;
    final rows = await Supabase.instance.client
        .from('community_members')
        .select('community_id, communities!inner(id, name, description)')
        .eq('user_id', userId)
        .order('joined_at');
    return rows.map<Map<String, dynamic>>((row) {
      final community = row['communities'] as Map<String, dynamic>;
      return community;
    }).toList();
  }

  Future<void> _refresh() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _showCreateCommunity() async {
    _nameController.clear();
    _descriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Новое сообщество'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameController, maxLength: 64,
              decoration: const InputDecoration(hintText: 'Название сообщества')),
            const SizedBox(height: 12),
            TextField(controller: _descriptionController, maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Описание (необязательно)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название должно содержать минимум 2 символа.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final id = await Supabase.instance.client.rpc('create_community', params: {
        'p_name': name,
        'p_description': _descriptionController.text.trim(),
      });
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщество создано!')),
      );
      final rows = await Supabase.instance.client
          .from('communities').select('id,name').eq('id', id).single();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => CommunityDetailScreen(
          communityId: rows['id'] as String,
          communityName: rows['name'] as String,
        ),
      ));
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать сообщество: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFF39205F), Color(0xFF211431)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.35)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(
                  color: Color(0xFFD8BFFF), fontSize: 11,
                  fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                SizedBox(height: 12),
                Text('Найди своих.', style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('Создавай сообщества, общайся и делись тем, что важно.',
                  style: TextStyle(color: Colors.white70, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const Expanded(child: Text('Твои сообщества',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                onPressed: _creating ? null : _showCreateCommunity,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Создать'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return _InfoPanel(title: 'Не удалось загрузить сообщества',
                  text: 'Проверь подключение и обнови экран. ${snapshot.error}');
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Пока здесь пусто',
                  text: 'Создай первое сообщество — для друзей, игр или общих интересов.',
                );
              }
              return Column(
                children: items.map((community) => Card(
                  color: discYouSurface,
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF39205F),
                      child: Icon(Icons.forum_rounded, color: Color(0xFFD8BFFF))),
                    title: Text(community['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((community['description'] as String?)?.isNotEmpty == true
                      ? community['description'] as String : 'Открыть каналы'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => CommunityDetailScreen(
                        communityId: community['id'] as String,
                        communityName: community['name'] as String,
                      ),
                    )),
                  ),
                )).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({
    super.key, required this.communityId, required this.communityName,
  });

  final String communityId;
  final String communityName;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  final _channelNameController = TextEditingController();
  final _channelDescriptionController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _channels;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
  }

  @override
  void dispose() {
    _channelNameController.dispose();
    _channelDescriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadChannels() async {
    final rows = await Supabase.instance.client.from('channels')
      .select('id,name,description')
      .eq('community_id', widget.communityId)
      .order('created_at');
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _showCreateChannelDialog() async {
    _channelNameController.clear();
    _channelDescriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Создать канал'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _channelNameController,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: 'Название: например, news',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _channelDescriptionController,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Описание (необязательно)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final name = _channelNameController.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Название: 2–40 символов, латинские буквы, цифры и дефис.'),
        ),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      await Supabase.instance.client.rpc('create_channel', params: {
        'p_community_id': widget.communityId,
        'p_name': name,
        'p_description': _channelDescriptionController.text.trim(),
      });
      setState(() => _channels = _loadChannels());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Канал создан.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать канал: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.communityName),
        actions: [
          IconButton(
            tooltip: 'Создать канал',
            onPressed: _creating ? null : _showCreateChannelDialog,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _channels,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Ошибка загрузки каналов: ${snapshot.error}'),
            );
          }
          final channels = snapshot.data ?? [];
          if (channels.isEmpty) {
            return const Center(
              child: Text('Каналов пока нет. Нажми +, чтобы создать первый.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'ТЕКСТОВЫЕ КАНАЛЫ',
                style: TextStyle(
                  color: Color(0xFFC7A6FF),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              ...channels.map((channel) => ListTile(
                leading: const Icon(Icons.tag, color: discYouPurple),
                title: Text(channel['name'] as String),
                subtitle: Text((channel['description'] as String?) ?? ''),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChannelChatScreen(
                    channelId: channel['id'] as String,
                    channelName: channel['name'] as String,
                  ),
                )),
              )),
            ],
          );
        },
      ),
    );
  }
}

class ChannelChatScreen extends StatefulWidget {
  const ChannelChatScreen({
    super.key, required this.channelId, required this.channelName,
  });

  final String channelId;
  final String channelName;

  @override
  State<ChannelChatScreen> createState() => _ChannelChatScreenState();
}

class _ChannelChatScreenState extends State<ChannelChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  late final Stream<List<Map<String, dynamic>>> _messageStream;

  @override
  void initState() {
    super.initState();
    _messageStream = Supabase.instance.client.from('messages')
      .stream(primaryKey: ['id'])
      .eq('channel_id', widget.channelId)
      .order('created_at');
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (_sending || text.isEmpty) return;
    if (!isValidDiscYouMessage(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение должно содержать не более 4000 символов.')),
      );
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сессия завершена. Войди снова.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('messages').insert({
        'channel_id': widget.channelId,
        'author_id': user.id,
        'content': text,
      });
      _messageController.clear();
    } catch (error) {
      debugPrint('Message send failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось отправить сообщение. Проверь подключение и доступ к каналу.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('# ${widget.channelName}')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messageStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) return Center(
                  child: Text('Ошибка загрузки сообщений: ${snapshot.error}'));
                if (!snapshot.hasData) return const Center(
                  child: CircularProgressIndicator());
                final messages = snapshot.data!;
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                final ordered = messages.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: ordered.length,
                  itemBuilder: (context, index) {
                    final message = ordered[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFF39205F) : discYouSurface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(message['content'] as String),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(child: TextField(
                    controller: _messageController,
                    minLines: 1, maxLines: 4, maxLength: 4000,
                    decoration: const InputDecoration(
                      hintText: 'Написать сообщение…', counterText: ''),
                    onSubmitted: (_) => _sendMessage(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: discYouSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text(text, style: const TextStyle(color: Colors.white54, height: 1.4)),
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: discYouPurple),
            const SizedBox(height: 18),
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
          ],
        ),
      ),
    );
  }
}
).hasMatch(token)) {
      _showMessage('Введи шестизначный код из SMS.');
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );
      if (!mounted) return;
      setState(() => _awaitingPhoneOtp = false);
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось проверить код. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('already registered') || lower.contains('already exists')) {
      return _isPhone
          ? 'Этот номер уже зарегистрирован.'
          : 'Этот email уже зарегистрирован.';
    }
    if (lower.contains('phone') && (lower.contains('disabled') || lower.contains('not enabled'))) {
      return 'Вход по телефону ещё не включён в настройках Supabase.';
    }
    if (lower.contains('sms') || lower.contains('provider')) {
      return 'Не настроена отправка SMS. Нужно подключить SMS-провайдера в Supabase.';
    }
    if (lower.contains('database error saving new user') ||
        lower.contains('duplicate key') ||
        lower.contains('profiles_username')) {
      return 'Этот username уже занят. Выбери другой.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Неверный email или пароль.';
    }
    if (lower.contains('password')) {
      return 'Пароль должен содержать минимум 8 символов.';
    }
    return message;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  const Center(child: _BrandMark()),
                  const SizedBox(height: 20),
                  const Text(
                    'DiscYou',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your community. Your vibe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 15),
                  ),
                  const SizedBox(height: 38),
                  Text(
                    _isRegister ? 'Создать аккаунт' : 'С возвращением',
                    style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Общайся, создавай сообщества и находи своих.',
                    style: TextStyle(color: Colors.white54),
                  ),
                  const SizedBox(height: 22),
                  if (_isRegister) ...[
                    TextField(
                      controller: _usernameController,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.alternate_email),
                        hintText: 'Уникальный username',
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Email'), icon: Icon(Icons.mail_outline)),
                      ButtonSegment(value: true, label: Text('Телефон'), icon: Icon(Icons.phone_outlined)),
                    ],
                    selected: {_isPhone},
                    onSelectionChanged: _busy || _awaitingPhoneOtp
                        ? null
                        : (selection) => setState(() => _isPhone = selection.first),
                  ),
                  const SizedBox(height: 14),
                  if (_isPhone)
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.phone_outlined),
                        hintText: 'Номер телефона (+49...)',
                        helperText: 'Укажи код страны, например +49 или +7.',
                      ),
                    )
                  else
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.mail_outline),
                        hintText: 'Электронная почта',
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passwordController,
                    obscureText: _hidePassword,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline),
                      hintText: 'Пароль (минимум 8 символов)',
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(_hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_awaitingPhoneOtp) ...[
                    TextField(
                      controller: _otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.sms_outlined),
                        hintText: 'Код из SMS',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _verifyPhoneOtp,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Text('Подтвердить номер'),
                      ),
                    ),
                  ] else
                  SizedBox(
                    height: 54,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [discYouPurple, discYouPink],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                _isRegister ? 'Создать аккаунт' : 'Войти',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? 'Уже есть аккаунт? Войти'
                          : 'Нет аккаунта? Зарегистрироваться',
                      style: const TextStyle(color: Color(0xFFC7A6FF)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Можно зарегистрироваться и входить через email или номер телефона. '
                    'Для подтверждения телефона нужен SMS-код.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _selectedIndex = 0;

  String get _username {
    final user = Supabase.instance.client.auth.currentUser;
    final value = user?.userMetadata?['username'];
    if (value is String && value.isNotEmpty) return '@$value';
    return user?.email ?? 'Пользователь DiscYou';
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeTab(),
      const _SimpleTab(
        icon: Icons.explore_outlined,
        title: 'Обзор сообществ',
        subtitle: 'Здесь появится поиск серверов и каналов.',
      ),
      const _SimpleTab(
        icon: Icons.inbox_outlined,
        title: 'Сообщения',
        subtitle: 'Здесь будут личные переписки и друзья.',
      ),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: discYouBackground,
        title: const Text(
          'DiscYou',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: discYouSurface,
        indicatorColor: discYouPurple.withOpacity(0.25),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({required this.username, required this.onSignOut});

  final String username;
  final Future<void> Function() onSignOut;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late String _username;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      final value = profile?['username'];
      if (mounted && value is String && value.isNotEmpty) {
        setState(() => _username = '@$value');
      }
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _editUsername() async {
    final controller = TextEditingController(
      text: _username.replaceFirst('@', ''),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          maxLength: 24,
          decoration: const InputDecoration(
            prefixText: '@',
            hintText: 'username',
            helperText: '3–24 символа: a-z, 0-9 и _',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    final username = controller.text.trim().toLowerCase();
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Username должен содержать 3–24 символа: a-z, 0-9 и _.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'username': username})
          .eq('id', user.id)
          .select('username')
          .single();

      // Keep the auth metadata in sync for places that display the username.
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {'username': username}),
        );
      } catch (error) {
        debugPrint('Username metadata refresh failed: $error');
      }

      if (!mounted) return;
      setState(() => _username = '@$username');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: Color(0xFF39205F),
              child: Icon(Icons.person, size: 42, color: Color(0xFFD8BFFF)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editUsername,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_outlined),
              label: const Text('Изменить username'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : widget.onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Выйти из аккаунта'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  late Future<List<Map<String, dynamic>>> _communities;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final userId = Supabase.instance.client.auth.currentUser!.id;
    final rows = await Supabase.instance.client
        .from('community_members')
        .select('community_id, communities!inner(id, name, description)')
        .eq('user_id', userId)
        .order('joined_at');
    return rows.map<Map<String, dynamic>>((row) {
      final community = row['communities'] as Map<String, dynamic>;
      return community;
    }).toList();
  }

  Future<void> _refresh() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _showCreateCommunity() async {
    _nameController.clear();
    _descriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Новое сообщество'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameController, maxLength: 64,
              decoration: const InputDecoration(hintText: 'Название сообщества')),
            const SizedBox(height: 12),
            TextField(controller: _descriptionController, maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Описание (необязательно)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название должно содержать минимум 2 символа.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final id = await Supabase.instance.client.rpc('create_community', params: {
        'p_name': name,
        'p_description': _descriptionController.text.trim(),
      });
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщество создано!')),
      );
      final rows = await Supabase.instance.client
          .from('communities').select('id,name').eq('id', id).single();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => CommunityDetailScreen(
          communityId: rows['id'] as String,
          communityName: rows['name'] as String,
        ),
      ));
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать сообщество: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFF39205F), Color(0xFF211431)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.35)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(
                  color: Color(0xFFD8BFFF), fontSize: 11,
                  fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                SizedBox(height: 12),
                Text('Найди своих.', style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('Создавай сообщества, общайся и делись тем, что важно.',
                  style: TextStyle(color: Colors.white70, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const Expanded(child: Text('Твои сообщества',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                onPressed: _creating ? null : _showCreateCommunity,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Создать'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return _InfoPanel(title: 'Не удалось загрузить сообщества',
                  text: 'Проверь подключение и обнови экран. ${snapshot.error}');
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Пока здесь пусто',
                  text: 'Создай первое сообщество — для друзей, игр или общих интересов.',
                );
              }
              return Column(
                children: items.map((community) => Card(
                  color: discYouSurface,
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF39205F),
                      child: Icon(Icons.forum_rounded, color: Color(0xFFD8BFFF))),
                    title: Text(community['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((community['description'] as String?)?.isNotEmpty == true
                      ? community['description'] as String : 'Открыть каналы'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => CommunityDetailScreen(
                        communityId: community['id'] as String,
                        communityName: community['name'] as String,
                      ),
                    )),
                  ),
                )).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({
    super.key, required this.communityId, required this.communityName,
  });

  final String communityId;
  final String communityName;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  final _channelNameController = TextEditingController();
  final _channelDescriptionController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _channels;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
  }

  @override
  void dispose() {
    _channelNameController.dispose();
    _channelDescriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadChannels() async {
    final rows = await Supabase.instance.client.from('channels')
      .select('id,name,description')
      .eq('community_id', widget.communityId)
      .order('created_at');
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _showCreateChannelDialog() async {
    _channelNameController.clear();
    _channelDescriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Создать канал'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _channelNameController,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: 'Название: например, news',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _channelDescriptionController,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Описание (необязательно)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final name = _channelNameController.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Название: 2–40 символов, латинские буквы, цифры и дефис.'),
        ),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      await Supabase.instance.client.rpc('create_channel', params: {
        'p_community_id': widget.communityId,
        'p_name': name,
        'p_description': _channelDescriptionController.text.trim(),
      });
      setState(() => _channels = _loadChannels());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Канал создан.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать канал: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.communityName),
        actions: [
          IconButton(
            tooltip: 'Создать канал',
            onPressed: _creating ? null : _showCreateChannelDialog,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _channels,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Ошибка загрузки каналов: ${snapshot.error}'),
            );
          }
          final channels = snapshot.data ?? [];
          if (channels.isEmpty) {
            return const Center(
              child: Text('Каналов пока нет. Нажми +, чтобы создать первый.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'ТЕКСТОВЫЕ КАНАЛЫ',
                style: TextStyle(
                  color: Color(0xFFC7A6FF),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              ...channels.map((channel) => ListTile(
                leading: const Icon(Icons.tag, color: discYouPurple),
                title: Text(channel['name'] as String),
                subtitle: Text((channel['description'] as String?) ?? ''),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChannelChatScreen(
                    channelId: channel['id'] as String,
                    channelName: channel['name'] as String,
                  ),
                )),
              )),
            ],
          );
        },
      ),
    );
  }
}

class ChannelChatScreen extends StatefulWidget {
  const ChannelChatScreen({
    super.key, required this.channelId, required this.channelName,
  });

  final String channelId;
  final String channelName;

  @override
  State<ChannelChatScreen> createState() => _ChannelChatScreenState();
}

class _ChannelChatScreenState extends State<ChannelChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  late final Stream<List<Map<String, dynamic>>> _messageStream;

  @override
  void initState() {
    super.initState();
    _messageStream = Supabase.instance.client.from('messages')
      .stream(primaryKey: ['id'])
      .eq('channel_id', widget.channelId)
      .order('created_at');
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (_sending || text.isEmpty) return;
    if (!isValidDiscYouMessage(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение должно содержать не более 4000 символов.')),
      );
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сессия завершена. Войди снова.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('messages').insert({
        'channel_id': widget.channelId,
        'author_id': user.id,
        'content': text,
      });
      _messageController.clear();
    } catch (error) {
      debugPrint('Message send failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось отправить сообщение. Проверь подключение и доступ к каналу.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('# ${widget.channelName}')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messageStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) return Center(
                  child: Text('Ошибка загрузки сообщений: ${snapshot.error}'));
                if (!snapshot.hasData) return const Center(
                  child: CircularProgressIndicator());
                final messages = snapshot.data!;
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                final ordered = messages.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: ordered.length,
                  itemBuilder: (context, index) {
                    final message = ordered[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFF39205F) : discYouSurface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(message['content'] as String),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(child: TextField(
                    controller: _messageController,
                    minLines: 1, maxLines: 4, maxLength: 4000,
                    decoration: const InputDecoration(
                      hintText: 'Написать сообщение…', counterText: ''),
                    onSubmitted: (_) => _sendMessage(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: discYouSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text(text, style: const TextStyle(color: Colors.white54, height: 1.4)),
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: discYouPurple),
            const SizedBox(height: 18),
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
          ],
        ),
      ),
    );
  }
}
).hasMatch(phone)) {
        _showMessage('Введи номер в международном формате, например +4915112345678.');
        return;
      }
    } else if (!isValidDiscYouEmail(email)) {
      _showMessage('Укажи корректный адрес электронной почты.');
      return;
    }
    if (password.length < 8) {
      _showMessage('Пароль должен содержать минимум 8 символов.');
      return;
    }
    if (_isRegister && !isValidDiscYouUsername(username)) {
      _showMessage('Username: 3–24 символа, только a-z, 0-9 и _.');
      return;
    }

    setState(() => _busy = true);
    try {
      if (_isRegister) {
        final response = _isPhone
            ? await Supabase.instance.client.auth.signUp(
                phone: phone,
                password: password,
                data: {'username': username},
              )
            : await Supabase.instance.client.auth.signUp(
                email: email,
                password: password,
                data: {'username': username},
              );
        if (!mounted) return;
        if (response.session == null) {
          if (_isPhone) {
            setState(() => _awaitingPhoneOtp = true);
            _showMessage('SMS с кодом отправлено. Введи код из сообщения.');
          } else {
            _showMessage('Проверь почту и подтверди регистрацию.');
          }
        }
      } else {
        if (_isPhone) {
          await Supabase.instance.client.auth.signInWithPassword(
            phone: phone,
            password: password,
          );
        } else {
          await Supabase.instance.client.auth.signInWithPassword(
            email: email,
            password: password,
          );
        }
      }
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось выполнить запрос. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyPhoneOtp() async {
    final phone = _normalizedPhone;
    final token = _otpController.text.trim();
    if (!RegExp(r'^\\d{6}$').hasMatch(token)) {
      _showMessage('Введи шестизначный код из SMS.');
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth.verifyOTP(
        phone: phone,
        token: token,
        type: OtpType.sms,
      );
      if (!mounted) return;
      setState(() => _awaitingPhoneOtp = false);
    } on AuthException catch (error) {
      if (mounted) _showMessage(_friendlyAuthError(error.message));
    } catch (_) {
      if (mounted) _showMessage('Не удалось проверить код. Попробуй ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('already registered') || lower.contains('already exists')) {
      return _isPhone
          ? 'Этот номер уже зарегистрирован.'
          : 'Этот email уже зарегистрирован.';
    }
    if (lower.contains('phone') && (lower.contains('disabled') || lower.contains('not enabled'))) {
      return 'Вход по телефону ещё не включён в настройках Supabase.';
    }
    if (lower.contains('sms') || lower.contains('provider')) {
      return 'Не настроена отправка SMS. Нужно подключить SMS-провайдера в Supabase.';
    }
    if (lower.contains('database error saving new user') ||
        lower.contains('duplicate key') ||
        lower.contains('profiles_username')) {
      return 'Этот username уже занят. Выбери другой.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Неверный email или пароль.';
    }
    if (lower.contains('password')) {
      return 'Пароль должен содержать минимум 8 символов.';
    }
    return message;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  const Center(child: _BrandMark()),
                  const SizedBox(height: 20),
                  const Text(
                    'DiscYou',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your community. Your vibe.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white60, fontSize: 15),
                  ),
                  const SizedBox(height: 38),
                  Text(
                    _isRegister ? 'Создать аккаунт' : 'С возвращением',
                    style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Общайся, создавай сообщества и находи своих.',
                    style: TextStyle(color: Colors.white54),
                  ),
                  const SizedBox(height: 22),
                  if (_isRegister) ...[
                    TextField(
                      controller: _usernameController,
                      textCapitalization: TextCapitalization.none,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.alternate_email),
                        hintText: 'Уникальный username',
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Email'), icon: Icon(Icons.mail_outline)),
                      ButtonSegment(value: true, label: Text('Телефон'), icon: Icon(Icons.phone_outlined)),
                    ],
                    selected: {_isPhone},
                    onSelectionChanged: _busy || _awaitingPhoneOtp
                        ? null
                        : (selection) => setState(() => _isPhone = selection.first),
                  ),
                  const SizedBox(height: 14),
                  if (_isPhone)
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.phone_outlined),
                        hintText: 'Номер телефона (+49...)',
                        helperText: 'Укажи код страны, например +49 или +7.',
                      ),
                    )
                  else
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.mail_outline),
                        hintText: 'Электронная почта',
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passwordController,
                    obscureText: _hidePassword,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.lock_outline),
                      hintText: 'Пароль (минимум 8 символов)',
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(_hidePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_awaitingPhoneOtp) ...[
                    TextField(
                      controller: _otpController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.sms_outlined),
                        hintText: 'Код из SMS',
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _verifyPhoneOtp,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Text('Подтвердить номер'),
                      ),
                    ),
                  ] else
                  SizedBox(
                    height: 54,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [discYouPurple, discYouPink],
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ElevatedButton(
                        onPressed: _busy ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          disabledBackgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                _isRegister ? 'Создать аккаунт' : 'Войти',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? 'Уже есть аккаунт? Войти'
                          : 'Нет аккаунта? Зарегистрироваться',
                      style: const TextStyle(color: Color(0xFFC7A6FF)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Можно зарегистрироваться и входить через email или номер телефона. '
                    'Для подтверждения телефона нужен SMS-код.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  int _selectedIndex = 0;

  String get _username {
    final user = Supabase.instance.client.auth.currentUser;
    final value = user?.userMetadata?['username'];
    if (value is String && value.isNotEmpty) return '@$value';
    return user?.email ?? 'Пользователь DiscYou';
  }

  Future<void> _signOut() async {
    await Supabase.instance.client.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _HomeTab(),
      const _SimpleTab(
        icon: Icons.explore_outlined,
        title: 'Обзор сообществ',
        subtitle: 'Здесь появится поиск серверов и каналов.',
      ),
      const _SimpleTab(
        icon: Icons.inbox_outlined,
        title: 'Сообщения',
        subtitle: 'Здесь будут личные переписки и друзья.',
      ),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: discYouBackground,
        title: const Text(
          'DiscYou',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.3),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: discYouSurface,
        indicatorColor: discYouPurple.withOpacity(0.25),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  const _ProfileTab({required this.username, required this.onSignOut});

  final String username;
  final Future<void> Function() onSignOut;

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late String _username;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username')
          .eq('id', user.id)
          .maybeSingle();
      final value = profile?['username'];
      if (mounted && value is String && value.isNotEmpty) {
        setState(() => _username = '@$value');
      }
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _editUsername() async {
    final controller = TextEditingController(
      text: _username.replaceFirst('@', ''),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить username'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          maxLength: 24,
          decoration: const InputDecoration(
            prefixText: '@',
            hintText: 'username',
            helperText: '3–24 символа: a-z, 0-9 и _',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      controller.dispose();
      return;
    }

    final username = controller.text.trim().toLowerCase();
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Username должен содержать 3–24 символа: a-z, 0-9 и _.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'username': username})
          .eq('id', user.id)
          .select('username')
          .single();

      // Keep the auth metadata in sync for places that display the username.
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {'username': username}),
        );
      } catch (error) {
        debugPrint('Username metadata refresh failed: $error');
      }

      if (!mounted) return;
      setState(() => _username = '@$username');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 42,
              backgroundColor: Color(0xFF39205F),
              child: Icon(Icons.person, size: 42, color: Color(0xFFD8BFFF)),
            ),
            const SizedBox(height: 16),
            const Text(
              'Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editUsername,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_outlined),
              label: const Text('Изменить username'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _saving ? null : widget.onSignOut,
              icon: const Icon(Icons.logout),
              label: const Text('Выйти из аккаунта'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  late Future<List<Map<String, dynamic>>> _communities;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final userId = Supabase.instance.client.auth.currentUser!.id;
    final rows = await Supabase.instance.client
        .from('community_members')
        .select('community_id, communities!inner(id, name, description)')
        .eq('user_id', userId)
        .order('joined_at');
    return rows.map<Map<String, dynamic>>((row) {
      final community = row['communities'] as Map<String, dynamic>;
      return community;
    }).toList();
  }

  Future<void> _refresh() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _showCreateCommunity() async {
    _nameController.clear();
    _descriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Новое сообщество'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _nameController, maxLength: 64,
              decoration: const InputDecoration(hintText: 'Название сообщества')),
            const SizedBox(height: 12),
            TextField(controller: _descriptionController, maxLength: 300,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Описание (необязательно)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название должно содержать минимум 2 символа.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final id = await Supabase.instance.client.rpc('create_community', params: {
        'p_name': name,
        'p_description': _descriptionController.text.trim(),
      });
      await _refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщество создано!')),
      );
      final rows = await Supabase.instance.client
          .from('communities').select('id,name').eq('id', id).single();
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => CommunityDetailScreen(
          communityId: rows['id'] as String,
          communityName: rows['name'] as String,
        ),
      ));
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать сообщество: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xFF39205F), Color(0xFF211431)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.35)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(
                  color: Color(0xFFD8BFFF), fontSize: 11,
                  fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                SizedBox(height: 12),
                Text('Найди своих.', style: TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text('Создавай сообщества, общайся и делись тем, что важно.',
                  style: TextStyle(color: Colors.white70, height: 1.4)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const Expanded(child: Text('Твои сообщества',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                onPressed: _creating ? null : _showCreateCommunity,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Создать'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator()));
              }
              if (snapshot.hasError) {
                return _InfoPanel(title: 'Не удалось загрузить сообщества',
                  text: 'Проверь подключение и обнови экран. ${snapshot.error}');
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Пока здесь пусто',
                  text: 'Создай первое сообщество — для друзей, игр или общих интересов.',
                );
              }
              return Column(
                children: items.map((community) => Card(
                  color: discYouSurface,
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFF39205F),
                      child: Icon(Icons.forum_rounded, color: Color(0xFFD8BFFF))),
                    title: Text(community['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((community['description'] as String?)?.isNotEmpty == true
                      ? community['description'] as String : 'Открыть каналы'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(
                      builder: (_) => CommunityDetailScreen(
                        communityId: community['id'] as String,
                        communityName: community['name'] as String,
                      ),
                    )),
                  ),
                )).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({
    super.key, required this.communityId, required this.communityName,
  });

  final String communityId;
  final String communityName;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  final _channelNameController = TextEditingController();
  final _channelDescriptionController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _channels;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
  }

  @override
  void dispose() {
    _channelNameController.dispose();
    _channelDescriptionController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadChannels() async {
    final rows = await Supabase.instance.client.from('channels')
      .select('id,name,description')
      .eq('community_id', widget.communityId)
      .order('created_at');
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _showCreateChannelDialog() async {
    _channelNameController.clear();
    _channelDescriptionController.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Создать канал'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _channelNameController,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: 'Название: например, news',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _channelDescriptionController,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Описание (необязательно)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final name = _channelNameController.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Название: 2–40 символов, латинские буквы, цифры и дефис.'),
        ),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      await Supabase.instance.client.rpc('create_channel', params: {
        'p_community_id': widget.communityId,
        'p_name': name,
        'p_description': _channelDescriptionController.text.trim(),
      });
      setState(() => _channels = _loadChannels());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Канал создан.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось создать канал: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.communityName),
        actions: [
          IconButton(
            tooltip: 'Создать канал',
            onPressed: _creating ? null : _showCreateChannelDialog,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _channels,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Text('Ошибка загрузки каналов: ${snapshot.error}'),
            );
          }
          final channels = snapshot.data ?? [];
          if (channels.isEmpty) {
            return const Center(
              child: Text('Каналов пока нет. Нажми +, чтобы создать первый.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'ТЕКСТОВЫЕ КАНАЛЫ',
                style: TextStyle(
                  color: Color(0xFFC7A6FF),
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              ...channels.map((channel) => ListTile(
                leading: const Icon(Icons.tag, color: discYouPurple),
                title: Text(channel['name'] as String),
                subtitle: Text((channel['description'] as String?) ?? ''),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChannelChatScreen(
                    channelId: channel['id'] as String,
                    channelName: channel['name'] as String,
                  ),
                )),
              )),
            ],
          );
        },
      ),
    );
  }
}

class ChannelChatScreen extends StatefulWidget {
  const ChannelChatScreen({
    super.key, required this.channelId, required this.channelName,
  });

  final String channelId;
  final String channelName;

  @override
  State<ChannelChatScreen> createState() => _ChannelChatScreenState();
}

class _ChannelChatScreenState extends State<ChannelChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  late final Stream<List<Map<String, dynamic>>> _messageStream;

  @override
  void initState() {
    super.initState();
    _messageStream = Supabase.instance.client.from('messages')
      .stream(primaryKey: ['id'])
      .eq('channel_id', widget.channelId)
      .order('created_at');
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (_sending || text.isEmpty) return;
    if (!isValidDiscYouMessage(text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение должно содержать не более 4000 символов.')),
      );
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сессия завершена. Войди снова.')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await Supabase.instance.client.from('messages').insert({
        'channel_id': widget.channelId,
        'author_id': user.id,
        'content': text,
      });
      _messageController.clear();
    } catch (error) {
      debugPrint('Message send failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось отправить сообщение. Проверь подключение и доступ к каналу.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('# ${widget.channelName}')),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _messageStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) return Center(
                  child: Text('Ошибка загрузки сообщений: ${snapshot.error}'));
                if (!snapshot.hasData) return const Center(
                  child: CircularProgressIndicator());
                final messages = snapshot.data!;
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                final ordered = messages.reversed.toList();
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: ordered.length,
                  itemBuilder: (context, index) {
                    final message = ordered[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: mine ? const Color(0xFF39205F) : discYouSurface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(message['content'] as String),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(child: TextField(
                    controller: _messageController,
                    minLines: 1, maxLines: 4, maxLength: 4000,
                    decoration: const InputDecoration(
                      hintText: 'Написать сообщение…', counterText: ''),
                    onSubmitted: (_) => _sendMessage(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: discYouSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 7),
          Text(text, style: const TextStyle(color: Colors.white54, height: 1.4)),
        ],
      ),
    );
  }
}

class _SimpleTab extends StatelessWidget {
  const _SimpleTab({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: discYouPurple),
            const SizedBox(height: 18),
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54)),
          ],
        ),
      ),
    );
  }
}
