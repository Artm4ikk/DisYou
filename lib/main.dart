import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'voice_message_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'legal_documents_screen.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const MethodChannel _callServiceChannel = MethodChannel('com.discyou/call_service');
String? _activeDirectConversationId;
bool _firebaseReady = false;

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

Future<void> _sendPushNotification(Map<String, dynamic> body) async {
  try {
    await Supabase.instance.client.functions.invoke('push-notification', body: body);
  } catch (error) {
    debugPrint('Push notification request failed: $error');
  }
}

Future<void> _requestAndroidNotifications() async {
  try { await _callServiceChannel.invokeMethod('requestNotifications'); }
  catch (error) { debugPrint('Notification permission request failed: $error'); }
}

Future<void> _showAndroidNotification(String method, Map<String, String> details) async {
  try { await _callServiceChannel.invokeMethod(method, details); }
  catch (error) { debugPrint('Notification display failed: $error'); }
}

Future<void> _startCallForegroundService(String otherName) async {
  try { await _callServiceChannel.invokeMethod('start', {'name': otherName}); }
  catch (error) { debugPrint('Could not start call foreground service: $error'); }
}

Future<void> _stopCallForegroundService() async {
  try { await _callServiceChannel.invokeMethod('stop'); }
  catch (error) { debugPrint('Could not stop call foreground service: $error'); }
}

const Color discYouBackground = Color(0xFF0B0814);
const Color discYouSurface = Color(0xFF171126);
const Color discYouPurple = Color(0xFF9B5CFF);
const Color discYouPink = Color(0xFFE45BFF);

String normalizeDiscYouUsername(String input) {
  final value = input.trim();
  final withoutPrefix = value.startsWith('@') ? value.substring(1) : value;
  return withoutPrefix.toLowerCase();
}

bool isValidDiscYouUsername(String username) =>
    RegExp(r'^[a-z0-9_]{3,24}

bool isValidDiscYouEmail(String email) {
  final value = email.trim();
  final at = value.indexOf('@');
  if (at <= 0 || at != value.lastIndexOf('@') || value.contains(' ') || value.contains('\t')) {
    return false;
  }
  final local = value.substring(0, at);
  final domain = value.substring(at + 1);
  if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
    return false;
  }
  final labels = domain.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) {
    return false;
  }
  for (final label in labels) {
    if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(label) ||
        !RegExp(r'^[a-zA-Z0-9]').hasMatch(label) ||
        !RegExp(r'[a-zA-Z0-9]$').hasMatch(label)) {
      return false;
    }
  }
  return RegExp(r'^[a-zA-Z]{2,}$').hasMatch(labels.last);
}
bool isValidDiscYouPhone(String phone) =>
    RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone.trim());

bool isValidDiscYouMessage(String content) {
  final normalized = content.trim();
  return normalized.isNotEmpty && normalized.length <= 4000;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isAndroid) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      _firebaseReady = true;
    } catch (error) {
      debugPrint('Firebase initialization failed: $error');
    }
  }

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
        appBarTheme: const AppBarTheme(
          backgroundColor: discYouBackground,
          foregroundColor: Colors.white,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 72,
          backgroundColor: discYouSurface,
          indicatorColor: discYouPurple.withOpacity(0.24),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.selected) ? Colors.white : Colors.white54,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          )),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF251A38),
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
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
        if (session != null) {
          return IncomingCallWatcher(child: const CommunityScreen());
        }
        return const WelcomeScreen();
      },
    );
  }
}

class IncomingCallWatcher extends StatefulWidget {
  const IncomingCallWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<IncomingCallWatcher> createState() => _IncomingCallWatcherState();
}

class _IncomingCallWatcherState extends State<IncomingCallWatcher> with WidgetsBindingObserver {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  Timer? _ringTimer;
  Timer? _presenceTimer;
  String? _activeCallId;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _publishPresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    _listenForCalls();
    _listenForDirectMessages();
    _setupPushNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAndroidNotifications());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _publishPresence();
      _presenceTimer ??= Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  Future<void> _publishPresence() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('user_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (error) {
      debugPrint('Presence heartbeat failed: $error');
    }
  }

  Future<void> _setupPushNotifications() async {
    if (!_firebaseReady) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await messaging.getToken();
      if (token != null) await _savePushToken(token);
      _tokenRefreshSubscription = messaging.onTokenRefresh.listen(_savePushToken);
    } catch (error) {
      debugPrint('Firebase Messaging setup failed: $error');
    }
  }

  Future<void> _savePushToken(String token) async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('push_tokens').upsert({
        'token': token,
        'user_id': userId,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (error) {
      debugPrint('Push token registration failed: $error');
    }
  }

  RealtimeChannel? _directMessageChannel;

  void _listenForDirectMessages() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _directMessageChannel = db.channel('discyou-direct-messages-$userId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'direct_messages',
        callback: (payload) {
          final message = payload.newRecord;
          if (message['sender_id'] == userId) return;
          if (message['conversation_id'] == _activeDirectConversationId) return;
          final content = message['content'] as String? ?? 'Новое сообщение';
          SystemSound.play(SystemSoundType.click);
          _showAndroidNotification('messageNotification', {
            'body': content.startsWith('photo:') ? 'Вам отправили фотографию' : content.startsWith('voice:') ? 'Вам отправили голосовое сообщение' : content,
          });
        },
      )
      .subscribe();
  }

  void _listenForCalls() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _subscription = db.from('call_signals')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .order('created_at')
        .listen((calls) {
      if (!mounted || _dialogOpen) return;
      final incoming = calls.where((c) => c['status'] == 'ringing').toList();
      if (incoming.isEmpty) return;
      final call = incoming.last;
      final id = call['id'] as String;
      if (_activeCallId == id) return;
      _activeCallId = id;
      _showIncomingCall(call);
    }, onError: (Object error) {
      debugPrint('Incoming call stream error: $error');
    });
  }

  Future<void> _showIncomingCall(Map<String, dynamic> call) async {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    final db = Supabase.instance.client;
    final callerId = call['caller_id'] as String;
    var callerName = 'Пользователь DiscYou';
    try {
      final profile = await db.from('profiles')
          .select('display_name,username').eq('id', callerId).maybeSingle();
      if (profile != null) {
        callerName = (profile['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile['display_name'] as String
            : '@${profile['username']}';
      }
    } catch (_) {}

    _ringTimer?.cancel();
    SystemSound.play(SystemSoundType.alert);
    _showAndroidNotification('incomingCallNotification', {'body': callerName});
    _ringTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      SystemSound.play(SystemSoundType.alert);
    });
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(call['call_type'] == 'video' ? 'Входящий видеозвонок' : 'Входящий аудиозвонок'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.call_rounded, color: discYouPurple, size: 52),
            const SizedBox(height: 14),
            Text(callerName, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            const Text('Звонит вам…', style: TextStyle(color: Colors.white60)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'reject'),
            child: const Text('Отклонить', style: TextStyle(color: Colors.redAccent)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, 'accept'),
            icon: const Icon(Icons.call_rounded),
            label: const Text('Принять'),
          ),
        ],
      ),
    );
    _ringTimer?.cancel();
    _ringTimer = null;
    if (!mounted) return;
    try {
      if (action == 'accept') {
        await _acceptCall(call, callerName);
      } else {
        await db.from('call_signals').update({
          'status': 'declined',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', call['id']);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подключить звонок: $error')),
        );
      }
    } finally {
      _dialogOpen = false;
      _activeCallId = null;
    }
  }

  Future<void> _acceptCall(Map<String, dynamic> call, String callerName) async {
    final db = Supabase.instance.client;
    await db.from('call_signals').update({
      'status': 'accepted',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', call['id']);
    final response = await db.functions.invoke(
      'livekit-token', body: {'call_id': call['id']});
    if (response.status < 200 || response.status >= 300) {
      throw Exception('Сервер не выдал токен звонка.');
    }
    final data = response.data as Map<String, dynamic>;
    final room = Room();
    try {
      await room.connect(
        data['server_url'] as String,
        data['participant_token'] as String,
      );
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (call['call_type'] == 'video') {
        await room.localParticipant?.setCameraEnabled(true);
      }
      await _startCallForegroundService(callerName);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room,
          otherName: callerName,
          callId: call['id'] as String,
        ),
      ));
    } catch (_) {
      await room.disconnect();
      rethrow;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _ringTimer?.cancel();
    _subscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    if (_directMessageChannel != null) {
      Supabase.instance.client.removeChannel(_directMessageChannel!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Image.asset(
          'assets/discyou_icon.jpg',
          width: 78,
          height: 78,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.chat_bubble_rounded,
            size: 42,
            color: Colors.white,
          ),
        ),
      ),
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
  String _phoneE164 = '';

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
      _phoneE164.replaceAll(RegExp(r'[\s()-]'), '');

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
        final username = normalizeDiscYouUsername(_usernameController.text);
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
        if (!isValidDiscYouPhone(phone)) {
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
        if (isPhone && !isValidDiscYouPhone(identifier)) {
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
                      IntlPhoneField(
                        initialCountryCode: 'RU',
                        languageCode: 'ru',
                        disableLengthCheck: false,
                        invalidNumberMessage: 'Проверь номер телефона',
                        decoration: const InputDecoration(
                          hintText: 'Номер телефона',
                          prefixIcon: Icon(Icons.phone_outlined, color: Color(0xFFC7A6FF)),
                        ),
                        onChanged: (phone) {
                          _phoneE164 = phone.completeNumber;
                        },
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
      const _ExploreCommunitiesTab(),
      const _FriendsChatsTab(),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 14)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset('assets/discyou_icon.jpg', fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.forum_rounded, size: 20)),
            ),
          ),
          const SizedBox(width: 11),
          const Text('DiscYou'),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: discYouPurple.withOpacity(0.16), borderRadius: BorderRadius.circular(8)),
            child: const Text('BETA', style: TextStyle(color: Color(0xFFD8BFFF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
          ),
        ]),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person_rounded), label: 'Профиль'),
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
  String _displayName = 'Пользователь DiscYou';
  String _statusText = '';
  String? _avatarUrl;
  String? _bannerUrl;
  String _bio = '';
  String _pronouns = '';
  String _profilePrimaryColor = '#171126';
  String _profileColor = '#9B5CFF';
  Map<String, dynamic> _socialLinks = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username,display_name,status_text,avatar_url,bio,banner_url,profile_color,profile_primary_color,pronouns,social_links')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted || profile == null) return;
      setState(() {
        final username = profile['username'];
        final name = profile['display_name'];
        if (username is String && username.isNotEmpty) _username = '@' + username;
        if (name is String && name.isNotEmpty) _displayName = name;
        final status = profile['status_text'];
        if (status is String) _statusText = status;
        final avatar = profile['avatar_url'];
        if (avatar is String && avatar.isNotEmpty) _avatarUrl = avatar;
        else _avatarUrl = null;
        final banner = profile['banner_url'];
        _bannerUrl = banner is String && banner.isNotEmpty ? banner : null;
        _bio = profile['bio'] as String? ?? '';
        _pronouns = profile['pronouns'] as String? ?? '';
        _profilePrimaryColor = profile['profile_primary_color'] as String? ?? '#171126';
        _profileColor = profile['profile_color'] as String? ?? '#9B5CFF';
        final links = profile['social_links'];
        _socialLinks = links is Map ? Map<String, dynamic>.from(links) : {};
        if ((name is! String || name.isEmpty)
            && user.userMetadata?['display_name'] is String) {
          _displayName = user.userMetadata!['display_name'] as String;
        }
      });
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _changeAvatar() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Аватар должен быть меньше 5 МБ.')),
        );
        return;
      }
      final pickedName = picked.name.toLowerCase();
      final extension = pickedName.endsWith('.png') ? 'png'
        : pickedName.endsWith('.webp') ? 'webp' : 'jpg';
      final contentType = extension == 'png' ? 'image/png'
        : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles')
        .update({'avatar_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аватар обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить аватар: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeBanner() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 2400,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Баннер должен быть меньше 5 МБ.')),
        );
        return;
      }
      final name = picked.name.toLowerCase();
      final extension = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
      final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-banners').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-banners').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'banner_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _bannerUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Баннер профиля обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить баннер: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editProfileSettings() async {
    final displayNameController = TextEditingController(text: _displayName);
    final pronounsController = TextEditingController(text: _pronouns);
    final bioController = TextEditingController(text: _bio);
    final websiteController = TextEditingController(text: _socialLinks['website'] as String? ?? '');
    final instagramController = TextEditingController(text: _socialLinks['instagram'] as String? ?? '');
    final youtubeController = TextEditingController(text: _socialLinks['youtube'] as String? ?? '');
    final tiktokController = TextEditingController(text: _socialLinks['tiktok'] as String? ?? '');
    var selectedColor = _profileColor;
    var selectedPrimaryColor = _profilePrimaryColor;
    const colors = <String, Color>{
      '#9B5CFF': Color(0xFF9B5CFF),
      '#E45BFF': Color(0xFFE45BFF),
      '#3B82F6': Color(0xFF3B82F6),
      '#22C55E': Color(0xFF22C55E),
      '#F59E0B': Color(0xFFF59E0B),
      '#EC4899': Color(0xFFEC4899),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Настройки профиля'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: displayNameController,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Отображаемое имя'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pronounsController,
                    maxLength: 32,
                    decoration: const InputDecoration(labelText: 'Местоимения', hintText: 'Например: он/его'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Color(int.parse(selectedPrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Color(int.parse(selectedColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.85), width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: discYouSurface,
                            backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                            child: _avatarUrl == null ? const Icon(Icons.person, color: Colors.white70) : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: displayNameController,
                                builder: (context, value, _) => Text(
                                  value.text.trim().isEmpty ? _displayName : value.text,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(_username, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ],
                          )),
                          const Icon(Icons.visibility_outlined, color: Colors.white54, size: 18),
                        ]),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: bioController,
                          builder: (context, value, _) => Text(
                            value.text.trim().isEmpty ? 'Предпросмотр раздела «Обо мне»' : value.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: bioController,
                    maxLength: 190,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Обо мне', hintText: 'Расскажи о себе'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: websiteController, keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Сайт', hintText: 'https://example.com')),
                  const SizedBox(height: 10),
                  TextField(controller: instagramController,
                    decoration: const InputDecoration(labelText: 'Instagram', hintText: '@username или ссылка')),
                  const SizedBox(height: 10),
                  TextField(controller: youtubeController,
                    decoration: const InputDecoration(labelText: 'YouTube', hintText: 'Ссылка на канал')),
                  const SizedBox(height: 10),
                  TextField(controller: tiktokController,
                    decoration: const InputDecoration(labelText: 'TikTok', hintText: '@username или ссылка')),
                  const SizedBox(height: 16),
                  const Align(alignment: Alignment.centerLeft, child: Text('Основной цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedPrimaryColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedPrimaryColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedPrimaryColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Align(alignment: Alignment.centerLeft, child: Text('Акцентный цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
      youtubeController.dispose(); tiktokController.dispose();
      return;
    }
    final links = <String, String>{
      if (websiteController.text.trim().isNotEmpty) 'website': websiteController.text.trim(),
      if (instagramController.text.trim().isNotEmpty) 'instagram': instagramController.text.trim(),
      if (youtubeController.text.trim().isNotEmpty) 'youtube': youtubeController.text.trim(),
      if (tiktokController.text.trim().isNotEmpty) 'tiktok': tiktokController.text.trim(),
    };
    final displayName = displayNameController.text.trim();
    final pronouns = pronounsController.text.trim();
    final bio = bioController.text.trim();
    displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
    youtubeController.dispose(); tiktokController.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      if (displayName.length < 2 || displayName.length > 40) {
        throw Exception('Отображаемое имя должно содержать от 2 до 40 символов.');
      }
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'pronouns': pronouns,
        'bio': bio,
        'social_links': links,
        'profile_color': selectedColor,
        'profile_primary_color': selectedPrimaryColor,
      }).eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': displayName}),
      );
      if (!mounted) return;
      setState(() {
        _displayName = displayName;
        _pronouns = pronouns;
        _bio = bio;
        _socialLinks = links;
        _profileColor = selectedColor;
        _profilePrimaryColor = selectedPrimaryColor;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Настройки профиля сохранены.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить профиль: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: _displayName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить имя'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Отображаемое имя'),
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
    final name = controller.text.trim();
    controller.dispose();
    if (name.length < 2 || name.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя должно содержать от 2 до 40 символов.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'display_name': name})
          .eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      if (!mounted) return;
      setState(() => _displayName = name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя обновлено.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить имя: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editStatus() async {
    final controller = TextEditingController(text: _statusText);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Мой статус'),
        content: TextField(
          controller: controller, autofocus: true, maxLength: 80,
          decoration: const InputDecoration(hintText: 'Например: На связи 💜'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (confirmed != true || !mounted) { controller.dispose(); return; }
    final status = controller.text.trim();
    controller.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена.');
      await Supabase.instance.client.from('profiles').update({'status_text': status}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _statusText = status);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Статус обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить статус: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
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
    final username = normalizeDiscYouUsername(controller.text);
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username: 3–24 символа, только a-z, 0-9 и _.')),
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
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'username': username}),
      );
      if (!mounted) return;
      setState(() => _username = '@' + username);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final extraAchievementFlags = <bool>[
      _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
      _username.trim().isNotEmpty,
      _statusText.trim().isNotEmpty,
      _pronouns.trim().isNotEmpty,
      _profileColor != '#9B5CFF',
      _profilePrimaryColor != '#171126',
      _socialLinks.length >= 2,
      (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
      _bio.trim().length >= 50,
      _bio.trim().length >= 120,
      _bio.trim().isNotEmpty && _bio.trim().length <= 80,
      _avatarUrl != null && _bannerUrl != null,
      _avatarUrl != null && _bio.trim().isNotEmpty,
      _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
      _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
      _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
      _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
    ];
    final earnedAchievementCount =
        1 + (_avatarUrl != null ? 1 : 0) + (_bio.trim().isNotEmpty ? 1 : 0) +
        (_bannerUrl != null ? 1 : 0) + (_socialLinks.isNotEmpty ? 1 : 0) +
        extraAchievementFlags.where((earned) => earned).length;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _saving ? null : _changeBanner,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 118,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color(int.parse(_profilePrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Color(int.parse(_profileColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.65),
                    width: 2,
                  ),
                  image: _bannerUrl == null ? null : DecorationImage(
                    image: NetworkImage(_bannerUrl!), fit: BoxFit.cover,
                  ),
                ),
                child: _bannerUrl == null
                    ? const Center(child: Text('Добавить баннер профиля', style: TextStyle(color: Colors.white70)))
                    : Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                            child: const Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(Icons.edit, size: 18, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: const Color(0xFF39205F),
                  backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                  child: _avatarUrl == null
                    ? const Icon(Icons.person, size: 46, color: Color(0xFFD8BFFF))
                    : null,
                ),
                Material(
                  color: discYouPurple,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Изменить аватар',
                    onPressed: _saving ? null : _changeAvatar,
                    icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_displayName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16)),
            if (_pronouns.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_pronouns, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
            if (_bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_bio, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
            ],
            if (_socialLinks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: _socialLinks.keys.map((key) => Chip(
                  avatar: const Icon(Icons.link, size: 15),
                  label: Text(key),
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const SizedBox(height: 18),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: discYouSurface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                  builder: (sheetContext) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC857)),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Достижения', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
                            Text('$earnedAchievementCount/25', style: const TextStyle(color: Colors.white70)),
                            IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                          ]),
                          const Text('Листай влево, чтобы увидеть остальные достижения', style: TextStyle(color: Colors.white60)),
                          const SizedBox(height: 12),
                          _AchievementGallery(
                            children: <Widget>[
                _ProfileAchievement(
                  icon: Icons.rocket_launch_rounded,
                  title: 'Первый шаг',
                  description: 'Создан аккаунт DiscYou',
                  earned: true,
                  color: const Color(0xFFFFC857),
                ),
                _ProfileAchievement(
                  icon: Icons.account_circle_rounded,
                  title: 'Лицо профиля',
                  description: 'Добавлен аватар',
                  earned: _avatarUrl != null,
                  color: const Color(0xFF9B5CFF),
                ),
                _ProfileAchievement(
                  icon: Icons.edit_note_rounded,
                  title: 'Открытая книга',
                  description: 'Заполнено «Обо мне»',
                  earned: _bio.trim().isNotEmpty,
                  color: const Color(0xFF3B82F6),
                ),
                _ProfileAchievement(
                  icon: Icons.wallpaper_rounded,
                  title: 'Своя атмосфера',
                  description: 'Установлен баннер',
                  earned: _bannerUrl != null,
                  color: const Color(0xFFE45BFF),
                ),
                _ProfileAchievement(
                  icon: Icons.public_rounded,
                  title: 'На связи',
                  description: 'Добавлена соцсеть или сайт',
                  earned: _socialLinks.isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.badge_rounded,
                  title: 'Имя выбрано',
                  description: 'Установлено отображаемое имя',
                  earned: _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.alternate_email_rounded,
                  title: 'Свой адрес',
                  description: 'Указан username',
                  earned: _username.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.mood_rounded,
                  title: 'На виду',
                  description: 'Установлен статус',
                  earned: _statusText.trim().isNotEmpty,
                  color: const Color(0xFFF59E0B),
                ),
                _ProfileAchievement(
                  icon: Icons.person_pin_rounded,
                  title: 'Самоопределение',
                  description: 'Добавлены местоимения',
                  earned: _pronouns.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.palette_rounded,
                  title: 'Новый оттенок',
                  description: 'Изменён цвет акцента',
                  earned: _profileColor != '#9B5CFF',
                  color: const Color(0xFFEC4899),
                ),
                _ProfileAchievement(
                  icon: Icons.dark_mode_rounded,
                  title: 'Своя глубина',
                  description: 'Изменён основной цвет',
                  earned: _profilePrimaryColor != '#171126',
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.link_rounded,
                  title: 'Связи крепнут',
                  description: 'Добавлены две ссылки',
                  earned: _socialLinks.length >= 2,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.language_rounded,
                  title: 'Свой сайт',
                  description: 'Добавлен сайт',
                  earned: (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.camera_alt_rounded,
                  title: 'Instagram',
                  description: 'Добавлен Instagram',
                  earned: (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.smart_display_rounded,
                  title: 'В эфире',
                  description: 'Добавлен YouTube',
                  earned: (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFEF4444),
                ),
                _ProfileAchievement(
                  icon: Icons.music_note_rounded,
                  title: 'В тренде',
                  description: 'Добавлен TikTok',
                  earned: (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF67E8F9),
                ),
                _ProfileAchievement(
                  icon: Icons.article_rounded,
                  title: 'Есть что сказать',
                  description: 'Описание от 50 символов',
                  earned: _bio.trim().length >= 50,
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.menu_book_rounded,
                  title: 'Открытая история',
                  description: 'Описание от 120 символов',
                  earned: _bio.trim().length >= 120,
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.short_text_rounded,
                  title: 'Краткость',
                  description: 'Короткое описание профиля',
                  earned: _bio.trim().isNotEmpty && _bio.trim().length <= 80,
                  color: const Color(0xFFFBBF24),
                ),
                _ProfileAchievement(
                  icon: Icons.photo_library_rounded,
                  title: 'Полный образ',
                  description: 'Есть аватар и баннер',
                  earned: _avatarUrl != null && _bannerUrl != null,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.face_retouching_natural_rounded,
                  title: 'Знакомство',
                  description: 'Аватар и описание заполнены',
                  earned: _avatarUrl != null && _bio.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.contact_page_rounded,
                  title: 'Визитка',
                  description: 'Имя, описание и ссылка заполнены',
                  earned: _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.brush_rounded,
                  title: 'Дизайнер',
                  description: 'Изменены оба цвета профиля',
                  earned: _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
                  color: const Color(0xFFF472B6),
                ),
                _ProfileAchievement(
                  icon: Icons.verified_user_rounded,
                  title: 'Всё о себе',
                  description: 'Заполнены статус и местоимения',
                  earned: _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Профиль мечты',
                  description: 'Заполнены все основные поля',
                  earned: _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFFFFC857),
                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: discYouPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166)),
                label: Text('Достижения  •  $earnedAchievementCount/25', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: discYouPurple.withOpacity(0.28)),
              ),
              child: Row(children: [
                const Icon(Icons.brightness_1_rounded, size: 9, color: discYouPink),
                const SizedBox(width: 9),
                Expanded(child: Text(_statusText.isEmpty ? 'Добавь свой статус' : _statusText,
                  style: TextStyle(color: _statusText.isEmpty ? Colors.white54 : Colors.white))),
                IconButton(
                  tooltip: 'Изменить статус',
                  onPressed: _saving ? null : _editStatus,
                  icon: const Icon(Icons.edit_rounded, color: discYouPurple, size: 19),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            _ProfileActionButton(
              onPressed: _saving ? null : _editProfileSettings,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Настроить профиль'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editDisplayName,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Изменить имя'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editUsername,
              icon: const Icon(Icons.alternate_email),
              label: const Text('Изменить username'),
            ),
            if (_username == '@discyou_official')
              _ProfileActionButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HostPanelPreview()),
                ),
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Панель HOST'),
              ),
            const SizedBox(height: 8),
            _ProfileActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Документы DiscYou'),
            ),
            const SizedBox(height: 8),
            _ProfileActionButton(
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


class _ProfileActionButton extends StatelessWidget {
  const _ProfileActionButton({required this.onPressed, required this.icon, required this.label});
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: icon,
          label: label,
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFD8BFFF),
            backgroundColor: const Color(0xFF211832),
            side: const BorderSide(color: Color(0xFF7044A9)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
      ),
    );
  }
}


// A visible scrollbar makes the horizontal collection discoverable.
class _AchievementGallery extends StatefulWidget {
  const _AchievementGallery({required this.children});
  final List<Widget> children;

  @override
  State<_AchievementGallery> createState() => _AchievementGalleryState();
}

class _AchievementGalleryState extends State<_AchievementGallery> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 204,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12, right: 4),
          itemCount: widget.children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, index) => widget.children[index],
        ),
      ),
    );
  }
}

class _ProfileAchievement extends StatelessWidget {
  const _ProfileAchievement({
    required this.icon,
    required this.title,
    required this.description,
    required this.earned,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool earned;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: earned ? color.withOpacity(0.13) : discYouSurface.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: earned ? color.withOpacity(0.75) : Colors.white12,
          width: earned ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 25, color: earned ? color : Colors.white30),
              const Spacer(),
              Icon(
                earned ? Icons.check_circle_rounded : Icons.lock_rounded,
                size: 16,
                color: earned ? color : Colors.white30,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(title, style: TextStyle(
            fontWeight: FontWeight.w800,
            color: earned ? Colors.white : Colors.white54,
          )),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(
            fontSize: 11,
            color: Colors.white54,
            height: 1.25,
          )),
          const SizedBox(height: 6),
          Text(
            earned ? 'Получено' : 'Не получено',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: earned ? color : Colors.white30,
            ),
          ),
        ],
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
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF51277D), Color(0xFF28183F), Color(0xFF171126)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                stops: [0, 0.58, 1],
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.42)),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.13), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFE7CFFF), size: 16),
                  SizedBox(width: 7),
                  Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(color: Color(0xFFE7CFFF), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
                ]),
                SizedBox(height: 14),
                Text('Найди своих.', style: TextStyle(fontSize: 30, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
                SizedBox(height: 10),
                Text('Создавай сообщества, общайся и делись тем, что важно.', style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 14)),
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
  late Future<List<Map<String, dynamic>>> _members;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
    _members = _loadMembers();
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

  Future<List<Map<String, dynamic>>> _loadMembers() async {
    final supabase = Supabase.instance.client;
    final memberships = await supabase.from('community_members')
      .select('user_id,role,joined_at')
      .eq('community_id', widget.communityId)
      .order('joined_at');
    final rows = memberships.map<Map<String, dynamic>>((row) => row).toList();
    if (rows.isEmpty) return rows;
    final userIds = rows.map((row) => row['user_id'] as String).toList();
    final profiles = await supabase.from('profiles')
      .select('id,username,display_name,avatar_url,status_text')
      .inFilter('id', userIds);
    final byId = <String, Map<String, dynamic>>{
      for (final profile in profiles) profile['id'] as String: profile,
    };
    return rows.map((row) => {
      ...row,
      'profile': byId[row['user_id']] ?? <String, dynamic>{},
    }).toList();
  }

  Future<void> _createInvite() async {
    try {
      final token = await Supabase.instance.client.rpc(
        'create_community_invite',
        params: {'p_community_id': widget.communityId},
      );
      if (!mounted) return;
      final code = token.toString();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Приглашение в сообщество'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Передай этот код другу. Он сможет вступить в сообщество. Код действует 7 дней.'),
              const SizedBox(height: 14),
              SelectableText(
                code,
                style: const TextStyle(color: Color(0xFFD8BFFF), fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Код приглашения скопирован.')),
                );
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Копировать'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось создать приглашение: $error')),
      );
    }
  }

  Future<void> _removeMember(String userId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить участника?'),
        content: Text('Пользователь «$displayName» будет удалён из сообщества.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await Supabase.instance.client.rpc(
        'remove_community_member',
        params: {
          'p_community_id': widget.communityId,
          'p_target_user_id': userId,
        },
      );
      if (!mounted) return;
      setState(() => _members = _loadMembers());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник удалён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить участника: $error')),
      );
    }
  }

  Future<void> _showAddMemberDialog() async {
    final usernameController = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Добавить участника'),
        content: TextField(
          controller: usernameController,
          autofocus: true,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(
            labelText: '@username',
            hintText: 'Например, alex_123',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext, usernameController.text.trim().replaceFirst('@', ''),
            ),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    usernameController.dispose();
    if (username == null || !mounted) return;
    if (!isValidDiscYouUsername(username.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь @username: 3–24 символа, латиница, цифры или _')),
      );
      return;
    }
    try {
      final result = await Supabase.instance.client.rpc(
        'add_community_member_by_username',
        params: {
          'p_community_id': widget.communityId,
          'p_username': username.toLowerCase(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник добавлен.')),
      );
      setState(() {
        _channels = _loadChannels();
        _members = _loadMembers();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить участника: $error')),
      );
    }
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
            tooltip: 'Создать приглашение',
            onPressed: _createInvite,
            icon: const Icon(Icons.link_rounded),
          ),
          IconButton(
            tooltip: 'Добавить участника',
            onPressed: _showAddMemberDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 42, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text('Не удалось загрузить каналы'),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _channels = _loadChannels();
                        _members = _loadMembers();
                      }),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          final channels = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _channels = _loadChannels();
                _members = _loadMembers();
              });
              await Future.wait([_channels, _members]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF482477), Color(0xFF211536), Color(0xFF171320)],
                    ),
                    border: Border.all(color: discYouPurple.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(Icons.groups_rounded, size: 32, color: Color(0xFFE6D5FF)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.communityName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            const Text('Пространство для общения и общих интересов',
                              style: TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(Icons.forum_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('КАНАЛЫ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    Text('${channels.length}',
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Создать канал',
                      onPressed: _creating ? null : _showCreateChannelDialog,
                      icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (channels.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    decoration: BoxDecoration(
                      color: discYouSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.tag_rounded, size: 36, color: Color(0xFFC7A6FF)),
                        const SizedBox(height: 10),
                        const Text('Пока нет каналов',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 5),
                        const Text('Создай первый канал, чтобы участники могли начать общаться.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12)),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _creating ? null : _showCreateChannelDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Создать канал'),
                        ),
                      ],
                    ),
                  )
                else
                  ...channels.map((channel) {
                    final name = channel['name'] as String? ?? 'Канал';
                    final description = (channel['description'] as String?) ?? '';
                    return Card(
                      color: discYouSurface,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF39205F),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF)),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          description.isEmpty ? 'Общий текстовый канал' : description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChannelChatScreen(
                            channelId: channel['id'] as String,
                            channelName: name,
                          ),
                        )),
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(Icons.people_alt_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('УЧАСТНИКИ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Добавить участника',
                      onPressed: _showAddMemberDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _members,
                  builder: (context, memberSnapshot) {
                    if (memberSnapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (memberSnapshot.hasError) {
                      return Card(
                        color: discYouSurface,
                        child: ListTile(
                          leading: const Icon(Icons.people_outline),
                          title: const Text('Не удалось загрузить участников'),
                          trailing: IconButton(
                            tooltip: 'Повторить',
                            onPressed: () => setState(() => _members = _loadMembers()),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ),
                      );
                    }
                    final members = memberSnapshot.data ?? [];
                    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                    final currentMember = members.where((m) => m['user_id'] == currentUserId).toList();
                    final myRole = currentMember.isEmpty ? null : currentMember.first['role'] as String?;
                    return Container(
                      decoration: BoxDecoration(
                        color: discYouSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        shape: const RoundedRectangleBorder(),
                        collapsedShape: const RoundedRectangleBorder(),
                        leading: const Icon(Icons.people_alt_rounded, color: Color(0xFFD8BFFF)),
                        title: Text('Все участники · ${members.length}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Состав сообщества',
                          style: TextStyle(color: Colors.white54, fontSize: 11)),
                        children: members.map((member) {
                          final profile = member['profile'] as Map<String, dynamic>;
                          final username = profile['username'] as String?;
                          final displayName = profile['display_name'] as String?;
                          final title = (displayName != null && displayName.isNotEmpty)
                            ? displayName : (username != null ? '@$username' : 'Пользователь');
                          final role = member['role'] as String? ?? 'member';
                          final roleLabel = role == 'owner' ? 'Владелец'
                            : role == 'moderator' ? 'Модератор' : 'Участник';
                          final avatarUrl = profile['avatar_url'] as String?;
                          final canRemove = currentUserId != null
                            && member['user_id'] != currentUserId
                            && role != 'owner'
                            && (myRole == 'owner' || (myRole == 'moderator' && role == 'member'));
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                                ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl == null || avatarUrl.isEmpty
                                ? const Icon(Icons.person_outline, size: 18) : null,
                            ),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(username == null ? roleLabel : '@$username · $roleLabel',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                            trailing: canRemove ? IconButton(
                              tooltip: 'Удалить участника',
                              onPressed: () => _removeMember(member['user_id'] as String, title),
                              icon: const Icon(Icons.person_remove_alt_1_rounded, color: Colors.redAccent, size: 20),
                            ) : null,
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ],
            ),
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
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF39205F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF), size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.channelName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const Text('Текстовый канал',
                    style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.normal)),
                ],
              ),
            ),
          ],
        ),
      ),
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
                final messages = [...snapshot.data!]..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                    final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () async {
                          await Clipboard.setData(ClipboardData(text: message['content'] as String));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Сообщение скопировано')),
                            );
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine ? const Color(0xFF39205F) : discYouSurface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(message['content'] as String),
                              const SizedBox(height: 4),
                              Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        hintText: 'Написать в #${widget.channelName}',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF171320),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: discYouPurple,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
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

class _FriendsChatsTab extends StatefulWidget {
  const _FriendsChatsTab();

  @override
  State<_FriendsChatsTab> createState() => _FriendsChatsTabState();
}

class _FriendsChatsTabState extends State<_FriendsChatsTab> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _chats = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _loadAll() async {
    final userId = _userId;
    if (userId == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final friendshipRows = await db.from('friendships')
          .select('user_low,user_high')
          .or('user_low.eq.' + userId + ',user_high.eq.' + userId);
      final friendIds = <String>[];
      for (final row in friendshipRows) {
        final id = row['user_low'] == userId ? row['user_high'] as String : row['user_low'] as String;
        friendIds.add(id);
      }

      List<Map<String, dynamic>> friends = [];
      if (friendIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', friendIds);
        friends = rows.map<Map<String, dynamic>>((row) => row).toList();
      }

      final incomingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('receiver_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);
      final outgoingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('sender_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);

      final chatRows = await db.from('direct_conversations')
          .select('id,user_one,user_two,created_at')
          .or('user_one.eq.' + userId + ',user_two.eq.' + userId)
          .order('created_at', ascending: false);
      final hiddenRows = await db.from('direct_conversation_user_state')
          .select('conversation_id').eq('user_id', userId);
      final hiddenConversationIds = hiddenRows
          .map<String>((row) => row['conversation_id'] as String).toSet();
      final visibleChatRows = chatRows
          .where((row) => !hiddenConversationIds.contains(row['id'] as String))
          .toList();
      final otherIds = <String>[];
      for (final row in visibleChatRows) {
        otherIds.add(row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String);
      }
      final uniqueOtherIds = otherIds.toSet().toList();
      List<Map<String, dynamic>> otherProfiles = [];
      if (uniqueOtherIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', uniqueOtherIds);
        otherProfiles = rows.map<Map<String, dynamic>>((row) => row).toList();
      }
      final profileMap = {for (final p in otherProfiles) p['id'] as String: p};
      final chats = <Map<String, dynamic>>[];
      for (final row in visibleChatRows) {
        final otherId = row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String;
        chats.add({...row, 'other_profile': profileMap[otherId] ?? {'id': otherId, 'username': 'пользователь'}});
      }

      final requestIds = <String>{
        for (final row in incomingRows) row['sender_id'] as String,
        for (final row in outgoingRows) row['receiver_id'] as String,
      }.toList();
      final requestProfiles = <String, Map<String, dynamic>>{};
      if (requestIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', requestIds);
        for (final row in rows) {
          requestProfiles[row['id'] as String] = row;
        }
      }
      final incoming = incomingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['sender_id']] ?? {'username': 'пользователь'},
      }).toList();
      final outgoing = outgoingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['receiver_id']] ?? {'username': 'пользователь'},
      }).toList();

      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _chats = chats;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить друзей и чаты: $error')),
      );
    }
  }

  Future<void> _searchUsers() async {
    final query = normalizeDiscYouUsername(_searchController.text);
    if (!isValidDiscYouUsername(query)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Введи от 3 до 24 символов: латинские буквы, цифры или _.'),
        ),
      );
      return;
    }
    setState(() {
      _searching = true;
    });
    try {
      final rows = await Supabase.instance.client.from('profiles')
          .select('id,username,display_name')
          .ilike('username', '%' + query + '%')
          .neq('id', _userId ?? '')
          .limit(25);
      if (!mounted) return;
      setState(() => _searchResults = rows.map<Map<String, dynamic>>((row) => row).toList());
      if (_searchResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Пользователи не найдены.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка поиска: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendFriendRequest(String receiverId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await Supabase.instance.client.from('friend_requests').insert({
        'sender_id': userId,
        'receiver_id': receiverId,
        'status': 'pending',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заявка в друзья отправлена.')),
      );
      await _loadAll();
      await _searchUsers();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().toLowerCase().contains('duplicate')
          ? 'Заявка этому пользователю уже отправлена.'
          : 'Не удалось отправить заявку. Возможно, вы уже друзья.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _respondToRequest(String requestId, bool accept) async {
    try {
      await Supabase.instance.client.from('friend_requests')
          .update({'status': accept ? 'accepted' : 'declined'})
          .eq('id', requestId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept ? 'Заявка принята. Вы теперь друзья!' : 'Заявка отклонена.')),
      );
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось обработать заявку: $error')),
        );
      }
    }
  }

  Future<void> _openChat(Map<String, dynamic> person) async {
    final userId = _userId;
    final friendId = person['id'] as String?;
    if (userId == null || friendId == null) return;
    final ids = [userId, friendId]..sort();
    try {
      final db = Supabase.instance.client;
      var conversation = await db.from('direct_conversations')
          .select('id,user_one,user_two')
          .eq('user_one', ids[0]).eq('user_two', ids[1]).maybeSingle();
      if (conversation == null) {
        try {
          conversation = await db.from('direct_conversations')
              .insert({
                'user_one': ids[0],
                'user_two': ids[1],
                'created_by': userId,
              })
              .select('id,user_one,user_two')
              .single();
        } catch (_) {
          conversation = await db.from('direct_conversations')
              .select('id,user_one,user_two')
              .eq('user_one', ids[0]).eq('user_two', ids[1]).single();
        }
      }
      await db.from('direct_conversation_user_state')
          .delete()
          .eq('conversation_id', conversation!['id'] as String)
          .eq('user_id', userId);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          conversationId: conversation!['id'] as String,
          otherName: (person['display_name'] as String?)?.isNotEmpty == true
              ? person['display_name'] as String
              : '@' + ((person['username'] as String?) ?? 'user'),
        ),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть чат: $error')),
        );
      }
    }
  }

  Future<void> _confirmDeleteChat(Map<String, dynamic> chat) async {
    var deleteForAll = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Удалить чат?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Переписка будет удалена из списка чатов.'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteForAll,
                activeColor: discYouPurple,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Удалить у всех?'),
                subtitle: const Text('Сообщения исчезнут у обоих собеседников.'),
                onChanged: (value) => setDialogState(() => deleteForAll = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    final conversationId = chat['id'] as String;
    try {
      if (deleteForAll) {
        await db.from('direct_conversations').delete().eq('id', conversationId);
      } else {
        await db.from('direct_conversation_user_state').upsert({
          'conversation_id': conversationId,
          'user_id': userId,
          'hidden_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'conversation_id,user_id');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(deleteForAll ? 'Чат удалён у обоих собеседников.' : 'Чат удалён только у тебя.'),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить чат: $error')),
      );
    }
  }

  Widget _personTile(Map<String, dynamic> person, {Widget? trailing, VoidCallback? onTap, bool showPresence = false}) {
    final name = (person['display_name'] as String?)?.trim();
    final username = person['username'] as String? ?? 'user';
    final userId = person['id'] as String?;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF39205F),
        child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
      ),
      title: Text(name?.isNotEmpty == true ? name! : '@' + username),
      subtitle: showPresence && userId != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
                _PresenceStatus(userId: userId),
              ],
            )
          : Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                const Text('ЛИЧНОЕ ОБЩЕНИЕ',
                  style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Найти по @username',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _searchUsers(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _searching ? null : _searchUsers,
                    icon: _searching
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.search),
                  ),
                ]),
                if (_searchResults.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('РЕЗУЛЬТАТЫ ПОИСКА', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._searchResults.map((person) {
                    final personId = person['id'] as String;
                    final alreadyFriend = _friends.any((friend) => friend['id'] == personId);
                    final outgoingPending = _outgoing.any((request) => request['receiver_id'] == personId);
                    final incomingRequest = _incoming.cast<Map<String, dynamic>?>().firstWhere(
                      (request) => request?['sender_id'] == personId,
                      orElse: () => null,
                    );
                    return _personTile(
                      person,
                      onTap: alreadyFriend ? () => _openChat(person) : null,
                      trailing: alreadyFriend
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : incomingRequest != null
                              ? TextButton(
                                  onPressed: () => _respondToRequest(incomingRequest['id'] as String, true),
                                  child: const Text('Принять'),
                                )
                              : outgoingPending
                                  ? const Text('Отправлено', style: TextStyle(color: Colors.white54))
                                  : IconButton(
                                      tooltip: 'Добавить в друзья',
                                      onPressed: () => _sendFriendRequest(personId),
                                      icon: const Icon(Icons.person_add_alt_1, color: discYouPurple),
                                    ),
                    );
                  }),
                ],
                if (_incoming.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Text('ЗАЯВКИ В ДРУЗЬЯ', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._incoming.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Принять',
                        onPressed: () => _respondToRequest(request['id'] as String, true),
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                      ),
                      IconButton(
                        tooltip: 'Отклонить',
                        onPressed: () => _respondToRequest(request['id'] as String, false),
                        icon: const Icon(Icons.close, color: Colors.redAccent),
                      ),
                    ]),
                  )),
                ],
                if (_outgoing.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('ОТПРАВЛЕННЫЕ ЗАЯВКИ', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                  ..._outgoing.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: const Text('Ожидание', style: TextStyle(color: Colors.white54)),
                  )),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  const Expanded(child: Text('ДРУЗЬЯ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  Text(_friends.length.toString(), style: const TextStyle(color: Colors.white54)),
                ]),
                if (_friends.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Пока нет друзей. Найди человека по @username и отправь заявку.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._friends.map((person) => _personTile(
                    person,
                    showPresence: true,
                    trailing: const Icon(Icons.chat_bubble_outline, color: discYouPurple),
                    onTap: () => _openChat(person),
                  )),
                const SizedBox(height: 22),
                const Text('ЛИЧНЫЕ ЧАТЫ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (_chats.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Здесь появятся переписки с друзьями.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._chats.map((chat) {
                    final person = chat['other_profile'] as Map<String, dynamic>;
                    return _personTile(
                      person,
                      showPresence: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Удалить чат',
                          onPressed: () => _confirmDeleteChat(chat),
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                      onTap: () => _openChat(person),
                    );
                  }),
              ],
            ),
    );
  }
}

bool isDiscYouUserOnline(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return false;
  final age = (now ?? DateTime.now().toUtc()).difference(lastSeen.toUtc());
  return age >= Duration.zero && age < const Duration(minutes: 2);
}

class _PresenceStatus extends StatefulWidget {
  const _PresenceStatus({required this.userId});

  final String userId;

  @override
  State<_PresenceStatus> createState() => _PresenceStatusState();
}

class _PresenceStatusState extends State<_PresenceStatus> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // Refresh locally so a friend switches to offline after the 2-minute
    // heartbeat timeout even when no further Realtime row update arrives.
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client
          .from('user_presence')
          .stream(primaryKey: ['user_id'])
          .eq('user_id', widget.userId),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        final raw = rows.isEmpty ? null : rows.first['last_seen_at'] as String?;
        final lastSeen = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
        final online = isDiscYouUserOnline(lastSeen);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: online ? const Color(0xFF35D07F) : Colors.white38,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              online ? 'В сети' : 'Не в сети',
              style: TextStyle(
                fontSize: 11,
                color: online ? const Color(0xFF35D07F) : Colors.white54,
              ),
            ),
          ],
        );
      },
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.conversationId,
    required this.otherName,
  });

  final String conversationId;
  final String otherName;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _calling = false;
  bool _sendingImage = false;
  bool _recordingVoice = false;
  bool _sendingVoice = false;
  String? _voiceRecordingPath;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  bool _initialMessageSnapshotLoaded = false;
  String? _lastObservedMessageId;
  final ImagePicker _imagePicker = ImagePicker();
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  final Set<String> _locallyDeletedMessageIds = <String>{};

  @override
  void initState() {
    super.initState();
    _activeDirectConversationId = widget.conversationId;
    _messageStream = Supabase.instance.client.from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: false);
  }

  @override
  void dispose() {
    if (_activeDirectConversationId == widget.conversationId) {
      _activeDirectConversationId = null;
    }
    _messageController.dispose();
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  Future<void> _startAudioCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations').select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id ? conversation['user_two'] as String : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' + DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({'conversation_id': widget.conversationId, 'caller_id': user.id, 'callee_id': calleeId, 'room_name': roomName, 'status': 'ringing'}).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke('livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) throw Exception('Не удалось получить токен звонка.');
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DiscYouCallScreen(room: room!, otherName: widget.otherName, callId: call['id'] as String)));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось начать звонок: $error')));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }


  Future<void> _startVideoCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations')
          .select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id
          ? conversation['user_two'] as String
          : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' +
          DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({
        'conversation_id': widget.conversationId,
        'caller_id': user.id,
        'callee_id': calleeId,
        'room_name': roomName,
        'call_type': 'video',
        'status': 'ringing',
      }).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke(
          'livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить токен видеозвонка.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String,
          data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room!, otherName: widget.otherName,
          callId: call['id'] as String,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать видеозвонок: $error')),
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _sendImage() async {
    if (_sendingImage || _sending) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2000,
      );
      if (picked == null || !mounted) return;
      final extension = picked.name.split('.').last.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'gif': 'image/gif',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются JPG, PNG, WEBP и GIF.')),
        );
        return;
      }
      final file = File(picked.path);
      if (await file.length() > 10 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Фото должно быть меньше 10 МБ.')),
        );
        return;
      }
      setState(() => _sendingImage = true);
      final path = '${widget.conversationId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await Supabase.instance.client.storage
          .from('direct-chat-images')
          .upload(path, file, fileOptions: FileOptions(contentType: mimeType));
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'photo:$path',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить фото: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }


  Future<void> _toggleVoiceRecording() async {
    if (_sendingVoice || _sending || _sendingImage) return;
    if (!_recordingVoice) {
      try {
        if (!await _voiceRecorder.hasPermission()) {
          throw Exception('Разреши DiscYou доступ к микрофону в настройках телефона.');
        }
        final path = '${Directory.systemTemp.path}/discyou_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
        await _voiceRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 24000),
          path: path,
        );
        if (!mounted) {
          await _voiceRecorder.cancel();
          return;
        }
        setState(() {
          _voiceRecordingPath = path;
          _recordingVoice = true;
        });
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось начать запись: $error')),
        );
      }
      return;
    }

    final localPath = _voiceRecordingPath;
    if (localPath == null) return;
    setState(() {
      _recordingVoice = false;
      _sendingVoice = true;
    });
    try {
      final stoppedPath = await _voiceRecorder.stop();
      final file = File(stoppedPath ?? localPath);
      if (!await file.exists()) throw Exception('Файл записи не найден.');
      final length = await file.length();
      if (length == 0) throw Exception('Запись получилась пустой.');
      if (length > 15 * 1024 * 1024) throw Exception('Голосовое сообщение больше 15 МБ.');
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Нужно войти в аккаунт.');
      final storagePath = '${widget.conversationId}/${user.id}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await Supabase.instance.client.storage.from('direct-chat-images').upload(
        storagePath,
        file,
        fileOptions: const FileOptions(contentType: 'audio/mp4', cacheControl: '3600'),
      );
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'voice:$storagePath',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить голосовое сообщение: $error')),
      );
    } finally {
      try {
        final file = File(localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (mounted) setState(() {
        _sendingVoice = false;
        _voiceRecordingPath = null;
      });
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (_sending || !isValidDiscYouMessage(content)) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': content,
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      _messageController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить сообщение: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _togglePinnedMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    final pinned = message['pinned_at'] != null;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      await Supabase.instance.client.from('direct_messages').update({
        'pinned_at': pinned ? null : DateTime.now().toUtc().toIso8601String(),
        'pinned_by': pinned ? null : userId,
      }).eq('id', id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить закрепление: $error')),
      );
    }
  }

  Future<void> _deleteDirectMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    try {
      await Supabase.instance.client.from('direct_messages')
          .delete().eq('id', id);
      if (mounted) {
        setState(() => _locallyDeletedMessageIds.add(id));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить сообщение: $error')),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.22), blurRadius: 12)],
            ),
            child: Center(child: Text(
              widget.otherName.trim().isEmpty ? '?' : widget.otherName.trim().characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
            )),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.otherName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const Text('Личный чат', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ],
          )),
        ]),
        actions: [
          IconButton(tooltip: 'Видеозвонок', onPressed: _calling ? null : _startVideoCall, icon: const Icon(Icons.videocam_rounded)),
          IconButton(tooltip: 'Аудиозвонок', onPressed: _calling ? null : _startAudioCall, icon: _calling ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.call_rounded)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _messageStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Ошибка загрузки сообщений: ' + snapshot.error.toString()));
              }
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final messages = [...snapshot.data!]
                ..removeWhere((message) => _locallyDeletedMessageIds.contains(message['id'] as String))
                ..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
              Map<String, dynamic>? pinnedMessage;
              for (final item in messages) {
                if (item['pinned_at'] != null) {
                  pinnedMessage = item;
                  break;
                }
              }
              if (messages.isNotEmpty) {
                final latest = messages.first;
                final latestId = latest['id'] as String?;
                final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                if (!_initialMessageSnapshotLoaded) {
                  _initialMessageSnapshotLoaded = true;
                  _lastObservedMessageId = latestId;
                } else if (latestId != null &&
                    latestId != _lastObservedMessageId &&
                    latest['sender_id'] != currentUserId) {
                  _lastObservedMessageId = latestId;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) SystemSound.play(SystemSoundType.click);
                  });
                }
              }
              if (messages.isEmpty) {
                return const Center(child: Text('Начни переписку с первым сообщением.'));
              }
              return Column(children: [
                if (pinnedMessage != null)
                  Material(
                    color: discYouSurface,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.white12)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.push_pin_rounded, color: Colors.amber, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('ЗАКРЕПЛЁННОЕ СООБЩЕНИЕ',
                              style: TextStyle(fontSize: 9, color: Colors.amber, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                            const SizedBox(height: 2),
                            Text((pinnedMessage['content'] as String).startsWith('photo:')
                                ? 'Фотография'
                                : (pinnedMessage['content'] as String).startsWith('voice:')
                                    ? 'Голосовое сообщение'
                                    : pinnedMessage['content'] as String,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Colors.white)),
                          ],
                        )),
                      ]),
                    ),
                  ),
                Expanded(child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final mine = message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
                  final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                  final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () async {
                        final content = message['content'] as String;
                        final pinned = message['pinned_at'] != null;
                        final action = await showModalBottomSheet<String>(
                          context: context,
                          backgroundColor: discYouSurface,
                          builder: (sheetContext) => SafeArea(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              ListTile(
                                leading: const Icon(Icons.push_pin_rounded, color: discYouPurple),
                                title: Text(pinned ? 'Открепить сообщение' : 'Закрепить сообщение'),
                                onTap: () => Navigator.pop(sheetContext, 'pin'),
                              ),
                              if (mine)
                                ListTile(
                                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  title: const Text('Удалить сообщение'),
                                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                                ),
                              if (!content.startsWith('photo:') && !content.startsWith('voice:'))
                                ListTile(
                                  leading: const Icon(Icons.copy_rounded),
                                  title: const Text('Копировать текст'),
                                  onTap: () => Navigator.pop(sheetContext, 'copy'),
                                ),
                            ]),
                          ),
                        );
                        if (!mounted || action == null) return;
                        if (action == 'pin') await _togglePinnedMessage(message);
                        if (action == 'delete') await _deleteDirectMessage(message);
                        if (action == 'copy') await Clipboard.setData(ClipboardData(text: content));
                      },
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: mine ? const LinearGradient(
                            begin: Alignment.topLeft, end: Alignment.bottomRight,
                            colors: [Color(0xFF713BC0), Color(0xFF39205F)],
                          ) : null,
                          color: mine ? null : discYouSurface,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(mine ? 18 : 5),
                            bottomRight: Radius.circular(mine ? 5 : 18),
                          ),
                          border: Border.all(color: mine ? discYouPurple.withOpacity(0.22) : Colors.white.withOpacity(0.045)),
                          boxShadow: mine ? [BoxShadow(color: discYouPurple.withOpacity(0.10), blurRadius: 14, offset: const Offset(0, 5))] : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message['pinned_at'] != null)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.push_pin_rounded, size: 12, color: Colors.amber),
                                  SizedBox(width: 4),
                                  Text('Закреплено', style: TextStyle(fontSize: 10, color: Colors.amber)),
                                ]),
                              ),
                            _DirectMessageContent(content: message['content'] as String),
                            const SizedBox(height: 4),
                            Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )),
              ]);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(children: [
              IconButton(
                tooltip: 'Отправить фотографию',
                onPressed: (_sendingImage || _sending || _recordingVoice || _sendingVoice) ? null : _sendImage,
                icon: _sendingImage
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded, color: discYouPurple),
              ),
              Expanded(child: TextField(
                enabled: !_recordingVoice && !_sendingVoice,
                onChanged: (_) => setState(() {}),
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(hintText: 'Написать сообщение…', counterText: ''),
                onSubmitted: (_) => _sendMessage(),
              )),
              const SizedBox(width: 8),
              if (_recordingVoice || (_messageController.text.trim().isEmpty && !_sendingVoice))
                IconButton.filled(
                  tooltip: _recordingVoice ? 'Остановить и отправить запись' : 'Записать голосовое сообщение',
                  onPressed: _sendingVoice ? null : _toggleVoiceRecording,
                  icon: _sendingVoice
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_recordingVoice ? Icons.stop_rounded : Icons.mic_rounded),
                )
              else
                IconButton.filled(
                  onPressed: _sending ? null : _sendMessage,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _DirectMessageContent extends StatelessWidget {
  const _DirectMessageContent({required this.content});
  final String content;

  @override
  Widget build(BuildContext context) {
    if (content.startsWith('voice:')) {
      return VoiceMessageContent(path: content.substring(6));
    }
    if (!content.startsWith('photo:')) return Text(content);
    final path = content.substring(6);
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('direct-chat-images')
          .createSignedUrl(path, 60 * 60 * 24 * 7),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Не удалось загрузить фотографию',
              style: TextStyle(color: Colors.white70));
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            snapshot.data!,
            width: 240,
            height: 240,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 220,
              height: 120,
              child: Center(child: Text('Фото временно недоступно')),
            ),
          ),
        );
      },
    );
  }
}

class DiscYouCallScreen extends StatefulWidget {
  const DiscYouCallScreen({super.key, required this.room, required this.otherName, required this.callId});
  final Room room;
  final String otherName;
  final String callId;

  @override
  State<DiscYouCallScreen> createState() => _DiscYouCallScreenState();
}

class _DiscYouCallScreenState extends State<DiscYouCallScreen> {
  bool _muted = false;
  bool _ending = false;
  bool _speakerOn = false;
  bool _polling = false;
  bool _disposed = false;
  String _status = 'Соединяем…';
  DateTime? _connectedAt;
  DateTime? _createdAt;
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_onRoomChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _ending) return;
      final connected = widget.room.remoteParticipants.isNotEmpty;
      if (connected && _connectedAt == null) {
        setState(() {
          _connectedAt = DateTime.now();
          _status = 'На связи';
        });
      } else if (!connected && _connectedAt == null && _status == 'Соединяем…') {
        setState(() => _status = 'Вызов…');
      }
      if (_connectedAt != null) {
        setState(() => _elapsedSeconds = DateTime.now().difference(_connectedAt!).inSeconds);
      }
      _refreshCallState();
    });
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  String get _formattedDuration {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final hours = _elapsedSeconds ~/ 3600;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _refreshCallState() async {
    if (_polling || _ending || _disposed) return;
    _polling = true;
    try {
      final row = await Supabase.instance.client
          .from('call_signals')
          .select('status,created_at')
          .eq('id', widget.callId)
          .maybeSingle();
      if (!mounted || row == null || _ending) return;
      final status = row['status'] as String? ?? 'ringing';
      _createdAt ??= DateTime.tryParse(row['created_at'] as String? ?? '');
      if (status == 'ringing' && _createdAt != null &&
          DateTime.now().difference(_createdAt!).inSeconds >= 60) {
        await Supabase.instance.client.from('call_signals').update({
          'status': 'missed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', widget.callId).eq('status', 'ringing');
        await _closeAfterRemoteEnd('Нет ответа');
        return;
      }
      if (status == 'declined') {
        await _closeAfterRemoteEnd('Звонок отклонён');
      } else if (status == 'missed') {
        await _closeAfterRemoteEnd('Пропущенный вызов');
      } else if (status == 'cancelled') {
        await _closeAfterRemoteEnd('Вызов отменён');
      } else if (status == 'ended') {
        await _closeAfterRemoteEnd('Звонок завершён');
      } else if (status == 'accepted' && _connectedAt == null && mounted) {
        setState(() => _status = 'Собеседник отвечает…');
      }
    } catch (error) {
      debugPrint('Call state refresh failed: $error');
    } finally {
      _polling = false;
    }
  }

  Future<void> _closeAfterRemoteEnd(String message) async {
    if (!mounted || _ending) return;
    setState(() {
      _ending = true;
      _status = message;
    });
    _ticker?.cancel();
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(next);
      if (mounted) setState(() => _speakerOn = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить громкую связь: $error')),
        );
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_ending) return;
    final enabled = widget.room.localParticipant?.isCameraEnabled() ?? false;
    try {
      await widget.room.localParticipant?.setCameraEnabled(!enabled);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось переключить камеру: $error')),
      );
    }
  }

  Future<void> _toggleMute() async {
    if (_ending) return;
    final next = !_muted;
    try {
      await widget.room.localParticipant?.setMicrophoneEnabled(!next);
      if (mounted) setState(() => _muted = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить микрофон: $error')),
        );
      }
    }
  }

  Future<void> _endCall() async {
    if (_ending) return;
    setState(() {
      _ending = true;
      _status = 'Завершаем звонок…';
    });
    _ticker?.cancel();
    final finalStatus = _connectedAt == null ? 'cancelled' : 'ended';
    try {
      await Supabase.instance.client.from('call_signals').update({
        'status': finalStatus,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.callId);
    } catch (error) {
      debugPrint('Could not update call status: $error');
    }
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disposed = true;
    widget.room.removeListener(_onRoomChanged);
    _ticker?.cancel();
    widget.room.disconnect();
    _stopCallForegroundService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initials = widget.otherName.trim().isEmpty
        ? '?'
        : widget.otherName.trim()[0].toUpperCase();
    final remoteParticipants = widget.room.remoteParticipants.values;
    final remoteVideoPublications = remoteParticipants
        .expand((participant) => participant.videoTrackPublications)
        .where((publication) => publication.subscribed && publication.track != null && !publication.isScreenShare)
        .toList();
    final localVideoPublications = widget.room.localParticipant?.videoTrackPublications
        .where((publication) => publication.track != null).toList() ?? [];
    return Scaffold(
      backgroundColor: discYouBackground,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF211238), Color(0xFF0B0814), Color(0xFF090711)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded, color: Colors.white54, size: 16),
                    const SizedBox(width: 8),
                    const Text('DiscYou · защищённый звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const Spacer(),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              const Spacer(),
              if (remoteVideoPublications.isNotEmpty)
                Container(
                  width: double.infinity,
                  height: 300,
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: VideoTrackRenderer(
                          remoteVideoPublications.first.track as VideoTrack,
                          fit: VideoViewFit.cover,
                        ),
                      ),
                      if (localVideoPublications.isNotEmpty)
                        Positioned(
                          right: 10, bottom: 10,
                          width: 94, height: 132,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: VideoTrackRenderer(
                              localVideoPublications.first.track as VideoTrack,
                              fit: VideoViewFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Container(
                  width: 142,
                  height: 142,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [discYouPurple, discYouPink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 42, spreadRadius: 8),
                    ],
                  ),
                  child: Center(
                    child: Text(initials,
                        style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(widget.otherName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(_connectedAt == null ? _status : _formattedDuration,
                  style: const TextStyle(fontSize: 17, color: Colors.white70)),
              const SizedBox(height: 8),
              if (_connectedAt != null)
                const Text('Соединение установлено',
                    style: TextStyle(color: Color(0xFF7BE0A2), fontSize: 12))
              else
                const Text('Ожидаем подключения собеседника',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              const Spacer(),
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallControl(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _muted ? 'Включить' : 'Микрофон',
                          active: _muted,
                          onTap: _ending ? null : _toggleMute,
                        ),
                        _CallControl(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'Динамик' : 'Наушник',
                          active: _speakerOn,
                          onTap: _ending ? null : _toggleSpeaker,
                        ),
                        _CallControl(
                          icon: widget.room.localParticipant?.isCameraEnabled() == true
                              ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: 'Камера',
                          active: widget.room.localParticipant?.isCameraEnabled() == true,
                          onTap: _ending ? null : _toggleCamera,
                        ),
                       ],
                    ),
                    const SizedBox(height: 26),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FloatingActionButton(
                        heroTag: 'discyou_end_call',
                        elevation: 0,
                        backgroundColor: Colors.redAccent,
                        onPressed: _ending ? null : _endCall,
                        child: const Icon(Icons.call_end_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Завершить звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: active ? discYouPurple.withOpacity(0.30) : Colors.white.withOpacity(0.09),
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            tooltip: disabledHint ?? label,
            iconSize: 27,
            padding: const EdgeInsets.all(18),
            icon: Icon(icon, color: onTap == null ? Colors.white30 : Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _ExploreCommunitiesTab extends StatefulWidget {
  const _ExploreCommunitiesTab();

  @override
  State<_ExploreCommunitiesTab> createState() => _ExploreCommunitiesTabState();
}

class _ExploreCommunitiesTabState extends State<_ExploreCommunitiesTab> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _communities;
  Set<String> _joinedIds = {};
  bool _joining = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return [];
    final memberships = await db.from('community_members')
        .select('community_id').eq('user_id', userId);
    _joinedIds = memberships.map<String>((row) => row['community_id'] as String).toSet();
    var request = db.from('communities').select('id,name,description');
    if (_query.trim().isNotEmpty) {
      request = request.ilike('name', '%${_query.trim()}%');
    }
    final rows = await request.order('created_at', ascending: false).limit(60);
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _search() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _joinByInvite() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Ввести код приглашения'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'Вставь код приглашения'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Вступить')),
        ],
      ),
    );
    final code = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;
    if (code.length < 16 || code.length > 64) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь код приглашения.')),
      );
      return;
    }
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.rpc(
        'join_community_by_invite',
        params: {'p_token': code},
      );
      if (!mounted) return;
      setState(() => _communities = _loadCommunities());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты вступил в сообщество по приглашению!')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось вступить: $error')),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _join(Map<String, dynamic> community) async {
    if (_joining) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.from('community_members').insert({
        'community_id': community['id'],
        'user_id': userId,
        'role': 'member',
      });
      if (!mounted) return;
      setState(() => _joinedIds.add(community['id'] as String));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты присоединился к сообществу!')),
      );
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().toLowerCase().contains('duplicate')
          ? 'Ты уже состоишь в этом сообществе.'
          : 'Не удалось присоединиться. Попробуй обновить список.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      await _search();
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _open(Map<String, dynamic> community) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CommunityDetailScreen(
        communityId: community['id'] as String,
        communityName: community['name'] as String,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ОТКРОЙ НОВЫЕ СООБЩЕСТВА',
            style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          const Text('Находи серверы по интересам, вступай и общайся в каналах.',
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _joining ? null : _joinByInvite,
            icon: const Icon(Icons.key_rounded),
            label: const Text('Ввести код приглашения'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Поиск сообществ',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (value) {
                _query = value;
                _search();
              },
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                _query = _searchController.text;
                _search();
              },
              icon: const Icon(Icons.search),
            ),
          ]),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _InfoPanel(
                  title: 'Не удалось загрузить каталог',
                  text: 'Обнови экран. Если ошибка повторится, проверь подключение.',
                );
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Сообщества не найдены',
                  text: 'Попробуй другое название или создай собственное сообщество.',
                );
              }
              return Column(children: items.map((community) {
                final joined = _joinedIds.contains(community['id']);
                final description = (community['description'] as String?) ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: joined
                        ? discYouPurple.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: joined ? () => _open(community) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF7543B8), Color(0xFF39205F)],
                              ),
                            ),
                            child: const Icon(Icons.groups_rounded, size: 28, color: Color(0xFFE9DCFF)),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(community['name'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 5),
                                Text(
                                  description.isEmpty ? 'Сообщество DiscYou' : description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.3),
                                ),
                                const SizedBox(height: 8),
                                if (joined)
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: Color(0xFF8CDBA5), size: 14),
                                      SizedBox(width: 5),
                                      Text('Вы участник', style: TextStyle(color: Color(0xFF8CDBA5), fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  )
                                else
                                  const Row(
                                    children: [
                                      Icon(Icons.public_rounded, color: Color(0xFFC7A6FF), size: 14),
                                      SizedBox(width: 5),
                                      Text('Открытое сообщество', style: TextStyle(color: Color(0xFFC7A6FF), fontSize: 11)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (joined)
                            const Icon(Icons.chevron_right_rounded, color: Colors.white54)
                          else
                            IconButton.filledTonal(
                              tooltip: 'Вступить',
                              onPressed: _joining ? null : () => _join(community),
                              icon: const Icon(Icons.add_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList());
            },
          ),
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

/// Interface preview only. No administrative actions are performed here.
class HostPanelPreview extends StatelessWidget {
  const HostPanelPreview({super.key});

  static const sections = <(IconData, String, String, String)>[
    (Icons.verified_rounded, 'Верификация', 'Выдача и снятие галочек',
      'Здесь будет список пользователей и статусы подтверждения аккаунтов.'),
    (Icons.manage_accounts_rounded, 'Администраторы', 'Управление ролями',
      'Здесь будет список команды DiscYou и назначенные роли HOST, ADMIN и MOD.'),
    (Icons.groups_rounded, 'Сообщества', 'Управление сообществами',
      'Здесь будет обзор сообществ, владельцев и обращений на модерацию.'),
    (Icons.campaign_rounded, 'Объявления', 'Официальные новости',
      'Здесь можно будет подготовить и опубликовать официальное объявление DiscYou.'),
    (Icons.bar_chart_rounded, 'Статистика', 'Данные приложения',
      'Здесь будут отображаться пользователи, сообщества и активность приложения.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Панель HOST')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_rounded, color: discYouPurple, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Центр управления DiscYou',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 6),
                        Text('Разделы панели подготовлены. Подключение серверных действий ещё не выполнено.',
                          style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final section in sections)
            Card(
              color: discYouSurface,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Icon(section.$1, color: discYouPurple, size: 28),
                title: Text(section.$2),
                subtitle: Text(section.$3),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HostPanelSectionPage(
                      icon: section.$1,
                      title: section.$2,
                      description: section.$4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HostPanelSectionPage extends StatelessWidget {
  const HostPanelSectionPage({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 52, color: discYouPurple),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: Colors.orangeAccent),
                      SizedBox(width: 8),
                      Text('Ожидает подключения сервера',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text('Этот экран уже добавлен в приложение, но пока не изменяет данные аккаунтов и не выдаёт права. Это будет подключено отдельно на серверной стороне.',
                    style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
).hasMatch(username);

bool isValidDiscYouEmail(String email) {
  final value = email.trim();
  final at = value.indexOf('@');
  if (at <= 0 || at != value.lastIndexOf('@') || value.contains(' ') || value.contains('\t')) {
    return false;
  }
  final local = value.substring(0, at);
  final domain = value.substring(at + 1);
  if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
    return false;
  }
  final labels = domain.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) {
    return false;
  }
  for (final label in labels) {
    if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(label) ||
        !RegExp(r'^[a-zA-Z0-9]').hasMatch(label) ||
        !RegExp(r'[a-zA-Z0-9]$').hasMatch(label)) {
      return false;
    }
  }
  return RegExp(r'^[a-zA-Z]{2,}$').hasMatch(labels.last);
}
bool isValidDiscYouPhone(String phone) =>
    RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone.trim());

bool isValidDiscYouMessage(String content) {
  final normalized = content.trim();
  return normalized.isNotEmpty && normalized.length <= 4000;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isAndroid) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      _firebaseReady = true;
    } catch (error) {
      debugPrint('Firebase initialization failed: $error');
    }
  }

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
        appBarTheme: const AppBarTheme(
          backgroundColor: discYouBackground,
          foregroundColor: Colors.white,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 72,
          backgroundColor: discYouSurface,
          indicatorColor: discYouPurple.withOpacity(0.24),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.selected) ? Colors.white : Colors.white54,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          )),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF251A38),
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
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
        if (session != null) {
          return IncomingCallWatcher(child: const CommunityScreen());
        }
        return const WelcomeScreen();
      },
    );
  }
}

class IncomingCallWatcher extends StatefulWidget {
  const IncomingCallWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<IncomingCallWatcher> createState() => _IncomingCallWatcherState();
}

class _IncomingCallWatcherState extends State<IncomingCallWatcher> with WidgetsBindingObserver {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  Timer? _ringTimer;
  Timer? _presenceTimer;
  String? _activeCallId;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _publishPresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    _listenForCalls();
    _listenForDirectMessages();
    _setupPushNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAndroidNotifications());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _publishPresence();
      _presenceTimer ??= Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  Future<void> _publishPresence() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('user_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (error) {
      debugPrint('Presence heartbeat failed: $error');
    }
  }

  Future<void> _setupPushNotifications() async {
    if (!_firebaseReady) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await messaging.getToken();
      if (token != null) await _savePushToken(token);
      _tokenRefreshSubscription = messaging.onTokenRefresh.listen(_savePushToken);
    } catch (error) {
      debugPrint('Firebase Messaging setup failed: $error');
    }
  }

  Future<void> _savePushToken(String token) async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('push_tokens').upsert({
        'token': token,
        'user_id': userId,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (error) {
      debugPrint('Push token registration failed: $error');
    }
  }

  RealtimeChannel? _directMessageChannel;

  void _listenForDirectMessages() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _directMessageChannel = db.channel('discyou-direct-messages-$userId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'direct_messages',
        callback: (payload) {
          final message = payload.newRecord;
          if (message['sender_id'] == userId) return;
          if (message['conversation_id'] == _activeDirectConversationId) return;
          final content = message['content'] as String? ?? 'Новое сообщение';
          SystemSound.play(SystemSoundType.click);
          _showAndroidNotification('messageNotification', {
            'body': content.startsWith('photo:') ? 'Вам отправили фотографию' : content.startsWith('voice:') ? 'Вам отправили голосовое сообщение' : content,
          });
        },
      )
      .subscribe();
  }

  void _listenForCalls() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _subscription = db.from('call_signals')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .order('created_at')
        .listen((calls) {
      if (!mounted || _dialogOpen) return;
      final incoming = calls.where((c) => c['status'] == 'ringing').toList();
      if (incoming.isEmpty) return;
      final call = incoming.last;
      final id = call['id'] as String;
      if (_activeCallId == id) return;
      _activeCallId = id;
      _showIncomingCall(call);
    }, onError: (Object error) {
      debugPrint('Incoming call stream error: $error');
    });
  }

  Future<void> _showIncomingCall(Map<String, dynamic> call) async {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    final db = Supabase.instance.client;
    final callerId = call['caller_id'] as String;
    var callerName = 'Пользователь DiscYou';
    try {
      final profile = await db.from('profiles')
          .select('display_name,username').eq('id', callerId).maybeSingle();
      if (profile != null) {
        callerName = (profile['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile['display_name'] as String
            : '@${profile['username']}';
      }
    } catch (_) {}

    _ringTimer?.cancel();
    SystemSound.play(SystemSoundType.alert);
    _showAndroidNotification('incomingCallNotification', {'body': callerName});
    _ringTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      SystemSound.play(SystemSoundType.alert);
    });
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(call['call_type'] == 'video' ? 'Входящий видеозвонок' : 'Входящий аудиозвонок'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.call_rounded, color: discYouPurple, size: 52),
            const SizedBox(height: 14),
            Text(callerName, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            const Text('Звонит вам…', style: TextStyle(color: Colors.white60)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'reject'),
            child: const Text('Отклонить', style: TextStyle(color: Colors.redAccent)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, 'accept'),
            icon: const Icon(Icons.call_rounded),
            label: const Text('Принять'),
          ),
        ],
      ),
    );
    _ringTimer?.cancel();
    _ringTimer = null;
    if (!mounted) return;
    try {
      if (action == 'accept') {
        await _acceptCall(call, callerName);
      } else {
        await db.from('call_signals').update({
          'status': 'declined',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', call['id']);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подключить звонок: $error')),
        );
      }
    } finally {
      _dialogOpen = false;
      _activeCallId = null;
    }
  }

  Future<void> _acceptCall(Map<String, dynamic> call, String callerName) async {
    final db = Supabase.instance.client;
    await db.from('call_signals').update({
      'status': 'accepted',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', call['id']);
    final response = await db.functions.invoke(
      'livekit-token', body: {'call_id': call['id']});
    if (response.status < 200 || response.status >= 300) {
      throw Exception('Сервер не выдал токен звонка.');
    }
    final data = response.data as Map<String, dynamic>;
    final room = Room();
    try {
      await room.connect(
        data['server_url'] as String,
        data['participant_token'] as String,
      );
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (call['call_type'] == 'video') {
        await room.localParticipant?.setCameraEnabled(true);
      }
      await _startCallForegroundService(callerName);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room,
          otherName: callerName,
          callId: call['id'] as String,
        ),
      ));
    } catch (_) {
      await room.disconnect();
      rethrow;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _ringTimer?.cancel();
    _subscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    if (_directMessageChannel != null) {
      Supabase.instance.client.removeChannel(_directMessageChannel!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Image.asset(
          'assets/discyou_icon.jpg',
          width: 78,
          height: 78,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.chat_bubble_rounded,
            size: 42,
            color: Colors.white,
          ),
        ),
      ),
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
  String _phoneE164 = '';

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
      _phoneE164.replaceAll(RegExp(r'[\s()-]'), '');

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
        if (!isValidDiscYouPhone(phone)) {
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
        if (isPhone && !isValidDiscYouPhone(identifier)) {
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
                      IntlPhoneField(
                        initialCountryCode: 'RU',
                        languageCode: 'ru',
                        disableLengthCheck: false,
                        invalidNumberMessage: 'Проверь номер телефона',
                        decoration: const InputDecoration(
                          hintText: 'Номер телефона',
                          prefixIcon: Icon(Icons.phone_outlined, color: Color(0xFFC7A6FF)),
                        ),
                        onChanged: (phone) {
                          _phoneE164 = phone.completeNumber;
                        },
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
      const _ExploreCommunitiesTab(),
      const _FriendsChatsTab(),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 14)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset('assets/discyou_icon.jpg', fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.forum_rounded, size: 20)),
            ),
          ),
          const SizedBox(width: 11),
          const Text('DiscYou'),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: discYouPurple.withOpacity(0.16), borderRadius: BorderRadius.circular(8)),
            child: const Text('BETA', style: TextStyle(color: Color(0xFFD8BFFF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
          ),
        ]),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person_rounded), label: 'Профиль'),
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
  String _displayName = 'Пользователь DiscYou';
  String _statusText = '';
  String? _avatarUrl;
  String? _bannerUrl;
  String _bio = '';
  String _pronouns = '';
  String _profilePrimaryColor = '#171126';
  String _profileColor = '#9B5CFF';
  Map<String, dynamic> _socialLinks = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username,display_name,status_text,avatar_url,bio,banner_url,profile_color,profile_primary_color,pronouns,social_links')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted || profile == null) return;
      setState(() {
        final username = profile['username'];
        final name = profile['display_name'];
        if (username is String && username.isNotEmpty) _username = '@' + username;
        if (name is String && name.isNotEmpty) _displayName = name;
        final status = profile['status_text'];
        if (status is String) _statusText = status;
        final avatar = profile['avatar_url'];
        if (avatar is String && avatar.isNotEmpty) _avatarUrl = avatar;
        else _avatarUrl = null;
        final banner = profile['banner_url'];
        _bannerUrl = banner is String && banner.isNotEmpty ? banner : null;
        _bio = profile['bio'] as String? ?? '';
        _pronouns = profile['pronouns'] as String? ?? '';
        _profilePrimaryColor = profile['profile_primary_color'] as String? ?? '#171126';
        _profileColor = profile['profile_color'] as String? ?? '#9B5CFF';
        final links = profile['social_links'];
        _socialLinks = links is Map ? Map<String, dynamic>.from(links) : {};
        if ((name is! String || name.isEmpty)
            && user.userMetadata?['display_name'] is String) {
          _displayName = user.userMetadata!['display_name'] as String;
        }
      });
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _changeAvatar() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Аватар должен быть меньше 5 МБ.')),
        );
        return;
      }
      final pickedName = picked.name.toLowerCase();
      final extension = pickedName.endsWith('.png') ? 'png'
        : pickedName.endsWith('.webp') ? 'webp' : 'jpg';
      final contentType = extension == 'png' ? 'image/png'
        : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles')
        .update({'avatar_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аватар обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить аватар: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeBanner() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 2400,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Баннер должен быть меньше 5 МБ.')),
        );
        return;
      }
      final name = picked.name.toLowerCase();
      final extension = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
      final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-banners').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-banners').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'banner_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _bannerUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Баннер профиля обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить баннер: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editProfileSettings() async {
    final displayNameController = TextEditingController(text: _displayName);
    final pronounsController = TextEditingController(text: _pronouns);
    final bioController = TextEditingController(text: _bio);
    final websiteController = TextEditingController(text: _socialLinks['website'] as String? ?? '');
    final instagramController = TextEditingController(text: _socialLinks['instagram'] as String? ?? '');
    final youtubeController = TextEditingController(text: _socialLinks['youtube'] as String? ?? '');
    final tiktokController = TextEditingController(text: _socialLinks['tiktok'] as String? ?? '');
    var selectedColor = _profileColor;
    var selectedPrimaryColor = _profilePrimaryColor;
    const colors = <String, Color>{
      '#9B5CFF': Color(0xFF9B5CFF),
      '#E45BFF': Color(0xFFE45BFF),
      '#3B82F6': Color(0xFF3B82F6),
      '#22C55E': Color(0xFF22C55E),
      '#F59E0B': Color(0xFFF59E0B),
      '#EC4899': Color(0xFFEC4899),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Настройки профиля'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: displayNameController,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Отображаемое имя'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pronounsController,
                    maxLength: 32,
                    decoration: const InputDecoration(labelText: 'Местоимения', hintText: 'Например: он/его'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Color(int.parse(selectedPrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Color(int.parse(selectedColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.85), width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: discYouSurface,
                            backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                            child: _avatarUrl == null ? const Icon(Icons.person, color: Colors.white70) : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: displayNameController,
                                builder: (context, value, _) => Text(
                                  value.text.trim().isEmpty ? _displayName : value.text,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(_username, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ],
                          )),
                          const Icon(Icons.visibility_outlined, color: Colors.white54, size: 18),
                        ]),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: bioController,
                          builder: (context, value, _) => Text(
                            value.text.trim().isEmpty ? 'Предпросмотр раздела «Обо мне»' : value.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: bioController,
                    maxLength: 190,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Обо мне', hintText: 'Расскажи о себе'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: websiteController, keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Сайт', hintText: 'https://example.com')),
                  const SizedBox(height: 10),
                  TextField(controller: instagramController,
                    decoration: const InputDecoration(labelText: 'Instagram', hintText: '@username или ссылка')),
                  const SizedBox(height: 10),
                  TextField(controller: youtubeController,
                    decoration: const InputDecoration(labelText: 'YouTube', hintText: 'Ссылка на канал')),
                  const SizedBox(height: 10),
                  TextField(controller: tiktokController,
                    decoration: const InputDecoration(labelText: 'TikTok', hintText: '@username или ссылка')),
                  const SizedBox(height: 16),
                  const Align(alignment: Alignment.centerLeft, child: Text('Основной цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedPrimaryColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedPrimaryColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedPrimaryColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Align(alignment: Alignment.centerLeft, child: Text('Акцентный цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
      youtubeController.dispose(); tiktokController.dispose();
      return;
    }
    final links = <String, String>{
      if (websiteController.text.trim().isNotEmpty) 'website': websiteController.text.trim(),
      if (instagramController.text.trim().isNotEmpty) 'instagram': instagramController.text.trim(),
      if (youtubeController.text.trim().isNotEmpty) 'youtube': youtubeController.text.trim(),
      if (tiktokController.text.trim().isNotEmpty) 'tiktok': tiktokController.text.trim(),
    };
    final displayName = displayNameController.text.trim();
    final pronouns = pronounsController.text.trim();
    final bio = bioController.text.trim();
    displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
    youtubeController.dispose(); tiktokController.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      if (displayName.length < 2 || displayName.length > 40) {
        throw Exception('Отображаемое имя должно содержать от 2 до 40 символов.');
      }
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'pronouns': pronouns,
        'bio': bio,
        'social_links': links,
        'profile_color': selectedColor,
        'profile_primary_color': selectedPrimaryColor,
      }).eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': displayName}),
      );
      if (!mounted) return;
      setState(() {
        _displayName = displayName;
        _pronouns = pronouns;
        _bio = bio;
        _socialLinks = links;
        _profileColor = selectedColor;
        _profilePrimaryColor = selectedPrimaryColor;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Настройки профиля сохранены.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить профиль: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: _displayName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить имя'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Отображаемое имя'),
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
    final name = controller.text.trim();
    controller.dispose();
    if (name.length < 2 || name.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя должно содержать от 2 до 40 символов.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'display_name': name})
          .eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      if (!mounted) return;
      setState(() => _displayName = name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя обновлено.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить имя: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editStatus() async {
    final controller = TextEditingController(text: _statusText);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Мой статус'),
        content: TextField(
          controller: controller, autofocus: true, maxLength: 80,
          decoration: const InputDecoration(hintText: 'Например: На связи 💜'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (confirmed != true || !mounted) { controller.dispose(); return; }
    final status = controller.text.trim();
    controller.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена.');
      await Supabase.instance.client.from('profiles').update({'status_text': status}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _statusText = status);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Статус обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить статус: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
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
        const SnackBar(content: Text('Username: 3–24 символа, только a-z, 0-9 и _.')),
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
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'username': username}),
      );
      if (!mounted) return;
      setState(() => _username = '@' + username);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final extraAchievementFlags = <bool>[
      _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
      _username.trim().isNotEmpty,
      _statusText.trim().isNotEmpty,
      _pronouns.trim().isNotEmpty,
      _profileColor != '#9B5CFF',
      _profilePrimaryColor != '#171126',
      _socialLinks.length >= 2,
      (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
      _bio.trim().length >= 50,
      _bio.trim().length >= 120,
      _bio.trim().isNotEmpty && _bio.trim().length <= 80,
      _avatarUrl != null && _bannerUrl != null,
      _avatarUrl != null && _bio.trim().isNotEmpty,
      _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
      _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
      _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
      _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
    ];
    final earnedAchievementCount =
        1 + (_avatarUrl != null ? 1 : 0) + (_bio.trim().isNotEmpty ? 1 : 0) +
        (_bannerUrl != null ? 1 : 0) + (_socialLinks.isNotEmpty ? 1 : 0) +
        extraAchievementFlags.where((earned) => earned).length;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _saving ? null : _changeBanner,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 118,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color(int.parse(_profilePrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Color(int.parse(_profileColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.65),
                    width: 2,
                  ),
                  image: _bannerUrl == null ? null : DecorationImage(
                    image: NetworkImage(_bannerUrl!), fit: BoxFit.cover,
                  ),
                ),
                child: _bannerUrl == null
                    ? const Center(child: Text('Добавить баннер профиля', style: TextStyle(color: Colors.white70)))
                    : Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                            child: const Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(Icons.edit, size: 18, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: const Color(0xFF39205F),
                  backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                  child: _avatarUrl == null
                    ? const Icon(Icons.person, size: 46, color: Color(0xFFD8BFFF))
                    : null,
                ),
                Material(
                  color: discYouPurple,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Изменить аватар',
                    onPressed: _saving ? null : _changeAvatar,
                    icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_displayName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16)),
            if (_pronouns.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_pronouns, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
            if (_bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_bio, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
            ],
            if (_socialLinks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: _socialLinks.keys.map((key) => Chip(
                  avatar: const Icon(Icons.link, size: 15),
                  label: Text(key),
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const SizedBox(height: 18),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: discYouSurface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                  builder: (sheetContext) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC857)),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Достижения', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
                            Text('$earnedAchievementCount/25', style: const TextStyle(color: Colors.white70)),
                            IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                          ]),
                          const Text('Листай влево, чтобы увидеть остальные достижения', style: TextStyle(color: Colors.white60)),
                          const SizedBox(height: 12),
                          _AchievementGallery(
                            children: <Widget>[
                _ProfileAchievement(
                  icon: Icons.rocket_launch_rounded,
                  title: 'Первый шаг',
                  description: 'Создан аккаунт DiscYou',
                  earned: true,
                  color: const Color(0xFFFFC857),
                ),
                _ProfileAchievement(
                  icon: Icons.account_circle_rounded,
                  title: 'Лицо профиля',
                  description: 'Добавлен аватар',
                  earned: _avatarUrl != null,
                  color: const Color(0xFF9B5CFF),
                ),
                _ProfileAchievement(
                  icon: Icons.edit_note_rounded,
                  title: 'Открытая книга',
                  description: 'Заполнено «Обо мне»',
                  earned: _bio.trim().isNotEmpty,
                  color: const Color(0xFF3B82F6),
                ),
                _ProfileAchievement(
                  icon: Icons.wallpaper_rounded,
                  title: 'Своя атмосфера',
                  description: 'Установлен баннер',
                  earned: _bannerUrl != null,
                  color: const Color(0xFFE45BFF),
                ),
                _ProfileAchievement(
                  icon: Icons.public_rounded,
                  title: 'На связи',
                  description: 'Добавлена соцсеть или сайт',
                  earned: _socialLinks.isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.badge_rounded,
                  title: 'Имя выбрано',
                  description: 'Установлено отображаемое имя',
                  earned: _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.alternate_email_rounded,
                  title: 'Свой адрес',
                  description: 'Указан username',
                  earned: _username.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.mood_rounded,
                  title: 'На виду',
                  description: 'Установлен статус',
                  earned: _statusText.trim().isNotEmpty,
                  color: const Color(0xFFF59E0B),
                ),
                _ProfileAchievement(
                  icon: Icons.person_pin_rounded,
                  title: 'Самоопределение',
                  description: 'Добавлены местоимения',
                  earned: _pronouns.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.palette_rounded,
                  title: 'Новый оттенок',
                  description: 'Изменён цвет акцента',
                  earned: _profileColor != '#9B5CFF',
                  color: const Color(0xFFEC4899),
                ),
                _ProfileAchievement(
                  icon: Icons.dark_mode_rounded,
                  title: 'Своя глубина',
                  description: 'Изменён основной цвет',
                  earned: _profilePrimaryColor != '#171126',
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.link_rounded,
                  title: 'Связи крепнут',
                  description: 'Добавлены две ссылки',
                  earned: _socialLinks.length >= 2,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.language_rounded,
                  title: 'Свой сайт',
                  description: 'Добавлен сайт',
                  earned: (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.camera_alt_rounded,
                  title: 'Instagram',
                  description: 'Добавлен Instagram',
                  earned: (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.smart_display_rounded,
                  title: 'В эфире',
                  description: 'Добавлен YouTube',
                  earned: (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFEF4444),
                ),
                _ProfileAchievement(
                  icon: Icons.music_note_rounded,
                  title: 'В тренде',
                  description: 'Добавлен TikTok',
                  earned: (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF67E8F9),
                ),
                _ProfileAchievement(
                  icon: Icons.article_rounded,
                  title: 'Есть что сказать',
                  description: 'Описание от 50 символов',
                  earned: _bio.trim().length >= 50,
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.menu_book_rounded,
                  title: 'Открытая история',
                  description: 'Описание от 120 символов',
                  earned: _bio.trim().length >= 120,
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.short_text_rounded,
                  title: 'Краткость',
                  description: 'Короткое описание профиля',
                  earned: _bio.trim().isNotEmpty && _bio.trim().length <= 80,
                  color: const Color(0xFFFBBF24),
                ),
                _ProfileAchievement(
                  icon: Icons.photo_library_rounded,
                  title: 'Полный образ',
                  description: 'Есть аватар и баннер',
                  earned: _avatarUrl != null && _bannerUrl != null,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.face_retouching_natural_rounded,
                  title: 'Знакомство',
                  description: 'Аватар и описание заполнены',
                  earned: _avatarUrl != null && _bio.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.contact_page_rounded,
                  title: 'Визитка',
                  description: 'Имя, описание и ссылка заполнены',
                  earned: _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.brush_rounded,
                  title: 'Дизайнер',
                  description: 'Изменены оба цвета профиля',
                  earned: _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
                  color: const Color(0xFFF472B6),
                ),
                _ProfileAchievement(
                  icon: Icons.verified_user_rounded,
                  title: 'Всё о себе',
                  description: 'Заполнены статус и местоимения',
                  earned: _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Профиль мечты',
                  description: 'Заполнены все основные поля',
                  earned: _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFFFFC857),
                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: discYouPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166)),
                label: Text('Достижения  •  $earnedAchievementCount/25', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: discYouPurple.withOpacity(0.28)),
              ),
              child: Row(children: [
                const Icon(Icons.brightness_1_rounded, size: 9, color: discYouPink),
                const SizedBox(width: 9),
                Expanded(child: Text(_statusText.isEmpty ? 'Добавь свой статус' : _statusText,
                  style: TextStyle(color: _statusText.isEmpty ? Colors.white54 : Colors.white))),
                IconButton(
                  tooltip: 'Изменить статус',
                  onPressed: _saving ? null : _editStatus,
                  icon: const Icon(Icons.edit_rounded, color: discYouPurple, size: 19),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            _ProfileActionButton(
              onPressed: _saving ? null : _editProfileSettings,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Настроить профиль'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editDisplayName,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Изменить имя'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editUsername,
              icon: const Icon(Icons.alternate_email),
              label: const Text('Изменить username'),
            ),
            if (_username == '@discyou_official')
              _ProfileActionButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HostPanelPreview()),
                ),
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Панель HOST'),
              ),
            const SizedBox(height: 8),
            _ProfileActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Документы DiscYou'),
            ),
            const SizedBox(height: 8),
            _ProfileActionButton(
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


class _ProfileActionButton extends StatelessWidget {
  const _ProfileActionButton({required this.onPressed, required this.icon, required this.label});
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: icon,
          label: label,
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFD8BFFF),
            backgroundColor: const Color(0xFF211832),
            side: const BorderSide(color: Color(0xFF7044A9)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
      ),
    );
  }
}


// A visible scrollbar makes the horizontal collection discoverable.
class _AchievementGallery extends StatefulWidget {
  const _AchievementGallery({required this.children});
  final List<Widget> children;

  @override
  State<_AchievementGallery> createState() => _AchievementGalleryState();
}

class _AchievementGalleryState extends State<_AchievementGallery> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 204,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12, right: 4),
          itemCount: widget.children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, index) => widget.children[index],
        ),
      ),
    );
  }
}

class _ProfileAchievement extends StatelessWidget {
  const _ProfileAchievement({
    required this.icon,
    required this.title,
    required this.description,
    required this.earned,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool earned;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: earned ? color.withOpacity(0.13) : discYouSurface.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: earned ? color.withOpacity(0.75) : Colors.white12,
          width: earned ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 25, color: earned ? color : Colors.white30),
              const Spacer(),
              Icon(
                earned ? Icons.check_circle_rounded : Icons.lock_rounded,
                size: 16,
                color: earned ? color : Colors.white30,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(title, style: TextStyle(
            fontWeight: FontWeight.w800,
            color: earned ? Colors.white : Colors.white54,
          )),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(
            fontSize: 11,
            color: Colors.white54,
            height: 1.25,
          )),
          const SizedBox(height: 6),
          Text(
            earned ? 'Получено' : 'Не получено',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: earned ? color : Colors.white30,
            ),
          ),
        ],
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
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF51277D), Color(0xFF28183F), Color(0xFF171126)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                stops: [0, 0.58, 1],
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.42)),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.13), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFE7CFFF), size: 16),
                  SizedBox(width: 7),
                  Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(color: Color(0xFFE7CFFF), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
                ]),
                SizedBox(height: 14),
                Text('Найди своих.', style: TextStyle(fontSize: 30, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
                SizedBox(height: 10),
                Text('Создавай сообщества, общайся и делись тем, что важно.', style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 14)),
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
  late Future<List<Map<String, dynamic>>> _members;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
    _members = _loadMembers();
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

  Future<List<Map<String, dynamic>>> _loadMembers() async {
    final supabase = Supabase.instance.client;
    final memberships = await supabase.from('community_members')
      .select('user_id,role,joined_at')
      .eq('community_id', widget.communityId)
      .order('joined_at');
    final rows = memberships.map<Map<String, dynamic>>((row) => row).toList();
    if (rows.isEmpty) return rows;
    final userIds = rows.map((row) => row['user_id'] as String).toList();
    final profiles = await supabase.from('profiles')
      .select('id,username,display_name,avatar_url,status_text')
      .inFilter('id', userIds);
    final byId = <String, Map<String, dynamic>>{
      for (final profile in profiles) profile['id'] as String: profile,
    };
    return rows.map((row) => {
      ...row,
      'profile': byId[row['user_id']] ?? <String, dynamic>{},
    }).toList();
  }

  Future<void> _createInvite() async {
    try {
      final token = await Supabase.instance.client.rpc(
        'create_community_invite',
        params: {'p_community_id': widget.communityId},
      );
      if (!mounted) return;
      final code = token.toString();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Приглашение в сообщество'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Передай этот код другу. Он сможет вступить в сообщество. Код действует 7 дней.'),
              const SizedBox(height: 14),
              SelectableText(
                code,
                style: const TextStyle(color: Color(0xFFD8BFFF), fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Код приглашения скопирован.')),
                );
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Копировать'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось создать приглашение: $error')),
      );
    }
  }

  Future<void> _removeMember(String userId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить участника?'),
        content: Text('Пользователь «$displayName» будет удалён из сообщества.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await Supabase.instance.client.rpc(
        'remove_community_member',
        params: {
          'p_community_id': widget.communityId,
          'p_target_user_id': userId,
        },
      );
      if (!mounted) return;
      setState(() => _members = _loadMembers());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник удалён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить участника: $error')),
      );
    }
  }

  Future<void> _showAddMemberDialog() async {
    final usernameController = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Добавить участника'),
        content: TextField(
          controller: usernameController,
          autofocus: true,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(
            labelText: '@username',
            hintText: 'Например, alex_123',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext, usernameController.text.trim().replaceFirst('@', ''),
            ),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    usernameController.dispose();
    if (username == null || !mounted) return;
    if (!isValidDiscYouUsername(username.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь @username: 3–24 символа, латиница, цифры или _')),
      );
      return;
    }
    try {
      final result = await Supabase.instance.client.rpc(
        'add_community_member_by_username',
        params: {
          'p_community_id': widget.communityId,
          'p_username': username.toLowerCase(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник добавлен.')),
      );
      setState(() {
        _channels = _loadChannels();
        _members = _loadMembers();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить участника: $error')),
      );
    }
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
            tooltip: 'Создать приглашение',
            onPressed: _createInvite,
            icon: const Icon(Icons.link_rounded),
          ),
          IconButton(
            tooltip: 'Добавить участника',
            onPressed: _showAddMemberDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 42, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text('Не удалось загрузить каналы'),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _channels = _loadChannels();
                        _members = _loadMembers();
                      }),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          final channels = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _channels = _loadChannels();
                _members = _loadMembers();
              });
              await Future.wait([_channels, _members]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF482477), Color(0xFF211536), Color(0xFF171320)],
                    ),
                    border: Border.all(color: discYouPurple.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(Icons.groups_rounded, size: 32, color: Color(0xFFE6D5FF)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.communityName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            const Text('Пространство для общения и общих интересов',
                              style: TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(Icons.forum_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('КАНАЛЫ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    Text('${channels.length}',
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Создать канал',
                      onPressed: _creating ? null : _showCreateChannelDialog,
                      icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (channels.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    decoration: BoxDecoration(
                      color: discYouSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.tag_rounded, size: 36, color: Color(0xFFC7A6FF)),
                        const SizedBox(height: 10),
                        const Text('Пока нет каналов',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 5),
                        const Text('Создай первый канал, чтобы участники могли начать общаться.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12)),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _creating ? null : _showCreateChannelDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Создать канал'),
                        ),
                      ],
                    ),
                  )
                else
                  ...channels.map((channel) {
                    final name = channel['name'] as String? ?? 'Канал';
                    final description = (channel['description'] as String?) ?? '';
                    return Card(
                      color: discYouSurface,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF39205F),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF)),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          description.isEmpty ? 'Общий текстовый канал' : description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChannelChatScreen(
                            channelId: channel['id'] as String,
                            channelName: name,
                          ),
                        )),
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(Icons.people_alt_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('УЧАСТНИКИ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Добавить участника',
                      onPressed: _showAddMemberDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _members,
                  builder: (context, memberSnapshot) {
                    if (memberSnapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (memberSnapshot.hasError) {
                      return Card(
                        color: discYouSurface,
                        child: ListTile(
                          leading: const Icon(Icons.people_outline),
                          title: const Text('Не удалось загрузить участников'),
                          trailing: IconButton(
                            tooltip: 'Повторить',
                            onPressed: () => setState(() => _members = _loadMembers()),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ),
                      );
                    }
                    final members = memberSnapshot.data ?? [];
                    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                    final currentMember = members.where((m) => m['user_id'] == currentUserId).toList();
                    final myRole = currentMember.isEmpty ? null : currentMember.first['role'] as String?;
                    return Container(
                      decoration: BoxDecoration(
                        color: discYouSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        shape: const RoundedRectangleBorder(),
                        collapsedShape: const RoundedRectangleBorder(),
                        leading: const Icon(Icons.people_alt_rounded, color: Color(0xFFD8BFFF)),
                        title: Text('Все участники · ${members.length}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Состав сообщества',
                          style: TextStyle(color: Colors.white54, fontSize: 11)),
                        children: members.map((member) {
                          final profile = member['profile'] as Map<String, dynamic>;
                          final username = profile['username'] as String?;
                          final displayName = profile['display_name'] as String?;
                          final title = (displayName != null && displayName.isNotEmpty)
                            ? displayName : (username != null ? '@$username' : 'Пользователь');
                          final role = member['role'] as String? ?? 'member';
                          final roleLabel = role == 'owner' ? 'Владелец'
                            : role == 'moderator' ? 'Модератор' : 'Участник';
                          final avatarUrl = profile['avatar_url'] as String?;
                          final canRemove = currentUserId != null
                            && member['user_id'] != currentUserId
                            && role != 'owner'
                            && (myRole == 'owner' || (myRole == 'moderator' && role == 'member'));
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                                ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl == null || avatarUrl.isEmpty
                                ? const Icon(Icons.person_outline, size: 18) : null,
                            ),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(username == null ? roleLabel : '@$username · $roleLabel',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                            trailing: canRemove ? IconButton(
                              tooltip: 'Удалить участника',
                              onPressed: () => _removeMember(member['user_id'] as String, title),
                              icon: const Icon(Icons.person_remove_alt_1_rounded, color: Colors.redAccent, size: 20),
                            ) : null,
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ],
            ),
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
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF39205F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF), size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.channelName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const Text('Текстовый канал',
                    style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.normal)),
                ],
              ),
            ),
          ],
        ),
      ),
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
                final messages = [...snapshot.data!]..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                    final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () async {
                          await Clipboard.setData(ClipboardData(text: message['content'] as String));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Сообщение скопировано')),
                            );
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine ? const Color(0xFF39205F) : discYouSurface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(message['content'] as String),
                              const SizedBox(height: 4),
                              Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        hintText: 'Написать в #${widget.channelName}',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF171320),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: discYouPurple,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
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

class _FriendsChatsTab extends StatefulWidget {
  const _FriendsChatsTab();

  @override
  State<_FriendsChatsTab> createState() => _FriendsChatsTabState();
}

class _FriendsChatsTabState extends State<_FriendsChatsTab> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _chats = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _loadAll() async {
    final userId = _userId;
    if (userId == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final friendshipRows = await db.from('friendships')
          .select('user_low,user_high')
          .or('user_low.eq.' + userId + ',user_high.eq.' + userId);
      final friendIds = <String>[];
      for (final row in friendshipRows) {
        final id = row['user_low'] == userId ? row['user_high'] as String : row['user_low'] as String;
        friendIds.add(id);
      }

      List<Map<String, dynamic>> friends = [];
      if (friendIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', friendIds);
        friends = rows.map<Map<String, dynamic>>((row) => row).toList();
      }

      final incomingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('receiver_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);
      final outgoingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('sender_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);

      final chatRows = await db.from('direct_conversations')
          .select('id,user_one,user_two,created_at')
          .or('user_one.eq.' + userId + ',user_two.eq.' + userId)
          .order('created_at', ascending: false);
      final hiddenRows = await db.from('direct_conversation_user_state')
          .select('conversation_id').eq('user_id', userId);
      final hiddenConversationIds = hiddenRows
          .map<String>((row) => row['conversation_id'] as String).toSet();
      final visibleChatRows = chatRows
          .where((row) => !hiddenConversationIds.contains(row['id'] as String))
          .toList();
      final otherIds = <String>[];
      for (final row in visibleChatRows) {
        otherIds.add(row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String);
      }
      final uniqueOtherIds = otherIds.toSet().toList();
      List<Map<String, dynamic>> otherProfiles = [];
      if (uniqueOtherIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', uniqueOtherIds);
        otherProfiles = rows.map<Map<String, dynamic>>((row) => row).toList();
      }
      final profileMap = {for (final p in otherProfiles) p['id'] as String: p};
      final chats = <Map<String, dynamic>>[];
      for (final row in visibleChatRows) {
        final otherId = row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String;
        chats.add({...row, 'other_profile': profileMap[otherId] ?? {'id': otherId, 'username': 'пользователь'}});
      }

      final requestIds = <String>{
        for (final row in incomingRows) row['sender_id'] as String,
        for (final row in outgoingRows) row['receiver_id'] as String,
      }.toList();
      final requestProfiles = <String, Map<String, dynamic>>{};
      if (requestIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', requestIds);
        for (final row in rows) {
          requestProfiles[row['id'] as String] = row;
        }
      }
      final incoming = incomingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['sender_id']] ?? {'username': 'пользователь'},
      }).toList();
      final outgoing = outgoingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['receiver_id']] ?? {'username': 'пользователь'},
      }).toList();

      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _chats = chats;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить друзей и чаты: $error')),
      );
    }
  }

  Future<void> _searchUsers() async {
    final query = _searchController.text.trim().replaceFirst('@', '').toLowerCase();
    if (!isValidDiscYouUsername(query)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Введи от 3 до 24 символов: латинские буквы, цифры или _.'),
        ),
      );
      return;
    }
    setState(() {
      _searching = true;
    });
    try {
      final rows = await Supabase.instance.client.from('profiles')
          .select('id,username,display_name')
          .ilike('username', '%' + query + '%')
          .neq('id', _userId ?? '')
          .limit(25);
      if (!mounted) return;
      setState(() => _searchResults = rows.map<Map<String, dynamic>>((row) => row).toList());
      if (_searchResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Пользователи не найдены.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка поиска: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendFriendRequest(String receiverId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await Supabase.instance.client.from('friend_requests').insert({
        'sender_id': userId,
        'receiver_id': receiverId,
        'status': 'pending',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заявка в друзья отправлена.')),
      );
      await _loadAll();
      await _searchUsers();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().toLowerCase().contains('duplicate')
          ? 'Заявка этому пользователю уже отправлена.'
          : 'Не удалось отправить заявку. Возможно, вы уже друзья.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _respondToRequest(String requestId, bool accept) async {
    try {
      await Supabase.instance.client.from('friend_requests')
          .update({'status': accept ? 'accepted' : 'declined'})
          .eq('id', requestId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept ? 'Заявка принята. Вы теперь друзья!' : 'Заявка отклонена.')),
      );
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось обработать заявку: $error')),
        );
      }
    }
  }

  Future<void> _openChat(Map<String, dynamic> person) async {
    final userId = _userId;
    final friendId = person['id'] as String?;
    if (userId == null || friendId == null) return;
    final ids = [userId, friendId]..sort();
    try {
      final db = Supabase.instance.client;
      var conversation = await db.from('direct_conversations')
          .select('id,user_one,user_two')
          .eq('user_one', ids[0]).eq('user_two', ids[1]).maybeSingle();
      if (conversation == null) {
        try {
          conversation = await db.from('direct_conversations')
              .insert({
                'user_one': ids[0],
                'user_two': ids[1],
                'created_by': userId,
              })
              .select('id,user_one,user_two')
              .single();
        } catch (_) {
          conversation = await db.from('direct_conversations')
              .select('id,user_one,user_two')
              .eq('user_one', ids[0]).eq('user_two', ids[1]).single();
        }
      }
      await db.from('direct_conversation_user_state')
          .delete()
          .eq('conversation_id', conversation!['id'] as String)
          .eq('user_id', userId);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          conversationId: conversation!['id'] as String,
          otherName: (person['display_name'] as String?)?.isNotEmpty == true
              ? person['display_name'] as String
              : '@' + ((person['username'] as String?) ?? 'user'),
        ),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть чат: $error')),
        );
      }
    }
  }

  Future<void> _confirmDeleteChat(Map<String, dynamic> chat) async {
    var deleteForAll = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Удалить чат?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Переписка будет удалена из списка чатов.'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteForAll,
                activeColor: discYouPurple,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Удалить у всех?'),
                subtitle: const Text('Сообщения исчезнут у обоих собеседников.'),
                onChanged: (value) => setDialogState(() => deleteForAll = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    final conversationId = chat['id'] as String;
    try {
      if (deleteForAll) {
        await db.from('direct_conversations').delete().eq('id', conversationId);
      } else {
        await db.from('direct_conversation_user_state').upsert({
          'conversation_id': conversationId,
          'user_id': userId,
          'hidden_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'conversation_id,user_id');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(deleteForAll ? 'Чат удалён у обоих собеседников.' : 'Чат удалён только у тебя.'),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить чат: $error')),
      );
    }
  }

  Widget _personTile(Map<String, dynamic> person, {Widget? trailing, VoidCallback? onTap, bool showPresence = false}) {
    final name = (person['display_name'] as String?)?.trim();
    final username = person['username'] as String? ?? 'user';
    final userId = person['id'] as String?;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF39205F),
        child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
      ),
      title: Text(name?.isNotEmpty == true ? name! : '@' + username),
      subtitle: showPresence && userId != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
                _PresenceStatus(userId: userId),
              ],
            )
          : Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                const Text('ЛИЧНОЕ ОБЩЕНИЕ',
                  style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Найти по @username',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _searchUsers(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _searching ? null : _searchUsers,
                    icon: _searching
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.search),
                  ),
                ]),
                if (_searchResults.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('РЕЗУЛЬТАТЫ ПОИСКА', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._searchResults.map((person) {
                    final personId = person['id'] as String;
                    final alreadyFriend = _friends.any((friend) => friend['id'] == personId);
                    final outgoingPending = _outgoing.any((request) => request['receiver_id'] == personId);
                    final incomingRequest = _incoming.cast<Map<String, dynamic>?>().firstWhere(
                      (request) => request?['sender_id'] == personId,
                      orElse: () => null,
                    );
                    return _personTile(
                      person,
                      onTap: alreadyFriend ? () => _openChat(person) : null,
                      trailing: alreadyFriend
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : incomingRequest != null
                              ? TextButton(
                                  onPressed: () => _respondToRequest(incomingRequest['id'] as String, true),
                                  child: const Text('Принять'),
                                )
                              : outgoingPending
                                  ? const Text('Отправлено', style: TextStyle(color: Colors.white54))
                                  : IconButton(
                                      tooltip: 'Добавить в друзья',
                                      onPressed: () => _sendFriendRequest(personId),
                                      icon: const Icon(Icons.person_add_alt_1, color: discYouPurple),
                                    ),
                    );
                  }),
                ],
                if (_incoming.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Text('ЗАЯВКИ В ДРУЗЬЯ', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._incoming.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Принять',
                        onPressed: () => _respondToRequest(request['id'] as String, true),
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                      ),
                      IconButton(
                        tooltip: 'Отклонить',
                        onPressed: () => _respondToRequest(request['id'] as String, false),
                        icon: const Icon(Icons.close, color: Colors.redAccent),
                      ),
                    ]),
                  )),
                ],
                if (_outgoing.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('ОТПРАВЛЕННЫЕ ЗАЯВКИ', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                  ..._outgoing.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: const Text('Ожидание', style: TextStyle(color: Colors.white54)),
                  )),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  const Expanded(child: Text('ДРУЗЬЯ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  Text(_friends.length.toString(), style: const TextStyle(color: Colors.white54)),
                ]),
                if (_friends.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Пока нет друзей. Найди человека по @username и отправь заявку.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._friends.map((person) => _personTile(
                    person,
                    showPresence: true,
                    trailing: const Icon(Icons.chat_bubble_outline, color: discYouPurple),
                    onTap: () => _openChat(person),
                  )),
                const SizedBox(height: 22),
                const Text('ЛИЧНЫЕ ЧАТЫ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (_chats.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Здесь появятся переписки с друзьями.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._chats.map((chat) {
                    final person = chat['other_profile'] as Map<String, dynamic>;
                    return _personTile(
                      person,
                      showPresence: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Удалить чат',
                          onPressed: () => _confirmDeleteChat(chat),
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                      onTap: () => _openChat(person),
                    );
                  }),
              ],
            ),
    );
  }
}

bool isDiscYouUserOnline(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return false;
  final age = (now ?? DateTime.now().toUtc()).difference(lastSeen.toUtc());
  return age >= Duration.zero && age < const Duration(minutes: 2);
}

class _PresenceStatus extends StatefulWidget {
  const _PresenceStatus({required this.userId});

  final String userId;

  @override
  State<_PresenceStatus> createState() => _PresenceStatusState();
}

class _PresenceStatusState extends State<_PresenceStatus> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // Refresh locally so a friend switches to offline after the 2-minute
    // heartbeat timeout even when no further Realtime row update arrives.
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client
          .from('user_presence')
          .stream(primaryKey: ['user_id'])
          .eq('user_id', widget.userId),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        final raw = rows.isEmpty ? null : rows.first['last_seen_at'] as String?;
        final lastSeen = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
        final online = isDiscYouUserOnline(lastSeen);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: online ? const Color(0xFF35D07F) : Colors.white38,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              online ? 'В сети' : 'Не в сети',
              style: TextStyle(
                fontSize: 11,
                color: online ? const Color(0xFF35D07F) : Colors.white54,
              ),
            ),
          ],
        );
      },
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.conversationId,
    required this.otherName,
  });

  final String conversationId;
  final String otherName;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _calling = false;
  bool _sendingImage = false;
  bool _recordingVoice = false;
  bool _sendingVoice = false;
  String? _voiceRecordingPath;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  bool _initialMessageSnapshotLoaded = false;
  String? _lastObservedMessageId;
  final ImagePicker _imagePicker = ImagePicker();
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  final Set<String> _locallyDeletedMessageIds = <String>{};

  @override
  void initState() {
    super.initState();
    _activeDirectConversationId = widget.conversationId;
    _messageStream = Supabase.instance.client.from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: false);
  }

  @override
  void dispose() {
    if (_activeDirectConversationId == widget.conversationId) {
      _activeDirectConversationId = null;
    }
    _messageController.dispose();
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  Future<void> _startAudioCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations').select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id ? conversation['user_two'] as String : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' + DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({'conversation_id': widget.conversationId, 'caller_id': user.id, 'callee_id': calleeId, 'room_name': roomName, 'status': 'ringing'}).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke('livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) throw Exception('Не удалось получить токен звонка.');
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DiscYouCallScreen(room: room!, otherName: widget.otherName, callId: call['id'] as String)));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось начать звонок: $error')));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }


  Future<void> _startVideoCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations')
          .select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id
          ? conversation['user_two'] as String
          : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' +
          DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({
        'conversation_id': widget.conversationId,
        'caller_id': user.id,
        'callee_id': calleeId,
        'room_name': roomName,
        'call_type': 'video',
        'status': 'ringing',
      }).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke(
          'livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить токен видеозвонка.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String,
          data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room!, otherName: widget.otherName,
          callId: call['id'] as String,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать видеозвонок: $error')),
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _sendImage() async {
    if (_sendingImage || _sending) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2000,
      );
      if (picked == null || !mounted) return;
      final extension = picked.name.split('.').last.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'gif': 'image/gif',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются JPG, PNG, WEBP и GIF.')),
        );
        return;
      }
      final file = File(picked.path);
      if (await file.length() > 10 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Фото должно быть меньше 10 МБ.')),
        );
        return;
      }
      setState(() => _sendingImage = true);
      final path = '${widget.conversationId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await Supabase.instance.client.storage
          .from('direct-chat-images')
          .upload(path, file, fileOptions: FileOptions(contentType: mimeType));
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'photo:$path',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить фото: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }


  Future<void> _toggleVoiceRecording() async {
    if (_sendingVoice || _sending || _sendingImage) return;
    if (!_recordingVoice) {
      try {
        if (!await _voiceRecorder.hasPermission()) {
          throw Exception('Разреши DiscYou доступ к микрофону в настройках телефона.');
        }
        final path = '${Directory.systemTemp.path}/discyou_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
        await _voiceRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 24000),
          path: path,
        );
        if (!mounted) {
          await _voiceRecorder.cancel();
          return;
        }
        setState(() {
          _voiceRecordingPath = path;
          _recordingVoice = true;
        });
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось начать запись: $error')),
        );
      }
      return;
    }

    final localPath = _voiceRecordingPath;
    if (localPath == null) return;
    setState(() {
      _recordingVoice = false;
      _sendingVoice = true;
    });
    try {
      final stoppedPath = await _voiceRecorder.stop();
      final file = File(stoppedPath ?? localPath);
      if (!await file.exists()) throw Exception('Файл записи не найден.');
      final length = await file.length();
      if (length == 0) throw Exception('Запись получилась пустой.');
      if (length > 15 * 1024 * 1024) throw Exception('Голосовое сообщение больше 15 МБ.');
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Нужно войти в аккаунт.');
      final storagePath = '${widget.conversationId}/${user.id}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await Supabase.instance.client.storage.from('direct-chat-images').upload(
        storagePath,
        file,
        fileOptions: const FileOptions(contentType: 'audio/mp4', cacheControl: '3600'),
      );
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'voice:$storagePath',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить голосовое сообщение: $error')),
      );
    } finally {
      try {
        final file = File(localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (mounted) setState(() {
        _sendingVoice = false;
        _voiceRecordingPath = null;
      });
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (_sending || !isValidDiscYouMessage(content)) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': content,
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      _messageController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить сообщение: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _togglePinnedMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    final pinned = message['pinned_at'] != null;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      await Supabase.instance.client.from('direct_messages').update({
        'pinned_at': pinned ? null : DateTime.now().toUtc().toIso8601String(),
        'pinned_by': pinned ? null : userId,
      }).eq('id', id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить закрепление: $error')),
      );
    }
  }

  Future<void> _deleteDirectMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    try {
      await Supabase.instance.client.from('direct_messages')
          .delete().eq('id', id);
      if (mounted) {
        setState(() => _locallyDeletedMessageIds.add(id));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить сообщение: $error')),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.22), blurRadius: 12)],
            ),
            child: Center(child: Text(
              widget.otherName.trim().isEmpty ? '?' : widget.otherName.trim().characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
            )),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.otherName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const Text('Личный чат', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ],
          )),
        ]),
        actions: [
          IconButton(tooltip: 'Видеозвонок', onPressed: _calling ? null : _startVideoCall, icon: const Icon(Icons.videocam_rounded)),
          IconButton(tooltip: 'Аудиозвонок', onPressed: _calling ? null : _startAudioCall, icon: _calling ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.call_rounded)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _messageStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Ошибка загрузки сообщений: ' + snapshot.error.toString()));
              }
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final messages = [...snapshot.data!]
                ..removeWhere((message) => _locallyDeletedMessageIds.contains(message['id'] as String))
                ..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
              Map<String, dynamic>? pinnedMessage;
              for (final item in messages) {
                if (item['pinned_at'] != null) {
                  pinnedMessage = item;
                  break;
                }
              }
              if (messages.isNotEmpty) {
                final latest = messages.first;
                final latestId = latest['id'] as String?;
                final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                if (!_initialMessageSnapshotLoaded) {
                  _initialMessageSnapshotLoaded = true;
                  _lastObservedMessageId = latestId;
                } else if (latestId != null &&
                    latestId != _lastObservedMessageId &&
                    latest['sender_id'] != currentUserId) {
                  _lastObservedMessageId = latestId;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) SystemSound.play(SystemSoundType.click);
                  });
                }
              }
              if (messages.isEmpty) {
                return const Center(child: Text('Начни переписку с первым сообщением.'));
              }
              return Column(children: [
                if (pinnedMessage != null)
                  Material(
                    color: discYouSurface,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.white12)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.push_pin_rounded, color: Colors.amber, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('ЗАКРЕПЛЁННОЕ СООБЩЕНИЕ',
                              style: TextStyle(fontSize: 9, color: Colors.amber, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                            const SizedBox(height: 2),
                            Text((pinnedMessage['content'] as String).startsWith('photo:')
                                ? 'Фотография'
                                : (pinnedMessage['content'] as String).startsWith('voice:')
                                    ? 'Голосовое сообщение'
                                    : pinnedMessage['content'] as String,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Colors.white)),
                          ],
                        )),
                      ]),
                    ),
                  ),
                Expanded(child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final mine = message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
                  final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                  final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () async {
                        final content = message['content'] as String;
                        final pinned = message['pinned_at'] != null;
                        final action = await showModalBottomSheet<String>(
                          context: context,
                          backgroundColor: discYouSurface,
                          builder: (sheetContext) => SafeArea(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              ListTile(
                                leading: const Icon(Icons.push_pin_rounded, color: discYouPurple),
                                title: Text(pinned ? 'Открепить сообщение' : 'Закрепить сообщение'),
                                onTap: () => Navigator.pop(sheetContext, 'pin'),
                              ),
                              if (mine)
                                ListTile(
                                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  title: const Text('Удалить сообщение'),
                                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                                ),
                              if (!content.startsWith('photo:') && !content.startsWith('voice:'))
                                ListTile(
                                  leading: const Icon(Icons.copy_rounded),
                                  title: const Text('Копировать текст'),
                                  onTap: () => Navigator.pop(sheetContext, 'copy'),
                                ),
                            ]),
                          ),
                        );
                        if (!mounted || action == null) return;
                        if (action == 'pin') await _togglePinnedMessage(message);
                        if (action == 'delete') await _deleteDirectMessage(message);
                        if (action == 'copy') await Clipboard.setData(ClipboardData(text: content));
                      },
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: mine ? const LinearGradient(
                            begin: Alignment.topLeft, end: Alignment.bottomRight,
                            colors: [Color(0xFF713BC0), Color(0xFF39205F)],
                          ) : null,
                          color: mine ? null : discYouSurface,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(mine ? 18 : 5),
                            bottomRight: Radius.circular(mine ? 5 : 18),
                          ),
                          border: Border.all(color: mine ? discYouPurple.withOpacity(0.22) : Colors.white.withOpacity(0.045)),
                          boxShadow: mine ? [BoxShadow(color: discYouPurple.withOpacity(0.10), blurRadius: 14, offset: const Offset(0, 5))] : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message['pinned_at'] != null)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.push_pin_rounded, size: 12, color: Colors.amber),
                                  SizedBox(width: 4),
                                  Text('Закреплено', style: TextStyle(fontSize: 10, color: Colors.amber)),
                                ]),
                              ),
                            _DirectMessageContent(content: message['content'] as String),
                            const SizedBox(height: 4),
                            Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )),
              ]);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(children: [
              IconButton(
                tooltip: 'Отправить фотографию',
                onPressed: (_sendingImage || _sending || _recordingVoice || _sendingVoice) ? null : _sendImage,
                icon: _sendingImage
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded, color: discYouPurple),
              ),
              Expanded(child: TextField(
                enabled: !_recordingVoice && !_sendingVoice,
                onChanged: (_) => setState(() {}),
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(hintText: 'Написать сообщение…', counterText: ''),
                onSubmitted: (_) => _sendMessage(),
              )),
              const SizedBox(width: 8),
              if (_recordingVoice || (_messageController.text.trim().isEmpty && !_sendingVoice))
                IconButton.filled(
                  tooltip: _recordingVoice ? 'Остановить и отправить запись' : 'Записать голосовое сообщение',
                  onPressed: _sendingVoice ? null : _toggleVoiceRecording,
                  icon: _sendingVoice
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_recordingVoice ? Icons.stop_rounded : Icons.mic_rounded),
                )
              else
                IconButton.filled(
                  onPressed: _sending ? null : _sendMessage,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _DirectMessageContent extends StatelessWidget {
  const _DirectMessageContent({required this.content});
  final String content;

  @override
  Widget build(BuildContext context) {
    if (content.startsWith('voice:')) {
      return VoiceMessageContent(path: content.substring(6));
    }
    if (!content.startsWith('photo:')) return Text(content);
    final path = content.substring(6);
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('direct-chat-images')
          .createSignedUrl(path, 60 * 60 * 24 * 7),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Не удалось загрузить фотографию',
              style: TextStyle(color: Colors.white70));
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            snapshot.data!,
            width: 240,
            height: 240,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 220,
              height: 120,
              child: Center(child: Text('Фото временно недоступно')),
            ),
          ),
        );
      },
    );
  }
}

class DiscYouCallScreen extends StatefulWidget {
  const DiscYouCallScreen({super.key, required this.room, required this.otherName, required this.callId});
  final Room room;
  final String otherName;
  final String callId;

  @override
  State<DiscYouCallScreen> createState() => _DiscYouCallScreenState();
}

class _DiscYouCallScreenState extends State<DiscYouCallScreen> {
  bool _muted = false;
  bool _ending = false;
  bool _speakerOn = false;
  bool _polling = false;
  bool _disposed = false;
  String _status = 'Соединяем…';
  DateTime? _connectedAt;
  DateTime? _createdAt;
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_onRoomChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _ending) return;
      final connected = widget.room.remoteParticipants.isNotEmpty;
      if (connected && _connectedAt == null) {
        setState(() {
          _connectedAt = DateTime.now();
          _status = 'На связи';
        });
      } else if (!connected && _connectedAt == null && _status == 'Соединяем…') {
        setState(() => _status = 'Вызов…');
      }
      if (_connectedAt != null) {
        setState(() => _elapsedSeconds = DateTime.now().difference(_connectedAt!).inSeconds);
      }
      _refreshCallState();
    });
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  String get _formattedDuration {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final hours = _elapsedSeconds ~/ 3600;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _refreshCallState() async {
    if (_polling || _ending || _disposed) return;
    _polling = true;
    try {
      final row = await Supabase.instance.client
          .from('call_signals')
          .select('status,created_at')
          .eq('id', widget.callId)
          .maybeSingle();
      if (!mounted || row == null || _ending) return;
      final status = row['status'] as String? ?? 'ringing';
      _createdAt ??= DateTime.tryParse(row['created_at'] as String? ?? '');
      if (status == 'ringing' && _createdAt != null &&
          DateTime.now().difference(_createdAt!).inSeconds >= 60) {
        await Supabase.instance.client.from('call_signals').update({
          'status': 'missed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', widget.callId).eq('status', 'ringing');
        await _closeAfterRemoteEnd('Нет ответа');
        return;
      }
      if (status == 'declined') {
        await _closeAfterRemoteEnd('Звонок отклонён');
      } else if (status == 'missed') {
        await _closeAfterRemoteEnd('Пропущенный вызов');
      } else if (status == 'cancelled') {
        await _closeAfterRemoteEnd('Вызов отменён');
      } else if (status == 'ended') {
        await _closeAfterRemoteEnd('Звонок завершён');
      } else if (status == 'accepted' && _connectedAt == null && mounted) {
        setState(() => _status = 'Собеседник отвечает…');
      }
    } catch (error) {
      debugPrint('Call state refresh failed: $error');
    } finally {
      _polling = false;
    }
  }

  Future<void> _closeAfterRemoteEnd(String message) async {
    if (!mounted || _ending) return;
    setState(() {
      _ending = true;
      _status = message;
    });
    _ticker?.cancel();
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(next);
      if (mounted) setState(() => _speakerOn = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить громкую связь: $error')),
        );
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_ending) return;
    final enabled = widget.room.localParticipant?.isCameraEnabled() ?? false;
    try {
      await widget.room.localParticipant?.setCameraEnabled(!enabled);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось переключить камеру: $error')),
      );
    }
  }

  Future<void> _toggleMute() async {
    if (_ending) return;
    final next = !_muted;
    try {
      await widget.room.localParticipant?.setMicrophoneEnabled(!next);
      if (mounted) setState(() => _muted = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить микрофон: $error')),
        );
      }
    }
  }

  Future<void> _endCall() async {
    if (_ending) return;
    setState(() {
      _ending = true;
      _status = 'Завершаем звонок…';
    });
    _ticker?.cancel();
    final finalStatus = _connectedAt == null ? 'cancelled' : 'ended';
    try {
      await Supabase.instance.client.from('call_signals').update({
        'status': finalStatus,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.callId);
    } catch (error) {
      debugPrint('Could not update call status: $error');
    }
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disposed = true;
    widget.room.removeListener(_onRoomChanged);
    _ticker?.cancel();
    widget.room.disconnect();
    _stopCallForegroundService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initials = widget.otherName.trim().isEmpty
        ? '?'
        : widget.otherName.trim()[0].toUpperCase();
    final remoteParticipants = widget.room.remoteParticipants.values;
    final remoteVideoPublications = remoteParticipants
        .expand((participant) => participant.videoTrackPublications)
        .where((publication) => publication.subscribed && publication.track != null && !publication.isScreenShare)
        .toList();
    final localVideoPublications = widget.room.localParticipant?.videoTrackPublications
        .where((publication) => publication.track != null).toList() ?? [];
    return Scaffold(
      backgroundColor: discYouBackground,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF211238), Color(0xFF0B0814), Color(0xFF090711)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded, color: Colors.white54, size: 16),
                    const SizedBox(width: 8),
                    const Text('DiscYou · защищённый звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const Spacer(),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              const Spacer(),
              if (remoteVideoPublications.isNotEmpty)
                Container(
                  width: double.infinity,
                  height: 300,
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: VideoTrackRenderer(
                          remoteVideoPublications.first.track as VideoTrack,
                          fit: VideoViewFit.cover,
                        ),
                      ),
                      if (localVideoPublications.isNotEmpty)
                        Positioned(
                          right: 10, bottom: 10,
                          width: 94, height: 132,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: VideoTrackRenderer(
                              localVideoPublications.first.track as VideoTrack,
                              fit: VideoViewFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Container(
                  width: 142,
                  height: 142,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [discYouPurple, discYouPink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 42, spreadRadius: 8),
                    ],
                  ),
                  child: Center(
                    child: Text(initials,
                        style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(widget.otherName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(_connectedAt == null ? _status : _formattedDuration,
                  style: const TextStyle(fontSize: 17, color: Colors.white70)),
              const SizedBox(height: 8),
              if (_connectedAt != null)
                const Text('Соединение установлено',
                    style: TextStyle(color: Color(0xFF7BE0A2), fontSize: 12))
              else
                const Text('Ожидаем подключения собеседника',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              const Spacer(),
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallControl(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _muted ? 'Включить' : 'Микрофон',
                          active: _muted,
                          onTap: _ending ? null : _toggleMute,
                        ),
                        _CallControl(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'Динамик' : 'Наушник',
                          active: _speakerOn,
                          onTap: _ending ? null : _toggleSpeaker,
                        ),
                        _CallControl(
                          icon: widget.room.localParticipant?.isCameraEnabled() == true
                              ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: 'Камера',
                          active: widget.room.localParticipant?.isCameraEnabled() == true,
                          onTap: _ending ? null : _toggleCamera,
                        ),
                       ],
                    ),
                    const SizedBox(height: 26),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FloatingActionButton(
                        heroTag: 'discyou_end_call',
                        elevation: 0,
                        backgroundColor: Colors.redAccent,
                        onPressed: _ending ? null : _endCall,
                        child: const Icon(Icons.call_end_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Завершить звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: active ? discYouPurple.withOpacity(0.30) : Colors.white.withOpacity(0.09),
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            tooltip: disabledHint ?? label,
            iconSize: 27,
            padding: const EdgeInsets.all(18),
            icon: Icon(icon, color: onTap == null ? Colors.white30 : Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _ExploreCommunitiesTab extends StatefulWidget {
  const _ExploreCommunitiesTab();

  @override
  State<_ExploreCommunitiesTab> createState() => _ExploreCommunitiesTabState();
}

class _ExploreCommunitiesTabState extends State<_ExploreCommunitiesTab> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _communities;
  Set<String> _joinedIds = {};
  bool _joining = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return [];
    final memberships = await db.from('community_members')
        .select('community_id').eq('user_id', userId);
    _joinedIds = memberships.map<String>((row) => row['community_id'] as String).toSet();
    var request = db.from('communities').select('id,name,description');
    if (_query.trim().isNotEmpty) {
      request = request.ilike('name', '%${_query.trim()}%');
    }
    final rows = await request.order('created_at', ascending: false).limit(60);
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _search() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _joinByInvite() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Ввести код приглашения'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'Вставь код приглашения'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Вступить')),
        ],
      ),
    );
    final code = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;
    if (code.length < 16 || code.length > 64) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь код приглашения.')),
      );
      return;
    }
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.rpc(
        'join_community_by_invite',
        params: {'p_token': code},
      );
      if (!mounted) return;
      setState(() => _communities = _loadCommunities());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты вступил в сообщество по приглашению!')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось вступить: $error')),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _join(Map<String, dynamic> community) async {
    if (_joining) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.from('community_members').insert({
        'community_id': community['id'],
        'user_id': userId,
        'role': 'member',
      });
      if (!mounted) return;
      setState(() => _joinedIds.add(community['id'] as String));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты присоединился к сообществу!')),
      );
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().toLowerCase().contains('duplicate')
          ? 'Ты уже состоишь в этом сообществе.'
          : 'Не удалось присоединиться. Попробуй обновить список.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      await _search();
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _open(Map<String, dynamic> community) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CommunityDetailScreen(
        communityId: community['id'] as String,
        communityName: community['name'] as String,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ОТКРОЙ НОВЫЕ СООБЩЕСТВА',
            style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          const Text('Находи серверы по интересам, вступай и общайся в каналах.',
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _joining ? null : _joinByInvite,
            icon: const Icon(Icons.key_rounded),
            label: const Text('Ввести код приглашения'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Поиск сообществ',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (value) {
                _query = value;
                _search();
              },
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                _query = _searchController.text;
                _search();
              },
              icon: const Icon(Icons.search),
            ),
          ]),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _InfoPanel(
                  title: 'Не удалось загрузить каталог',
                  text: 'Обнови экран. Если ошибка повторится, проверь подключение.',
                );
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Сообщества не найдены',
                  text: 'Попробуй другое название или создай собственное сообщество.',
                );
              }
              return Column(children: items.map((community) {
                final joined = _joinedIds.contains(community['id']);
                final description = (community['description'] as String?) ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: joined
                        ? discYouPurple.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: joined ? () => _open(community) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF7543B8), Color(0xFF39205F)],
                              ),
                            ),
                            child: const Icon(Icons.groups_rounded, size: 28, color: Color(0xFFE9DCFF)),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(community['name'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 5),
                                Text(
                                  description.isEmpty ? 'Сообщество DiscYou' : description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.3),
                                ),
                                const SizedBox(height: 8),
                                if (joined)
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: Color(0xFF8CDBA5), size: 14),
                                      SizedBox(width: 5),
                                      Text('Вы участник', style: TextStyle(color: Color(0xFF8CDBA5), fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  )
                                else
                                  const Row(
                                    children: [
                                      Icon(Icons.public_rounded, color: Color(0xFFC7A6FF), size: 14),
                                      SizedBox(width: 5),
                                      Text('Открытое сообщество', style: TextStyle(color: Color(0xFFC7A6FF), fontSize: 11)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (joined)
                            const Icon(Icons.chevron_right_rounded, color: Colors.white54)
                          else
                            IconButton.filledTonal(
                              tooltip: 'Вступить',
                              onPressed: _joining ? null : () => _join(community),
                              icon: const Icon(Icons.add_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList());
            },
          ),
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

/// Interface preview only. No administrative actions are performed here.
class HostPanelPreview extends StatelessWidget {
  const HostPanelPreview({super.key});

  static const sections = <(IconData, String, String, String)>[
    (Icons.verified_rounded, 'Верификация', 'Выдача и снятие галочек',
      'Здесь будет список пользователей и статусы подтверждения аккаунтов.'),
    (Icons.manage_accounts_rounded, 'Администраторы', 'Управление ролями',
      'Здесь будет список команды DiscYou и назначенные роли HOST, ADMIN и MOD.'),
    (Icons.groups_rounded, 'Сообщества', 'Управление сообществами',
      'Здесь будет обзор сообществ, владельцев и обращений на модерацию.'),
    (Icons.campaign_rounded, 'Объявления', 'Официальные новости',
      'Здесь можно будет подготовить и опубликовать официальное объявление DiscYou.'),
    (Icons.bar_chart_rounded, 'Статистика', 'Данные приложения',
      'Здесь будут отображаться пользователи, сообщества и активность приложения.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Панель HOST')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_rounded, color: discYouPurple, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Центр управления DiscYou',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 6),
                        Text('Разделы панели подготовлены. Подключение серверных действий ещё не выполнено.',
                          style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final section in sections)
            Card(
              color: discYouSurface,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Icon(section.$1, color: discYouPurple, size: 28),
                title: Text(section.$2),
                subtitle: Text(section.$3),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HostPanelSectionPage(
                      icon: section.$1,
                      title: section.$2,
                      description: section.$4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HostPanelSectionPage extends StatelessWidget {
  const HostPanelSectionPage({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 52, color: discYouPurple),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: Colors.orangeAccent),
                      SizedBox(width: 8),
                      Text('Ожидает подключения сервера',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text('Этот экран уже добавлен в приложение, но пока не изменяет данные аккаунтов и не выдаёт права. Это будет подключено отдельно на серверной стороне.',
                    style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
).hasMatch(username);

bool isValidDiscYouEmail(String email) {
  final value = email.trim();
  final at = value.indexOf('@');
  if (at <= 0 || at != value.lastIndexOf('@') || value.contains(' ') || value.contains('\t')) {
    return false;
  }
  final local = value.substring(0, at);
  final domain = value.substring(at + 1);
  if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
    return false;
  }
  final labels = domain.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) {
    return false;
  }
  for (final label in labels) {
    if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(label) ||
        !RegExp(r'^[a-zA-Z0-9]').hasMatch(label) ||
        !RegExp(r'[a-zA-Z0-9]$').hasMatch(label)) {
      return false;
    }
  }
  return RegExp(r'^[a-zA-Z]{2,}$').hasMatch(labels.last);
}
bool isValidDiscYouPhone(String phone) =>
    RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone.trim());

bool isValidDiscYouMessage(String content) {
  final normalized = content.trim();
  return normalized.isNotEmpty && normalized.length <= 4000;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isAndroid) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      _firebaseReady = true;
    } catch (error) {
      debugPrint('Firebase initialization failed: $error');
    }
  }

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
        appBarTheme: const AppBarTheme(
          backgroundColor: discYouBackground,
          foregroundColor: Colors.white,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 72,
          backgroundColor: discYouSurface,
          indicatorColor: discYouPurple.withOpacity(0.24),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.selected) ? Colors.white : Colors.white54,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          )),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF251A38),
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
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
        if (session != null) {
          return IncomingCallWatcher(child: const CommunityScreen());
        }
        return const WelcomeScreen();
      },
    );
  }
}

class IncomingCallWatcher extends StatefulWidget {
  const IncomingCallWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<IncomingCallWatcher> createState() => _IncomingCallWatcherState();
}

class _IncomingCallWatcherState extends State<IncomingCallWatcher> with WidgetsBindingObserver {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  Timer? _ringTimer;
  Timer? _presenceTimer;
  String? _activeCallId;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _publishPresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    _listenForCalls();
    _listenForDirectMessages();
    _setupPushNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAndroidNotifications());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _publishPresence();
      _presenceTimer ??= Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  Future<void> _publishPresence() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('user_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (error) {
      debugPrint('Presence heartbeat failed: $error');
    }
  }

  Future<void> _setupPushNotifications() async {
    if (!_firebaseReady) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await messaging.getToken();
      if (token != null) await _savePushToken(token);
      _tokenRefreshSubscription = messaging.onTokenRefresh.listen(_savePushToken);
    } catch (error) {
      debugPrint('Firebase Messaging setup failed: $error');
    }
  }

  Future<void> _savePushToken(String token) async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('push_tokens').upsert({
        'token': token,
        'user_id': userId,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (error) {
      debugPrint('Push token registration failed: $error');
    }
  }

  RealtimeChannel? _directMessageChannel;

  void _listenForDirectMessages() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _directMessageChannel = db.channel('discyou-direct-messages-$userId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'direct_messages',
        callback: (payload) {
          final message = payload.newRecord;
          if (message['sender_id'] == userId) return;
          if (message['conversation_id'] == _activeDirectConversationId) return;
          final content = message['content'] as String? ?? 'Новое сообщение';
          SystemSound.play(SystemSoundType.click);
          _showAndroidNotification('messageNotification', {
            'body': content.startsWith('photo:') ? 'Вам отправили фотографию' : content.startsWith('voice:') ? 'Вам отправили голосовое сообщение' : content,
          });
        },
      )
      .subscribe();
  }

  void _listenForCalls() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _subscription = db.from('call_signals')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .order('created_at')
        .listen((calls) {
      if (!mounted || _dialogOpen) return;
      final incoming = calls.where((c) => c['status'] == 'ringing').toList();
      if (incoming.isEmpty) return;
      final call = incoming.last;
      final id = call['id'] as String;
      if (_activeCallId == id) return;
      _activeCallId = id;
      _showIncomingCall(call);
    }, onError: (Object error) {
      debugPrint('Incoming call stream error: $error');
    });
  }

  Future<void> _showIncomingCall(Map<String, dynamic> call) async {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    final db = Supabase.instance.client;
    final callerId = call['caller_id'] as String;
    var callerName = 'Пользователь DiscYou';
    try {
      final profile = await db.from('profiles')
          .select('display_name,username').eq('id', callerId).maybeSingle();
      if (profile != null) {
        callerName = (profile['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile['display_name'] as String
            : '@${profile['username']}';
      }
    } catch (_) {}

    _ringTimer?.cancel();
    SystemSound.play(SystemSoundType.alert);
    _showAndroidNotification('incomingCallNotification', {'body': callerName});
    _ringTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      SystemSound.play(SystemSoundType.alert);
    });
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(call['call_type'] == 'video' ? 'Входящий видеозвонок' : 'Входящий аудиозвонок'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.call_rounded, color: discYouPurple, size: 52),
            const SizedBox(height: 14),
            Text(callerName, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            const Text('Звонит вам…', style: TextStyle(color: Colors.white60)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'reject'),
            child: const Text('Отклонить', style: TextStyle(color: Colors.redAccent)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, 'accept'),
            icon: const Icon(Icons.call_rounded),
            label: const Text('Принять'),
          ),
        ],
      ),
    );
    _ringTimer?.cancel();
    _ringTimer = null;
    if (!mounted) return;
    try {
      if (action == 'accept') {
        await _acceptCall(call, callerName);
      } else {
        await db.from('call_signals').update({
          'status': 'declined',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', call['id']);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подключить звонок: $error')),
        );
      }
    } finally {
      _dialogOpen = false;
      _activeCallId = null;
    }
  }

  Future<void> _acceptCall(Map<String, dynamic> call, String callerName) async {
    final db = Supabase.instance.client;
    await db.from('call_signals').update({
      'status': 'accepted',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', call['id']);
    final response = await db.functions.invoke(
      'livekit-token', body: {'call_id': call['id']});
    if (response.status < 200 || response.status >= 300) {
      throw Exception('Сервер не выдал токен звонка.');
    }
    final data = response.data as Map<String, dynamic>;
    final room = Room();
    try {
      await room.connect(
        data['server_url'] as String,
        data['participant_token'] as String,
      );
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (call['call_type'] == 'video') {
        await room.localParticipant?.setCameraEnabled(true);
      }
      await _startCallForegroundService(callerName);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room,
          otherName: callerName,
          callId: call['id'] as String,
        ),
      ));
    } catch (_) {
      await room.disconnect();
      rethrow;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _ringTimer?.cancel();
    _subscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    if (_directMessageChannel != null) {
      Supabase.instance.client.removeChannel(_directMessageChannel!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Image.asset(
          'assets/discyou_icon.jpg',
          width: 78,
          height: 78,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.chat_bubble_rounded,
            size: 42,
            color: Colors.white,
          ),
        ),
      ),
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
  String _phoneE164 = '';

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
      _phoneE164.replaceAll(RegExp(r'[\s()-]'), '');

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
        final username = normalizeDiscYouUsername(_usernameController.text);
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
        if (!isValidDiscYouPhone(phone)) {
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
        if (isPhone && !isValidDiscYouPhone(identifier)) {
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
                      IntlPhoneField(
                        initialCountryCode: 'RU',
                        languageCode: 'ru',
                        disableLengthCheck: false,
                        invalidNumberMessage: 'Проверь номер телефона',
                        decoration: const InputDecoration(
                          hintText: 'Номер телефона',
                          prefixIcon: Icon(Icons.phone_outlined, color: Color(0xFFC7A6FF)),
                        ),
                        onChanged: (phone) {
                          _phoneE164 = phone.completeNumber;
                        },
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
      const _ExploreCommunitiesTab(),
      const _FriendsChatsTab(),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 14)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset('assets/discyou_icon.jpg', fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.forum_rounded, size: 20)),
            ),
          ),
          const SizedBox(width: 11),
          const Text('DiscYou'),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: discYouPurple.withOpacity(0.16), borderRadius: BorderRadius.circular(8)),
            child: const Text('BETA', style: TextStyle(color: Color(0xFFD8BFFF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
          ),
        ]),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person_rounded), label: 'Профиль'),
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
  String _displayName = 'Пользователь DiscYou';
  String _statusText = '';
  String? _avatarUrl;
  String? _bannerUrl;
  String _bio = '';
  String _pronouns = '';
  String _profilePrimaryColor = '#171126';
  String _profileColor = '#9B5CFF';
  Map<String, dynamic> _socialLinks = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username,display_name,status_text,avatar_url,bio,banner_url,profile_color,profile_primary_color,pronouns,social_links')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted || profile == null) return;
      setState(() {
        final username = profile['username'];
        final name = profile['display_name'];
        if (username is String && username.isNotEmpty) _username = '@' + username;
        if (name is String && name.isNotEmpty) _displayName = name;
        final status = profile['status_text'];
        if (status is String) _statusText = status;
        final avatar = profile['avatar_url'];
        if (avatar is String && avatar.isNotEmpty) _avatarUrl = avatar;
        else _avatarUrl = null;
        final banner = profile['banner_url'];
        _bannerUrl = banner is String && banner.isNotEmpty ? banner : null;
        _bio = profile['bio'] as String? ?? '';
        _pronouns = profile['pronouns'] as String? ?? '';
        _profilePrimaryColor = profile['profile_primary_color'] as String? ?? '#171126';
        _profileColor = profile['profile_color'] as String? ?? '#9B5CFF';
        final links = profile['social_links'];
        _socialLinks = links is Map ? Map<String, dynamic>.from(links) : {};
        if ((name is! String || name.isEmpty)
            && user.userMetadata?['display_name'] is String) {
          _displayName = user.userMetadata!['display_name'] as String;
        }
      });
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _changeAvatar() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Аватар должен быть меньше 5 МБ.')),
        );
        return;
      }
      final pickedName = picked.name.toLowerCase();
      final extension = pickedName.endsWith('.png') ? 'png'
        : pickedName.endsWith('.webp') ? 'webp' : 'jpg';
      final contentType = extension == 'png' ? 'image/png'
        : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles')
        .update({'avatar_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аватар обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить аватар: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeBanner() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 2400,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Баннер должен быть меньше 5 МБ.')),
        );
        return;
      }
      final name = picked.name.toLowerCase();
      final extension = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
      final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-banners').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-banners').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'banner_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _bannerUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Баннер профиля обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить баннер: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editProfileSettings() async {
    final displayNameController = TextEditingController(text: _displayName);
    final pronounsController = TextEditingController(text: _pronouns);
    final bioController = TextEditingController(text: _bio);
    final websiteController = TextEditingController(text: _socialLinks['website'] as String? ?? '');
    final instagramController = TextEditingController(text: _socialLinks['instagram'] as String? ?? '');
    final youtubeController = TextEditingController(text: _socialLinks['youtube'] as String? ?? '');
    final tiktokController = TextEditingController(text: _socialLinks['tiktok'] as String? ?? '');
    var selectedColor = _profileColor;
    var selectedPrimaryColor = _profilePrimaryColor;
    const colors = <String, Color>{
      '#9B5CFF': Color(0xFF9B5CFF),
      '#E45BFF': Color(0xFFE45BFF),
      '#3B82F6': Color(0xFF3B82F6),
      '#22C55E': Color(0xFF22C55E),
      '#F59E0B': Color(0xFFF59E0B),
      '#EC4899': Color(0xFFEC4899),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Настройки профиля'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: displayNameController,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Отображаемое имя'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pronounsController,
                    maxLength: 32,
                    decoration: const InputDecoration(labelText: 'Местоимения', hintText: 'Например: он/его'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Color(int.parse(selectedPrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Color(int.parse(selectedColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.85), width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: discYouSurface,
                            backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                            child: _avatarUrl == null ? const Icon(Icons.person, color: Colors.white70) : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: displayNameController,
                                builder: (context, value, _) => Text(
                                  value.text.trim().isEmpty ? _displayName : value.text,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(_username, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ],
                          )),
                          const Icon(Icons.visibility_outlined, color: Colors.white54, size: 18),
                        ]),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: bioController,
                          builder: (context, value, _) => Text(
                            value.text.trim().isEmpty ? 'Предпросмотр раздела «Обо мне»' : value.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: bioController,
                    maxLength: 190,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Обо мне', hintText: 'Расскажи о себе'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: websiteController, keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Сайт', hintText: 'https://example.com')),
                  const SizedBox(height: 10),
                  TextField(controller: instagramController,
                    decoration: const InputDecoration(labelText: 'Instagram', hintText: '@username или ссылка')),
                  const SizedBox(height: 10),
                  TextField(controller: youtubeController,
                    decoration: const InputDecoration(labelText: 'YouTube', hintText: 'Ссылка на канал')),
                  const SizedBox(height: 10),
                  TextField(controller: tiktokController,
                    decoration: const InputDecoration(labelText: 'TikTok', hintText: '@username или ссылка')),
                  const SizedBox(height: 16),
                  const Align(alignment: Alignment.centerLeft, child: Text('Основной цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedPrimaryColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedPrimaryColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedPrimaryColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Align(alignment: Alignment.centerLeft, child: Text('Акцентный цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
      youtubeController.dispose(); tiktokController.dispose();
      return;
    }
    final links = <String, String>{
      if (websiteController.text.trim().isNotEmpty) 'website': websiteController.text.trim(),
      if (instagramController.text.trim().isNotEmpty) 'instagram': instagramController.text.trim(),
      if (youtubeController.text.trim().isNotEmpty) 'youtube': youtubeController.text.trim(),
      if (tiktokController.text.trim().isNotEmpty) 'tiktok': tiktokController.text.trim(),
    };
    final displayName = displayNameController.text.trim();
    final pronouns = pronounsController.text.trim();
    final bio = bioController.text.trim();
    displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
    youtubeController.dispose(); tiktokController.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      if (displayName.length < 2 || displayName.length > 40) {
        throw Exception('Отображаемое имя должно содержать от 2 до 40 символов.');
      }
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'pronouns': pronouns,
        'bio': bio,
        'social_links': links,
        'profile_color': selectedColor,
        'profile_primary_color': selectedPrimaryColor,
      }).eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': displayName}),
      );
      if (!mounted) return;
      setState(() {
        _displayName = displayName;
        _pronouns = pronouns;
        _bio = bio;
        _socialLinks = links;
        _profileColor = selectedColor;
        _profilePrimaryColor = selectedPrimaryColor;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Настройки профиля сохранены.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить профиль: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: _displayName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить имя'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Отображаемое имя'),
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
    final name = controller.text.trim();
    controller.dispose();
    if (name.length < 2 || name.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя должно содержать от 2 до 40 символов.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'display_name': name})
          .eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      if (!mounted) return;
      setState(() => _displayName = name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя обновлено.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить имя: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editStatus() async {
    final controller = TextEditingController(text: _statusText);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Мой статус'),
        content: TextField(
          controller: controller, autofocus: true, maxLength: 80,
          decoration: const InputDecoration(hintText: 'Например: На связи 💜'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (confirmed != true || !mounted) { controller.dispose(); return; }
    final status = controller.text.trim();
    controller.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена.');
      await Supabase.instance.client.from('profiles').update({'status_text': status}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _statusText = status);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Статус обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить статус: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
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
    final username = normalizeDiscYouUsername(controller.text);
    controller.dispose();
    if (!isValidDiscYouUsername(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username: 3–24 символа, только a-z, 0-9 и _.')),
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
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'username': username}),
      );
      if (!mounted) return;
      setState(() => _username = '@' + username);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final extraAchievementFlags = <bool>[
      _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
      _username.trim().isNotEmpty,
      _statusText.trim().isNotEmpty,
      _pronouns.trim().isNotEmpty,
      _profileColor != '#9B5CFF',
      _profilePrimaryColor != '#171126',
      _socialLinks.length >= 2,
      (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
      _bio.trim().length >= 50,
      _bio.trim().length >= 120,
      _bio.trim().isNotEmpty && _bio.trim().length <= 80,
      _avatarUrl != null && _bannerUrl != null,
      _avatarUrl != null && _bio.trim().isNotEmpty,
      _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
      _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
      _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
      _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
    ];
    final earnedAchievementCount =
        1 + (_avatarUrl != null ? 1 : 0) + (_bio.trim().isNotEmpty ? 1 : 0) +
        (_bannerUrl != null ? 1 : 0) + (_socialLinks.isNotEmpty ? 1 : 0) +
        extraAchievementFlags.where((earned) => earned).length;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _saving ? null : _changeBanner,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 118,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color(int.parse(_profilePrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Color(int.parse(_profileColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.65),
                    width: 2,
                  ),
                  image: _bannerUrl == null ? null : DecorationImage(
                    image: NetworkImage(_bannerUrl!), fit: BoxFit.cover,
                  ),
                ),
                child: _bannerUrl == null
                    ? const Center(child: Text('Добавить баннер профиля', style: TextStyle(color: Colors.white70)))
                    : Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                            child: const Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(Icons.edit, size: 18, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: const Color(0xFF39205F),
                  backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                  child: _avatarUrl == null
                    ? const Icon(Icons.person, size: 46, color: Color(0xFFD8BFFF))
                    : null,
                ),
                Material(
                  color: discYouPurple,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Изменить аватар',
                    onPressed: _saving ? null : _changeAvatar,
                    icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_displayName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16)),
            if (_pronouns.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_pronouns, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
            if (_bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_bio, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
            ],
            if (_socialLinks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: _socialLinks.keys.map((key) => Chip(
                  avatar: const Icon(Icons.link, size: 15),
                  label: Text(key),
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const SizedBox(height: 18),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: discYouSurface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                  builder: (sheetContext) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC857)),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Достижения', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
                            Text('$earnedAchievementCount/25', style: const TextStyle(color: Colors.white70)),
                            IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                          ]),
                          const Text('Листай влево, чтобы увидеть остальные достижения', style: TextStyle(color: Colors.white60)),
                          const SizedBox(height: 12),
                          _AchievementGallery(
                            children: <Widget>[
                _ProfileAchievement(
                  icon: Icons.rocket_launch_rounded,
                  title: 'Первый шаг',
                  description: 'Создан аккаунт DiscYou',
                  earned: true,
                  color: const Color(0xFFFFC857),
                ),
                _ProfileAchievement(
                  icon: Icons.account_circle_rounded,
                  title: 'Лицо профиля',
                  description: 'Добавлен аватар',
                  earned: _avatarUrl != null,
                  color: const Color(0xFF9B5CFF),
                ),
                _ProfileAchievement(
                  icon: Icons.edit_note_rounded,
                  title: 'Открытая книга',
                  description: 'Заполнено «Обо мне»',
                  earned: _bio.trim().isNotEmpty,
                  color: const Color(0xFF3B82F6),
                ),
                _ProfileAchievement(
                  icon: Icons.wallpaper_rounded,
                  title: 'Своя атмосфера',
                  description: 'Установлен баннер',
                  earned: _bannerUrl != null,
                  color: const Color(0xFFE45BFF),
                ),
                _ProfileAchievement(
                  icon: Icons.public_rounded,
                  title: 'На связи',
                  description: 'Добавлена соцсеть или сайт',
                  earned: _socialLinks.isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.badge_rounded,
                  title: 'Имя выбрано',
                  description: 'Установлено отображаемое имя',
                  earned: _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.alternate_email_rounded,
                  title: 'Свой адрес',
                  description: 'Указан username',
                  earned: _username.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.mood_rounded,
                  title: 'На виду',
                  description: 'Установлен статус',
                  earned: _statusText.trim().isNotEmpty,
                  color: const Color(0xFFF59E0B),
                ),
                _ProfileAchievement(
                  icon: Icons.person_pin_rounded,
                  title: 'Самоопределение',
                  description: 'Добавлены местоимения',
                  earned: _pronouns.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.palette_rounded,
                  title: 'Новый оттенок',
                  description: 'Изменён цвет акцента',
                  earned: _profileColor != '#9B5CFF',
                  color: const Color(0xFFEC4899),
                ),
                _ProfileAchievement(
                  icon: Icons.dark_mode_rounded,
                  title: 'Своя глубина',
                  description: 'Изменён основной цвет',
                  earned: _profilePrimaryColor != '#171126',
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.link_rounded,
                  title: 'Связи крепнут',
                  description: 'Добавлены две ссылки',
                  earned: _socialLinks.length >= 2,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.language_rounded,
                  title: 'Свой сайт',
                  description: 'Добавлен сайт',
                  earned: (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.camera_alt_rounded,
                  title: 'Instagram',
                  description: 'Добавлен Instagram',
                  earned: (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.smart_display_rounded,
                  title: 'В эфире',
                  description: 'Добавлен YouTube',
                  earned: (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFEF4444),
                ),
                _ProfileAchievement(
                  icon: Icons.music_note_rounded,
                  title: 'В тренде',
                  description: 'Добавлен TikTok',
                  earned: (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF67E8F9),
                ),
                _ProfileAchievement(
                  icon: Icons.article_rounded,
                  title: 'Есть что сказать',
                  description: 'Описание от 50 символов',
                  earned: _bio.trim().length >= 50,
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.menu_book_rounded,
                  title: 'Открытая история',
                  description: 'Описание от 120 символов',
                  earned: _bio.trim().length >= 120,
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.short_text_rounded,
                  title: 'Краткость',
                  description: 'Короткое описание профиля',
                  earned: _bio.trim().isNotEmpty && _bio.trim().length <= 80,
                  color: const Color(0xFFFBBF24),
                ),
                _ProfileAchievement(
                  icon: Icons.photo_library_rounded,
                  title: 'Полный образ',
                  description: 'Есть аватар и баннер',
                  earned: _avatarUrl != null && _bannerUrl != null,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.face_retouching_natural_rounded,
                  title: 'Знакомство',
                  description: 'Аватар и описание заполнены',
                  earned: _avatarUrl != null && _bio.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.contact_page_rounded,
                  title: 'Визитка',
                  description: 'Имя, описание и ссылка заполнены',
                  earned: _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.brush_rounded,
                  title: 'Дизайнер',
                  description: 'Изменены оба цвета профиля',
                  earned: _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
                  color: const Color(0xFFF472B6),
                ),
                _ProfileAchievement(
                  icon: Icons.verified_user_rounded,
                  title: 'Всё о себе',
                  description: 'Заполнены статус и местоимения',
                  earned: _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Профиль мечты',
                  description: 'Заполнены все основные поля',
                  earned: _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFFFFC857),
                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: discYouPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166)),
                label: Text('Достижения  •  $earnedAchievementCount/25', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: discYouPurple.withOpacity(0.28)),
              ),
              child: Row(children: [
                const Icon(Icons.brightness_1_rounded, size: 9, color: discYouPink),
                const SizedBox(width: 9),
                Expanded(child: Text(_statusText.isEmpty ? 'Добавь свой статус' : _statusText,
                  style: TextStyle(color: _statusText.isEmpty ? Colors.white54 : Colors.white))),
                IconButton(
                  tooltip: 'Изменить статус',
                  onPressed: _saving ? null : _editStatus,
                  icon: const Icon(Icons.edit_rounded, color: discYouPurple, size: 19),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            _ProfileActionButton(
              onPressed: _saving ? null : _editProfileSettings,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Настроить профиль'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editDisplayName,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Изменить имя'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editUsername,
              icon: const Icon(Icons.alternate_email),
              label: const Text('Изменить username'),
            ),
            if (_username == '@discyou_official')
              _ProfileActionButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HostPanelPreview()),
                ),
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Панель HOST'),
              ),
            const SizedBox(height: 8),
            _ProfileActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Документы DiscYou'),
            ),
            const SizedBox(height: 8),
            _ProfileActionButton(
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


class _ProfileActionButton extends StatelessWidget {
  const _ProfileActionButton({required this.onPressed, required this.icon, required this.label});
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: icon,
          label: label,
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFD8BFFF),
            backgroundColor: const Color(0xFF211832),
            side: const BorderSide(color: Color(0xFF7044A9)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
      ),
    );
  }
}


// A visible scrollbar makes the horizontal collection discoverable.
class _AchievementGallery extends StatefulWidget {
  const _AchievementGallery({required this.children});
  final List<Widget> children;

  @override
  State<_AchievementGallery> createState() => _AchievementGalleryState();
}

class _AchievementGalleryState extends State<_AchievementGallery> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 204,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12, right: 4),
          itemCount: widget.children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, index) => widget.children[index],
        ),
      ),
    );
  }
}

class _ProfileAchievement extends StatelessWidget {
  const _ProfileAchievement({
    required this.icon,
    required this.title,
    required this.description,
    required this.earned,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool earned;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: earned ? color.withOpacity(0.13) : discYouSurface.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: earned ? color.withOpacity(0.75) : Colors.white12,
          width: earned ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 25, color: earned ? color : Colors.white30),
              const Spacer(),
              Icon(
                earned ? Icons.check_circle_rounded : Icons.lock_rounded,
                size: 16,
                color: earned ? color : Colors.white30,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(title, style: TextStyle(
            fontWeight: FontWeight.w800,
            color: earned ? Colors.white : Colors.white54,
          )),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(
            fontSize: 11,
            color: Colors.white54,
            height: 1.25,
          )),
          const SizedBox(height: 6),
          Text(
            earned ? 'Получено' : 'Не получено',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: earned ? color : Colors.white30,
            ),
          ),
        ],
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
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF51277D), Color(0xFF28183F), Color(0xFF171126)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                stops: [0, 0.58, 1],
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.42)),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.13), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFE7CFFF), size: 16),
                  SizedBox(width: 7),
                  Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(color: Color(0xFFE7CFFF), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
                ]),
                SizedBox(height: 14),
                Text('Найди своих.', style: TextStyle(fontSize: 30, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
                SizedBox(height: 10),
                Text('Создавай сообщества, общайся и делись тем, что важно.', style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 14)),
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
  late Future<List<Map<String, dynamic>>> _members;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
    _members = _loadMembers();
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

  Future<List<Map<String, dynamic>>> _loadMembers() async {
    final supabase = Supabase.instance.client;
    final memberships = await supabase.from('community_members')
      .select('user_id,role,joined_at')
      .eq('community_id', widget.communityId)
      .order('joined_at');
    final rows = memberships.map<Map<String, dynamic>>((row) => row).toList();
    if (rows.isEmpty) return rows;
    final userIds = rows.map((row) => row['user_id'] as String).toList();
    final profiles = await supabase.from('profiles')
      .select('id,username,display_name,avatar_url,status_text')
      .inFilter('id', userIds);
    final byId = <String, Map<String, dynamic>>{
      for (final profile in profiles) profile['id'] as String: profile,
    };
    return rows.map((row) => {
      ...row,
      'profile': byId[row['user_id']] ?? <String, dynamic>{},
    }).toList();
  }

  Future<void> _createInvite() async {
    try {
      final token = await Supabase.instance.client.rpc(
        'create_community_invite',
        params: {'p_community_id': widget.communityId},
      );
      if (!mounted) return;
      final code = token.toString();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Приглашение в сообщество'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Передай этот код другу. Он сможет вступить в сообщество. Код действует 7 дней.'),
              const SizedBox(height: 14),
              SelectableText(
                code,
                style: const TextStyle(color: Color(0xFFD8BFFF), fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Код приглашения скопирован.')),
                );
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Копировать'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось создать приглашение: $error')),
      );
    }
  }

  Future<void> _removeMember(String userId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить участника?'),
        content: Text('Пользователь «$displayName» будет удалён из сообщества.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await Supabase.instance.client.rpc(
        'remove_community_member',
        params: {
          'p_community_id': widget.communityId,
          'p_target_user_id': userId,
        },
      );
      if (!mounted) return;
      setState(() => _members = _loadMembers());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник удалён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить участника: $error')),
      );
    }
  }

  Future<void> _showAddMemberDialog() async {
    final usernameController = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Добавить участника'),
        content: TextField(
          controller: usernameController,
          autofocus: true,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(
            labelText: '@username',
            hintText: 'Например, alex_123',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext, usernameController.text.trim().replaceFirst('@', ''),
            ),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    usernameController.dispose();
    if (username == null || !mounted) return;
    if (!isValidDiscYouUsername(username.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь @username: 3–24 символа, латиница, цифры или _')),
      );
      return;
    }
    try {
      final result = await Supabase.instance.client.rpc(
        'add_community_member_by_username',
        params: {
          'p_community_id': widget.communityId,
          'p_username': username.toLowerCase(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник добавлен.')),
      );
      setState(() {
        _channels = _loadChannels();
        _members = _loadMembers();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить участника: $error')),
      );
    }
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
            tooltip: 'Создать приглашение',
            onPressed: _createInvite,
            icon: const Icon(Icons.link_rounded),
          ),
          IconButton(
            tooltip: 'Добавить участника',
            onPressed: _showAddMemberDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 42, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text('Не удалось загрузить каналы'),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _channels = _loadChannels();
                        _members = _loadMembers();
                      }),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          final channels = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _channels = _loadChannels();
                _members = _loadMembers();
              });
              await Future.wait([_channels, _members]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF482477), Color(0xFF211536), Color(0xFF171320)],
                    ),
                    border: Border.all(color: discYouPurple.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(Icons.groups_rounded, size: 32, color: Color(0xFFE6D5FF)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.communityName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            const Text('Пространство для общения и общих интересов',
                              style: TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(Icons.forum_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('КАНАЛЫ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    Text('${channels.length}',
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Создать канал',
                      onPressed: _creating ? null : _showCreateChannelDialog,
                      icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (channels.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    decoration: BoxDecoration(
                      color: discYouSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.tag_rounded, size: 36, color: Color(0xFFC7A6FF)),
                        const SizedBox(height: 10),
                        const Text('Пока нет каналов',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 5),
                        const Text('Создай первый канал, чтобы участники могли начать общаться.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12)),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _creating ? null : _showCreateChannelDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Создать канал'),
                        ),
                      ],
                    ),
                  )
                else
                  ...channels.map((channel) {
                    final name = channel['name'] as String? ?? 'Канал';
                    final description = (channel['description'] as String?) ?? '';
                    return Card(
                      color: discYouSurface,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF39205F),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF)),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          description.isEmpty ? 'Общий текстовый канал' : description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChannelChatScreen(
                            channelId: channel['id'] as String,
                            channelName: name,
                          ),
                        )),
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(Icons.people_alt_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('УЧАСТНИКИ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Добавить участника',
                      onPressed: _showAddMemberDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _members,
                  builder: (context, memberSnapshot) {
                    if (memberSnapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (memberSnapshot.hasError) {
                      return Card(
                        color: discYouSurface,
                        child: ListTile(
                          leading: const Icon(Icons.people_outline),
                          title: const Text('Не удалось загрузить участников'),
                          trailing: IconButton(
                            tooltip: 'Повторить',
                            onPressed: () => setState(() => _members = _loadMembers()),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ),
                      );
                    }
                    final members = memberSnapshot.data ?? [];
                    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                    final currentMember = members.where((m) => m['user_id'] == currentUserId).toList();
                    final myRole = currentMember.isEmpty ? null : currentMember.first['role'] as String?;
                    return Container(
                      decoration: BoxDecoration(
                        color: discYouSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        shape: const RoundedRectangleBorder(),
                        collapsedShape: const RoundedRectangleBorder(),
                        leading: const Icon(Icons.people_alt_rounded, color: Color(0xFFD8BFFF)),
                        title: Text('Все участники · ${members.length}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Состав сообщества',
                          style: TextStyle(color: Colors.white54, fontSize: 11)),
                        children: members.map((member) {
                          final profile = member['profile'] as Map<String, dynamic>;
                          final username = profile['username'] as String?;
                          final displayName = profile['display_name'] as String?;
                          final title = (displayName != null && displayName.isNotEmpty)
                            ? displayName : (username != null ? '@$username' : 'Пользователь');
                          final role = member['role'] as String? ?? 'member';
                          final roleLabel = role == 'owner' ? 'Владелец'
                            : role == 'moderator' ? 'Модератор' : 'Участник';
                          final avatarUrl = profile['avatar_url'] as String?;
                          final canRemove = currentUserId != null
                            && member['user_id'] != currentUserId
                            && role != 'owner'
                            && (myRole == 'owner' || (myRole == 'moderator' && role == 'member'));
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                                ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl == null || avatarUrl.isEmpty
                                ? const Icon(Icons.person_outline, size: 18) : null,
                            ),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(username == null ? roleLabel : '@$username · $roleLabel',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                            trailing: canRemove ? IconButton(
                              tooltip: 'Удалить участника',
                              onPressed: () => _removeMember(member['user_id'] as String, title),
                              icon: const Icon(Icons.person_remove_alt_1_rounded, color: Colors.redAccent, size: 20),
                            ) : null,
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ],
            ),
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
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF39205F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF), size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.channelName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const Text('Текстовый канал',
                    style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.normal)),
                ],
              ),
            ),
          ],
        ),
      ),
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
                final messages = [...snapshot.data!]..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                    final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () async {
                          await Clipboard.setData(ClipboardData(text: message['content'] as String));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Сообщение скопировано')),
                            );
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine ? const Color(0xFF39205F) : discYouSurface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(message['content'] as String),
                              const SizedBox(height: 4),
                              Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        hintText: 'Написать в #${widget.channelName}',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF171320),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: discYouPurple,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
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

class _FriendsChatsTab extends StatefulWidget {
  const _FriendsChatsTab();

  @override
  State<_FriendsChatsTab> createState() => _FriendsChatsTabState();
}

class _FriendsChatsTabState extends State<_FriendsChatsTab> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _chats = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _loadAll() async {
    final userId = _userId;
    if (userId == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final friendshipRows = await db.from('friendships')
          .select('user_low,user_high')
          .or('user_low.eq.' + userId + ',user_high.eq.' + userId);
      final friendIds = <String>[];
      for (final row in friendshipRows) {
        final id = row['user_low'] == userId ? row['user_high'] as String : row['user_low'] as String;
        friendIds.add(id);
      }

      List<Map<String, dynamic>> friends = [];
      if (friendIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', friendIds);
        friends = rows.map<Map<String, dynamic>>((row) => row).toList();
      }

      final incomingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('receiver_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);
      final outgoingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('sender_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);

      final chatRows = await db.from('direct_conversations')
          .select('id,user_one,user_two,created_at')
          .or('user_one.eq.' + userId + ',user_two.eq.' + userId)
          .order('created_at', ascending: false);
      final hiddenRows = await db.from('direct_conversation_user_state')
          .select('conversation_id').eq('user_id', userId);
      final hiddenConversationIds = hiddenRows
          .map<String>((row) => row['conversation_id'] as String).toSet();
      final visibleChatRows = chatRows
          .where((row) => !hiddenConversationIds.contains(row['id'] as String))
          .toList();
      final otherIds = <String>[];
      for (final row in visibleChatRows) {
        otherIds.add(row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String);
      }
      final uniqueOtherIds = otherIds.toSet().toList();
      List<Map<String, dynamic>> otherProfiles = [];
      if (uniqueOtherIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', uniqueOtherIds);
        otherProfiles = rows.map<Map<String, dynamic>>((row) => row).toList();
      }
      final profileMap = {for (final p in otherProfiles) p['id'] as String: p};
      final chats = <Map<String, dynamic>>[];
      for (final row in visibleChatRows) {
        final otherId = row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String;
        chats.add({...row, 'other_profile': profileMap[otherId] ?? {'id': otherId, 'username': 'пользователь'}});
      }

      final requestIds = <String>{
        for (final row in incomingRows) row['sender_id'] as String,
        for (final row in outgoingRows) row['receiver_id'] as String,
      }.toList();
      final requestProfiles = <String, Map<String, dynamic>>{};
      if (requestIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', requestIds);
        for (final row in rows) {
          requestProfiles[row['id'] as String] = row;
        }
      }
      final incoming = incomingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['sender_id']] ?? {'username': 'пользователь'},
      }).toList();
      final outgoing = outgoingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['receiver_id']] ?? {'username': 'пользователь'},
      }).toList();

      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _chats = chats;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить друзей и чаты: $error')),
      );
    }
  }

  Future<void> _searchUsers() async {
    final query = normalizeDiscYouUsername(_searchController.text);
    if (!isValidDiscYouUsername(query)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Введи от 3 до 24 символов: латинские буквы, цифры или _.'),
        ),
      );
      return;
    }
    setState(() {
      _searching = true;
    });
    try {
      final rows = await Supabase.instance.client.from('profiles')
          .select('id,username,display_name')
          .ilike('username', '%' + query + '%')
          .neq('id', _userId ?? '')
          .limit(25);
      if (!mounted) return;
      setState(() => _searchResults = rows.map<Map<String, dynamic>>((row) => row).toList());
      if (_searchResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Пользователи не найдены.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка поиска: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendFriendRequest(String receiverId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await Supabase.instance.client.from('friend_requests').insert({
        'sender_id': userId,
        'receiver_id': receiverId,
        'status': 'pending',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заявка в друзья отправлена.')),
      );
      await _loadAll();
      await _searchUsers();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().toLowerCase().contains('duplicate')
          ? 'Заявка этому пользователю уже отправлена.'
          : 'Не удалось отправить заявку. Возможно, вы уже друзья.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _respondToRequest(String requestId, bool accept) async {
    try {
      await Supabase.instance.client.from('friend_requests')
          .update({'status': accept ? 'accepted' : 'declined'})
          .eq('id', requestId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept ? 'Заявка принята. Вы теперь друзья!' : 'Заявка отклонена.')),
      );
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось обработать заявку: $error')),
        );
      }
    }
  }

  Future<void> _openChat(Map<String, dynamic> person) async {
    final userId = _userId;
    final friendId = person['id'] as String?;
    if (userId == null || friendId == null) return;
    final ids = [userId, friendId]..sort();
    try {
      final db = Supabase.instance.client;
      var conversation = await db.from('direct_conversations')
          .select('id,user_one,user_two')
          .eq('user_one', ids[0]).eq('user_two', ids[1]).maybeSingle();
      if (conversation == null) {
        try {
          conversation = await db.from('direct_conversations')
              .insert({
                'user_one': ids[0],
                'user_two': ids[1],
                'created_by': userId,
              })
              .select('id,user_one,user_two')
              .single();
        } catch (_) {
          conversation = await db.from('direct_conversations')
              .select('id,user_one,user_two')
              .eq('user_one', ids[0]).eq('user_two', ids[1]).single();
        }
      }
      await db.from('direct_conversation_user_state')
          .delete()
          .eq('conversation_id', conversation!['id'] as String)
          .eq('user_id', userId);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          conversationId: conversation!['id'] as String,
          otherName: (person['display_name'] as String?)?.isNotEmpty == true
              ? person['display_name'] as String
              : '@' + ((person['username'] as String?) ?? 'user'),
        ),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть чат: $error')),
        );
      }
    }
  }

  Future<void> _confirmDeleteChat(Map<String, dynamic> chat) async {
    var deleteForAll = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Удалить чат?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Переписка будет удалена из списка чатов.'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteForAll,
                activeColor: discYouPurple,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Удалить у всех?'),
                subtitle: const Text('Сообщения исчезнут у обоих собеседников.'),
                onChanged: (value) => setDialogState(() => deleteForAll = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    final conversationId = chat['id'] as String;
    try {
      if (deleteForAll) {
        await db.from('direct_conversations').delete().eq('id', conversationId);
      } else {
        await db.from('direct_conversation_user_state').upsert({
          'conversation_id': conversationId,
          'user_id': userId,
          'hidden_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'conversation_id,user_id');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(deleteForAll ? 'Чат удалён у обоих собеседников.' : 'Чат удалён только у тебя.'),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить чат: $error')),
      );
    }
  }

  Widget _personTile(Map<String, dynamic> person, {Widget? trailing, VoidCallback? onTap, bool showPresence = false}) {
    final name = (person['display_name'] as String?)?.trim();
    final username = person['username'] as String? ?? 'user';
    final userId = person['id'] as String?;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF39205F),
        child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
      ),
      title: Text(name?.isNotEmpty == true ? name! : '@' + username),
      subtitle: showPresence && userId != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
                _PresenceStatus(userId: userId),
              ],
            )
          : Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                const Text('ЛИЧНОЕ ОБЩЕНИЕ',
                  style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Найти по @username',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _searchUsers(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _searching ? null : _searchUsers,
                    icon: _searching
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.search),
                  ),
                ]),
                if (_searchResults.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('РЕЗУЛЬТАТЫ ПОИСКА', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._searchResults.map((person) {
                    final personId = person['id'] as String;
                    final alreadyFriend = _friends.any((friend) => friend['id'] == personId);
                    final outgoingPending = _outgoing.any((request) => request['receiver_id'] == personId);
                    final incomingRequest = _incoming.cast<Map<String, dynamic>?>().firstWhere(
                      (request) => request?['sender_id'] == personId,
                      orElse: () => null,
                    );
                    return _personTile(
                      person,
                      onTap: alreadyFriend ? () => _openChat(person) : null,
                      trailing: alreadyFriend
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : incomingRequest != null
                              ? TextButton(
                                  onPressed: () => _respondToRequest(incomingRequest['id'] as String, true),
                                  child: const Text('Принять'),
                                )
                              : outgoingPending
                                  ? const Text('Отправлено', style: TextStyle(color: Colors.white54))
                                  : IconButton(
                                      tooltip: 'Добавить в друзья',
                                      onPressed: () => _sendFriendRequest(personId),
                                      icon: const Icon(Icons.person_add_alt_1, color: discYouPurple),
                                    ),
                    );
                  }),
                ],
                if (_incoming.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Text('ЗАЯВКИ В ДРУЗЬЯ', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._incoming.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Принять',
                        onPressed: () => _respondToRequest(request['id'] as String, true),
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                      ),
                      IconButton(
                        tooltip: 'Отклонить',
                        onPressed: () => _respondToRequest(request['id'] as String, false),
                        icon: const Icon(Icons.close, color: Colors.redAccent),
                      ),
                    ]),
                  )),
                ],
                if (_outgoing.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('ОТПРАВЛЕННЫЕ ЗАЯВКИ', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                  ..._outgoing.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: const Text('Ожидание', style: TextStyle(color: Colors.white54)),
                  )),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  const Expanded(child: Text('ДРУЗЬЯ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  Text(_friends.length.toString(), style: const TextStyle(color: Colors.white54)),
                ]),
                if (_friends.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Пока нет друзей. Найди человека по @username и отправь заявку.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._friends.map((person) => _personTile(
                    person,
                    showPresence: true,
                    trailing: const Icon(Icons.chat_bubble_outline, color: discYouPurple),
                    onTap: () => _openChat(person),
                  )),
                const SizedBox(height: 22),
                const Text('ЛИЧНЫЕ ЧАТЫ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (_chats.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Здесь появятся переписки с друзьями.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._chats.map((chat) {
                    final person = chat['other_profile'] as Map<String, dynamic>;
                    return _personTile(
                      person,
                      showPresence: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Удалить чат',
                          onPressed: () => _confirmDeleteChat(chat),
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                      onTap: () => _openChat(person),
                    );
                  }),
              ],
            ),
    );
  }
}

bool isDiscYouUserOnline(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return false;
  final age = (now ?? DateTime.now().toUtc()).difference(lastSeen.toUtc());
  return age >= Duration.zero && age < const Duration(minutes: 2);
}

class _PresenceStatus extends StatefulWidget {
  const _PresenceStatus({required this.userId});

  final String userId;

  @override
  State<_PresenceStatus> createState() => _PresenceStatusState();
}

class _PresenceStatusState extends State<_PresenceStatus> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // Refresh locally so a friend switches to offline after the 2-minute
    // heartbeat timeout even when no further Realtime row update arrives.
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client
          .from('user_presence')
          .stream(primaryKey: ['user_id'])
          .eq('user_id', widget.userId),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        final raw = rows.isEmpty ? null : rows.first['last_seen_at'] as String?;
        final lastSeen = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
        final online = isDiscYouUserOnline(lastSeen);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: online ? const Color(0xFF35D07F) : Colors.white38,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              online ? 'В сети' : 'Не в сети',
              style: TextStyle(
                fontSize: 11,
                color: online ? const Color(0xFF35D07F) : Colors.white54,
              ),
            ),
          ],
        );
      },
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.conversationId,
    required this.otherName,
  });

  final String conversationId;
  final String otherName;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _calling = false;
  bool _sendingImage = false;
  bool _recordingVoice = false;
  bool _sendingVoice = false;
  String? _voiceRecordingPath;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  bool _initialMessageSnapshotLoaded = false;
  String? _lastObservedMessageId;
  final ImagePicker _imagePicker = ImagePicker();
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  final Set<String> _locallyDeletedMessageIds = <String>{};

  @override
  void initState() {
    super.initState();
    _activeDirectConversationId = widget.conversationId;
    _messageStream = Supabase.instance.client.from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: false);
  }

  @override
  void dispose() {
    if (_activeDirectConversationId == widget.conversationId) {
      _activeDirectConversationId = null;
    }
    _messageController.dispose();
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  Future<void> _startAudioCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations').select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id ? conversation['user_two'] as String : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' + DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({'conversation_id': widget.conversationId, 'caller_id': user.id, 'callee_id': calleeId, 'room_name': roomName, 'status': 'ringing'}).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke('livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) throw Exception('Не удалось получить токен звонка.');
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DiscYouCallScreen(room: room!, otherName: widget.otherName, callId: call['id'] as String)));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось начать звонок: $error')));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }


  Future<void> _startVideoCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations')
          .select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id
          ? conversation['user_two'] as String
          : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' +
          DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({
        'conversation_id': widget.conversationId,
        'caller_id': user.id,
        'callee_id': calleeId,
        'room_name': roomName,
        'call_type': 'video',
        'status': 'ringing',
      }).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke(
          'livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить токен видеозвонка.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String,
          data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room!, otherName: widget.otherName,
          callId: call['id'] as String,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать видеозвонок: $error')),
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _sendImage() async {
    if (_sendingImage || _sending) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2000,
      );
      if (picked == null || !mounted) return;
      final extension = picked.name.split('.').last.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'gif': 'image/gif',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются JPG, PNG, WEBP и GIF.')),
        );
        return;
      }
      final file = File(picked.path);
      if (await file.length() > 10 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Фото должно быть меньше 10 МБ.')),
        );
        return;
      }
      setState(() => _sendingImage = true);
      final path = '${widget.conversationId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await Supabase.instance.client.storage
          .from('direct-chat-images')
          .upload(path, file, fileOptions: FileOptions(contentType: mimeType));
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'photo:$path',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить фото: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }


  Future<void> _toggleVoiceRecording() async {
    if (_sendingVoice || _sending || _sendingImage) return;
    if (!_recordingVoice) {
      try {
        if (!await _voiceRecorder.hasPermission()) {
          throw Exception('Разреши DiscYou доступ к микрофону в настройках телефона.');
        }
        final path = '${Directory.systemTemp.path}/discyou_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
        await _voiceRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 24000),
          path: path,
        );
        if (!mounted) {
          await _voiceRecorder.cancel();
          return;
        }
        setState(() {
          _voiceRecordingPath = path;
          _recordingVoice = true;
        });
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось начать запись: $error')),
        );
      }
      return;
    }

    final localPath = _voiceRecordingPath;
    if (localPath == null) return;
    setState(() {
      _recordingVoice = false;
      _sendingVoice = true;
    });
    try {
      final stoppedPath = await _voiceRecorder.stop();
      final file = File(stoppedPath ?? localPath);
      if (!await file.exists()) throw Exception('Файл записи не найден.');
      final length = await file.length();
      if (length == 0) throw Exception('Запись получилась пустой.');
      if (length > 15 * 1024 * 1024) throw Exception('Голосовое сообщение больше 15 МБ.');
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Нужно войти в аккаунт.');
      final storagePath = '${widget.conversationId}/${user.id}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await Supabase.instance.client.storage.from('direct-chat-images').upload(
        storagePath,
        file,
        fileOptions: const FileOptions(contentType: 'audio/mp4', cacheControl: '3600'),
      );
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'voice:$storagePath',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить голосовое сообщение: $error')),
      );
    } finally {
      try {
        final file = File(localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (mounted) setState(() {
        _sendingVoice = false;
        _voiceRecordingPath = null;
      });
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (_sending || !isValidDiscYouMessage(content)) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': content,
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      _messageController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить сообщение: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _togglePinnedMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    final pinned = message['pinned_at'] != null;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      await Supabase.instance.client.from('direct_messages').update({
        'pinned_at': pinned ? null : DateTime.now().toUtc().toIso8601String(),
        'pinned_by': pinned ? null : userId,
      }).eq('id', id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить закрепление: $error')),
      );
    }
  }

  Future<void> _deleteDirectMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    try {
      await Supabase.instance.client.from('direct_messages')
          .delete().eq('id', id);
      if (mounted) {
        setState(() => _locallyDeletedMessageIds.add(id));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить сообщение: $error')),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.22), blurRadius: 12)],
            ),
            child: Center(child: Text(
              widget.otherName.trim().isEmpty ? '?' : widget.otherName.trim().characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
            )),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.otherName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const Text('Личный чат', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ],
          )),
        ]),
        actions: [
          IconButton(tooltip: 'Видеозвонок', onPressed: _calling ? null : _startVideoCall, icon: const Icon(Icons.videocam_rounded)),
          IconButton(tooltip: 'Аудиозвонок', onPressed: _calling ? null : _startAudioCall, icon: _calling ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.call_rounded)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _messageStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Ошибка загрузки сообщений: ' + snapshot.error.toString()));
              }
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final messages = [...snapshot.data!]
                ..removeWhere((message) => _locallyDeletedMessageIds.contains(message['id'] as String))
                ..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
              Map<String, dynamic>? pinnedMessage;
              for (final item in messages) {
                if (item['pinned_at'] != null) {
                  pinnedMessage = item;
                  break;
                }
              }
              if (messages.isNotEmpty) {
                final latest = messages.first;
                final latestId = latest['id'] as String?;
                final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                if (!_initialMessageSnapshotLoaded) {
                  _initialMessageSnapshotLoaded = true;
                  _lastObservedMessageId = latestId;
                } else if (latestId != null &&
                    latestId != _lastObservedMessageId &&
                    latest['sender_id'] != currentUserId) {
                  _lastObservedMessageId = latestId;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) SystemSound.play(SystemSoundType.click);
                  });
                }
              }
              if (messages.isEmpty) {
                return const Center(child: Text('Начни переписку с первым сообщением.'));
              }
              return Column(children: [
                if (pinnedMessage != null)
                  Material(
                    color: discYouSurface,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.white12)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.push_pin_rounded, color: Colors.amber, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('ЗАКРЕПЛЁННОЕ СООБЩЕНИЕ',
                              style: TextStyle(fontSize: 9, color: Colors.amber, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                            const SizedBox(height: 2),
                            Text((pinnedMessage['content'] as String).startsWith('photo:')
                                ? 'Фотография'
                                : (pinnedMessage['content'] as String).startsWith('voice:')
                                    ? 'Голосовое сообщение'
                                    : pinnedMessage['content'] as String,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Colors.white)),
                          ],
                        )),
                      ]),
                    ),
                  ),
                Expanded(child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final mine = message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
                  final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                  final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () async {
                        final content = message['content'] as String;
                        final pinned = message['pinned_at'] != null;
                        final action = await showModalBottomSheet<String>(
                          context: context,
                          backgroundColor: discYouSurface,
                          builder: (sheetContext) => SafeArea(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              ListTile(
                                leading: const Icon(Icons.push_pin_rounded, color: discYouPurple),
                                title: Text(pinned ? 'Открепить сообщение' : 'Закрепить сообщение'),
                                onTap: () => Navigator.pop(sheetContext, 'pin'),
                              ),
                              if (mine)
                                ListTile(
                                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  title: const Text('Удалить сообщение'),
                                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                                ),
                              if (!content.startsWith('photo:') && !content.startsWith('voice:'))
                                ListTile(
                                  leading: const Icon(Icons.copy_rounded),
                                  title: const Text('Копировать текст'),
                                  onTap: () => Navigator.pop(sheetContext, 'copy'),
                                ),
                            ]),
                          ),
                        );
                        if (!mounted || action == null) return;
                        if (action == 'pin') await _togglePinnedMessage(message);
                        if (action == 'delete') await _deleteDirectMessage(message);
                        if (action == 'copy') await Clipboard.setData(ClipboardData(text: content));
                      },
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: mine ? const LinearGradient(
                            begin: Alignment.topLeft, end: Alignment.bottomRight,
                            colors: [Color(0xFF713BC0), Color(0xFF39205F)],
                          ) : null,
                          color: mine ? null : discYouSurface,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(mine ? 18 : 5),
                            bottomRight: Radius.circular(mine ? 5 : 18),
                          ),
                          border: Border.all(color: mine ? discYouPurple.withOpacity(0.22) : Colors.white.withOpacity(0.045)),
                          boxShadow: mine ? [BoxShadow(color: discYouPurple.withOpacity(0.10), blurRadius: 14, offset: const Offset(0, 5))] : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message['pinned_at'] != null)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.push_pin_rounded, size: 12, color: Colors.amber),
                                  SizedBox(width: 4),
                                  Text('Закреплено', style: TextStyle(fontSize: 10, color: Colors.amber)),
                                ]),
                              ),
                            _DirectMessageContent(content: message['content'] as String),
                            const SizedBox(height: 4),
                            Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )),
              ]);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(children: [
              IconButton(
                tooltip: 'Отправить фотографию',
                onPressed: (_sendingImage || _sending || _recordingVoice || _sendingVoice) ? null : _sendImage,
                icon: _sendingImage
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded, color: discYouPurple),
              ),
              Expanded(child: TextField(
                enabled: !_recordingVoice && !_sendingVoice,
                onChanged: (_) => setState(() {}),
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(hintText: 'Написать сообщение…', counterText: ''),
                onSubmitted: (_) => _sendMessage(),
              )),
              const SizedBox(width: 8),
              if (_recordingVoice || (_messageController.text.trim().isEmpty && !_sendingVoice))
                IconButton.filled(
                  tooltip: _recordingVoice ? 'Остановить и отправить запись' : 'Записать голосовое сообщение',
                  onPressed: _sendingVoice ? null : _toggleVoiceRecording,
                  icon: _sendingVoice
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_recordingVoice ? Icons.stop_rounded : Icons.mic_rounded),
                )
              else
                IconButton.filled(
                  onPressed: _sending ? null : _sendMessage,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _DirectMessageContent extends StatelessWidget {
  const _DirectMessageContent({required this.content});
  final String content;

  @override
  Widget build(BuildContext context) {
    if (content.startsWith('voice:')) {
      return VoiceMessageContent(path: content.substring(6));
    }
    if (!content.startsWith('photo:')) return Text(content);
    final path = content.substring(6);
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('direct-chat-images')
          .createSignedUrl(path, 60 * 60 * 24 * 7),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Не удалось загрузить фотографию',
              style: TextStyle(color: Colors.white70));
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            snapshot.data!,
            width: 240,
            height: 240,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 220,
              height: 120,
              child: Center(child: Text('Фото временно недоступно')),
            ),
          ),
        );
      },
    );
  }
}

class DiscYouCallScreen extends StatefulWidget {
  const DiscYouCallScreen({super.key, required this.room, required this.otherName, required this.callId});
  final Room room;
  final String otherName;
  final String callId;

  @override
  State<DiscYouCallScreen> createState() => _DiscYouCallScreenState();
}

class _DiscYouCallScreenState extends State<DiscYouCallScreen> {
  bool _muted = false;
  bool _ending = false;
  bool _speakerOn = false;
  bool _polling = false;
  bool _disposed = false;
  String _status = 'Соединяем…';
  DateTime? _connectedAt;
  DateTime? _createdAt;
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_onRoomChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _ending) return;
      final connected = widget.room.remoteParticipants.isNotEmpty;
      if (connected && _connectedAt == null) {
        setState(() {
          _connectedAt = DateTime.now();
          _status = 'На связи';
        });
      } else if (!connected && _connectedAt == null && _status == 'Соединяем…') {
        setState(() => _status = 'Вызов…');
      }
      if (_connectedAt != null) {
        setState(() => _elapsedSeconds = DateTime.now().difference(_connectedAt!).inSeconds);
      }
      _refreshCallState();
    });
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  String get _formattedDuration {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final hours = _elapsedSeconds ~/ 3600;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _refreshCallState() async {
    if (_polling || _ending || _disposed) return;
    _polling = true;
    try {
      final row = await Supabase.instance.client
          .from('call_signals')
          .select('status,created_at')
          .eq('id', widget.callId)
          .maybeSingle();
      if (!mounted || row == null || _ending) return;
      final status = row['status'] as String? ?? 'ringing';
      _createdAt ??= DateTime.tryParse(row['created_at'] as String? ?? '');
      if (status == 'ringing' && _createdAt != null &&
          DateTime.now().difference(_createdAt!).inSeconds >= 60) {
        await Supabase.instance.client.from('call_signals').update({
          'status': 'missed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', widget.callId).eq('status', 'ringing');
        await _closeAfterRemoteEnd('Нет ответа');
        return;
      }
      if (status == 'declined') {
        await _closeAfterRemoteEnd('Звонок отклонён');
      } else if (status == 'missed') {
        await _closeAfterRemoteEnd('Пропущенный вызов');
      } else if (status == 'cancelled') {
        await _closeAfterRemoteEnd('Вызов отменён');
      } else if (status == 'ended') {
        await _closeAfterRemoteEnd('Звонок завершён');
      } else if (status == 'accepted' && _connectedAt == null && mounted) {
        setState(() => _status = 'Собеседник отвечает…');
      }
    } catch (error) {
      debugPrint('Call state refresh failed: $error');
    } finally {
      _polling = false;
    }
  }

  Future<void> _closeAfterRemoteEnd(String message) async {
    if (!mounted || _ending) return;
    setState(() {
      _ending = true;
      _status = message;
    });
    _ticker?.cancel();
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(next);
      if (mounted) setState(() => _speakerOn = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить громкую связь: $error')),
        );
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_ending) return;
    final enabled = widget.room.localParticipant?.isCameraEnabled() ?? false;
    try {
      await widget.room.localParticipant?.setCameraEnabled(!enabled);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось переключить камеру: $error')),
      );
    }
  }

  Future<void> _toggleMute() async {
    if (_ending) return;
    final next = !_muted;
    try {
      await widget.room.localParticipant?.setMicrophoneEnabled(!next);
      if (mounted) setState(() => _muted = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить микрофон: $error')),
        );
      }
    }
  }

  Future<void> _endCall() async {
    if (_ending) return;
    setState(() {
      _ending = true;
      _status = 'Завершаем звонок…';
    });
    _ticker?.cancel();
    final finalStatus = _connectedAt == null ? 'cancelled' : 'ended';
    try {
      await Supabase.instance.client.from('call_signals').update({
        'status': finalStatus,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.callId);
    } catch (error) {
      debugPrint('Could not update call status: $error');
    }
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disposed = true;
    widget.room.removeListener(_onRoomChanged);
    _ticker?.cancel();
    widget.room.disconnect();
    _stopCallForegroundService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initials = widget.otherName.trim().isEmpty
        ? '?'
        : widget.otherName.trim()[0].toUpperCase();
    final remoteParticipants = widget.room.remoteParticipants.values;
    final remoteVideoPublications = remoteParticipants
        .expand((participant) => participant.videoTrackPublications)
        .where((publication) => publication.subscribed && publication.track != null && !publication.isScreenShare)
        .toList();
    final localVideoPublications = widget.room.localParticipant?.videoTrackPublications
        .where((publication) => publication.track != null).toList() ?? [];
    return Scaffold(
      backgroundColor: discYouBackground,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF211238), Color(0xFF0B0814), Color(0xFF090711)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded, color: Colors.white54, size: 16),
                    const SizedBox(width: 8),
                    const Text('DiscYou · защищённый звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const Spacer(),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              const Spacer(),
              if (remoteVideoPublications.isNotEmpty)
                Container(
                  width: double.infinity,
                  height: 300,
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: VideoTrackRenderer(
                          remoteVideoPublications.first.track as VideoTrack,
                          fit: VideoViewFit.cover,
                        ),
                      ),
                      if (localVideoPublications.isNotEmpty)
                        Positioned(
                          right: 10, bottom: 10,
                          width: 94, height: 132,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: VideoTrackRenderer(
                              localVideoPublications.first.track as VideoTrack,
                              fit: VideoViewFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Container(
                  width: 142,
                  height: 142,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [discYouPurple, discYouPink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 42, spreadRadius: 8),
                    ],
                  ),
                  child: Center(
                    child: Text(initials,
                        style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(widget.otherName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(_connectedAt == null ? _status : _formattedDuration,
                  style: const TextStyle(fontSize: 17, color: Colors.white70)),
              const SizedBox(height: 8),
              if (_connectedAt != null)
                const Text('Соединение установлено',
                    style: TextStyle(color: Color(0xFF7BE0A2), fontSize: 12))
              else
                const Text('Ожидаем подключения собеседника',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              const Spacer(),
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallControl(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _muted ? 'Включить' : 'Микрофон',
                          active: _muted,
                          onTap: _ending ? null : _toggleMute,
                        ),
                        _CallControl(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'Динамик' : 'Наушник',
                          active: _speakerOn,
                          onTap: _ending ? null : _toggleSpeaker,
                        ),
                        _CallControl(
                          icon: widget.room.localParticipant?.isCameraEnabled() == true
                              ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: 'Камера',
                          active: widget.room.localParticipant?.isCameraEnabled() == true,
                          onTap: _ending ? null : _toggleCamera,
                        ),
                       ],
                    ),
                    const SizedBox(height: 26),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FloatingActionButton(
                        heroTag: 'discyou_end_call',
                        elevation: 0,
                        backgroundColor: Colors.redAccent,
                        onPressed: _ending ? null : _endCall,
                        child: const Icon(Icons.call_end_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Завершить звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: active ? discYouPurple.withOpacity(0.30) : Colors.white.withOpacity(0.09),
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            tooltip: disabledHint ?? label,
            iconSize: 27,
            padding: const EdgeInsets.all(18),
            icon: Icon(icon, color: onTap == null ? Colors.white30 : Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _ExploreCommunitiesTab extends StatefulWidget {
  const _ExploreCommunitiesTab();

  @override
  State<_ExploreCommunitiesTab> createState() => _ExploreCommunitiesTabState();
}

class _ExploreCommunitiesTabState extends State<_ExploreCommunitiesTab> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _communities;
  Set<String> _joinedIds = {};
  bool _joining = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return [];
    final memberships = await db.from('community_members')
        .select('community_id').eq('user_id', userId);
    _joinedIds = memberships.map<String>((row) => row['community_id'] as String).toSet();
    var request = db.from('communities').select('id,name,description');
    if (_query.trim().isNotEmpty) {
      request = request.ilike('name', '%${_query.trim()}%');
    }
    final rows = await request.order('created_at', ascending: false).limit(60);
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _search() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _joinByInvite() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Ввести код приглашения'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'Вставь код приглашения'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Вступить')),
        ],
      ),
    );
    final code = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;
    if (code.length < 16 || code.length > 64) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь код приглашения.')),
      );
      return;
    }
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.rpc(
        'join_community_by_invite',
        params: {'p_token': code},
      );
      if (!mounted) return;
      setState(() => _communities = _loadCommunities());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты вступил в сообщество по приглашению!')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось вступить: $error')),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _join(Map<String, dynamic> community) async {
    if (_joining) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.from('community_members').insert({
        'community_id': community['id'],
        'user_id': userId,
        'role': 'member',
      });
      if (!mounted) return;
      setState(() => _joinedIds.add(community['id'] as String));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты присоединился к сообществу!')),
      );
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().toLowerCase().contains('duplicate')
          ? 'Ты уже состоишь в этом сообществе.'
          : 'Не удалось присоединиться. Попробуй обновить список.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      await _search();
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _open(Map<String, dynamic> community) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CommunityDetailScreen(
        communityId: community['id'] as String,
        communityName: community['name'] as String,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ОТКРОЙ НОВЫЕ СООБЩЕСТВА',
            style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          const Text('Находи серверы по интересам, вступай и общайся в каналах.',
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _joining ? null : _joinByInvite,
            icon: const Icon(Icons.key_rounded),
            label: const Text('Ввести код приглашения'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Поиск сообществ',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (value) {
                _query = value;
                _search();
              },
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                _query = _searchController.text;
                _search();
              },
              icon: const Icon(Icons.search),
            ),
          ]),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _InfoPanel(
                  title: 'Не удалось загрузить каталог',
                  text: 'Обнови экран. Если ошибка повторится, проверь подключение.',
                );
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Сообщества не найдены',
                  text: 'Попробуй другое название или создай собственное сообщество.',
                );
              }
              return Column(children: items.map((community) {
                final joined = _joinedIds.contains(community['id']);
                final description = (community['description'] as String?) ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: joined
                        ? discYouPurple.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: joined ? () => _open(community) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF7543B8), Color(0xFF39205F)],
                              ),
                            ),
                            child: const Icon(Icons.groups_rounded, size: 28, color: Color(0xFFE9DCFF)),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(community['name'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 5),
                                Text(
                                  description.isEmpty ? 'Сообщество DiscYou' : description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.3),
                                ),
                                const SizedBox(height: 8),
                                if (joined)
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: Color(0xFF8CDBA5), size: 14),
                                      SizedBox(width: 5),
                                      Text('Вы участник', style: TextStyle(color: Color(0xFF8CDBA5), fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  )
                                else
                                  const Row(
                                    children: [
                                      Icon(Icons.public_rounded, color: Color(0xFFC7A6FF), size: 14),
                                      SizedBox(width: 5),
                                      Text('Открытое сообщество', style: TextStyle(color: Color(0xFFC7A6FF), fontSize: 11)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (joined)
                            const Icon(Icons.chevron_right_rounded, color: Colors.white54)
                          else
                            IconButton.filledTonal(
                              tooltip: 'Вступить',
                              onPressed: _joining ? null : () => _join(community),
                              icon: const Icon(Icons.add_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList());
            },
          ),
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

/// Interface preview only. No administrative actions are performed here.
class HostPanelPreview extends StatelessWidget {
  const HostPanelPreview({super.key});

  static const sections = <(IconData, String, String, String)>[
    (Icons.verified_rounded, 'Верификация', 'Выдача и снятие галочек',
      'Здесь будет список пользователей и статусы подтверждения аккаунтов.'),
    (Icons.manage_accounts_rounded, 'Администраторы', 'Управление ролями',
      'Здесь будет список команды DiscYou и назначенные роли HOST, ADMIN и MOD.'),
    (Icons.groups_rounded, 'Сообщества', 'Управление сообществами',
      'Здесь будет обзор сообществ, владельцев и обращений на модерацию.'),
    (Icons.campaign_rounded, 'Объявления', 'Официальные новости',
      'Здесь можно будет подготовить и опубликовать официальное объявление DiscYou.'),
    (Icons.bar_chart_rounded, 'Статистика', 'Данные приложения',
      'Здесь будут отображаться пользователи, сообщества и активность приложения.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Панель HOST')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_rounded, color: discYouPurple, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Центр управления DiscYou',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 6),
                        Text('Разделы панели подготовлены. Подключение серверных действий ещё не выполнено.',
                          style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final section in sections)
            Card(
              color: discYouSurface,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Icon(section.$1, color: discYouPurple, size: 28),
                title: Text(section.$2),
                subtitle: Text(section.$3),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HostPanelSectionPage(
                      icon: section.$1,
                      title: section.$2,
                      description: section.$4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HostPanelSectionPage extends StatelessWidget {
  const HostPanelSectionPage({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 52, color: discYouPurple),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: Colors.orangeAccent),
                      SizedBox(width: 8),
                      Text('Ожидает подключения сервера',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text('Этот экран уже добавлен в приложение, но пока не изменяет данные аккаунтов и не выдаёт права. Это будет подключено отдельно на серверной стороне.',
                    style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
).hasMatch(username);

bool isValidDiscYouEmail(String email) {
  final value = email.trim();
  final at = value.indexOf('@');
  if (at <= 0 || at != value.lastIndexOf('@') || value.contains(' ') || value.contains('\t')) {
    return false;
  }
  final local = value.substring(0, at);
  final domain = value.substring(at + 1);
  if (local.startsWith('.') || local.endsWith('.') || local.contains('..')) {
    return false;
  }
  final labels = domain.split('.');
  if (labels.length < 2 || labels.any((label) => label.isEmpty)) {
    return false;
  }
  for (final label in labels) {
    if (!RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(label) ||
        !RegExp(r'^[a-zA-Z0-9]').hasMatch(label) ||
        !RegExp(r'[a-zA-Z0-9]$').hasMatch(label)) {
      return false;
    }
  }
  return RegExp(r'^[a-zA-Z]{2,}$').hasMatch(labels.last);
}
bool isValidDiscYouPhone(String phone) =>
    RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(phone.trim());

bool isValidDiscYouMessage(String content) {
  final normalized = content.trim();
  return normalized.isNotEmpty && normalized.length <= 4000;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isAndroid) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      _firebaseReady = true;
    } catch (error) {
      debugPrint('Firebase initialization failed: $error');
    }
  }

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
        appBarTheme: const AppBarTheme(
          backgroundColor: discYouBackground,
          foregroundColor: Colors.white,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleTextStyle: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 72,
          backgroundColor: discYouSurface,
          indicatorColor: discYouPurple.withOpacity(0.24),
          labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            color: states.contains(WidgetState.selected) ? Colors.white : Colors.white54,
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          )),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF251A38),
          contentTextStyle: const TextStyle(color: Colors.white),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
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
        if (session != null) {
          return IncomingCallWatcher(child: const CommunityScreen());
        }
        return const WelcomeScreen();
      },
    );
  }
}

class IncomingCallWatcher extends StatefulWidget {
  const IncomingCallWatcher({super.key, required this.child});
  final Widget child;

  @override
  State<IncomingCallWatcher> createState() => _IncomingCallWatcherState();
}

class _IncomingCallWatcherState extends State<IncomingCallWatcher> with WidgetsBindingObserver {
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  Timer? _ringTimer;
  Timer? _presenceTimer;
  String? _activeCallId;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _publishPresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    _listenForCalls();
    _listenForDirectMessages();
    _setupPushNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAndroidNotifications());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _publishPresence();
      _presenceTimer ??= Timer.periodic(const Duration(seconds: 45), (_) => _publishPresence());
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  Future<void> _publishPresence() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      await Supabase.instance.client.from('user_presence').upsert({
        'user_id': user.id,
        'last_seen_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id');
    } catch (error) {
      debugPrint('Presence heartbeat failed: $error');
    }
  }

  Future<void> _setupPushNotifications() async {
    if (!_firebaseReady) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await messaging.getToken();
      if (token != null) await _savePushToken(token);
      _tokenRefreshSubscription = messaging.onTokenRefresh.listen(_savePushToken);
    } catch (error) {
      debugPrint('Firebase Messaging setup failed: $error');
    }
  }

  Future<void> _savePushToken(String token) async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('push_tokens').upsert({
        'token': token,
        'user_id': userId,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'token');
    } catch (error) {
      debugPrint('Push token registration failed: $error');
    }
  }

  RealtimeChannel? _directMessageChannel;

  void _listenForDirectMessages() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _directMessageChannel = db.channel('discyou-direct-messages-$userId')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'direct_messages',
        callback: (payload) {
          final message = payload.newRecord;
          if (message['sender_id'] == userId) return;
          if (message['conversation_id'] == _activeDirectConversationId) return;
          final content = message['content'] as String? ?? 'Новое сообщение';
          SystemSound.play(SystemSoundType.click);
          _showAndroidNotification('messageNotification', {
            'body': content.startsWith('photo:') ? 'Вам отправили фотографию' : content.startsWith('voice:') ? 'Вам отправили голосовое сообщение' : content,
          });
        },
      )
      .subscribe();
  }

  void _listenForCalls() {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    _subscription = db.from('call_signals')
        .stream(primaryKey: ['id'])
        .eq('callee_id', userId)
        .order('created_at')
        .listen((calls) {
      if (!mounted || _dialogOpen) return;
      final incoming = calls.where((c) => c['status'] == 'ringing').toList();
      if (incoming.isEmpty) return;
      final call = incoming.last;
      final id = call['id'] as String;
      if (_activeCallId == id) return;
      _activeCallId = id;
      _showIncomingCall(call);
    }, onError: (Object error) {
      debugPrint('Incoming call stream error: $error');
    });
  }

  Future<void> _showIncomingCall(Map<String, dynamic> call) async {
    if (!mounted || _dialogOpen) return;
    _dialogOpen = true;
    final db = Supabase.instance.client;
    final callerId = call['caller_id'] as String;
    var callerName = 'Пользователь DiscYou';
    try {
      final profile = await db.from('profiles')
          .select('display_name,username').eq('id', callerId).maybeSingle();
      if (profile != null) {
        callerName = (profile['display_name'] as String?)?.trim().isNotEmpty == true
            ? profile['display_name'] as String
            : '@${profile['username']}';
      }
    } catch (_) {}

    _ringTimer?.cancel();
    SystemSound.play(SystemSoundType.alert);
    _showAndroidNotification('incomingCallNotification', {'body': callerName});
    _ringTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      SystemSound.play(SystemSoundType.alert);
    });
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(call['call_type'] == 'video' ? 'Входящий видеозвонок' : 'Входящий аудиозвонок'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.call_rounded, color: discYouPurple, size: 52),
            const SizedBox(height: 14),
            Text(callerName, style: const TextStyle(fontSize: 18)),
            const SizedBox(height: 6),
            const Text('Звонит вам…', style: TextStyle(color: Colors.white60)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'reject'),
            child: const Text('Отклонить', style: TextStyle(color: Colors.redAccent)),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, 'accept'),
            icon: const Icon(Icons.call_rounded),
            label: const Text('Принять'),
          ),
        ],
      ),
    );
    _ringTimer?.cancel();
    _ringTimer = null;
    if (!mounted) return;
    try {
      if (action == 'accept') {
        await _acceptCall(call, callerName);
      } else {
        await db.from('call_signals').update({
          'status': 'declined',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', call['id']);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подключить звонок: $error')),
        );
      }
    } finally {
      _dialogOpen = false;
      _activeCallId = null;
    }
  }

  Future<void> _acceptCall(Map<String, dynamic> call, String callerName) async {
    final db = Supabase.instance.client;
    await db.from('call_signals').update({
      'status': 'accepted',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', call['id']);
    final response = await db.functions.invoke(
      'livekit-token', body: {'call_id': call['id']});
    if (response.status < 200 || response.status >= 300) {
      throw Exception('Сервер не выдал токен звонка.');
    }
    final data = response.data as Map<String, dynamic>;
    final room = Room();
    try {
      await room.connect(
        data['server_url'] as String,
        data['participant_token'] as String,
      );
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (call['call_type'] == 'video') {
        await room.localParticipant?.setCameraEnabled(true);
      }
      await _startCallForegroundService(callerName);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room,
          otherName: callerName,
          callId: call['id'] as String,
        ),
      ));
    } catch (_) {
      await room.disconnect();
      rethrow;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _ringTimer?.cancel();
    _subscription?.cancel();
    _tokenRefreshSubscription?.cancel();
    if (_directMessageChannel != null) {
      Supabase.instance.client.removeChannel(_directMessageChannel!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: Image.asset(
          'assets/discyou_icon.jpg',
          width: 78,
          height: 78,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(
            Icons.chat_bubble_rounded,
            size: 42,
            color: Colors.white,
          ),
        ),
      ),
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
  String _phoneE164 = '';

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
      _phoneE164.replaceAll(RegExp(r'[\s()-]'), '');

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
        if (!isValidDiscYouPhone(phone)) {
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
        if (isPhone && !isValidDiscYouPhone(identifier)) {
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
                      IntlPhoneField(
                        initialCountryCode: 'RU',
                        languageCode: 'ru',
                        disableLengthCheck: false,
                        invalidNumberMessage: 'Проверь номер телефона',
                        decoration: const InputDecoration(
                          hintText: 'Номер телефона',
                          prefixIcon: Icon(Icons.phone_outlined, color: Color(0xFFC7A6FF)),
                        ),
                        onChanged: (phone) {
                          _phoneE164 = phone.completeNumber;
                        },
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
      const _ExploreCommunitiesTab(),
      const _FriendsChatsTab(),
      _ProfileTab(username: _username, onSignOut: _signOut),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 18,
        title: Row(children: [
          Container(
            width: 34, height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 14)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset('assets/discyou_icon.jpg', fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.forum_rounded, size: 20)),
            ),
          ),
          const SizedBox(width: 11),
          const Text('DiscYou'),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(color: discYouPurple.withOpacity(0.16), borderRadius: BorderRadius.circular(8)),
            child: const Text('BETA', style: TextStyle(color: Color(0xFFD8BFFF), fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
          ),
        ]),
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Главная'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded), label: 'Обзор'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), selectedIcon: Icon(Icons.forum_rounded), label: 'Чаты'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person_rounded), label: 'Профиль'),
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
  String _displayName = 'Пользователь DiscYou';
  String _statusText = '';
  String? _avatarUrl;
  String? _bannerUrl;
  String _bio = '';
  String _pronouns = '';
  String _profilePrimaryColor = '#171126';
  String _profileColor = '#9B5CFF';
  Map<String, dynamic> _socialLinks = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _username = widget.username;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('username,display_name,status_text,avatar_url,bio,banner_url,profile_color,profile_primary_color,pronouns,social_links')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted || profile == null) return;
      setState(() {
        final username = profile['username'];
        final name = profile['display_name'];
        if (username is String && username.isNotEmpty) _username = '@' + username;
        if (name is String && name.isNotEmpty) _displayName = name;
        final status = profile['status_text'];
        if (status is String) _statusText = status;
        final avatar = profile['avatar_url'];
        if (avatar is String && avatar.isNotEmpty) _avatarUrl = avatar;
        else _avatarUrl = null;
        final banner = profile['banner_url'];
        _bannerUrl = banner is String && banner.isNotEmpty ? banner : null;
        _bio = profile['bio'] as String? ?? '';
        _pronouns = profile['pronouns'] as String? ?? '';
        _profilePrimaryColor = profile['profile_primary_color'] as String? ?? '#171126';
        _profileColor = profile['profile_color'] as String? ?? '#9B5CFF';
        final links = profile['social_links'];
        _socialLinks = links is Map ? Map<String, dynamic>.from(links) : {};
        if ((name is! String || name.isEmpty)
            && user.userMetadata?['display_name'] is String) {
          _displayName = user.userMetadata!['display_name'] as String;
        }
      });
    } catch (error) {
      debugPrint('Profile load failed: $error');
    }
  }

  Future<void> _changeAvatar() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Аватар должен быть меньше 5 МБ.')),
        );
        return;
      }
      final pickedName = picked.name.toLowerCase();
      final extension = pickedName.endsWith('.png') ? 'png'
        : pickedName.endsWith('.webp') ? 'webp' : 'jpg';
      final contentType = extension == 'png' ? 'image/png'
        : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-avatars').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-avatars').getPublicUrl(path);
      await Supabase.instance.client.from('profiles')
        .update({'avatar_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _avatarUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аватар обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить аватар: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changeBanner() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || _saving) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 86,
        maxWidth: 2400,
        maxHeight: 1200,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Баннер должен быть меньше 5 МБ.')),
        );
        return;
      }
      final name = picked.name.toLowerCase();
      final extension = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
      final mime = extension == 'png' ? 'image/png' : extension == 'webp' ? 'image/webp' : 'image/jpeg';
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      setState(() => _saving = true);
      await Supabase.instance.client.storage.from('profile-banners').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false),
      );
      final url = Supabase.instance.client.storage.from('profile-banners').getPublicUrl(path);
      await Supabase.instance.client.from('profiles').update({'banner_url': url}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _bannerUrl = url);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Баннер профиля обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обновить баннер: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editProfileSettings() async {
    final displayNameController = TextEditingController(text: _displayName);
    final pronounsController = TextEditingController(text: _pronouns);
    final bioController = TextEditingController(text: _bio);
    final websiteController = TextEditingController(text: _socialLinks['website'] as String? ?? '');
    final instagramController = TextEditingController(text: _socialLinks['instagram'] as String? ?? '');
    final youtubeController = TextEditingController(text: _socialLinks['youtube'] as String? ?? '');
    final tiktokController = TextEditingController(text: _socialLinks['tiktok'] as String? ?? '');
    var selectedColor = _profileColor;
    var selectedPrimaryColor = _profilePrimaryColor;
    const colors = <String, Color>{
      '#9B5CFF': Color(0xFF9B5CFF),
      '#E45BFF': Color(0xFFE45BFF),
      '#3B82F6': Color(0xFF3B82F6),
      '#22C55E': Color(0xFF22C55E),
      '#F59E0B': Color(0xFFF59E0B),
      '#EC4899': Color(0xFFEC4899),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Настройки профиля'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: displayNameController,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'Отображаемое имя'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pronounsController,
                    maxLength: 32,
                    decoration: const InputDecoration(labelText: 'Местоимения', hintText: 'Например: он/его'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: Color(int.parse(selectedPrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Color(int.parse(selectedColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.85), width: 2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          CircleAvatar(
                            radius: 21,
                            backgroundColor: discYouSurface,
                            backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                            child: _avatarUrl == null ? const Icon(Icons.person, color: Colors.white70) : null,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: displayNameController,
                                builder: (context, value, _) => Text(
                                  value.text.trim().isEmpty ? _displayName : value.text,
                                  style: const TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(_username, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                            ],
                          )),
                          const Icon(Icons.visibility_outlined, color: Colors.white54, size: 18),
                        ]),
                        const SizedBox(height: 10),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: bioController,
                          builder: (context, value, _) => Text(
                            value.text.trim().isEmpty ? 'Предпросмотр раздела «Обо мне»' : value.text,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextField(
                    controller: bioController,
                    maxLength: 190,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Обо мне', hintText: 'Расскажи о себе'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: websiteController, keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Сайт', hintText: 'https://example.com')),
                  const SizedBox(height: 10),
                  TextField(controller: instagramController,
                    decoration: const InputDecoration(labelText: 'Instagram', hintText: '@username или ссылка')),
                  const SizedBox(height: 10),
                  TextField(controller: youtubeController,
                    decoration: const InputDecoration(labelText: 'YouTube', hintText: 'Ссылка на канал')),
                  const SizedBox(height: 10),
                  TextField(controller: tiktokController,
                    decoration: const InputDecoration(labelText: 'TikTok', hintText: '@username или ссылка')),
                  const SizedBox(height: 16),
                  const Align(alignment: Alignment.centerLeft, child: Text('Основной цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedPrimaryColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedPrimaryColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedPrimaryColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Align(alignment: Alignment.centerLeft, child: Text('Акцентный цвет')),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: colors.entries.map((entry) => InkWell(
                      onTap: () => setDialogState(() => selectedColor = entry.key),
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selectedColor == entry.key ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: selectedColor == entry.key
                            ? const Icon(Icons.check, color: Colors.white, size: 20)
                            : null,
                      ),
                    )).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
      youtubeController.dispose(); tiktokController.dispose();
      return;
    }
    final links = <String, String>{
      if (websiteController.text.trim().isNotEmpty) 'website': websiteController.text.trim(),
      if (instagramController.text.trim().isNotEmpty) 'instagram': instagramController.text.trim(),
      if (youtubeController.text.trim().isNotEmpty) 'youtube': youtubeController.text.trim(),
      if (tiktokController.text.trim().isNotEmpty) 'tiktok': tiktokController.text.trim(),
    };
    final displayName = displayNameController.text.trim();
    final pronouns = pronounsController.text.trim();
    final bio = bioController.text.trim();
    displayNameController.dispose(); pronounsController.dispose(); bioController.dispose(); websiteController.dispose(); instagramController.dispose();
    youtubeController.dispose(); tiktokController.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      if (displayName.length < 2 || displayName.length > 40) {
        throw Exception('Отображаемое имя должно содержать от 2 до 40 символов.');
      }
      await Supabase.instance.client.from('profiles').update({
        'display_name': displayName,
        'pronouns': pronouns,
        'bio': bio,
        'social_links': links,
        'profile_color': selectedColor,
        'profile_primary_color': selectedPrimaryColor,
      }).eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': displayName}),
      );
      if (!mounted) return;
      setState(() {
        _displayName = displayName;
        _pronouns = pronouns;
        _bio = bio;
        _socialLinks = links;
        _profileColor = selectedColor;
        _profilePrimaryColor = selectedPrimaryColor;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Настройки профиля сохранены.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить профиль: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: _displayName);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Изменить имя'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(hintText: 'Отображаемое имя'),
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
    final name = controller.text.trim();
    controller.dispose();
    if (name.length < 2 || name.length > 40) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя должно содержать от 2 до 40 символов.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена. Войди снова.');
      await Supabase.instance.client
          .from('profiles')
          .update({'display_name': name})
          .eq('id', user.id);
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'display_name': name}),
      );
      if (!mounted) return;
      setState(() => _displayName = name);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Имя обновлено.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить имя: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editStatus() async {
    final controller = TextEditingController(text: _statusText);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Мой статус'),
        content: TextField(
          controller: controller, autofocus: true, maxLength: 80,
          decoration: const InputDecoration(hintText: 'Например: На связи 💜'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (confirmed != true || !mounted) { controller.dispose(); return; }
    final status = controller.text.trim();
    controller.dispose();
    setState(() => _saving = true);
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Сессия завершена.');
      await Supabase.instance.client.from('profiles').update({'status_text': status}).eq('id', user.id);
      if (!mounted) return;
      setState(() => _statusText = status);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Статус обновлён.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить статус: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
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
        const SnackBar(content: Text('Username: 3–24 символа, только a-z, 0-9 и _.')),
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
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(data: {'username': username}),
      );
      if (!mounted) return;
      setState(() => _username = '@' + username);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username обновлён.')),
      );
    } catch (error) {
      if (!mounted) return;
      final details = error.toString().toLowerCase();
      final message = details.contains('duplicate') || details.contains('23505')
          ? 'Этот username уже занят.'
          : 'Не удалось изменить username. Проверь подключение и попробуй снова.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final extraAchievementFlags = <bool>[
      _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
      _username.trim().isNotEmpty,
      _statusText.trim().isNotEmpty,
      _pronouns.trim().isNotEmpty,
      _profileColor != '#9B5CFF',
      _profilePrimaryColor != '#171126',
      _socialLinks.length >= 2,
      (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
      (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
      _bio.trim().length >= 50,
      _bio.trim().length >= 120,
      _bio.trim().isNotEmpty && _bio.trim().length <= 80,
      _avatarUrl != null && _bannerUrl != null,
      _avatarUrl != null && _bio.trim().isNotEmpty,
      _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
      _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
      _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
      _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
    ];
    final earnedAchievementCount =
        1 + (_avatarUrl != null ? 1 : 0) + (_bio.trim().isNotEmpty ? 1 : 0) +
        (_bannerUrl != null ? 1 : 0) + (_socialLinks.isNotEmpty ? 1 : 0) +
        extraAchievementFlags.where((earned) => earned).length;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: _saving ? null : _changeBanner,
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 118,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Color(int.parse(_profilePrimaryColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.72),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Color(int.parse(_profileColor.replaceFirst('#', ''), radix: 16) | 0xFF000000).withOpacity(0.65),
                    width: 2,
                  ),
                  image: _bannerUrl == null ? null : DecorationImage(
                    image: NetworkImage(_bannerUrl!), fit: BoxFit.cover,
                  ),
                ),
                child: _bannerUrl == null
                    ? const Center(child: Text('Добавить баннер профиля', style: TextStyle(color: Colors.white70)))
                    : Align(
                        alignment: Alignment.bottomRight,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                            child: const Padding(
                              padding: EdgeInsets.all(7),
                              child: Icon(Icons.edit, size: 18, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: const Color(0xFF39205F),
                  backgroundImage: _avatarUrl == null ? null : NetworkImage(_avatarUrl!),
                  child: _avatarUrl == null
                    ? const Icon(Icons.person, size: 46, color: Color(0xFFD8BFFF))
                    : null,
                ),
                Material(
                  color: discYouPurple,
                  shape: const CircleBorder(),
                  child: IconButton(
                    tooltip: 'Изменить аватар',
                    onPressed: _saving ? null : _changeAvatar,
                    icon: const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Твой профиль',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_displayName,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(_username,
              style: const TextStyle(color: Color(0xFFC7A6FF), fontSize: 16)),
            if (_pronouns.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(_pronouns, style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
            if (_bio.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_bio, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, height: 1.4)),
            ],
            if (_socialLinks.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: _socialLinks.keys.map((key) => Chip(
                  avatar: const Icon(Icons.link, size: 15),
                  label: Text(key),
                  visualDensity: VisualDensity.compact,
                )).toList(),
              ),
            ],
            const SizedBox(height: 18),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: discYouSurface,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  ),
                  builder: (sheetContext) => SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC857)),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Достижения', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
                            Text('$earnedAchievementCount/25', style: const TextStyle(color: Colors.white70)),
                            IconButton(onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                          ]),
                          const Text('Листай влево, чтобы увидеть остальные достижения', style: TextStyle(color: Colors.white60)),
                          const SizedBox(height: 12),
                          _AchievementGallery(
                            children: <Widget>[
                _ProfileAchievement(
                  icon: Icons.rocket_launch_rounded,
                  title: 'Первый шаг',
                  description: 'Создан аккаунт DiscYou',
                  earned: true,
                  color: const Color(0xFFFFC857),
                ),
                _ProfileAchievement(
                  icon: Icons.account_circle_rounded,
                  title: 'Лицо профиля',
                  description: 'Добавлен аватар',
                  earned: _avatarUrl != null,
                  color: const Color(0xFF9B5CFF),
                ),
                _ProfileAchievement(
                  icon: Icons.edit_note_rounded,
                  title: 'Открытая книга',
                  description: 'Заполнено «Обо мне»',
                  earned: _bio.trim().isNotEmpty,
                  color: const Color(0xFF3B82F6),
                ),
                _ProfileAchievement(
                  icon: Icons.wallpaper_rounded,
                  title: 'Своя атмосфера',
                  description: 'Установлен баннер',
                  earned: _bannerUrl != null,
                  color: const Color(0xFFE45BFF),
                ),
                _ProfileAchievement(
                  icon: Icons.public_rounded,
                  title: 'На связи',
                  description: 'Добавлена соцсеть или сайт',
                  earned: _socialLinks.isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.badge_rounded,
                  title: 'Имя выбрано',
                  description: 'Установлено отображаемое имя',
                  earned: _displayName.trim().isNotEmpty && _displayName != 'Пользователь DiscYou',
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.alternate_email_rounded,
                  title: 'Свой адрес',
                  description: 'Указан username',
                  earned: _username.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.mood_rounded,
                  title: 'На виду',
                  description: 'Установлен статус',
                  earned: _statusText.trim().isNotEmpty,
                  color: const Color(0xFFF59E0B),
                ),
                _ProfileAchievement(
                  icon: Icons.person_pin_rounded,
                  title: 'Самоопределение',
                  description: 'Добавлены местоимения',
                  earned: _pronouns.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.palette_rounded,
                  title: 'Новый оттенок',
                  description: 'Изменён цвет акцента',
                  earned: _profileColor != '#9B5CFF',
                  color: const Color(0xFFEC4899),
                ),
                _ProfileAchievement(
                  icon: Icons.dark_mode_rounded,
                  title: 'Своя глубина',
                  description: 'Изменён основной цвет',
                  earned: _profilePrimaryColor != '#171126',
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.link_rounded,
                  title: 'Связи крепнут',
                  description: 'Добавлены две ссылки',
                  earned: _socialLinks.length >= 2,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.language_rounded,
                  title: 'Свой сайт',
                  description: 'Добавлен сайт',
                  earned: (_socialLinks['website'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF22C55E),
                ),
                _ProfileAchievement(
                  icon: Icons.camera_alt_rounded,
                  title: 'Instagram',
                  description: 'Добавлен Instagram',
                  earned: (_socialLinks['instagram'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.smart_display_rounded,
                  title: 'В эфире',
                  description: 'Добавлен YouTube',
                  earned: (_socialLinks['youtube'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFFEF4444),
                ),
                _ProfileAchievement(
                  icon: Icons.music_note_rounded,
                  title: 'В тренде',
                  description: 'Добавлен TikTok',
                  earned: (_socialLinks['tiktok'] as String? ?? '').trim().isNotEmpty,
                  color: const Color(0xFF67E8F9),
                ),
                _ProfileAchievement(
                  icon: Icons.article_rounded,
                  title: 'Есть что сказать',
                  description: 'Описание от 50 символов',
                  earned: _bio.trim().length >= 50,
                  color: const Color(0xFF60A5FA),
                ),
                _ProfileAchievement(
                  icon: Icons.menu_book_rounded,
                  title: 'Открытая история',
                  description: 'Описание от 120 символов',
                  earned: _bio.trim().length >= 120,
                  color: const Color(0xFF818CF8),
                ),
                _ProfileAchievement(
                  icon: Icons.short_text_rounded,
                  title: 'Краткость',
                  description: 'Короткое описание профиля',
                  earned: _bio.trim().isNotEmpty && _bio.trim().length <= 80,
                  color: const Color(0xFFFBBF24),
                ),
                _ProfileAchievement(
                  icon: Icons.photo_library_rounded,
                  title: 'Полный образ',
                  description: 'Есть аватар и баннер',
                  earned: _avatarUrl != null && _bannerUrl != null,
                  color: const Color(0xFFE879F9),
                ),
                _ProfileAchievement(
                  icon: Icons.face_retouching_natural_rounded,
                  title: 'Знакомство',
                  description: 'Аватар и описание заполнены',
                  earned: _avatarUrl != null && _bio.trim().isNotEmpty,
                  color: const Color(0xFF38BDF8),
                ),
                _ProfileAchievement(
                  icon: Icons.contact_page_rounded,
                  title: 'Визитка',
                  description: 'Имя, описание и ссылка заполнены',
                  earned: _displayName.trim().isNotEmpty && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFF34D399),
                ),
                _ProfileAchievement(
                  icon: Icons.brush_rounded,
                  title: 'Дизайнер',
                  description: 'Изменены оба цвета профиля',
                  earned: _profileColor != '#9B5CFF' && _profilePrimaryColor != '#171126',
                  color: const Color(0xFFF472B6),
                ),
                _ProfileAchievement(
                  icon: Icons.verified_user_rounded,
                  title: 'Всё о себе',
                  description: 'Заполнены статус и местоимения',
                  earned: _pronouns.trim().isNotEmpty && _statusText.trim().isNotEmpty,
                  color: const Color(0xFFA78BFA),
                ),
                _ProfileAchievement(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Профиль мечты',
                  description: 'Заполнены все основные поля',
                  earned: _avatarUrl != null && _bannerUrl != null && _bio.trim().isNotEmpty && _socialLinks.isNotEmpty,
                  color: const Color(0xFFFFC857),
                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: discYouPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                icon: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFD166)),
                label: Text('Достижения  •  $earnedAchievementCount/25', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: discYouPurple.withOpacity(0.28)),
              ),
              child: Row(children: [
                const Icon(Icons.brightness_1_rounded, size: 9, color: discYouPink),
                const SizedBox(width: 9),
                Expanded(child: Text(_statusText.isEmpty ? 'Добавь свой статус' : _statusText,
                  style: TextStyle(color: _statusText.isEmpty ? Colors.white54 : Colors.white))),
                IconButton(
                  tooltip: 'Изменить статус',
                  onPressed: _saving ? null : _editStatus,
                  icon: const Icon(Icons.edit_rounded, color: discYouPurple, size: 19),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            _ProfileActionButton(
              onPressed: _saving ? null : _editProfileSettings,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Настроить профиль'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editDisplayName,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Изменить имя'),
            ),
            _ProfileActionButton(
              onPressed: _saving ? null : _editUsername,
              icon: const Icon(Icons.alternate_email),
              label: const Text('Изменить username'),
            ),
            if (_username == '@discyou_official')
              _ProfileActionButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HostPanelPreview()),
                ),
                icon: const Icon(Icons.admin_panel_settings_rounded),
                label: const Text('Панель HOST'),
              ),
            const SizedBox(height: 8),
            _ProfileActionButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Документы DiscYou'),
            ),
            const SizedBox(height: 8),
            _ProfileActionButton(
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


class _ProfileActionButton extends StatelessWidget {
  const _ProfileActionButton({required this.onPressed, required this.icon, required this.label});
  final VoidCallback? onPressed;
  final Widget icon;
  final Widget label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: icon,
          label: label,
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFD8BFFF),
            backgroundColor: const Color(0xFF211832),
            side: const BorderSide(color: Color(0xFF7044A9)),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
      ),
    );
  }
}


// A visible scrollbar makes the horizontal collection discoverable.
class _AchievementGallery extends StatefulWidget {
  const _AchievementGallery({required this.children});
  final List<Widget> children;

  @override
  State<_AchievementGallery> createState() => _AchievementGalleryState();
}

class _AchievementGalleryState extends State<_AchievementGallery> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 204,
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 12, right: 4),
          itemCount: widget.children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, index) => widget.children[index],
        ),
      ),
    );
  }
}

class _ProfileAchievement extends StatelessWidget {
  const _ProfileAchievement({
    required this.icon,
    required this.title,
    required this.description,
    required this.earned,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool earned;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: earned ? color.withOpacity(0.13) : discYouSurface.withOpacity(0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: earned ? color.withOpacity(0.75) : Colors.white12,
          width: earned ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 25, color: earned ? color : Colors.white30),
              const Spacer(),
              Icon(
                earned ? Icons.check_circle_rounded : Icons.lock_rounded,
                size: 16,
                color: earned ? color : Colors.white30,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(title, style: TextStyle(
            fontWeight: FontWeight.w800,
            color: earned ? Colors.white : Colors.white54,
          )),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(
            fontSize: 11,
            color: Colors.white54,
            height: 1.25,
          )),
          const SizedBox(height: 6),
          Text(
            earned ? 'Получено' : 'Не получено',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: earned ? color : Colors.white30,
            ),
          ),
        ],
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
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                colors: [Color(0xFF51277D), Color(0xFF28183F), Color(0xFF171126)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                stops: [0, 0.58, 1],
              ),
              border: Border.all(color: discYouPurple.withOpacity(0.42)),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.13), blurRadius: 30, offset: const Offset(0, 12))],
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.auto_awesome_rounded, color: Color(0xFFE7CFFF), size: 16),
                  SizedBox(width: 7),
                  Text('ТВОЁ ПРОСТРАНСТВО', style: TextStyle(color: Color(0xFFE7CFFF), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1.6)),
                ]),
                SizedBox(height: 14),
                Text('Найди своих.', style: TextStyle(fontSize: 30, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
                SizedBox(height: 10),
                Text('Создавай сообщества, общайся и делись тем, что важно.', style: TextStyle(color: Colors.white70, height: 1.45, fontSize: 14)),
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
  late Future<List<Map<String, dynamic>>> _members;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _channels = _loadChannels();
    _members = _loadMembers();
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

  Future<List<Map<String, dynamic>>> _loadMembers() async {
    final supabase = Supabase.instance.client;
    final memberships = await supabase.from('community_members')
      .select('user_id,role,joined_at')
      .eq('community_id', widget.communityId)
      .order('joined_at');
    final rows = memberships.map<Map<String, dynamic>>((row) => row).toList();
    if (rows.isEmpty) return rows;
    final userIds = rows.map((row) => row['user_id'] as String).toList();
    final profiles = await supabase.from('profiles')
      .select('id,username,display_name,avatar_url,status_text')
      .inFilter('id', userIds);
    final byId = <String, Map<String, dynamic>>{
      for (final profile in profiles) profile['id'] as String: profile,
    };
    return rows.map((row) => {
      ...row,
      'profile': byId[row['user_id']] ?? <String, dynamic>{},
    }).toList();
  }

  Future<void> _createInvite() async {
    try {
      final token = await Supabase.instance.client.rpc(
        'create_community_invite',
        params: {'p_community_id': widget.communityId},
      );
      if (!mounted) return;
      final code = token.toString();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Приглашение в сообщество'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Передай этот код другу. Он сможет вступить в сообщество. Код действует 7 дней.'),
              const SizedBox(height: 14),
              SelectableText(
                code,
                style: const TextStyle(color: Color(0xFFD8BFFF), fontWeight: FontWeight.bold, letterSpacing: 1.1),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Закрыть'),
            ),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!mounted) return;
                Navigator.pop(dialogContext);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Код приглашения скопирован.')),
                );
              },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Копировать'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось создать приглашение: $error')),
      );
    }
  }

  Future<void> _removeMember(String userId, String displayName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить участника?'),
        content: Text('Пользователь «$displayName» будет удалён из сообщества.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await Supabase.instance.client.rpc(
        'remove_community_member',
        params: {
          'p_community_id': widget.communityId,
          'p_target_user_id': userId,
        },
      );
      if (!mounted) return;
      setState(() => _members = _loadMembers());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник удалён.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить участника: $error')),
      );
    }
  }

  Future<void> _showAddMemberDialog() async {
    final usernameController = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Добавить участника'),
        content: TextField(
          controller: usernameController,
          autofocus: true,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(
            labelText: '@username',
            hintText: 'Например, alex_123',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              dialogContext, usernameController.text.trim().replaceFirst('@', ''),
            ),
            child: const Text('Добавить'),
          ),
        ],
      ),
    );
    usernameController.dispose();
    if (username == null || !mounted) return;
    if (!isValidDiscYouUsername(username.toLowerCase())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь @username: 3–24 символа, латиница, цифры или _')),
      );
      return;
    }
    try {
      final result = await Supabase.instance.client.rpc(
        'add_community_member_by_username',
        params: {
          'p_community_id': widget.communityId,
          'p_username': username.toLowerCase(),
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result?.toString() ?? 'Участник добавлен.')),
      );
      setState(() {
        _channels = _loadChannels();
        _members = _loadMembers();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить участника: $error')),
      );
    }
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
            tooltip: 'Создать приглашение',
            onPressed: _createInvite,
            icon: const Icon(Icons.link_rounded),
          ),
          IconButton(
            tooltip: 'Добавить участника',
            onPressed: _showAddMemberDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded),
          ),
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 42, color: Colors.white54),
                    const SizedBox(height: 12),
                    const Text('Не удалось загрузить каналы'),
                    const SizedBox(height: 8),
                    Text(snapshot.error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _channels = _loadChannels();
                        _members = _loadMembers();
                      }),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }
          final channels = snapshot.data ?? [];
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _channels = _loadChannels();
                _members = _loadMembers();
              });
              await Future.wait([_channels, _members]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF482477), Color(0xFF211536), Color(0xFF171320)],
                    ),
                    border: Border.all(color: discYouPurple.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(Icons.groups_rounded, size: 32, color: Color(0xFFE6D5FF)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.communityName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 5),
                            const Text('Пространство для общения и общих интересов',
                              style: TextStyle(color: Colors.white70, fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Icon(Icons.forum_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('КАНАЛЫ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    Text('${channels.length}',
                      style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.w600)),
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Создать канал',
                      onPressed: _creating ? null : _showCreateChannelDialog,
                      icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (channels.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    decoration: BoxDecoration(
                      color: discYouSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.tag_rounded, size: 36, color: Color(0xFFC7A6FF)),
                        const SizedBox(height: 10),
                        const Text('Пока нет каналов',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 5),
                        const Text('Создай первый канал, чтобы участники могли начать общаться.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12)),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _creating ? null : _showCreateChannelDialog,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Создать канал'),
                        ),
                      ],
                    ),
                  )
                else
                  ...channels.map((channel) {
                    final name = channel['name'] as String? ?? 'Канал';
                    final description = (channel['description'] as String?) ?? '';
                    return Card(
                      color: discYouSurface,
                      elevation: 0,
                      margin: const EdgeInsets.only(bottom: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF39205F),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF)),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          description.isEmpty ? 'Общий текстовый канал' : description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChannelChatScreen(
                            channelId: channel['id'] as String,
                            channelName: name,
                          ),
                        )),
                      ),
                    );
                  }),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(Icons.people_alt_rounded, color: Color(0xFFC7A6FF), size: 19),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('УЧАСТНИКИ',
                        style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.3)),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Добавить участника',
                      onPressed: _showAddMemberDialog,
                      icon: const Icon(Icons.person_add_alt_1_rounded, color: Color(0xFFD8BFFF)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                FutureBuilder<List<Map<String, dynamic>>>(
                  future: _members,
                  builder: (context, memberSnapshot) {
                    if (memberSnapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(18),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (memberSnapshot.hasError) {
                      return Card(
                        color: discYouSurface,
                        child: ListTile(
                          leading: const Icon(Icons.people_outline),
                          title: const Text('Не удалось загрузить участников'),
                          trailing: IconButton(
                            tooltip: 'Повторить',
                            onPressed: () => setState(() => _members = _loadMembers()),
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ),
                      );
                    }
                    final members = memberSnapshot.data ?? [];
                    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                    final currentMember = members.where((m) => m['user_id'] == currentUserId).toList();
                    final myRole = currentMember.isEmpty ? null : currentMember.first['role'] as String?;
                    return Container(
                      decoration: BoxDecoration(
                        color: discYouSurface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: true,
                        shape: const RoundedRectangleBorder(),
                        collapsedShape: const RoundedRectangleBorder(),
                        leading: const Icon(Icons.people_alt_rounded, color: Color(0xFFD8BFFF)),
                        title: Text('Все участники · ${members.length}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Состав сообщества',
                          style: TextStyle(color: Colors.white54, fontSize: 11)),
                        children: members.map((member) {
                          final profile = member['profile'] as Map<String, dynamic>;
                          final username = profile['username'] as String?;
                          final displayName = profile['display_name'] as String?;
                          final title = (displayName != null && displayName.isNotEmpty)
                            ? displayName : (username != null ? '@$username' : 'Пользователь');
                          final role = member['role'] as String? ?? 'member';
                          final roleLabel = role == 'owner' ? 'Владелец'
                            : role == 'moderator' ? 'Модератор' : 'Участник';
                          final avatarUrl = profile['avatar_url'] as String?;
                          final canRemove = currentUserId != null
                            && member['user_id'] != currentUserId
                            && role != 'owner'
                            && (myRole == 'owner' || (myRole == 'moderator' && role == 'member'));
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
                                ? NetworkImage(avatarUrl) : null,
                              child: avatarUrl == null || avatarUrl.isEmpty
                                ? const Icon(Icons.person_outline, size: 18) : null,
                            ),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(username == null ? roleLabel : '@$username · $roleLabel',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                            trailing: canRemove ? IconButton(
                              tooltip: 'Удалить участника',
                              onPressed: () => _removeMember(member['user_id'] as String, title),
                              icon: const Icon(Icons.person_remove_alt_1_rounded, color: Colors.redAccent, size: 20),
                            ) : null,
                          );
                        }).toList(),
                      ),
                    );
                  },
                ),
              ],
            ),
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
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF39205F),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tag_rounded, color: Color(0xFFD8BFFF), size: 21),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.channelName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const Text('Текстовый канал',
                    style: TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.normal)),
                ],
              ),
            ),
          ],
        ),
      ),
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
                final messages = [...snapshot.data!]..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
                if (messages.isEmpty) return const Center(
                  child: Text('Пока нет сообщений. Начни разговор!'));
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                    final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () async {
                          await Clipboard.setData(ClipboardData(text: message['content'] as String));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Сообщение скопировано')),
                            );
                          }
                        },
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: mine ? const Color(0xFF39205F) : discYouSurface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(message['content'] as String),
                              const SizedBox(height: 4),
                              Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
              decoration: BoxDecoration(
                color: discYouSurface,
                border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        hintText: 'Написать в #${widget.channelName}',
                        counterText: '',
                        filled: true,
                        fillColor: const Color(0xFF171320),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 9),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: discYouPurple,
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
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

class _FriendsChatsTab extends StatefulWidget {
  const _FriendsChatsTab();

  @override
  State<_FriendsChatsTab> createState() => _FriendsChatsTabState();
}

class _FriendsChatsTabState extends State<_FriendsChatsTab> {
  final _searchController = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  List<Map<String, dynamic>> _searchResults = [];
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _chats = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String? get _userId => Supabase.instance.client.auth.currentUser?.id;

  Future<void> _loadAll() async {
    final userId = _userId;
    if (userId == null) return;
    if (mounted) setState(() => _loading = true);
    try {
      final db = Supabase.instance.client;
      final friendshipRows = await db.from('friendships')
          .select('user_low,user_high')
          .or('user_low.eq.' + userId + ',user_high.eq.' + userId);
      final friendIds = <String>[];
      for (final row in friendshipRows) {
        final id = row['user_low'] == userId ? row['user_high'] as String : row['user_low'] as String;
        friendIds.add(id);
      }

      List<Map<String, dynamic>> friends = [];
      if (friendIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', friendIds);
        friends = rows.map<Map<String, dynamic>>((row) => row).toList();
      }

      final incomingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('receiver_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);
      final outgoingRows = await db.from('friend_requests')
          .select('id,sender_id,receiver_id,status,created_at')
          .eq('sender_id', userId).eq('status', 'pending')
          .order('created_at', ascending: false);

      final chatRows = await db.from('direct_conversations')
          .select('id,user_one,user_two,created_at')
          .or('user_one.eq.' + userId + ',user_two.eq.' + userId)
          .order('created_at', ascending: false);
      final hiddenRows = await db.from('direct_conversation_user_state')
          .select('conversation_id').eq('user_id', userId);
      final hiddenConversationIds = hiddenRows
          .map<String>((row) => row['conversation_id'] as String).toSet();
      final visibleChatRows = chatRows
          .where((row) => !hiddenConversationIds.contains(row['id'] as String))
          .toList();
      final otherIds = <String>[];
      for (final row in visibleChatRows) {
        otherIds.add(row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String);
      }
      final uniqueOtherIds = otherIds.toSet().toList();
      List<Map<String, dynamic>> otherProfiles = [];
      if (uniqueOtherIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', uniqueOtherIds);
        otherProfiles = rows.map<Map<String, dynamic>>((row) => row).toList();
      }
      final profileMap = {for (final p in otherProfiles) p['id'] as String: p};
      final chats = <Map<String, dynamic>>[];
      for (final row in visibleChatRows) {
        final otherId = row['user_one'] == userId ? row['user_two'] as String : row['user_one'] as String;
        chats.add({...row, 'other_profile': profileMap[otherId] ?? {'id': otherId, 'username': 'пользователь'}});
      }

      final requestIds = <String>{
        for (final row in incomingRows) row['sender_id'] as String,
        for (final row in outgoingRows) row['receiver_id'] as String,
      }.toList();
      final requestProfiles = <String, Map<String, dynamic>>{};
      if (requestIds.isNotEmpty) {
        final rows = await db.from('profiles')
            .select('id,username,display_name')
            .inFilter('id', requestIds);
        for (final row in rows) {
          requestProfiles[row['id'] as String] = row;
        }
      }
      final incoming = incomingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['sender_id']] ?? {'username': 'пользователь'},
      }).toList();
      final outgoing = outgoingRows.map<Map<String, dynamic>>((row) => {
        ...row,
        'person': requestProfiles[row['receiver_id']] ?? {'username': 'пользователь'},
      }).toList();

      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _chats = chats;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить друзей и чаты: $error')),
      );
    }
  }

  Future<void> _searchUsers() async {
    final query = _searchController.text.trim().replaceFirst('@', '').toLowerCase();
    if (!isValidDiscYouUsername(query)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Введи от 3 до 24 символов: латинские буквы, цифры или _.'),
        ),
      );
      return;
    }
    setState(() {
      _searching = true;
    });
    try {
      final rows = await Supabase.instance.client.from('profiles')
          .select('id,username,display_name')
          .ilike('username', '%' + query + '%')
          .neq('id', _userId ?? '')
          .limit(25);
      if (!mounted) return;
      setState(() => _searchResults = rows.map<Map<String, dynamic>>((row) => row).toList());
      if (_searchResults.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Пользователи не найдены.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка поиска: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _sendFriendRequest(String receiverId) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await Supabase.instance.client.from('friend_requests').insert({
        'sender_id': userId,
        'receiver_id': receiverId,
        'status': 'pending',
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заявка в друзья отправлена.')),
      );
      await _loadAll();
      await _searchUsers();
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().toLowerCase().contains('duplicate')
          ? 'Заявка этому пользователю уже отправлена.'
          : 'Не удалось отправить заявку. Возможно, вы уже друзья.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _respondToRequest(String requestId, bool accept) async {
    try {
      await Supabase.instance.client.from('friend_requests')
          .update({'status': accept ? 'accepted' : 'declined'})
          .eq('id', requestId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(accept ? 'Заявка принята. Вы теперь друзья!' : 'Заявка отклонена.')),
      );
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось обработать заявку: $error')),
        );
      }
    }
  }

  Future<void> _openChat(Map<String, dynamic> person) async {
    final userId = _userId;
    final friendId = person['id'] as String?;
    if (userId == null || friendId == null) return;
    final ids = [userId, friendId]..sort();
    try {
      final db = Supabase.instance.client;
      var conversation = await db.from('direct_conversations')
          .select('id,user_one,user_two')
          .eq('user_one', ids[0]).eq('user_two', ids[1]).maybeSingle();
      if (conversation == null) {
        try {
          conversation = await db.from('direct_conversations')
              .insert({
                'user_one': ids[0],
                'user_two': ids[1],
                'created_by': userId,
              })
              .select('id,user_one,user_two')
              .single();
        } catch (_) {
          conversation = await db.from('direct_conversations')
              .select('id,user_one,user_two')
              .eq('user_one', ids[0]).eq('user_two', ids[1]).single();
        }
      }
      await db.from('direct_conversation_user_state')
          .delete()
          .eq('conversation_id', conversation!['id'] as String)
          .eq('user_id', userId);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          conversationId: conversation!['id'] as String,
          otherName: (person['display_name'] as String?)?.isNotEmpty == true
              ? person['display_name'] as String
              : '@' + ((person['username'] as String?) ?? 'user'),
        ),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть чат: $error')),
        );
      }
    }
  }

  Future<void> _confirmDeleteChat(Map<String, dynamic> chat) async {
    var deleteForAll = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Удалить чат?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Переписка будет удалена из списка чатов.'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteForAll,
                activeColor: discYouPurple,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Удалить у всех?'),
                subtitle: const Text('Сообщения исчезнут у обоих собеседников.'),
                onChanged: (value) => setDialogState(() => deleteForAll = value ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    final conversationId = chat['id'] as String;
    try {
      if (deleteForAll) {
        await db.from('direct_conversations').delete().eq('id', conversationId);
      } else {
        await db.from('direct_conversation_user_state').upsert({
          'conversation_id': conversationId,
          'user_id': userId,
          'hidden_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'conversation_id,user_id');
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(deleteForAll ? 'Чат удалён у обоих собеседников.' : 'Чат удалён только у тебя.'),
      ));
      await _loadAll();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить чат: $error')),
      );
    }
  }

  Widget _personTile(Map<String, dynamic> person, {Widget? trailing, VoidCallback? onTap, bool showPresence = false}) {
    final name = (person['display_name'] as String?)?.trim();
    final username = person['username'] as String? ?? 'user';
    final userId = person['id'] as String?;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF39205F),
        child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
      ),
      title: Text(name?.isNotEmpty == true ? name! : '@' + username),
      subtitle: showPresence && userId != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
                _PresenceStatus(userId: userId),
              ],
            )
          : Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
      trailing: trailing,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                const Text('ЛИЧНОЕ ОБЩЕНИЕ',
                  style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Найти по @username',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _searchUsers(),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _searching ? null : _searchUsers,
                    icon: _searching
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.search),
                  ),
                ]),
                if (_searchResults.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('РЕЗУЛЬТАТЫ ПОИСКА', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._searchResults.map((person) {
                    final personId = person['id'] as String;
                    final alreadyFriend = _friends.any((friend) => friend['id'] == personId);
                    final outgoingPending = _outgoing.any((request) => request['receiver_id'] == personId);
                    final incomingRequest = _incoming.cast<Map<String, dynamic>?>().firstWhere(
                      (request) => request?['sender_id'] == personId,
                      orElse: () => null,
                    );
                    return _personTile(
                      person,
                      onTap: alreadyFriend ? () => _openChat(person) : null,
                      trailing: alreadyFriend
                          ? const Icon(Icons.check_circle, color: Colors.green)
                          : incomingRequest != null
                              ? TextButton(
                                  onPressed: () => _respondToRequest(incomingRequest['id'] as String, true),
                                  child: const Text('Принять'),
                                )
                              : outgoingPending
                                  ? const Text('Отправлено', style: TextStyle(color: Colors.white54))
                                  : IconButton(
                                      tooltip: 'Добавить в друзья',
                                      onPressed: () => _sendFriendRequest(personId),
                                      icon: const Icon(Icons.person_add_alt_1, color: discYouPurple),
                                    ),
                    );
                  }),
                ],
                if (_incoming.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  const Text('ЗАЯВКИ В ДРУЗЬЯ', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._incoming.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'Принять',
                        onPressed: () => _respondToRequest(request['id'] as String, true),
                        icon: const Icon(Icons.check_circle, color: Colors.green),
                      ),
                      IconButton(
                        tooltip: 'Отклонить',
                        onPressed: () => _respondToRequest(request['id'] as String, false),
                        icon: const Icon(Icons.close, color: Colors.redAccent),
                      ),
                    ]),
                  )),
                ],
                if (_outgoing.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text('ОТПРАВЛЕННЫЕ ЗАЯВКИ', style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                  ..._outgoing.map((request) => _personTile(
                    request['person'] as Map<String, dynamic>,
                    trailing: const Text('Ожидание', style: TextStyle(color: Colors.white54)),
                  )),
                ],
                const SizedBox(height: 22),
                Row(children: [
                  const Expanded(child: Text('ДРУЗЬЯ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                  Text(_friends.length.toString(), style: const TextStyle(color: Colors.white54)),
                ]),
                if (_friends.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Пока нет друзей. Найди человека по @username и отправь заявку.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._friends.map((person) => _personTile(
                    person,
                    showPresence: true,
                    trailing: const Icon(Icons.chat_bubble_outline, color: discYouPurple),
                    onTap: () => _openChat(person),
                  )),
                const SizedBox(height: 22),
                const Text('ЛИЧНЫЕ ЧАТЫ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                if (_chats.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text('Здесь появятся переписки с друзьями.',
                      style: TextStyle(color: Colors.white54)),
                  )
                else
                  ..._chats.map((chat) {
                    final person = chat['other_profile'] as Map<String, dynamic>;
                    return _personTile(
                      person,
                      showPresence: true,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: 'Удалить чат',
                          onPressed: () => _confirmDeleteChat(chat),
                          icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                        ),
                        const Icon(Icons.chevron_right),
                      ]),
                      onTap: () => _openChat(person),
                    );
                  }),
              ],
            ),
    );
  }
}

bool isDiscYouUserOnline(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return false;
  final age = (now ?? DateTime.now().toUtc()).difference(lastSeen.toUtc());
  return age >= Duration.zero && age < const Duration(minutes: 2);
}

class _PresenceStatus extends StatefulWidget {
  const _PresenceStatus({required this.userId});

  final String userId;

  @override
  State<_PresenceStatus> createState() => _PresenceStatusState();
}

class _PresenceStatusState extends State<_PresenceStatus> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    // Refresh locally so a friend switches to offline after the 2-minute
    // heartbeat timeout even when no further Realtime row update arrives.
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client
          .from('user_presence')
          .stream(primaryKey: ['user_id'])
          .eq('user_id', widget.userId),
      builder: (context, snapshot) {
        final rows = snapshot.data ?? [];
        final raw = rows.isEmpty ? null : rows.first['last_seen_at'] as String?;
        final lastSeen = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
        final online = isDiscYouUserOnline(lastSeen);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: online ? const Color(0xFF35D07F) : Colors.white38,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              online ? 'В сети' : 'Не в сети',
              style: TextStyle(
                fontSize: 11,
                color: online ? const Color(0xFF35D07F) : Colors.white54,
              ),
            ),
          ],
        );
      },
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.conversationId,
    required this.otherName,
  });

  final String conversationId;
  final String otherName;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _calling = false;
  bool _sendingImage = false;
  bool _recordingVoice = false;
  bool _sendingVoice = false;
  String? _voiceRecordingPath;
  final AudioRecorder _voiceRecorder = AudioRecorder();
  bool _initialMessageSnapshotLoaded = false;
  String? _lastObservedMessageId;
  final ImagePicker _imagePicker = ImagePicker();
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  final Set<String> _locallyDeletedMessageIds = <String>{};

  @override
  void initState() {
    super.initState();
    _activeDirectConversationId = widget.conversationId;
    _messageStream = Supabase.instance.client.from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at', ascending: false);
  }

  @override
  void dispose() {
    if (_activeDirectConversationId == widget.conversationId) {
      _activeDirectConversationId = null;
    }
    _messageController.dispose();
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  Future<void> _startAudioCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations').select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id ? conversation['user_two'] as String : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' + DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({'conversation_id': widget.conversationId, 'caller_id': user.id, 'callee_id': calleeId, 'room_name': roomName, 'status': 'ringing'}).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke('livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) throw Exception('Не удалось получить токен звонка.');
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DiscYouCallScreen(room: room!, otherName: widget.otherName, callId: call['id'] as String)));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось начать звонок: $error')));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }


  Future<void> _startVideoCall() async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    try {
      final conversation = await db.from('direct_conversations')
          .select('user_one,user_two').eq('id', widget.conversationId).single();
      final calleeId = conversation['user_one'] == user.id
          ? conversation['user_two'] as String
          : conversation['user_one'] as String;
      final roomName = 'discyou-' + widget.conversationId + '-' +
          DateTime.now().microsecondsSinceEpoch.toString();
      final call = await db.from('call_signals').insert({
        'conversation_id': widget.conversationId,
        'caller_id': user.id,
        'callee_id': calleeId,
        'room_name': roomName,
        'call_type': 'video',
        'status': 'ringing',
      }).select('id').single();
      await _sendPushNotification({'type': 'call', 'call_id': call['id']});
      final response = await db.functions.invoke(
          'livekit-token', body: {'call_id': call['id']});
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить токен видеозвонка.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String,
          data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(widget.otherName);
      if (!mounted) { await room.disconnect(); return; }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room!, otherName: widget.otherName,
          callId: call['id'] as String,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать видеозвонок: $error')),
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _sendImage() async {
    if (_sendingImage || _sending) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2000,
      );
      if (picked == null || !mounted) return;
      final extension = picked.name.split('.').last.toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'gif': 'image/gif',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются JPG, PNG, WEBP и GIF.')),
        );
        return;
      }
      final file = File(picked.path);
      if (await file.length() > 10 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Фото должно быть меньше 10 МБ.')),
        );
        return;
      }
      setState(() => _sendingImage = true);
      final path = '${widget.conversationId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}.$extension';
      await Supabase.instance.client.storage
          .from('direct-chat-images')
          .upload(path, file, fileOptions: FileOptions(contentType: mimeType));
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'photo:$path',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить фото: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }


  Future<void> _toggleVoiceRecording() async {
    if (_sendingVoice || _sending || _sendingImage) return;
    if (!_recordingVoice) {
      try {
        if (!await _voiceRecorder.hasPermission()) {
          throw Exception('Разреши DiscYou доступ к микрофону в настройках телефона.');
        }
        final path = '${Directory.systemTemp.path}/discyou_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
        await _voiceRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 24000),
          path: path,
        );
        if (!mounted) {
          await _voiceRecorder.cancel();
          return;
        }
        setState(() {
          _voiceRecordingPath = path;
          _recordingVoice = true;
        });
      } catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось начать запись: $error')),
        );
      }
      return;
    }

    final localPath = _voiceRecordingPath;
    if (localPath == null) return;
    setState(() {
      _recordingVoice = false;
      _sendingVoice = true;
    });
    try {
      final stoppedPath = await _voiceRecorder.stop();
      final file = File(stoppedPath ?? localPath);
      if (!await file.exists()) throw Exception('Файл записи не найден.');
      final length = await file.length();
      if (length == 0) throw Exception('Запись получилась пустой.');
      if (length > 15 * 1024 * 1024) throw Exception('Голосовое сообщение больше 15 МБ.');
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) throw Exception('Нужно войти в аккаунт.');
      final storagePath = '${widget.conversationId}/${user.id}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await Supabase.instance.client.storage.from('direct-chat-images').upload(
        storagePath,
        file,
        fileOptions: const FileOptions(contentType: 'audio/mp4', cacheControl: '3600'),
      );
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': 'voice:$storagePath',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить голосовое сообщение: $error')),
      );
    } finally {
      try {
        final file = File(localPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
      if (mounted) setState(() {
        _sendingVoice = false;
        _voiceRecordingPath = null;
      });
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (_sending || !isValidDiscYouMessage(content)) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      final inserted = await Supabase.instance.client.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': content,
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      _messageController.clear();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отправить сообщение: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _togglePinnedMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    final pinned = message['pinned_at'] != null;
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      await Supabase.instance.client.from('direct_messages').update({
        'pinned_at': pinned ? null : DateTime.now().toUtc().toIso8601String(),
        'pinned_by': pinned ? null : userId,
      }).eq('id', id);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить закрепление: $error')),
      );
    }
  }

  Future<void> _deleteDirectMessage(Map<String, dynamic> message) async {
    final id = message['id'] as String;
    try {
      await Supabase.instance.client.from('direct_messages')
          .delete().eq('id', id);
      if (mounted) {
        setState(() => _locallyDeletedMessageIds.add(id));
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить сообщение: $error')),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(colors: [discYouPurple, discYouPink]),
              boxShadow: [BoxShadow(color: discYouPurple.withOpacity(0.22), blurRadius: 12)],
            ),
            child: Center(child: Text(
              widget.otherName.trim().isEmpty ? '?' : widget.otherName.trim().characters.first.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
            )),
          ),
          const SizedBox(width: 11),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.otherName, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const Text('Личный чат', style: TextStyle(fontSize: 11, color: Colors.white54)),
            ],
          )),
        ]),
        actions: [
          IconButton(tooltip: 'Видеозвонок', onPressed: _calling ? null : _startVideoCall, icon: const Icon(Icons.videocam_rounded)),
          IconButton(tooltip: 'Аудиозвонок', onPressed: _calling ? null : _startAudioCall, icon: _calling ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.call_rounded)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _messageStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('Ошибка загрузки сообщений: ' + snapshot.error.toString()));
              }
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final messages = [...snapshot.data!]
                ..removeWhere((message) => _locallyDeletedMessageIds.contains(message['id'] as String))
                ..sort((a, b) => DateTime.parse(b['created_at'] as String).compareTo(DateTime.parse(a['created_at'] as String)));
              Map<String, dynamic>? pinnedMessage;
              for (final item in messages) {
                if (item['pinned_at'] != null) {
                  pinnedMessage = item;
                  break;
                }
              }
              if (messages.isNotEmpty) {
                final latest = messages.first;
                final latestId = latest['id'] as String?;
                final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                if (!_initialMessageSnapshotLoaded) {
                  _initialMessageSnapshotLoaded = true;
                  _lastObservedMessageId = latestId;
                } else if (latestId != null &&
                    latestId != _lastObservedMessageId &&
                    latest['sender_id'] != currentUserId) {
                  _lastObservedMessageId = latestId;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) SystemSound.play(SystemSoundType.click);
                  });
                }
              }
              if (messages.isEmpty) {
                return const Center(child: Text('Начни переписку с первым сообщением.'));
              }
              return Column(children: [
                if (pinnedMessage != null)
                  Material(
                    color: discYouSurface,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.white12)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.push_pin_rounded, color: Colors.amber, size: 18),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('ЗАКРЕПЛЁННОЕ СООБЩЕНИЕ',
                              style: TextStyle(fontSize: 9, color: Colors.amber, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
                            const SizedBox(height: 2),
                            Text((pinnedMessage['content'] as String).startsWith('photo:')
                                ? 'Фотография'
                                : (pinnedMessage['content'] as String).startsWith('voice:')
                                    ? 'Голосовое сообщение'
                                    : pinnedMessage['content'] as String,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Colors.white)),
                          ],
                        )),
                      ]),
                    ),
                  ),
                Expanded(child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final mine = message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
                  final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                  final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () async {
                        final content = message['content'] as String;
                        final pinned = message['pinned_at'] != null;
                        final action = await showModalBottomSheet<String>(
                          context: context,
                          backgroundColor: discYouSurface,
                          builder: (sheetContext) => SafeArea(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              ListTile(
                                leading: const Icon(Icons.push_pin_rounded, color: discYouPurple),
                                title: Text(pinned ? 'Открепить сообщение' : 'Закрепить сообщение'),
                                onTap: () => Navigator.pop(sheetContext, 'pin'),
                              ),
                              if (mine)
                                ListTile(
                                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  title: const Text('Удалить сообщение'),
                                  onTap: () => Navigator.pop(sheetContext, 'delete'),
                                ),
                              if (!content.startsWith('photo:') && !content.startsWith('voice:'))
                                ListTile(
                                  leading: const Icon(Icons.copy_rounded),
                                  title: const Text('Копировать текст'),
                                  onTap: () => Navigator.pop(sheetContext, 'copy'),
                                ),
                            ]),
                          ),
                        );
                        if (!mounted || action == null) return;
                        if (action == 'pin') await _togglePinnedMessage(message);
                        if (action == 'delete') await _deleteDirectMessage(message);
                        if (action == 'copy') await Clipboard.setData(ClipboardData(text: content));
                      },
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 320),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: mine ? const LinearGradient(
                            begin: Alignment.topLeft, end: Alignment.bottomRight,
                            colors: [Color(0xFF713BC0), Color(0xFF39205F)],
                          ) : null,
                          color: mine ? null : discYouSurface,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(mine ? 18 : 5),
                            bottomRight: Radius.circular(mine ? 5 : 18),
                          ),
                          border: Border.all(color: mine ? discYouPurple.withOpacity(0.22) : Colors.white.withOpacity(0.045)),
                          boxShadow: mine ? [BoxShadow(color: discYouPurple.withOpacity(0.10), blurRadius: 14, offset: const Offset(0, 5))] : null,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message['pinned_at'] != null)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.push_pin_rounded, size: 12, color: Colors.amber),
                                  SizedBox(width: 4),
                                  Text('Закреплено', style: TextStyle(fontSize: 10, color: Colors.amber)),
                                ]),
                              ),
                            _DirectMessageContent(content: message['content'] as String),
                            const SizedBox(height: 4),
                            Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )),
              ]);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(children: [
              IconButton(
                tooltip: 'Отправить фотографию',
                onPressed: (_sendingImage || _sending || _recordingVoice || _sendingVoice) ? null : _sendImage,
                icon: _sendingImage
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded, color: discYouPurple),
              ),
              Expanded(child: TextField(
                enabled: !_recordingVoice && !_sendingVoice,
                onChanged: (_) => setState(() {}),
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                decoration: const InputDecoration(hintText: 'Написать сообщение…', counterText: ''),
                onSubmitted: (_) => _sendMessage(),
              )),
              const SizedBox(width: 8),
              if (_recordingVoice || (_messageController.text.trim().isEmpty && !_sendingVoice))
                IconButton.filled(
                  tooltip: _recordingVoice ? 'Остановить и отправить запись' : 'Записать голосовое сообщение',
                  onPressed: _sendingVoice ? null : _toggleVoiceRecording,
                  icon: _sendingVoice
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_recordingVoice ? Icons.stop_rounded : Icons.mic_rounded),
                )
              else
                IconButton.filled(
                  onPressed: _sending ? null : _sendMessage,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}


class _DirectMessageContent extends StatelessWidget {
  const _DirectMessageContent({required this.content});
  final String content;

  @override
  Widget build(BuildContext context) {
    if (content.startsWith('voice:')) {
      return VoiceMessageContent(path: content.substring(6));
    }
    if (!content.startsWith('photo:')) return Text(content);
    final path = content.substring(6);
    return FutureBuilder<String>(
      future: Supabase.instance.client.storage
          .from('direct-chat-images')
          .createSignedUrl(path, 60 * 60 * 24 * 7),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Не удалось загрузить фотографию',
              style: TextStyle(color: Colors.white70));
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            width: 220,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            snapshot.data!,
            width: 240,
            height: 240,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox(
              width: 220,
              height: 120,
              child: Center(child: Text('Фото временно недоступно')),
            ),
          ),
        );
      },
    );
  }
}

class DiscYouCallScreen extends StatefulWidget {
  const DiscYouCallScreen({super.key, required this.room, required this.otherName, required this.callId});
  final Room room;
  final String otherName;
  final String callId;

  @override
  State<DiscYouCallScreen> createState() => _DiscYouCallScreenState();
}

class _DiscYouCallScreenState extends State<DiscYouCallScreen> {
  bool _muted = false;
  bool _ending = false;
  bool _speakerOn = false;
  bool _polling = false;
  bool _disposed = false;
  String _status = 'Соединяем…';
  DateTime? _connectedAt;
  DateTime? _createdAt;
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_onRoomChanged);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _ending) return;
      final connected = widget.room.remoteParticipants.isNotEmpty;
      if (connected && _connectedAt == null) {
        setState(() {
          _connectedAt = DateTime.now();
          _status = 'На связи';
        });
      } else if (!connected && _connectedAt == null && _status == 'Соединяем…') {
        setState(() => _status = 'Вызов…');
      }
      if (_connectedAt != null) {
        setState(() => _elapsedSeconds = DateTime.now().difference(_connectedAt!).inSeconds);
      }
      _refreshCallState();
    });
  }

  void _onRoomChanged() {
    if (mounted) setState(() {});
  }

  String get _formattedDuration {
    final minutes = (_elapsedSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_elapsedSeconds % 60).toString().padLeft(2, '0');
    final hours = _elapsedSeconds ~/ 3600;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:$minutes:$seconds'
        : '$minutes:$seconds';
  }

  Future<void> _refreshCallState() async {
    if (_polling || _ending || _disposed) return;
    _polling = true;
    try {
      final row = await Supabase.instance.client
          .from('call_signals')
          .select('status,created_at')
          .eq('id', widget.callId)
          .maybeSingle();
      if (!mounted || row == null || _ending) return;
      final status = row['status'] as String? ?? 'ringing';
      _createdAt ??= DateTime.tryParse(row['created_at'] as String? ?? '');
      if (status == 'ringing' && _createdAt != null &&
          DateTime.now().difference(_createdAt!).inSeconds >= 60) {
        await Supabase.instance.client.from('call_signals').update({
          'status': 'missed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', widget.callId).eq('status', 'ringing');
        await _closeAfterRemoteEnd('Нет ответа');
        return;
      }
      if (status == 'declined') {
        await _closeAfterRemoteEnd('Звонок отклонён');
      } else if (status == 'missed') {
        await _closeAfterRemoteEnd('Пропущенный вызов');
      } else if (status == 'cancelled') {
        await _closeAfterRemoteEnd('Вызов отменён');
      } else if (status == 'ended') {
        await _closeAfterRemoteEnd('Звонок завершён');
      } else if (status == 'accepted' && _connectedAt == null && mounted) {
        setState(() => _status = 'Собеседник отвечает…');
      }
    } catch (error) {
      debugPrint('Call state refresh failed: $error');
    } finally {
      _polling = false;
    }
  }

  Future<void> _closeAfterRemoteEnd(String message) async {
    if (!mounted || _ending) return;
    setState(() {
      _ending = true;
      _status = message;
    });
    _ticker?.cancel();
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _toggleSpeaker() async {
    final next = !_speakerOn;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(next);
      if (mounted) setState(() => _speakerOn = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить громкую связь: $error')),
        );
      }
    }
  }

  Future<void> _toggleCamera() async {
    if (_ending) return;
    final enabled = widget.room.localParticipant?.isCameraEnabled() ?? false;
    try {
      await widget.room.localParticipant?.setCameraEnabled(!enabled);
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось переключить камеру: $error')),
      );
    }
  }

  Future<void> _toggleMute() async {
    if (_ending) return;
    final next = !_muted;
    try {
      await widget.room.localParticipant?.setMicrophoneEnabled(!next);
      if (mounted) setState(() => _muted = next);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось переключить микрофон: $error')),
        );
      }
    }
  }

  Future<void> _endCall() async {
    if (_ending) return;
    setState(() {
      _ending = true;
      _status = 'Завершаем звонок…';
    });
    _ticker?.cancel();
    final finalStatus = _connectedAt == null ? 'cancelled' : 'ended';
    try {
      await Supabase.instance.client.from('call_signals').update({
        'status': finalStatus,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', widget.callId);
    } catch (error) {
      debugPrint('Could not update call status: $error');
    }
    await widget.room.disconnect();
    await _stopCallForegroundService();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _disposed = true;
    widget.room.removeListener(_onRoomChanged);
    _ticker?.cancel();
    widget.room.disconnect();
    _stopCallForegroundService();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initials = widget.otherName.trim().isEmpty
        ? '?'
        : widget.otherName.trim()[0].toUpperCase();
    final remoteParticipants = widget.room.remoteParticipants.values;
    final remoteVideoPublications = remoteParticipants
        .expand((participant) => participant.videoTrackPublications)
        .where((publication) => publication.subscribed && publication.track != null && !publication.isScreenShare)
        .toList();
    final localVideoPublications = widget.room.localParticipant?.videoTrackPublications
        .where((publication) => publication.track != null).toList() ?? [];
    return Scaffold(
      backgroundColor: discYouBackground,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF211238), Color(0xFF0B0814), Color(0xFF090711)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    const Icon(Icons.lock_rounded, color: Colors.white54, size: 16),
                    const SizedBox(width: 8),
                    const Text('DiscYou · защищённый звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                    const Spacer(),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
              const Spacer(),
              if (remoteVideoPublications.isNotEmpty)
                Container(
                  width: double.infinity,
                  height: 300,
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: VideoTrackRenderer(
                          remoteVideoPublications.first.track as VideoTrack,
                          fit: VideoViewFit.cover,
                        ),
                      ),
                      if (localVideoPublications.isNotEmpty)
                        Positioned(
                          right: 10, bottom: 10,
                          width: 94, height: 132,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: VideoTrackRenderer(
                              localVideoPublications.first.track as VideoTrack,
                              fit: VideoViewFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Container(
                  width: 142,
                  height: 142,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [discYouPurple, discYouPink],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(color: discYouPurple.withOpacity(0.28), blurRadius: 42, spreadRadius: 8),
                    ],
                  ),
                  child: Center(
                    child: Text(initials,
                        style: const TextStyle(fontSize: 58, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(widget.otherName,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(height: 12),
              Text(_connectedAt == null ? _status : _formattedDuration,
                  style: const TextStyle(fontSize: 17, color: Colors.white70)),
              const SizedBox(height: 8),
              if (_connectedAt != null)
                const Text('Соединение установлено',
                    style: TextStyle(color: Color(0xFF7BE0A2), fontSize: 12))
              else
                const Text('Ожидаем подключения собеседника',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              const Spacer(),
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 20),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _CallControl(
                          icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: _muted ? 'Включить' : 'Микрофон',
                          active: _muted,
                          onTap: _ending ? null : _toggleMute,
                        ),
                        _CallControl(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'Динамик' : 'Наушник',
                          active: _speakerOn,
                          onTap: _ending ? null : _toggleSpeaker,
                        ),
                        _CallControl(
                          icon: widget.room.localParticipant?.isCameraEnabled() == true
                              ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: 'Камера',
                          active: widget.room.localParticipant?.isCameraEnabled() == true,
                          onTap: _ending ? null : _toggleCamera,
                        ),
                       ],
                    ),
                    const SizedBox(height: 26),
                    SizedBox(
                      width: 76,
                      height: 76,
                      child: FloatingActionButton(
                        heroTag: 'discyou_end_call',
                        elevation: 0,
                        backgroundColor: Colors.redAccent,
                        onPressed: _ending ? null : _endCall,
                        child: const Icon(Icons.call_end_rounded, size: 34, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Завершить звонок',
                        style: TextStyle(color: Colors.white60, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallControl extends StatelessWidget {
  const _CallControl({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.disabledHint,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? disabledHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: active ? discYouPurple.withOpacity(0.30) : Colors.white.withOpacity(0.09),
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            tooltip: disabledHint ?? label,
            iconSize: 27,
            padding: const EdgeInsets.all(18),
            icon: Icon(icon, color: onTap == null ? Colors.white30 : Colors.white),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}

class _ExploreCommunitiesTab extends StatefulWidget {
  const _ExploreCommunitiesTab();

  @override
  State<_ExploreCommunitiesTab> createState() => _ExploreCommunitiesTabState();
}

class _ExploreCommunitiesTabState extends State<_ExploreCommunitiesTab> {
  final _searchController = TextEditingController();
  late Future<List<Map<String, dynamic>>> _communities;
  Set<String> _joinedIds = {};
  bool _joining = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _communities = _loadCommunities();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadCommunities() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return [];
    final memberships = await db.from('community_members')
        .select('community_id').eq('user_id', userId);
    _joinedIds = memberships.map<String>((row) => row['community_id'] as String).toSet();
    var request = db.from('communities').select('id,name,description');
    if (_query.trim().isNotEmpty) {
      request = request.ilike('name', '%${_query.trim()}%');
    }
    final rows = await request.order('created_at', ascending: false).limit(60);
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  Future<void> _search() async {
    setState(() => _communities = _loadCommunities());
    await _communities;
  }

  Future<void> _joinByInvite() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Ввести код приглашения'),
        content: TextField(
          controller: controller,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.none,
          decoration: const InputDecoration(hintText: 'Вставь код приглашения'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Вступить')),
        ],
      ),
    );
    final code = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;
    if (code.length < 16 || code.length > 64) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Проверь код приглашения.')),
      );
      return;
    }
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.rpc(
        'join_community_by_invite',
        params: {'p_token': code},
      );
      if (!mounted) return;
      setState(() => _communities = _loadCommunities());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты вступил в сообщество по приглашению!')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось вступить: $error')),
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _join(Map<String, dynamic> community) async {
    if (_joining) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _joining = true);
    try {
      await Supabase.instance.client.from('community_members').insert({
        'community_id': community['id'],
        'user_id': userId,
        'role': 'member',
      });
      if (!mounted) return;
      setState(() => _joinedIds.add(community['id'] as String));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ты присоединился к сообществу!')),
      );
    } catch (error) {
      if (!mounted) return;
      final text = error.toString().toLowerCase().contains('duplicate')
          ? 'Ты уже состоишь в этом сообществе.'
          : 'Не удалось присоединиться. Попробуй обновить список.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      await _search();
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  void _open(Map<String, dynamic> community) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CommunityDetailScreen(
        communityId: community['id'] as String,
        communityName: community['name'] as String,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _search,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('ОТКРОЙ НОВЫЕ СООБЩЕСТВА',
            style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.w900, letterSpacing: 1.1)),
          const SizedBox(height: 8),
          const Text('Находи серверы по интересам, вступай и общайся в каналах.',
            style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _joining ? null : _joinByInvite,
            icon: const Icon(Icons.key_rounded),
            label: const Text('Ввести код приглашения'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Поиск сообществ',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (value) {
                _query = value;
                _search();
              },
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                _query = _searchController.text;
                _search();
              },
              icon: const Icon(Icons.search),
            ),
          ]),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _communities,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _InfoPanel(
                  title: 'Не удалось загрузить каталог',
                  text: 'Обнови экран. Если ошибка повторится, проверь подключение.',
                );
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const _InfoPanel(
                  title: 'Сообщества не найдены',
                  text: 'Попробуй другое название или создай собственное сообщество.',
                );
              }
              return Column(children: items.map((community) {
                final joined = _joinedIds.contains(community['id']);
                final description = (community['description'] as String?) ?? '';
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: joined
                        ? discYouPurple.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: joined ? () => _open(community) : null,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF7543B8), Color(0xFF39205F)],
                              ),
                            ),
                            child: const Icon(Icons.groups_rounded, size: 28, color: Color(0xFFE9DCFF)),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(community['name'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                const SizedBox(height: 5),
                                Text(
                                  description.isEmpty ? 'Сообщество DiscYou' : description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.3),
                                ),
                                const SizedBox(height: 8),
                                if (joined)
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle_rounded, color: Color(0xFF8CDBA5), size: 14),
                                      SizedBox(width: 5),
                                      Text('Вы участник', style: TextStyle(color: Color(0xFF8CDBA5), fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  )
                                else
                                  const Row(
                                    children: [
                                      Icon(Icons.public_rounded, color: Color(0xFFC7A6FF), size: 14),
                                      SizedBox(width: 5),
                                      Text('Открытое сообщество', style: TextStyle(color: Color(0xFFC7A6FF), fontSize: 11)),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (joined)
                            const Icon(Icons.chevron_right_rounded, color: Colors.white54)
                          else
                            IconButton.filledTonal(
                              tooltip: 'Вступить',
                              onPressed: _joining ? null : () => _join(community),
                              icon: const Icon(Icons.add_rounded),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList());
            },
          ),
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

/// Interface preview only. No administrative actions are performed here.
class HostPanelPreview extends StatelessWidget {
  const HostPanelPreview({super.key});

  static const sections = <(IconData, String, String, String)>[
    (Icons.verified_rounded, 'Верификация', 'Выдача и снятие галочек',
      'Здесь будет список пользователей и статусы подтверждения аккаунтов.'),
    (Icons.manage_accounts_rounded, 'Администраторы', 'Управление ролями',
      'Здесь будет список команды DiscYou и назначенные роли HOST, ADMIN и MOD.'),
    (Icons.groups_rounded, 'Сообщества', 'Управление сообществами',
      'Здесь будет обзор сообществ, владельцев и обращений на модерацию.'),
    (Icons.campaign_rounded, 'Объявления', 'Официальные новости',
      'Здесь можно будет подготовить и опубликовать официальное объявление DiscYou.'),
    (Icons.bar_chart_rounded, 'Статистика', 'Данные приложения',
      'Здесь будут отображаться пользователи, сообщества и активность приложения.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Панель HOST')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_rounded, color: discYouPurple, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Центр управления DiscYou',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        SizedBox(height: 6),
                        Text('Разделы панели подготовлены. Подключение серверных действий ещё не выполнено.',
                          style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final section in sections)
            Card(
              color: discYouSurface,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                leading: Icon(section.$1, color: discYouPurple, size: 28),
                title: Text(section.$2),
                subtitle: Text(section.$3),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => HostPanelSectionPage(
                      icon: section.$1,
                      title: section.$2,
                      description: section.$4,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HostPanelSectionPage extends StatelessWidget {
  const HostPanelSectionPage({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(icon, size: 52, color: discYouPurple),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Card(
            color: discYouSurface,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, color: Colors.orangeAccent),
                      SizedBox(width: 8),
                      Text('Ожидает подключения сервера',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  SizedBox(height: 10),
                  Text('Этот экран уже добавлен в приложение, но пока не изменяет данные аккаунтов и не выдаёт права. Это будет подключено отдельно на серверной стороне.',
                    style: TextStyle(color: Colors.white70)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
