import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:video_player/video_player.dart' hide VideoTrack;
import 'package:url_launcher/url_launcher.dart';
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

Future<void> _startCallForegroundService(String otherName, {bool video = false}) async {
  try {
    await _callServiceChannel.invokeMethod('start', {'name': otherName, 'video': video});
  }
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
    _updatePresence();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) => _updatePresence());
    _listenForCalls();
    _listenForDirectMessages();
    _setupPushNotifications();
    WidgetsBinding.instance.addPostFrameCallback((_) => _requestAndroidNotifications());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _updatePresence();
  }

  Future<void> _updatePresence() async {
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
          final notificationBody = content.startsWith('photo:')
              ? 'Вам отправили фотографию'
              : content.startsWith('video:')
                  ? 'Вам отправили видео'
                  : content.startsWith('audio:')
                      ? 'Вам отправили голосовое сообщение'
                      : content.startsWith('file:')
                          ? 'Вам отправили файл'
                          : content;
          SystemSound.play(SystemSoundType.click);
          _showAndroidNotification('messageNotification', {
            'body': notificationBody,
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
    final isVideo = call['call_type'] == 'video';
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
    _showAndroidNotification('incomingCallNotification', {
      'title': isVideo ? 'Входящий видеозвонок' : 'Входящий аудиозвонок',
      'body': isVideo ? '$callerName · Видеозвонок' : callerName,
    });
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
        title: Text(isVideo ? 'Входящий видеозвонок' : 'Входящий аудиозвонок'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(isVideo ? Icons.videocam_rounded : Icons.call_rounded,
                color: discYouPurple, size: 52),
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
            icon: Icon(isVideo ? Icons.videocam_rounded : Icons.call_rounded),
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
    final isVideo = call['call_type'] == 'video';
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
      if (isVideo) await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(callerName, video: isVideo);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room,
          otherName: callerName,
          callId: call['id'] as String,
          isVideo: isVideo,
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
  Future<void> _showQrProfile() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final qrData = 'discyou://user/${user.id}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Твой QR-профиль'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: QrImageView(
                data: qrData,
                size: 220,
                backgroundColor: Colors.white,
                version: QrVersions.auto,
              ),
            ),
            const SizedBox(height: 14),
            Text(_displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            Text(_username, style: const TextStyle(color: Color(0xFFC7A6FF))),
            const SizedBox(height: 12),
            const Text('Отсканируй этот код, чтобы добавить меня в друзья.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 8),
            SelectableText(
              'DiscYou ID: ${user.id}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, color: Colors.white54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: user.id));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('DiscYou ID скопирован.')),
              );
            },
            child: const Text('Скопировать ID'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Готово'),
          ),
        ],
      ),
    );
  }

  late String _username;
  String _displayName = 'Пользователь DiscYou';
  String _statusText = '';
  String? _avatarUrl;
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
          .select('username,display_name,status_text,avatar_url')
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            OutlinedButton.icon(
              onPressed: _showQrProfile,
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text('Мой QR-профиль'),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const _CloudStorageScreen(),
                ));
              },
              icon: const Icon(Icons.cloud_outlined),
              label: const Text('Облачное хранилище'),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editDisplayName,
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Изменить имя'),
            ),
            OutlinedButton.icon(
              onPressed: _saving ? null : _editUsername,
              icon: const Icon(Icons.alternate_email),
              label: const Text('Изменить username'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LegalDocumentsScreen()),
              ),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Документы DiscYou'),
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
  bool _newChannelPrivate = false;
  bool _canManageChannels = false;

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
      .select('id,name,description,is_private')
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
    final currentUserId = supabase.auth.currentUser?.id;
    final ownMembership = rows.where((row) => row['user_id'] == currentUserId).toList();
    if (mounted) {
      setState(() => _canManageChannels = ownMembership.isNotEmpty &&
          ['owner', 'moderator'].contains(ownMembership.first['role']));
    }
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
    _newChannelPrivate = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: discYouSurface,
          title: const Text('Создать канал'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _channelNameController,
                maxLength: 40,
                decoration: const InputDecoration(hintText: 'Название: например, news'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _channelDescriptionController,
                maxLength: 300,
                decoration: const InputDecoration(hintText: 'Описание (необязательно)'),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _newChannelPrivate,
                onChanged: (value) => setDialogState(() => _newChannelPrivate = value ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Закрытый канал'),
                subtitle: const Text(
                  'Только выбранные участники и модераторы смогут читать сообщения.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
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
      ),
    );
    if (confirmed != true || !mounted) return;

    final name = _channelNameController.text.trim().toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(name)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Название: 2–40 символов, латинские буквы, цифры и дефис.')),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      await Supabase.instance.client.rpc('create_channel_with_privacy', params: {
        'p_community_id': widget.communityId,
        'p_name': name,
        'p_description': _channelDescriptionController.text.trim(),
        'p_is_private': _newChannelPrivate,
      });
      setState(() => _channels = _loadChannels());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_newChannelPrivate ? 'Закрытый канал создан.' : 'Канал создан.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось создать канал: $error')),
      );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _showManageChannelAccess(Map<String, dynamic> channel) async {
    final db = Supabase.instance.client;
    final channelId = channel['id'] as String;
    try {
      final members = await _members;
      final rows = await db.from('channel_members')
          .select('user_id')
          .eq('channel_id', channelId);
      final selected = rows.map<String>((row) => row['user_id'] as String).toSet();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: discYouSurface,
            title: Text('Доступ к #${channel['name']}'),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: ListView(
                children: members.map((member) {
                  final profile = member['profile'] as Map<String, dynamic>? ?? {};
                  final userId = member['user_id'] as String;
                  final role = member['role'] as String? ?? 'member';
                  final displayName = (profile['display_name'] as String?)?.trim();
                  final username = profile['username'] as String? ?? 'user';
                  final name = displayName?.isNotEmpty == true ? displayName! : '@$username';
                  final manager = role == 'owner' || role == 'moderator';
                  return CheckboxListTile(
                    value: manager || selected.contains(userId),
                    onChanged: manager ? null : (value) async {
                      setDialogState(() {
                        if (value == true) {
                          selected.add(userId);
                        } else {
                          selected.remove(userId);
                        }
                      });
                      try {
                        if (value == true) {
                          await db.from('channel_members').insert({
                            'channel_id': channelId,
                            'user_id': userId,
                            'added_by': db.auth.currentUser!.id,
                          });
                        } else {
                          await db.from('channel_members')
                              .delete()
                              .eq('channel_id', channelId)
                              .eq('user_id', userId);
                        }
                      } catch (error) {
                        setDialogState(() {
                          if (value == true) {
                            selected.remove(userId);
                          } else {
                            selected.add(userId);
                          }
                        });
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Не удалось изменить доступ: $error')),
                        );
                      }
                    },
                    title: Text(name),
                    subtitle: Text(manager ? (role == 'owner' ? 'Владелец' : 'Модератор') : '@$username'),
                    activeColor: discYouPurple,
                  );
                }).toList(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Готово'),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить доступ к каналу: $error')),
      );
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
            tooltip: 'Эмодзи сообщества',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _CommunityEmojiManager(
                communityId: widget.communityId,
                canManage: _canManageChannels,
              ),
            )),
            icon: const Icon(Icons.emoji_emotions_outlined),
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
                    final isPrivate = channel['is_private'] == true;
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
                          child: Icon(
                            isPrivate ? Icons.lock_rounded : Icons.tag_rounded,
                            color: const Color(0xFFD8BFFF),
                          ),
                        ),
                        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          isPrivate
                              ? (description.isEmpty ? 'Закрытый канал • доступ по списку' : '$description • закрытый')
                              : (description.isEmpty ? 'Общий текстовый канал' : description),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isPrivate && _canManageChannels)
                              IconButton(
                                tooltip: 'Настроить доступ',
                                onPressed: () => _showManageChannelAccess(channel),
                                icon: const Icon(Icons.manage_accounts_rounded, color: Color(0xFFC7A6FF)),
                              ),
                            const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                          ],
                        ),
                        onTap: () => Navigator.push(context, MaterialPageRoute(
                          builder: (_) => ChannelChatScreen(
                            channelId: channel['id'] as String,
                            channelName: name,
                            communityId: widget.communityId,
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
    super.key,
    required this.channelId,
    required this.channelName,
    required this.communityId,
  });

  final String channelId;
  final String channelName;
  final String communityId;

  @override
  State<ChannelChatScreen> createState() => _ChannelChatScreenState();
}

class _ChannelChatScreenState extends State<ChannelChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  bool _sendingAttachment = false;
  bool _joiningVoice = false;
  String? _replyToId;
  String? _replyPreview;
  String? _editingMessageId;
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  late final Stream<List<Map<String, dynamic>>> _reactionStream;
  late final Stream<List<Map<String, dynamic>>> _typingStream;
  Timer? _typingClearTimer;
  DateTime? _lastTypingSentAt;
  Map<String, String> _customEmojiUrls = {};

  @override
  void initState() {
    super.initState();
    _messageStream = Supabase.instance.client.from('messages')
      .stream(primaryKey: ['id'])
      .eq('channel_id', widget.channelId)
      .order('created_at');
    _reactionStream = Supabase.instance.client.from('message_reactions')
      .stream(primaryKey: ['id'])
      .order('created_at');
    _typingStream = Supabase.instance.client.from('channel_typing_indicators')
      .stream(primaryKey: ['channel_id', 'user_id'])
      .eq('channel_id', widget.channelId);
    _loadCommunityEmojis();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _typingClearTimer?.cancel();
    unawaited(_clearChannelTyping());
    super.dispose();
  }


  Future<void> _loadCommunityEmojis() async {
    final db = Supabase.instance.client;
    try {
      final rows = await db.from('community_emojis')
          .select('shortcode,storage_path')
          .eq('community_id', widget.communityId);
      final urls = <String, String>{};
      for (final row in rows) {
        try {
          final url = await db.storage.from('community-emojis').createSignedUrl(
            row['storage_path'] as String,
            24 * 60 * 60,
          );
          urls[row['shortcode'] as String] = url;
        } catch (error) {
          debugPrint('Custom emoji URL failed: $error');
        }
      }
      if (mounted) setState(() => _customEmojiUrls = urls);
    } catch (error) {
      debugPrint('Community emoji load failed: $error');
    }
  }

  void _onChannelTypingChanged(String value) {
    if (value.trim().isEmpty) {
      _clearChannelTyping();
      return;
    }
    _typingClearTimer?.cancel();
    final now = DateTime.now();
    if (_lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) >= const Duration(seconds: 1)) {
      _lastTypingSentAt = now;
      _publishChannelTyping();
    }
    _typingClearTimer = Timer(const Duration(seconds: 3), _clearChannelTyping);
  }

  Future<void> _publishChannelTyping() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('channel_typing_indicators').upsert({
        'channel_id': widget.channelId,
        'user_id': userId,
        'last_typed_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'channel_id,user_id');
    } catch (error) {
      debugPrint('Channel typing update failed: $error');
    }
  }

  Future<void> _clearChannelTyping() async {
    _typingClearTimer?.cancel();
    _typingClearTimer = null;
    _lastTypingSentAt = null;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('channel_typing_indicators')
          .delete()
          .eq('channel_id', widget.channelId)
          .eq('user_id', userId);
    } catch (error) {
      debugPrint('Channel typing cleanup failed: $error');
    }
  }

  Future<void> _joinVoiceRoom() async {
    if (_joiningVoice) return;
    setState(() => _joiningVoice = true);
    Room? room;
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'livekit-token',
        body: {'channel_id': widget.channelId},
      );
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить доступ к голосовой комнате.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await _startCallForegroundService(widget.channelName);
      if (!mounted) {
        await room.disconnect();
        await _stopCallForegroundService();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _CommunityVoiceRoomScreen(
          room: room!,
          channelName: widget.channelName,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      await _stopCallForegroundService();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось войти в голосовую комнату: $error')),
      );
    } finally {
      if (mounted) setState(() => _joiningVoice = false);
    }
  }

  Future<void> _sendChannelAttachment() async {
    if (_sending || _sendingAttachment) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      final size = file.lengthSync() ?? (await file.length()) ?? 0;
      if (size <= 0 || size > 50 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Размер вложения должен быть до 50 МБ.')),
        );
        return;
      }
      final extension = (file.extension ?? '').toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp',
        'mp4': 'video/mp4', 'mov': 'video/quicktime', 'webm': 'video/webm',
        'pdf': 'application/pdf', 'txt': 'text/plain', 'csv': 'text/csv',
        'zip': 'application/zip', 'doc': 'application/msword', 'xls': 'application/vnd.ms-excel',
        'ppt': 'application/vnd.ms-powerpoint',
        'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Этот тип вложения пока не поддерживается.')),
        );
        return;
      }
      setState(() => _sendingAttachment = true);
      final bytes = await file.readAsBytes();
      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = '${widget.channelId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}_$safeName';
      final isImage = mimeType.startsWith('image/');
      final isVideo = mimeType.startsWith('video/');
      final displayName = file.name.replaceAll('|', '_');
      final messageContent = isImage
          ? 'photo:' + path
          : (isVideo ? 'video:' : 'file:') + path + '|' + displayName;
      await db.storage.from('channel-media').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mimeType),
      );
      try {
        await db.from('messages').insert({
          'channel_id': widget.channelId,
          'author_id': user.id,
          'content': messageContent,
        });
      } catch (_) {
        await db.storage.from('channel-media').remove([path]);
        rethrow;
      }
      await _clearChannelTyping();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вложение отправлено.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить вложение: $error')),
      );
    } finally {
      if (mounted) setState(() => _sendingAttachment = false);
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (_sending || _sendingAttachment || !isValidDiscYouMessage(text)) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      if (_editingMessageId != null) {
        await db.from('messages').update({'content': text}).eq('id', _editingMessageId!);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Сообщение изменено.')),
        );
      } else {
        await db.from('messages').insert({
          'channel_id': widget.channelId,
          'author_id': user.id,
          'content': text,
          if (_replyToId != null) 'reply_to_id': _replyToId,
        });
      }
      _messageController.clear();
      await _clearChannelTyping();
      if (mounted) setState(() {
        _editingMessageId = null;
        _replyToId = null;
        _replyPreview = null;
      });
    } catch (error) {
      debugPrint('Message send failed: $error');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить сообщение: $error')),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startReply(Map<String, dynamic> message) {
    final content = message['content'] as String? ?? '';
    final isAttachment = content.startsWith('photo:') || content.startsWith('video:') || content.startsWith('file:');
    setState(() {
      _editingMessageId = null;
      _replyToId = message['id'] as String;
      _replyPreview = isAttachment ? 'Вложение' : content;
      _messageController.clear();
    });
  }

  void _startEdit(Map<String, dynamic> message) {
    final content = message['content'] as String? ?? '';
    if (content.startsWith('photo:') || content.startsWith('video:') || content.startsWith('file:')) return;
    setState(() {
      _replyToId = null;
      _editingMessageId = message['id'] as String;
      _replyPreview = message['content'] as String;
      _messageController.text = message['content'] as String;
    });
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final existing = await db.from('message_reactions')
        .select('id').eq('message_id', messageId)
        .eq('user_id', user.id).eq('emoji', emoji).maybeSingle();
      if (existing != null) {
        await db.from('message_reactions').delete().eq('id', existing['id']);
      } else {
        await db.from('message_reactions').insert({
          'message_id': messageId, 'user_id': user.id, 'emoji': emoji,
        });
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось поставить реакцию: $error')),
      );
    }
  }

  Future<void> _showMessageActions(Map<String, dynamic> message, bool mine) async {
    final content = message['content'] as String? ?? '';
    final isAttachment = content.startsWith('photo:') || content.startsWith('video:') || content.startsWith('file:');
    final action = await showModalBottomSheet<String>(
      context: context, backgroundColor: discYouSurface, showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.reply_rounded, color: discYouPurple),
            title: const Text('Ответить'), onTap: () => Navigator.pop(sheetContext, 'reply')),
          ListTile(leading: const Icon(Icons.add_reaction_outlined, color: discYouPurple),
            title: const Text('Добавить реакцию'), onTap: () => Navigator.pop(sheetContext, 'react')),
          if (mine && !isAttachment) ListTile(leading: const Icon(Icons.edit_rounded, color: discYouPurple),
            title: const Text('Изменить сообщение'), onTap: () => Navigator.pop(sheetContext, 'edit')),
          if (mine) ListTile(leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
            title: const Text('Удалить сообщение'), onTap: () => Navigator.pop(sheetContext, 'delete')),
          if (!isAttachment) ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Копировать'),
            onTap: () => Navigator.pop(sheetContext, 'copy')),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    final id = message['id'] as String;
    switch (action) {
      case 'reply': _startReply(message); break;
      case 'edit': _startEdit(message); break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: content));
        break;
      case 'react':
        final emoji = await showModalBottomSheet<String>(
          context: context, backgroundColor: discYouSurface,
          builder: (sheetContext) => SafeArea(child: Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(alignment: WrapAlignment.spaceEvenly, spacing: 12,
              children: [
                ...['💜','❤️','😂','🔥','👍','👎','😮','😢'].map((value) =>
                  IconButton(iconSize: 28, onPressed: () => Navigator.pop(sheetContext, value),
                    icon: Text(value, style: const TextStyle(fontSize: 25))),
                ),
                ..._customEmojiUrls.entries.map((entry) => IconButton(
                  tooltip: ':${entry.key}:',
                  onPressed: () => Navigator.pop(sheetContext, ':${entry.key}:'),
                  icon: Image.network(entry.value, width: 28, height: 28,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)),
                )),
              ],
            ),
          )),
        );
        if (emoji != null && mounted) await _toggleReaction(id, emoji);
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: discYouSurface, title: const Text('Удалить сообщение?'),
            content: const Text('Это действие нельзя отменить.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
              FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Удалить')),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          try {
             if (isAttachment) {
               final path = content.startsWith('photo:')
                   ? content.substring(6)
                   : content.substring(content.startsWith('video:') ? 6 : 5).split('|').first;
               await Supabase.instance.client.storage.from('channel-media').remove([path]);
             }
             await Supabase.instance.client.from('messages').delete().eq('id', id);
           }
          catch (error) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Не удалось удалить сообщение: $error'))); }
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        actions: [
          IconButton(
            tooltip: 'Войти в голосовую комнату',
            onPressed: _joiningVoice ? null : _joinVoiceRoom,
            icon: _joiningVoice
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.headset_mic_rounded),
          ),
        ],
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
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _typingStream,
                    builder: (context, snapshot) {
                      final currentUserId = Supabase.instance.client.auth.currentUser?.id;
                      final now = DateTime.now().toUtc();
                      final typing = (snapshot.data ?? []).any((row) {
                        if (row['user_id'] == currentUserId) return false;
                        final value = row['last_typed_at'] as String?;
                        return value != null &&
                            now.difference(DateTime.parse(value).toUtc()) < const Duration(seconds: 5);
                      });
                      return Text(
                        typing ? 'печатает…' : 'Текстовый канал',
                        style: TextStyle(
                          fontSize: 11,
                          color: typing ? discYouPink : Colors.white54,
                          fontWeight: FontWeight.normal,
                        ),
                      );
                    },
                  ),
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
                return StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _reactionStream,
                  builder: (context, reactionSnapshot) {
                    final allReactions = reactionSnapshot.data ?? [];
                    return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final messageId = message['id'] as String;
                    final reactions = allReactions.where((r) => r['message_id'] == messageId).toList();
                    final reactionCounts = <String, int>{};
                    for (final reaction in reactions) {
                      final emoji = reaction['emoji'] as String;
                      reactionCounts[emoji] = (reactionCounts[emoji] ?? 0) + 1;
                    }
                    final replyId = message['reply_to_id'] as String?;
                    final replyMatches = replyId == null ? <Map<String, dynamic>>[] :
                      messages.where((candidate) => candidate['id'] == replyId).toList();
                    final repliedTo = replyMatches.isEmpty ? null : replyMatches.first;
                    final currentUserId =
                      Supabase.instance.client.auth.currentUser?.id;
                    final mine = currentUserId != null &&
                      message['author_id'] == currentUserId;
                    final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                    final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () => _showMessageActions(message, mine),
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
                              if (repliedTo != null)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 7),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withOpacity(0.16),
                                    borderRadius: BorderRadius.circular(9),
                                    border: const Border(left: BorderSide(color: discYouPink, width: 3)),
                                  ),
                                  child: Text(repliedTo['content'] as String, maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Colors.white70)),
                                ),
                              _DirectMessageContent(
                                content: message['content'] as String,
                                imageBucket: 'channel-media',
                                mediaBucket: 'channel-media',
                                signedUrlTtlSeconds: 60 * 60,
                              ),
                              if (reactionCounts.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                Wrap(spacing: 5, runSpacing: 4,
                                  children: reactionCounts.entries.map((entry) {
                                    final shortcode = entry.key.startsWith(':') && entry.key.endsWith(':')
                                        ? entry.key.substring(1, entry.key.length - 1)
                                        : null;
                                    final imageUrl = shortcode == null ? null : _customEmojiUrls[shortcode];
                                    return ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: imageUrl == null
                                          ? Text('${entry.key} ${entry.value}', style: const TextStyle(fontSize: 11))
                                          : Row(mainAxisSize: MainAxisSize.min, children: [
                                              Image.network(imageUrl, width: 18, height: 18,
                                                errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, size: 16)),
                                              const SizedBox(width: 4),
                                              Text('${entry.value}', style: const TextStyle(fontSize: 11)),
                                            ]),
                                      onPressed: () => _toggleReaction(messageId, entry.key),
                                      backgroundColor: discYouPurple.withOpacity(0.18),
                                      side: BorderSide(color: discYouPurple.withOpacity(0.25)),
                                    );
                                  }).toList(),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                if (message['edited_at'] != null)
                                  const Padding(padding: EdgeInsets.only(right: 5),
                                    child: Text('изменено', style: TextStyle(fontSize: 9, color: Colors.white38))),
                                Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                              ]),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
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
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_replyPreview != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF171320),
                      borderRadius: BorderRadius.circular(12),
                      border: const Border(left: BorderSide(color: discYouPink, width: 3)),
                    ),
                    child: Row(children: [
                      Expanded(child: Text(
                        _editingMessageId != null ? 'Редактирование: $_replyPreview' : 'Ответ: $_replyPreview',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      )),
                      IconButton(visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() {
                          _replyToId = null; _replyPreview = null; _editingMessageId = null;
                          _messageController.clear();
                        }),
                        icon: const Icon(Icons.close_rounded, size: 18)),
                    ]),
                  ),
                Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Прикрепить файл',
                    onPressed: _sendingAttachment ? null : _sendChannelAttachment,
                    icon: _sendingAttachment
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.attach_file_rounded, color: discYouPink),
                  ),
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
                      onChanged: _onChannelTypingChanged,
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
                    onPressed: (_sending || _sendingAttachment) ? null : _sendMessage,
                    icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  ),
                ],
                ),
              ]),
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

class _CommunityEmojiManager extends StatefulWidget {
  const _CommunityEmojiManager({
    required this.communityId,
    required this.canManage,
  });

  final String communityId;
  final bool canManage;

  @override
  State<_CommunityEmojiManager> createState() => _CommunityEmojiManagerState();
}

class _CommunityEmojiManagerState extends State<_CommunityEmojiManager> {
  late Future<List<Map<String, dynamic>>> _emojis;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _emojis = _loadEmojis();
  }

  Future<List<Map<String, dynamic>>> _loadEmojis() async {
    final db = Supabase.instance.client;
    final rows = await db.from('community_emojis')
        .select('id,shortcode,storage_path,created_at')
        .eq('community_id', widget.communityId)
        .order('created_at');
    final result = <Map<String, dynamic>>[];
    for (final row in rows) {
      final item = Map<String, dynamic>.from(row);
      try {
        item['url'] = await db.storage.from('community-emojis').createSignedUrl(
          row['storage_path'] as String,
          24 * 60 * 60,
        );
      } catch (error) {
        debugPrint('Community emoji URL failed: $error');
      }
      result.add(item);
    }
    return result;
  }

  Future<String?> _askShortcode() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Название эмодзи'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 14,
          decoration: const InputDecoration(
            prefixText: ':',
            suffixText: ':',
            hintText: 'например, discyou',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Отмена')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim().toLowerCase()),
            child: const Text('Продолжить'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _uploadEmoji() async {
    if (!widget.canManage || _uploading) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 256,
        maxHeight: 256,
        imageQuality: 90,
      );
      if (image == null || !mounted) return;
      final shortcode = await _askShortcode();
      if (shortcode == null || !mounted) return;
      if (!RegExp(r'^[a-z0-9_]{2,14}$').hasMatch(shortcode)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Название: 2–14 символов, латинские буквы, цифры и _.')),
        );
        return;
      }
      final extension = image.path.split('.').last.toLowerCase();
      const mimeTypes = {
        'png': 'image/png',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'webp': 'image/webp',
        'gif': 'image/gif',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются PNG, JPG, WEBP и GIF.')),
        );
        return;
      }
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty || bytes.length > 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Размер эмодзи не должен превышать 1 МБ.')),
        );
        return;
      }
      setState(() => _uploading = true);
      final path = '${widget.communityId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}_$shortcode.$extension';
      final db = Supabase.instance.client;
      await db.storage.from('community-emojis').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mimeType),
      );
      try {
        await db.from('community_emojis').insert({
          'community_id': widget.communityId,
          'shortcode': shortcode,
          'storage_path': path,
          'created_by': user.id,
        });
      } catch (_) {
        await db.storage.from('community-emojis').remove([path]);
        rethrow;
      }
      if (mounted) {
        setState(() => _emojis = _loadEmojis());
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Эмодзи добавлен в сообщество.')),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось добавить эмодзи: ' + error.toString())),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteEmoji(Map<String, dynamic> emoji) async {
    if (!widget.canManage) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить эмодзи?'),
        content: const Text('Эмодзи будет удалён из сообщества.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final db = Supabase.instance.client;
      await db.storage.from('community-emojis').remove([emoji['storage_path'] as String]);
      await db.from('community_emojis').delete().eq('id', emoji['id']);
      if (mounted) setState(() => _emojis = _loadEmojis());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить эмодзи: ' + error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Эмодзи сообщества'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: () => setState(() => _emojis = _loadEmojis()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: widget.canManage
          ? FloatingActionButton.extended(
              onPressed: _uploading ? null : _uploadEmoji,
              icon: _uploading
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_rounded),
              label: Text(_uploading ? 'Загрузка…' : 'Добавить эмодзи'),
            )
          : null,
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _emojis,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Не удалось загрузить эмодзи: ' + snapshot.error.toString()));
          }
          final emojis = snapshot.data ?? [];
          if (emojis.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.emoji_emotions_outlined, size: 60, color: discYouPurple),
                    SizedBox(height: 12),
                    Text('Пока нет собственных эмодзи',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    SizedBox(height: 8),
                    Text('Владелец и модераторы могут добавить эмодзи для всех участников.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                  ],
                ),
              ),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.9,
            ),
            itemCount: emojis.length,
            itemBuilder: (context, index) {
              final emoji = emojis[index];
              return Container(
                decoration: BoxDecoration(
                  color: discYouSurface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: discYouPurple.withOpacity(0.2)),
                ),
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: (emoji['url'] as String?) == null
                          ? const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 34)
                          : Image.network(emoji['url'] as String, fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined, color: Colors.white38, size: 34)),
                    ),
                    const SizedBox(height: 8),
                    Text(':' + (emoji['shortcode'] as String) + ':',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    if (widget.canManage)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deleteEmoji(emoji),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CommunityVoiceRoomScreen extends StatefulWidget {
  const _CommunityVoiceRoomScreen({
    required this.room,
    required this.channelName,
  });

  final Room room;
  final String channelName;

  @override
  State<_CommunityVoiceRoomScreen> createState() => _CommunityVoiceRoomScreenState();
}

class _CommunityVoiceRoomScreenState extends State<_CommunityVoiceRoomScreen> {
  bool _muted = false;
  bool _cameraEnabled = false;
  Timer? _participantTicker;

  @override
  void initState() {
    super.initState();
    _participantTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _participantTicker?.cancel();
    unawaited(widget.room.disconnect());
    unawaited(_stopCallForegroundService());
    super.dispose();
  }

  VideoTrack? _firstVideoTrack(dynamic participant) {
    if (participant == null) return null;
    for (final publication in participant.videoTrackPublications) {
      if (!publication.muted && publication.track is VideoTrack) {
        return publication.track as VideoTrack;
      }
    }
    return null;
  }

  Future<void> _toggleCamera() async {
    final next = !_cameraEnabled;
    try {
      await widget.room.localParticipant?.setCameraEnabled(next);
      await _startCallForegroundService(widget.channelName, video: next);
      if (mounted) setState(() => _cameraEnabled = next);
    } catch (error) {
      if (next) {
        try { await widget.room.localParticipant?.setCameraEnabled(false); } catch (_) {}
      } else if (mounted) {
        setState(() => _cameraEnabled = false);
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить камеру: $error')),
      );
    }
  }

  Future<void> _toggleMute() async {
    try {
      final next = !_muted;
      await widget.room.localParticipant?.setMicrophoneEnabled(!next);
      if (mounted) setState(() => _muted = next);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить микрофон: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final remoteParticipants = widget.room.remoteParticipants.values.toList();
    final currentUser = Supabase.instance.client.auth.currentUser;
    final ownName = (currentUser?.userMetadata?['username'] as String?) ?? 'Ты';
    final participants = [
      {'name': ownName, 'self': true, 'participant': widget.room.localParticipant},
      ...remoteParticipants.map((participant) => {
        'name': participant.identity,
        'self': false,
        'participant': participant,
      }),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('Голосовая комната'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),
            const Icon(Icons.graphic_eq_rounded, size: 64, color: discYouPink),
            const SizedBox(height: 12),
            Text('#${widget.channelName}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              '${participants.length} ${participants.length == 1 ? 'участник' : 'участников'} в комнате',
              style: const TextStyle(color: Colors.white60),
            ),
            const SizedBox(height: 32),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 18,
                    runSpacing: 22,
                    children: participants.map((participant) {
                      final name = participant['name'] as String;
                      final isSelf = participant['self'] as bool;
                      final label = isSelf ? 'Ты' : name;
                      final videoTrack = _firstVideoTrack(participant['participant']);
                      return SizedBox(
                        width: 132,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                width: 132,
                                height: 112,
                                child: videoTrack != null
                                    ? VideoTrackRenderer(videoTrack)
                                    : Container(
                                        color: isSelf ? discYouPurple.withOpacity(0.35) : const Color(0xFF39205F),
                                        child: Center(
                                          child: Text(
                                            label.isEmpty ? '?' : label.characters.first.toUpperCase(),
                                            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                            if (isSelf)
                              const Text('Ты', style: TextStyle(fontSize: 10, color: Colors.white54)),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 18),
              decoration: BoxDecoration(
                color: discYouSurface,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: discYouPurple.withOpacity(0.25)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _CallControl(
                    icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    label: _muted ? 'Включить' : 'Выключить',
                    active: !_muted,
                    onTap: _toggleMute,
                  ),
                  _CallControl(
                    icon: _cameraEnabled ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                    label: _cameraEnabled ? 'Камера' : 'Включить камеру',
                    active: _cameraEnabled,
                    onTap: _toggleCamera,
                  ),
                  _CallControl(
                    icon: Icons.call_end_rounded,
                    label: 'Выйти',
                    active: false,
                    onTap: () => Navigator.pop(context),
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
  StreamSubscription<List<Map<String, dynamic>>>? _presenceSubscription;
  Map<String, DateTime> _presence = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _presenceSubscription?.cancel();
    super.dispose();
  }

  void _subscribePresence(List<String> userIds) {
    _presenceSubscription?.cancel();
    if (userIds.isEmpty) {
      if (mounted) setState(() => _presence = {});
      return;
    }
    _presenceSubscription = Supabase.instance.client
        .from('user_presence')
        .stream(primaryKey: ['user_id'])
        .inFilter('user_id', userIds)
        .listen((rows) {
      if (!mounted) return;
      setState(() {
        _presence = {
          for (final row in rows)
            if (row['last_seen_at'] is String)
              row['user_id'] as String: DateTime.parse(row['last_seen_at'] as String).toUtc(),
        };
      });
    }, onError: (Object error) {
      debugPrint('Friend presence stream error: $error');
    });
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
      final otherIds = <String>[];
      for (final row in chatRows) {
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
      for (final row in chatRows) {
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
      _subscribePresence({...friendIds, ...uniqueOtherIds}.toList());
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
    if (query.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введи минимум 3 символа username.')),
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

  Future<void> _scanFriendQr() async {
    final scanned = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _DiscYouQrScanner()),
    );
    if (!mounted || scanned == null) return;
    final uri = Uri.tryParse(scanned);
    if (uri == null || uri.scheme != 'discyou' || uri.host != 'user' || uri.pathSegments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Это не QR-профиль DiscYou.')),
      );
      return;
    }
    final friendId = uri.pathSegments.first;
    if (friendId == _userId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Это твой собственный QR-код.')),
      );
      return;
    }
    try {
      final person = await Supabase.instance.client.from('profiles')
          .select('id,username,display_name')
          .eq('id', friendId)
          .maybeSingle();
      if (!mounted) return;
      if (person == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Профиль DiscYou не найден.')),
        );
        return;
      }
      if (_friends.any((friend) => friend['id'] == friendId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Этот пользователь уже у тебя в друзьях.')),
        );
        return;
      }
      await _sendFriendRequest(friendId);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось обработать QR-код: $error')),
      );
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
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(
        builder: (_) => DirectChatScreen(
          conversationId: conversation!['id'] as String,
          otherUserId: friendId,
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

  Widget _personTile(Map<String, dynamic> person, {Widget? trailing, VoidCallback? onTap}) {
    final name = (person['display_name'] as String?)?.trim();
    final username = person['username'] as String? ?? 'user';
    final userId = person['id'] as String?;
    final lastSeen = userId == null ? null : _presence[userId];
    final online = lastSeen != null &&
        DateTime.now().toUtc().difference(lastSeen) < const Duration(minutes: 2);
    return ListTile(
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFF39205F),
            child: Text(username.isNotEmpty ? username[0].toUpperCase() : '?'),
          ),
          if (online)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF35D07F),
                  shape: BoxShape.circle,
                  border: Border.all(color: discYouBackground, width: 2),
                ),
              ),
            ),
        ],
      ),
      title: Text(name?.isNotEmpty == true ? name! : '@' + username),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('@' + username, style: const TextStyle(color: Color(0xFFC7A6FF))),
          if (lastSeen != null)
            Text(
              online ? 'В сети' : 'Был(а) недавно',
              style: TextStyle(
                color: online ? const Color(0xFF35D07F) : Colors.white38,
                fontSize: 10,
              ),
            ),
        ],
      ),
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
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: 'Добавить по QR-коду',
                    onPressed: _scanFriendQr,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ]),
                if (_searchResults.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('РЕЗУЛЬТАТЫ ПОИСКА', style: TextStyle(color: Color(0xFFC7A6FF), fontWeight: FontWeight.bold)),
                  ..._searchResults.map((person) {
                    final alreadyFriend = _friends.any((friend) => friend['id'] == person['id']);
                    final pending = _outgoing.any((request) => request['receiver_id'] == person['id']);
                    return _personTile(person, trailing: alreadyFriend
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : pending
                            ? const Text('Отправлено', style: TextStyle(color: Colors.white54))
                            : IconButton(
                                tooltip: 'Добавить в друзья',
                                onPressed: () => _sendFriendRequest(person['id'] as String),
                                icon: const Icon(Icons.person_add_alt_1, color: discYouPurple),
                              ));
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
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openChat(person),
                    );
                  }),
              ],
            ),
    );
  }
}

class _CloudStorageScreen extends StatefulWidget {
  const _CloudStorageScreen();

  @override
  State<_CloudStorageScreen> createState() => _CloudStorageScreenState();
}

class _CloudStorageScreenState extends State<_CloudStorageScreen> {
  late Future<List<Map<String, dynamic>>> _files;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _files = _loadFiles();
  }

  Future<List<Map<String, dynamic>>> _loadFiles() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return [];
    final rows = await Supabase.instance.client.from('user_cloud_files')
        .select('id,file_name,storage_path,mime_type,file_size,created_at')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    return rows.map<Map<String, dynamic>>((row) => row).toList();
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  IconData _fileIcon(String mimeType) {
    if (mimeType.startsWith('image/')) return Icons.image_rounded;
    if (mimeType.startsWith('video/')) return Icons.video_file_rounded;
    if (mimeType == 'application/pdf') return Icons.picture_as_pdf_rounded;
    if (mimeType.contains('spreadsheet') || mimeType == 'application/vnd.ms-excel') {
      return Icons.table_chart_rounded;
    }
    return Icons.insert_drive_file_rounded;
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      final size = file.lengthSync() ?? (await file.length()) ?? 0;
      if (size <= 0 || size > 100 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Размер файла должен быть от 1 байта до 100 МБ.')),
        );
        return;
      }
      final extension = (file.extension ?? '').toLowerCase();
      const mimeTypes = {
        'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp',
        'mp4': 'video/mp4', 'mov': 'video/quicktime', 'webm': 'video/webm',
        'pdf': 'application/pdf', 'txt': 'text/plain', 'csv': 'text/csv',
        'md': 'text/markdown', 'json': 'application/json', 'zip': 'application/zip',
        'rtf': 'application/rtf', 'doc': 'application/msword', 'xls': 'application/vnd.ms-excel',
        'ppt': 'application/vnd.ms-powerpoint',
        'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Этот тип файла пока не поддерживается.')),
        );
        return;
      }
      final bytes = await file.readAsBytes();
      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path = '${user.id}/${DateTime.now().microsecondsSinceEpoch}_$safeName';
      setState(() => _uploading = true);
      final db = Supabase.instance.client;
      await db.storage.from('user-cloud').uploadBinary(
        path, bytes, fileOptions: FileOptions(contentType: mimeType),
      );
      try {
        await db.from('user_cloud_files').insert({
          'user_id': user.id,
          'file_name': file.name,
          'storage_path': path,
          'mime_type': mimeType,
          'file_size': bytes.length,
        });
      } catch (_) {
        await db.storage.from('user-cloud').remove([path]);
        rethrow;
      }
      if (!mounted) return;
      setState(() => _files = _loadFiles());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Файл сохранён в облаке DiscYou.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось загрузить файл: $error')),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _openFile(Map<String, dynamic> file) async {
    try {
      final url = await Supabase.instance.client.storage.from('user-cloud')
          .createSignedUrl(file['storage_path'] as String, 60 * 60);
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось открыть файл.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось получить ссылку на файл: $error')),
      );
    }
  }

  Future<void> _deleteFile(Map<String, dynamic> file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: discYouSurface,
        title: const Text('Удалить файл?'),
        content: Text('Файл «${file['file_name']}» будет удалён из облака.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final db = Supabase.instance.client;
      await db.storage.from('user-cloud').remove([file['storage_path'] as String]);
      await db.from('user_cloud_files').delete().eq('id', file['id']);
      if (mounted) setState(() => _files = _loadFiles());
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось удалить файл: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Облачное хранилище'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: () => setState(() => _files = _loadFiles()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _uploading ? null : _pickAndUpload,
        icon: _uploading
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add_rounded),
        label: Text(_uploading ? 'Загрузка…' : 'Загрузить файл'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _files,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Не удалось загрузить список файлов: ${snapshot.error}'));
          }
          final files = snapshot.data ?? [];
          if (files.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_outlined, size: 62, color: discYouPurple),
                    SizedBox(height: 14),
                    Text('Твоё облако пока пустое', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    SizedBox(height: 8),
                    Text('Загружай документы, фотографии и видео. Файлы доступны только тебе.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
                  ],
                ),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => setState(() => _files = _loadFiles()),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
              itemCount: files.length,
              separatorBuilder: (_, __) => const Divider(color: Colors.white10),
              itemBuilder: (context, index) {
                final file = files[index];
                final createdAt = DateTime.tryParse(file['created_at'] as String? ?? '')?.toLocal();
                final dateLabel = createdAt == null
                    ? ''
                    : '${createdAt.day.toString().padLeft(2, '0')}.${createdAt.month.toString().padLeft(2, '0')}.${createdAt.year}';
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFF39205F),
                    child: Icon(_fileIcon(file['mime_type'] as String), color: const Color(0xFFD8BFFF)),
                  ),
                  title: Text(file['file_name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${_formatSize(file['file_size'] as int)} • $dateLabel',
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  onTap: () => _openFile(file),
                  trailing: IconButton(
                    tooltip: 'Удалить',
                    onPressed: () => _deleteFile(file),
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _DiscYouQrScanner extends StatefulWidget {
  const _DiscYouQrScanner();

  @override
  State<_DiscYouQrScanner> createState() => _DiscYouQrScannerState();
}

class _DiscYouQrScannerState extends State<_DiscYouQrScanner> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Сканировать QR-профиль')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_handled || capture.barcodes.isEmpty) return;
              final value = capture.barcodes.first.rawValue;
              if (value == null || value.isEmpty) return;
              _handled = true;
              Navigator.of(context).pop(value);
            },
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: discYouPink, width: 3),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
          const Positioned(
            left: 24,
            right: 24,
            bottom: 34,
            child: Text(
              'Наведи камеру на QR-код пользователя DiscYou',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600,
                shadows: [Shadow(color: Colors.black, blurRadius: 8)]),
            ),
          ),
        ],
      ),
    );
  }
}

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({
    super.key,
    required this.conversationId,
    required this.otherUserId,
    required this.otherName,
  });

  final String conversationId;
  final String otherUserId;
  final String otherName;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  bool _sending = false;
  String _wallpaperKey = 'ultraviolet';
  bool _calling = false;
  bool _sendingImage = false;
  bool _initialMessageSnapshotLoaded = false;
  String? _lastObservedMessageId;
  String? _replyToId;
  String? _replyPreview;
  String? _editingMessageId;
  final ImagePicker _imagePicker = ImagePicker();
  final AudioRecorder _voiceRecorder = AudioRecorder();
  Timer? _voiceTimer;
  String? _voiceRecordingPath;
  bool _recordingVoice = false;
  int _voiceSeconds = 0;
  late final Stream<List<Map<String, dynamic>>> _messageStream;
  late final Stream<List<Map<String, dynamic>>> _reactionStream;
  late final Stream<List<Map<String, dynamic>>> _typingStream;
  late final Stream<List<Map<String, dynamic>>> _otherPresenceStream;
  Timer? _typingClearTimer;
  DateTime? _lastTypingSentAt;

  @override
  void initState() {
    super.initState();
    _activeDirectConversationId = widget.conversationId;
    _loadWallpaper();
    _messageStream = Supabase.instance.client.from('direct_messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', widget.conversationId)
        .order('created_at');
    _reactionStream = Supabase.instance.client.from('message_reactions')
        .stream(primaryKey: ['id'])
        .order('created_at');
    _typingStream = Supabase.instance.client.from('typing_indicators')
        .stream(primaryKey: ['conversation_id', 'user_id'])
        .eq('conversation_id', widget.conversationId);
    _otherPresenceStream = Supabase.instance.client.from('user_presence')
        .stream(primaryKey: ['user_id'])
        .eq('user_id', widget.otherUserId);
  }

  @override
  void dispose() {
    if (_activeDirectConversationId == widget.conversationId) {
      _activeDirectConversationId = null;
    }
    _messageController.dispose();
    _typingClearTimer?.cancel();
    unawaited(_clearTyping());
    _voiceTimer?.cancel();
    unawaited(_voiceRecorder.dispose());
    super.dispose();
  }

  Color get _wallpaperColor {
    switch (_wallpaperKey) {
      case 'midnight': return const Color(0xFF080B17);
      case 'ocean': return const Color(0xFF071923);
      case 'rose': return const Color(0xFF1C0B19);
      case 'forest': return const Color(0xFF0B1914);
      default: return discYouBackground;
    }
  }

  Future<void> _loadWallpaper() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final row = await db.from('direct_conversation_preferences')
          .select('wallpaper_key')
          .eq('conversation_id', widget.conversationId)
          .eq('user_id', userId)
          .maybeSingle();
      if (mounted && row != null) {
        setState(() => _wallpaperKey = row['wallpaper_key'] as String? ?? 'ultraviolet');
      }
    } catch (error) {
      debugPrint('Chat wallpaper load failed: $error');
    }
  }

  Future<void> _setWallpaper(String key) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await Supabase.instance.client.from('direct_conversation_preferences').upsert({
        'conversation_id': widget.conversationId,
        'user_id': userId,
        'wallpaper_key': key,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'conversation_id,user_id');
      if (mounted) setState(() => _wallpaperKey = key);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить обои чата: $error')),
      );
    }
  }

  void _onTypingChanged(String value) {
    if (value.trim().isEmpty) {
      _clearTyping();
      return;
    }
    _typingClearTimer?.cancel();
    final now = DateTime.now();
    if (_lastTypingSentAt == null ||
        now.difference(_lastTypingSentAt!) >= const Duration(seconds: 1)) {
      _lastTypingSentAt = now;
      _publishTyping();
    }
    _typingClearTimer = Timer(const Duration(seconds: 3), _clearTyping);
  }

  Future<void> _publishTyping() async {
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('typing_indicators').upsert({
        'conversation_id': widget.conversationId,
        'user_id': userId,
        'last_typed_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'conversation_id,user_id');
    } catch (error) {
      debugPrint('Typing status update failed: $error');
    }
  }

  Future<void> _clearTyping() async {
    _typingClearTimer?.cancel();
    _typingClearTimer = null;
    _lastTypingSentAt = null;
    final db = Supabase.instance.client;
    final userId = db.auth.currentUser?.id;
    if (userId == null) return;
    try {
      await db.from('typing_indicators')
          .delete()
          .eq('conversation_id', widget.conversationId)
          .eq('user_id', userId);
    } catch (error) {
      debugPrint('Typing status cleanup failed: $error');
    }
  }

  Future<void> _startAudioCall() => _startCall(video: false);

  Future<void> _startVideoCall() => _startCall(video: true);

  Future<void> _startCall({required bool video}) async {
    if (_calling) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _calling = true);
    Room? room;
    String? createdCallId;
    try {
      final conversation = await db.from('direct_conversations')
          .select('user_one,user_two')
          .eq('id', widget.conversationId)
          .single();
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
        'call_type': video ? 'video' : 'audio',
        'status': 'ringing',
      }).select('id').single();
      createdCallId = call['id'] as String;
      await _sendPushNotification({'type': 'call', 'call_id': createdCallId});
      final response = await db.functions.invoke('livekit-token', body: {'call_id': createdCallId});
      if (response.status < 200 || response.status >= 300) {
        throw Exception('Не удалось получить токен звонка.');
      }
      final data = response.data as Map<String, dynamic>;
      room = Room();
      await room.connect(data['server_url'] as String, data['participant_token'] as String);
      await room.localParticipant?.setMicrophoneEnabled(true);
      if (video) await room.localParticipant?.setCameraEnabled(true);
      await _startCallForegroundService(widget.otherName, video: video);
      if (!mounted) {
        await room.disconnect();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => DiscYouCallScreen(
          room: room!,
          otherName: widget.otherName,
          callId: createdCallId!,
          isVideo: video,
        ),
      ));
    } catch (error) {
      await room?.disconnect();
      if (createdCallId != null) {
        try {
          await db.from('call_signals').update({
            'status': 'cancelled',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }).eq('id', createdCallId);
        } catch (_) {}
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать звонок: $error')),
      );
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  Future<void> _toggleVoiceRecording() async {
    if (_recordingVoice) {
      await _finishVoiceRecording();
      return;
    }
    if (_sendingImage || _sending) return;
    try {
      final allowed = await _voiceRecorder.hasPermission();
      if (!allowed) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Разреши доступ к микрофону для записи голосового сообщения.')),
        );
        return;
      }
      final directory = await Directory.systemTemp.createTemp('discyou_voice_');
      final path = '${directory.path}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _voiceRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
        ),
        path: path,
      );
      if (!mounted) {
        await _voiceRecorder.cancel();
        return;
      }
      setState(() {
        _recordingVoice = true;
        _voiceRecordingPath = path;
        _voiceSeconds = 0;
      });
      _voiceTimer?.cancel();
      _voiceTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_recordingVoice) return;
        if (_voiceSeconds >= 119) {
          _finishVoiceRecording();
          return;
        }
        setState(() => _voiceSeconds++);
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось начать запись: $error')),
      );
    }
  }

  Future<void> _finishVoiceRecording() async {
    _voiceTimer?.cancel();
    _voiceTimer = null;
    String? path;
    try {
      path = await _voiceRecorder.stop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось завершить запись: $error')),
      );
    }
    if (mounted) setState(() => _recordingVoice = false);
    final recordingPath = path ?? _voiceRecordingPath;
    _voiceRecordingPath = null;
    if (recordingPath == null) return;
    final file = File(recordingPath);
    try {
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) {
        await _uploadChatMedia(
          bytes: bytes,
          fileName: 'voice_message.m4a',
          mimeType: 'audio/mp4',
          prefix: 'audio',
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить голосовое сообщение: $error')),
      );
    } finally {
      try {
        if (await file.exists()) await file.delete();
        if (await file.parent.exists()) await file.parent.delete();
      } catch (_) {}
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

  Future<void> _uploadChatMedia({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    required String prefix,
  }) async {
    if (_sendingImage || _sending) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    if (bytes.isEmpty || bytes.length > 50 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Файл должен быть меньше 50 МБ.')),
      );
      return;
    }
    final safeName = fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    setState(() => _sendingImage = true);
    try {
      final path = '${widget.conversationId}/${user.id}/${DateTime.now().microsecondsSinceEpoch}_$safeName';
      await db.storage.from('direct-chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: mimeType),
      );
      final inserted = await db.from('direct_messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': user.id,
        'content': '$prefix:$path|$safeName',
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось отправить файл: $error')),
      );
    } finally {
      if (mounted) setState(() => _sendingImage = false);
    }
  }

  Future<void> _sendVideo() async {
    if (_sendingImage || _sending) return;
    try {
      final picked = await _imagePicker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(minutes: 5),
      );
      if (picked == null || !mounted) return;
      final extension = picked.name.split('.').last.toLowerCase();
      const types = {
        'mp4': 'video/mp4',
        'mov': 'video/quicktime',
        'webm': 'video/webm',
      };
      final mimeType = types[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Поддерживаются MP4, MOV и WEBM.')),
        );
        return;
      }
      final bytes = await picked.readAsBytes();
      await _uploadChatMedia(
        bytes: bytes, fileName: picked.name, mimeType: mimeType, prefix: 'video',
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось выбрать видео: $error')),
      );
    }
  }

  Future<void> _sendFile() async {
    if (_sendingImage || _sending) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      final extension = (file.extension ?? '').toLowerCase();
      const types = {
        'pdf': 'application/pdf',
        'txt': 'text/plain',
        'csv': 'text/csv',
        'md': 'text/markdown',
        'json': 'application/json',
        'zip': 'application/zip',
        'rtf': 'application/rtf',
        'doc': 'application/msword',
        'xls': 'application/vnd.ms-excel',
        'ppt': 'application/vnd.ms-powerpoint',
        'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      };
      final mimeType = types[extension];
      if (mimeType == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Этот тип файла пока не поддерживается.')),
        );
        return;
      }
      final fileSize = file.lengthSync() ?? (await file.length()) ?? 0;
      if (fileSize > 50 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Файл должен быть меньше 50 МБ.')),
        );
        return;
      }
      final bytes = await file.readAsBytes();
      await _uploadChatMedia(
        bytes: bytes, fileName: file.name, mimeType: mimeType, prefix: 'file',
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось выбрать файл: $error')),
      );
    }
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (_sending || !isValidDiscYouMessage(content)) return;
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    setState(() => _sending = true);
    try {
      if (_editingMessageId != null) {
        await db.from('direct_messages')
            .update({'content': content})
            .eq('id', _editingMessageId!);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Сообщение изменено.')),
          );
        }
      } else {
        final inserted = await db.from('direct_messages').insert({
          'conversation_id': widget.conversationId,
          'sender_id': user.id,
          'content': content,
          if (_replyToId != null) 'reply_to_id': _replyToId,
        }).select('id').single();
        await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      }
      _messageController.clear();
      await _clearTyping();
      if (mounted) setState(() {
        _editingMessageId = null;
        _replyToId = null;
        _replyPreview = null;
      });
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

  void _startReply(Map<String, dynamic> message) {
    final content = message['content'] as String? ?? '';
    setState(() {
      _editingMessageId = null;
      _replyToId = message['id'] as String;
      _clearTyping();
      _replyPreview = content.startsWith('photo:')
          ? 'Фотография'
          : content.startsWith('video:')
              ? 'Видео'
              : content.startsWith('audio:')
                  ? 'Голосовое сообщение'
                  : content.startsWith('file:')
                      ? (content.substring(5).split('|').length > 1
                          ? 'Файл: ${content.substring(5).split('|')[1]}'
                          : 'Файл')
                      : content;
      _messageController.clear();
    });
  }

  void _startEdit(Map<String, dynamic> message) {
    final content = message['content'] as String? ?? '';
    if (content.startsWith('photo:') || content.startsWith('video:') || content.startsWith('audio:') || content.startsWith('file:')) return;
    setState(() {
      _replyToId = null;
      _clearTyping();
      _replyPreview = content;
      _editingMessageId = message['id'] as String;
      _messageController.text = content;
    });
  }

  Future<void> _toggleReaction(String messageId, String emoji) async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final existing = await db.from('message_reactions')
          .select('id')
          .eq('direct_message_id', messageId)
          .eq('user_id', user.id)
          .eq('emoji', emoji)
          .maybeSingle();
      if (existing != null) {
        await db.from('message_reactions').delete().eq('id', existing['id']);
      } else {
        await db.from('message_reactions').insert({
          'direct_message_id': messageId,
          'user_id': user.id,
          'emoji': emoji,
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось поставить реакцию: $error')),
        );
      }
    }
  }

  Future<void> _forwardMessage(Map<String, dynamic> message) async {
    final db = Supabase.instance.client;
    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      final rows = await db.from('friendships')
          .select('user_low,user_high')
          .or('user_low.eq.${user.id},user_high.eq.${user.id}');
      final friendIds = rows.map<String>((row) =>
        row['user_low'] == user.id ? row['user_high'] as String : row['user_low'] as String
      ).toSet().toList();
      if (friendIds.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Сначала добавь друга, чтобы переслать ему сообщение.')),
        );
        return;
      }
      final profiles = await db.from('profiles')
          .select('id,username,display_name,avatar_url')
          .inFilter('id', friendIds);
      final people = profiles.map<Map<String, dynamic>>((row) => row).toList();
      if (!mounted) return;
      final targetId = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: discYouSurface,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: SizedBox(
            height: 420,
            child: Column(children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Переслать другу', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
              Expanded(child: ListView.builder(
                itemCount: people.length,
                itemBuilder: (context, index) {
                  final person = people[index];
                  final displayName = (person['display_name'] as String?)?.trim();
                  final username = person['username'] as String? ?? 'user';
                  final name = displayName?.isNotEmpty == true ? displayName! : '@$username';
                  final avatar = person['avatar_url'] as String?;
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF39205F),
                      backgroundImage: avatar == null || avatar.isEmpty ? null : NetworkImage(avatar),
                      child: avatar == null || avatar.isEmpty
                          ? Text(name.characters.first.toUpperCase())
                          : null,
                    ),
                    title: Text(name),
                    subtitle: Text('@$username'),
                    onTap: () => Navigator.pop(sheetContext, person['id'] as String),
                  );
                },
              )),
            ]),
          ),
        ),
      );
      if (!mounted || targetId == null) return;
      final first = user.id.compareTo(targetId) < 0 ? user.id : targetId;
      final second = user.id.compareTo(targetId) < 0 ? targetId : user.id;
      var conversation = await db.from('direct_conversations')
          .select('id')
          .eq('user_one', first)
          .eq('user_two', second)
          .maybeSingle();
      if (conversation == null) {
        conversation = await db.from('direct_conversations').insert({
          'user_one': first,
          'user_two': second,
          'created_by': user.id,
        }).select('id').single();
      }
      final conversationId = conversation['id'] as String;
      final originalContent = message['content'] as String? ?? '';
      var forwardedContent = originalContent;
      final isPhoto = originalContent.startsWith('photo:');
      final isVideo = originalContent.startsWith('video:');
      final isAudio = originalContent.startsWith('audio:');
      final isFile = originalContent.startsWith('file:');
      if (isPhoto || isVideo || isAudio || isFile) {
        final prefix = isPhoto ? 'photo' : isVideo ? 'video' : isAudio ? 'audio' : 'file';
        final bucket = isPhoto ? 'direct-chat-images' : 'direct-chat-media';
        final rawParts = originalContent.substring(isPhoto ? 6 : isVideo || isAudio ? 6 : 5).split('|');
        final sourcePath = rawParts.first;
        final fileName = rawParts.length > 1 ? rawParts[1] : sourcePath.split('/').last;
        final extension = fileName.split('.').last.toLowerCase();
        const mimeTypes = {
          'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
          'webp': 'image/webp', 'gif': 'image/gif',
          'mp4': 'video/mp4', 'mov': 'video/quicktime', 'webm': 'video/webm',
          'm4a': 'audio/mp4', 'pdf': 'application/pdf', 'txt': 'text/plain',
          'csv': 'text/csv', 'md': 'text/markdown', 'json': 'application/json',
          'zip': 'application/zip', 'rtf': 'application/rtf',
          'doc': 'application/msword', 'xls': 'application/vnd.ms-excel',
          'ppt': 'application/vnd.ms-powerpoint',
          'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
          'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        };
        final mimeType = mimeTypes[extension];
        if (mimeType == null) throw Exception('Нельзя переслать этот тип файла.');
        final bytes = await db.storage.from(bucket).download(sourcePath);
        final newPath = '$conversationId/${user.id}/${DateTime.now().microsecondsSinceEpoch}_$fileName';
        await db.storage.from(bucket).uploadBinary(
          newPath, bytes, fileOptions: FileOptions(contentType: mimeType),
        );
        forwardedContent = '$prefix:$newPath${isPhoto ? '' : '|$fileName'}';
      }
      final inserted = await db.from('direct_messages').insert({
        'conversation_id': conversationId,
        'sender_id': user.id,
        'content': forwardedContent,
      }).select('id').single();
      await _sendPushNotification({'type': 'message', 'message_id': inserted['id']});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение переслано.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось переслать сообщение: $error')),
      );
    }
  }

  Future<void> _showMessageActions(Map<String, dynamic> message, bool mine) async {
    final content = message['content'] as String? ?? '';
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: discYouSurface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.reply_rounded, color: discYouPurple),
            title: const Text('Ответить'),
            onTap: () => Navigator.pop(sheetContext, 'reply'),
          ),
          ListTile(
            leading: const Icon(Icons.add_reaction_outlined, color: discYouPurple),
            title: const Text('Добавить реакцию'),
            onTap: () => Navigator.pop(sheetContext, 'react'),
          ),
          ListTile(
            leading: const Icon(Icons.forward_rounded, color: discYouPurple),
            title: const Text('Переслать'),
            onTap: () => Navigator.pop(sheetContext, 'forward'),
          ),
          if (mine && !content.startsWith('photo:') && !content.startsWith('video:') && !content.startsWith('audio:') && !content.startsWith('file:'))
            ListTile(
              leading: const Icon(Icons.edit_rounded, color: discYouPurple),
              title: const Text('Изменить сообщение'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              title: const Text('Удалить сообщение'),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          if (!content.startsWith('photo:') && !content.startsWith('video:') && !content.startsWith('audio:') && !content.startsWith('file:'))
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Копировать'),
              onTap: () => Navigator.pop(sheetContext, 'copy'),
            ),
        ]),
      ),
    );
    if (!mounted || action == null) return;
    final messageId = message['id'] as String;
    switch (action) {
      case 'reply':
        _startReply(message);
        break;
      case 'edit':
        _startEdit(message);
        break;
      case 'copy':
        await Clipboard.setData(ClipboardData(text: content));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Сообщение скопировано.')),
          );
        }
        break;
      case 'forward':
        await _forwardMessage(message);
        break;
      case 'react':
        final emoji = await showModalBottomSheet<String>(
          context: context,
          backgroundColor: discYouSurface,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Wrap(
                alignment: WrapAlignment.spaceEvenly,
                spacing: 12,
                children: ['💜','❤️','😂','🔥','👍','👎','😮','😢'].map((value) =>
                  IconButton(
                    iconSize: 28,
                    onPressed: () => Navigator.pop(sheetContext, value),
                    icon: Text(value, style: const TextStyle(fontSize: 25)),
                  ),
                ).toList(),
              ),
            ),
          ),
        );
        if (emoji != null && mounted) await _toggleReaction(messageId, emoji);
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: discYouSurface,
            title: const Text('Удалить сообщение?'),
            content: const Text('Это действие нельзя отменить.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Отмена')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Удалить'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          try {
            final db = Supabase.instance.client;
            if (content.startsWith('photo:') || content.startsWith('video:') ||
                content.startsWith('audio:') || content.startsWith('file:')) {
              final isPhoto = content.startsWith('photo:');
              final path = content.substring(isPhoto ? 6 : content.startsWith('file:') ? 5 : 6).split('|').first;
              final bucket = isPhoto ? 'direct-chat-images' : 'direct-chat-media';
              try {
                await db.storage.from(bucket).remove([path]);
              } catch (storageError) {
                debugPrint('Media cleanup failed: $storageError');
              }
            }
            await db.from('direct_messages').delete().eq('id', messageId);
          } catch (error) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Не удалось удалить сообщение: $error')),
            );
          }
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _wallpaperColor,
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
              StreamBuilder<List<Map<String, dynamic>>>(
                 stream: _typingStream,
                 builder: (context, typingSnapshot) {
                   final rows = typingSnapshot.data ?? [];
                   final now = DateTime.now().toUtc();
                   final otherTyping = rows.any((row) {
                     if (row['user_id'] != widget.otherUserId) return false;
                     final value = row['last_typed_at'] as String?;
                     if (value == null) return false;
                     return now.difference(DateTime.parse(value).toUtc()) < const Duration(seconds: 5);
                   });
                   if (otherTyping) {
                     return const Text('печатает…', style: TextStyle(fontSize: 11, color: discYouPink));
                   }
                   return StreamBuilder<List<Map<String, dynamic>>>(
                     stream: _otherPresenceStream,
                     builder: (context, presenceSnapshot) {
                       final presenceRows = presenceSnapshot.data ?? [];
                       final lastSeen = presenceRows.isEmpty ? null : presenceRows.first['last_seen_at'] as String?;
                       final online = lastSeen != null &&
                           now.difference(DateTime.parse(lastSeen).toUtc()) < const Duration(minutes: 2);
                       return Text(
                         online ? 'В сети' : 'Не в сети',
                         style: TextStyle(
                           fontSize: 11,
                           color: online ? const Color(0xFF35D07F) : Colors.white54,
                         ),
                       );
                     },
                   );
                 },
               ),
            ],
          )),
        ]),
        actions: [
          IconButton(
            tooltip: 'Аудиозвонок',
            onPressed: _calling ? null : _startAudioCall,
            icon: _calling
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.call_rounded),
          ),
          IconButton(
            tooltip: 'Видеозвонок',
            onPressed: _calling ? null : _startVideoCall,
            icon: const Icon(Icons.videocam_rounded),
          ),
        
           PopupMenuButton<String>(
             tooltip: 'Обои чата',
             icon: const Icon(Icons.wallpaper_rounded),
             onSelected: _setWallpaper,
             itemBuilder: (context) => const [
               PopupMenuItem(value: 'ultraviolet', child: Text('Ультрафиолет')),
               PopupMenuItem(value: 'midnight', child: Text('Полночь')),
               PopupMenuItem(value: 'ocean', child: Text('Океан')),
               PopupMenuItem(value: 'rose', child: Text('Розовый неон')),
               PopupMenuItem(value: 'forest', child: Text('Лес')),
             ],
           ),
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
              final messages = [...snapshot.data!]..sort((a, b) => DateTime.parse(a['created_at'] as String).compareTo(DateTime.parse(b['created_at'] as String)));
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
              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: _reactionStream,
                builder: (context, reactionSnapshot) {
                  final allReactions = reactionSnapshot.data ?? [];
                  return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final message = messages[index];
                  final mine = message['sender_id'] == Supabase.instance.client.auth.currentUser?.id;
                  final messageId = message['id'] as String;
                  final reactions = allReactions.where((r) => r['direct_message_id'] == messageId).toList();
                  final reactionCounts = <String, int>{};
                  for (final reaction in reactions) {
                    final emoji = reaction['emoji'] as String;
                    reactionCounts[emoji] = (reactionCounts[emoji] ?? 0) + 1;
                  }
                  final replyId = message['reply_to_id'] as String?;
                  final replyMatches = replyId == null ? <Map<String, dynamic>>[] :
                    messages.where((candidate) => candidate['id'] == replyId).toList();
                  final repliedTo = replyMatches.isEmpty ? null : replyMatches.first;
                  final createdAt = DateTime.parse(message['created_at'] as String).toLocal();
                  final timeLabel = '${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}';
                  return Align(
                    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () => _showMessageActions(message, mine),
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
                            if (repliedTo != null)
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(bottom: 7),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(9),
                                  border: const Border(left: BorderSide(color: discYouPink, width: 3)),
                                ),
                                child: Text(
                                  (repliedTo['content'] as String).startsWith('photo:')
                                      ? '📷 Фотография'
                                      : repliedTo['content'] as String,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ),
                            _DirectMessageContent(content: message['content'] as String),
                            if (reactionCounts.isNotEmpty) ...[
                              const SizedBox(height: 7),
                              Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                children: reactionCounts.entries.map((entry) => ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text('${entry.key} ${entry.value}', style: const TextStyle(fontSize: 11)),
                                  onPressed: () => _toggleReaction(messageId, entry.key),
                                  backgroundColor: discYouPurple.withOpacity(0.18),
                                  side: BorderSide(color: discYouPurple.withOpacity(0.25)),
                                )).toList(),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              if (message['edited_at'] != null)
                                const Padding(
                                  padding: EdgeInsets.only(right: 5),
                                  child: Text('изменено', style: TextStyle(fontSize: 9, color: Colors.white38)),
                                ),
                              Text(timeLabel, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  );
                },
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
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_replyPreview != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: discYouSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: const Border(left: BorderSide(color: discYouPink, width: 3)),
                  ),
                  child: Row(children: [
                    Expanded(child: Text(
                      _editingMessageId != null ? 'Редактирование: $_replyPreview' : 'Ответ: $_replyPreview',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    )),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() {
                        _replyToId = null;
                        _replyPreview = null;
                        _editingMessageId = null;
                        _messageController.clear();
                      }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ]),
                ),
              Row(children: [
              IconButton(
                tooltip: 'Отправить фотографию',
                onPressed: (_sendingImage || _sending) ? null : _sendImage,
                icon: _sendingImage
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.image_rounded, color: discYouPurple),
              ),
              IconButton(
                tooltip: _recordingVoice ? 'Остановить и отправить голосовое' : 'Записать голосовое',
                onPressed: (_sendingImage || _sending) ? null : _toggleVoiceRecording,
                icon: Icon(
                  _recordingVoice ? Icons.stop_circle_rounded : Icons.mic_none_rounded,
                  color: _recordingVoice ? Colors.redAccent : discYouPurple,
                ),
              ),
              if (_recordingVoice)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '00:${_voiceSeconds.toString().padLeft(2, '0')}',
                    style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700),
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Прикрепить файл или видео',
                icon: const Icon(Icons.attach_file_rounded, color: discYouPurple),
                onSelected: (value) {
                  if (value == 'video') _sendVideo();
                  if (value == 'file') _sendFile();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'video', child: ListTile(
                    dense: true, leading: Icon(Icons.video_library_outlined),
                    title: Text('Видео'),
                  )),
                  PopupMenuItem(value: 'file', child: ListTile(
                    dense: true, leading: Icon(Icons.insert_drive_file_outlined),
                    title: Text('Документ или файл'),
                  )),
                ],
              ),
              Expanded(child: TextField(
                controller: _messageController,
                minLines: 1,
                maxLines: 4,
                maxLength: 4000,
                readOnly: _recordingVoice,
                decoration: const InputDecoration(hintText: 'Написать сообщение…', counterText: ''),
                onChanged: _onTypingChanged,
                onSubmitted: (_) => _sendMessage(),
              )),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _sendMessage,
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
              ),
            ]),
          ]),
        ),
        ),
      ]),
    );
  }
}


class _DirectMessageContent extends StatelessWidget {
  const _DirectMessageContent({
    required this.content,
    this.imageBucket = 'direct-chat-images',
    this.mediaBucket = 'direct-chat-media',
    this.signedUrlTtlSeconds = 60 * 60 * 24 * 7,
  });
  final String content;
  final String imageBucket;
  final String mediaBucket;
  final int signedUrlTtlSeconds;

  @override
  Widget build(BuildContext context) {
    if (content.startsWith('photo:')) {
      final path = content.substring(6);
      return FutureBuilder<String>(
        future: Supabase.instance.client.storage
            .from(imageBucket)
            .createSignedUrl(path, signedUrlTtlSeconds),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Не удалось загрузить фотографию',
                style: TextStyle(color: Colors.white70));
          }
          if (!snapshot.hasData) {
            return const SizedBox(
              width: 220, height: 150,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              snapshot.data!, width: 240, height: 240, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(
                width: 220, height: 120,
                child: Center(child: Text('Фото временно недоступно')),
              ),
            ),
          );
        },
      );
    }

    if (content.startsWith('video:') || content.startsWith('audio:') || content.startsWith('file:')) {
      final isVideo = content.startsWith('video:');
      final isAudio = content.startsWith('audio:');
      final prefixLength = isVideo || isAudio ? 6 : 5;
      final parts = content.substring(prefixLength).split('|');
      final path = parts.first;
      final fileName = parts.length > 1 ? parts[1] : (isVideo ? 'Видео' : isAudio ? 'Голосовое сообщение' : 'Файл');
      return FutureBuilder<String>(
        future: Supabase.instance.client.storage
            .from(mediaBucket)
            .createSignedUrl(path, signedUrlTtlSeconds),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text('Не удалось загрузить ${isVideo ? 'видео' : 'файл'}',
                style: const TextStyle(color: Colors.white70));
          }
          if (!snapshot.hasData) {
            return const SizedBox(
              width: 220, height: 90,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (isVideo) return _DirectVideoPlayer(key: ValueKey(snapshot.data!), url: snapshot.data!);
          if (isAudio) return _DirectAudioMessage(key: ValueKey(snapshot.data!), url: snapshot.data!);
          return _DirectFileAttachment(url: snapshot.data!, fileName: fileName);
        },
      );
    }
    return Text(content);
  }
}

class _DirectAudioMessage extends StatefulWidget {
  const _DirectAudioMessage({super.key, required this.url});
  final String url;

  @override
  State<_DirectAudioMessage> createState() => _DirectAudioMessageState();
}

class _DirectAudioMessageState extends State<_DirectAudioMessage> {
  final AudioPlayer _player = AudioPlayer();
  late final StreamSubscription<PlayerState> _stateSubscription;
  late final StreamSubscription<Duration> _durationSubscription;
  late final StreamSubscription<Duration> _positionSubscription;
  bool _playing = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  @override
  void initState() {
    super.initState();
    _stateSubscription = _player.onPlayerStateChanged.listen((state) {
      if (mounted) setState(() => _playing = state == PlayerState.playing);
    });
    _durationSubscription = _player.onDurationChanged.listen((duration) {
      if (mounted) setState(() => _duration = duration);
    });
    _positionSubscription = _player.onPositionChanged.listen((position) {
      if (mounted) setState(() => _position = position);
    });
  }

  @override
  void dispose() {
    _stateSubscription.cancel();
    _durationSubscription.cancel();
    _positionSubscription.cancel();
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    if (_playing) {
      await _player.pause();
    } else if (_position > Duration.zero && _position < _duration) {
      await _player.resume();
    } else {
      await _player.play(UrlSource(widget.url));
    }
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final progress = _duration.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0).toDouble();
    return Container(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        IconButton(
          onPressed: _togglePlayback,
          icon: Icon(_playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
              color: discYouPink, size: 32),
        ),
        Expanded(child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Голосовое сообщение', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(discYouPink),
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatDuration(_position)} / ${_formatDuration(_duration)}',
              style: const TextStyle(fontSize: 9, color: Colors.white60),
            ),
          ],
        )),
      ]),
    );
  }
}

class _DirectVideoPlayer extends StatefulWidget {
  const _DirectVideoPlayer({super.key, required this.url});
  final String url;

  @override
  State<_DirectVideoPlayer> createState() => _DirectVideoPlayerState();
}

class _DirectVideoPlayerState extends State<_DirectVideoPlayer> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialize;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _initialize = _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initialize,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text('Не удалось воспроизвести видео',
              style: TextStyle(color: Colors.white70));
        }
        if (!snapshot.hasData && !_controller.value.isInitialized) {
          return const SizedBox(
            width: 240, height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (!_controller.value.isInitialized) {
          return const Text('Видео временно недоступно');
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: GestureDetector(
            onTap: () {
              setState(() {
                if (_controller.value.isPlaying) {
                  _controller.pause();
                } else {
                  _controller.play();
                }
              });
            },
            child: AspectRatio(
              aspectRatio: _controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  VideoPlayer(_controller),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.45),
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        _controller.value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: Colors.white, size: 32,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DirectFileAttachment extends StatelessWidget {
  const _DirectFileAttachment({required this.url, required this.fileName});
  final String url;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final opened = await launchUrl(
          Uri.parse(url), mode: LaunchMode.externalApplication,
        );
        if (!opened && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось открыть файл на устройстве.')),
          );
        }
      },
      child: Container(
        constraints: const BoxConstraints(maxWidth: 250),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.18),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.insert_drive_file_rounded, color: discYouPink, size: 28),
          const SizedBox(width: 10),
          Flexible(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(fileName, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              const Text('Нажми, чтобы открыть', style: TextStyle(
                color: Colors.white54, fontSize: 10,
              )),
            ],
          )),
        ]),
      ),
    );
  }
}

class DiscYouCallScreen extends StatefulWidget {
  const DiscYouCallScreen({
    super.key,
    required this.room,
    required this.otherName,
    required this.callId,
    this.isVideo = false,
  });
  final Room room;
  final String otherName;
  final String callId;
  final bool isVideo;

  @override
  State<DiscYouCallScreen> createState() => _DiscYouCallScreenState();
}

class _DiscYouCallScreenState extends State<DiscYouCallScreen> {
  bool _muted = false;
  bool _cameraEnabled = false;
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
    _cameraEnabled = widget.isVideo;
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
    final next = !_cameraEnabled;
    try {
      await widget.room.localParticipant?.setCameraEnabled(next);
      if (mounted) setState(() => _cameraEnabled = next);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось включить камеру: $error')),
      );
    }
  }

  VideoTrack? _firstVideoTrack(dynamic participant) {
    if (participant == null) return null;
    for (final publication in participant.videoTrackPublications) {
      if (!publication.muted) {
        final track = publication.track;
        if (track is VideoTrack) return track;
      }
    }
    return null;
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
                    Text(
                       widget.isVideo ? 'DiscYou · защищённый видеозвонок' : 'DiscYou · защищённый аудиозвонок',
                       style: const TextStyle(color: Colors.white60, fontSize: 12),
                     ),
                    const Spacer(),
                    const SizedBox(width: 8),
                  ],
                ),
              ),
                      Builder(builder: (context) {
                final remoteParticipants = widget.room.remoteParticipants.values.toList();
                final remoteParticipant = remoteParticipants.isEmpty ? null : remoteParticipants.first;
                final remoteTrack = _firstVideoTrack(remoteParticipant);
                final localTrack = _firstVideoTrack(widget.room.localParticipant);
                final showVideo = widget.isVideo || _cameraEnabled || remoteTrack != null;
                if (showVideo) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (remoteTrack != null)
                              VideoTrackRenderer(remoteTrack)
                            else
                              Container(
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color(0xFF2C1A45), Color(0xFF0D0A16)],
                                  ),
                                ),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircleAvatar(
                                        radius: 48,
                                        backgroundColor: discYouPurple,
                                        child: Text(initials, style: const TextStyle(
                                          color: Colors.white, fontSize: 38, fontWeight: FontWeight.w800,
                                        )),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(widget.otherName, style: const TextStyle(
                                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700,
                                      )),
                                      const SizedBox(height: 6),
                                      Text(_status, style: const TextStyle(color: Colors.white60)),
                                    ],
                                  ),
                                ),
                              ),
                            if (localTrack != null)
                              Positioned(
                                right: 12,
                                top: 12,
                                width: 104,
                                height: 150,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: VideoTrackRenderer(localTrack),
                                ),
                              ),
                            Positioned(
                              left: 14,
                              bottom: 14,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.55),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  child: Text(
                                    _connectedAt == null ? _status : _formattedDuration,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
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
                            textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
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
                      ],
                    ),
                  ),
                );
              }),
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
                          icon: _cameraEnabled ? Icons.videocam_rounded : Icons.videocam_off_rounded,
                          label: _cameraEnabled ? 'Камера' : 'Включить камеру',
                          active: _cameraEnabled,
                          onTap: _ending ? null : _toggleCamera,
                        ),
                         _CallControl(
                          icon: _speakerOn ? Icons.volume_up_rounded : Icons.hearing_rounded,
                          label: _speakerOn ? 'Динамик' : 'Наушник',
                          active: _speakerOn,
                          onTap: _ending ? null : _toggleSpeaker,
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
