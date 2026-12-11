import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import '../catalog/catalog_map_screen.dart';

/// Экран входа (SYS-ACC-030 — основной вход по SMS-коду; SYS-ACC-010 — запасной по логину и паролю).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _useOtp = true;
  bool _codeSent = false;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};
  int _resendSeconds = 0;
  Timer? _resendTimer;

  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePass = true;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds--);
      }
    });
  }

  Future<void> _sendOtp() async {
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await widget.appState.requestOtp(_phoneCtrl.text);
      if (mounted) {
        setState(() => _codeSent = true);
        _startResendCountdown();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserError(e, widget.appState.strings);
          _fieldErrors = e.fields;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = formatUserError(e, widget.appState.strings));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await widget.appState.verifyOtp(_phoneCtrl.text, _codeCtrl.text);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserError(e, widget.appState.strings);
          _fieldErrors = e.fields;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = formatUserError(e, widget.appState.strings));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginPassword() async {
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      await widget.appState.loginWithPassword(_loginCtrl.text, _passCtrl.text);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = formatUserError(e, widget.appState.strings);
          _fieldErrors = e.fields;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = formatUserError(e, widget.appState.strings));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fillDemo() {
    setState(() {
      _error = null;
      _fieldErrors = const {};
      if (_useOtp) {
        _phoneCtrl.text = '+992 90 555 01 01';
        _codeCtrl.text = '1234';
        _codeSent = true;
      } else {
        _loginCtrl.text = 'ustod';
        _passCtrl.text = 'Pass1234';
      }
    });
  }

  Future<void> _openServerSettings() async {
    final ctrl = TextEditingController(text: widget.appState.baseUrl);
    var mode = widget.appState.mode;
    final s = L10n.of(context);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.dataModeLabel),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<DataMode>(
                segments: const [
                  ButtonSegment(
                    value: DataMode.mock,
                    icon: Icon(Icons.science_outlined),
                    label: Text('Mock'),
                  ),
                  ButtonSegment(
                    value: DataMode.api,
                    icon: Icon(Icons.cloud_outlined),
                    label: Text('API'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (sel) =>
                    setDialogState(() => mode = sel.first),
              ),
              if (mode == DataMode.api) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL',
                    hintText: 'http://10.0.2.2:8080',
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: () {
                widget.appState.configureDataSource(mode, baseUrl: ctrl.text);
                Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: SoftPageBackdrop(
        imageAsset: LiniyaAssets.loginBg,
        veilOpacity: 0.92,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HeroImageBanner(
                      imageAsset: LiniyaAssets.heroCampus,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              GestureDetector(
                                onLongPress: _openServerSettings,
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.25),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.school_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s.appName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    Text(
                                      s.appSubtitle,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: LiniyaColors.slate200,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              ActionChip(
                                label: Text(
                                  switch (widget.appState.locale) {
                                    AppLocale.ru => 'RU',
                                    AppLocale.tg => 'TJ',
                                    AppLocale.en => 'EN',
                                  },
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: LiniyaColors.brandDark,
                                  ),
                                ),
                                backgroundColor: Colors.white,
                                side: BorderSide.none,
                                onPressed: widget.appState.toggleLocale,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _heroFeaturePill(
                                Icons.calendar_today_outlined,
                                s.tr3(
                                  'Расписание и ДЗ',
                                  'Ҷадвал ва вазифа',
                                  'Schedule & HW',
                                ),
                              ),
                              _heroFeaturePill(
                                Icons.trending_up_rounded,
                                s.tr3(
                                  'Успехи ребёнка',
                                  'Пешрафти фарзанд',
                                  'Child progress',
                                ),
                              ),
                              _heroFeaturePill(
                                Icons.verified_user_outlined,
                                s.tr3(
                                  'Прозрачная оплата',
                                  'Пардохти шаффоф',
                                  'Clear billing',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _formKey,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  s.loginTitle,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SegmentedButton<bool>(
                                  segments: [
                                    ButtonSegment(
                                        value: true, label: Text(s.otpTab)),
                                    ButtonSegment(
                                        value: false,
                                        label: Text(s.passwordTab)),
                                  ],
                                  selected: {_useOtp},
                                  onSelectionChanged: _busy
                                      ? null
                                      : (sel) => setState(() {
                                            _useOtp = sel.first;
                                            _error = null;
                                            _fieldErrors = const {};
                                          }),
                                ),
                                const SizedBox(height: 16),
                                if (_error != null) ...[
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: context.dangerBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: context.dangerFg
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Text(
                                      _error!,
                                      style: TextStyle(
                                        color: context.dangerFg,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                if (_useOtp) ...[
                                  TextFormField(
                                    controller: _phoneCtrl,
                                    enabled: !_codeSent && !_busy,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: _codeSent
                                        ? TextInputAction.next
                                        : TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber
                                    ],
                                    validator: (v) {
                                      final digits = (v ?? '')
                                          .replaceAll(RegExp(r'\D'), '');
                                      if (digits.length < 9) {
                                        return s.tr(
                                          'Укажите номер телефона',
                                          'Рақами телефонро ворид кунед',
                                        );
                                      }
                                      return null;
                                    },
                                    decoration: InputDecoration(
                                      labelText: s.phoneLabel,
                                      hintText: s.phoneHint,
                                      prefixIcon:
                                          const Icon(Icons.phone_outlined),
                                      errorText: _fieldErrors['phone'],
                                    ),
                                  ),
                                  if (_codeSent) ...[
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _codeCtrl,
                                      enabled: !_busy,
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.done,
                                      autofillHints: const [
                                        AutofillHints.oneTimeCode
                                      ],
                                      onFieldSubmitted: (_) => _verifyOtp(),
                                      validator: (v) {
                                        if ((v ?? '').trim().length < 4) {
                                          return s.tr(
                                            'Введите 4-значный SMS-код',
                                            'Рамзи 4-рақамаро ворид кунед',
                                          );
                                        }
                                        return null;
                                      },
                                      decoration: InputDecoration(
                                        labelText: s.otpCodeLabel,
                                        hintText: '1234',
                                        prefixIcon:
                                            const Icon(Icons.sms_outlined),
                                        errorText: _fieldErrors['code'],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: _busy
                                        ? null
                                        : (_codeSent ? _verifyOtp : _sendOtp),
                                    child: _busy
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(_codeSent
                                            ? s.verifyCode
                                            : s.sendCode),
                                  ),
                                  if (_codeSent) ...[
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        TextButton(
                                          onPressed: _busy
                                              ? null
                                              : () {
                                                  _resendTimer?.cancel();
                                                  setState(() {
                                                    _codeSent = false;
                                                    _resendSeconds = 0;
                                                    _codeCtrl.clear();
                                                    _error = null;
                                                    _fieldErrors = const {};
                                                  });
                                                },
                                          child: Text(s.changePhone),
                                        ),
                                        TextButton(
                                          onPressed:
                                              (_busy || _resendSeconds > 0)
                                                  ? null
                                                  : _sendOtp,
                                          child: Text(
                                            _resendSeconds > 0
                                                ? '${s.resendCode} ($_resendSeconds с)'
                                                : s.resendCode,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ] else ...[
                                  TextFormField(
                                    controller: _loginCtrl,
                                    enabled: !_busy,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.username
                                    ],
                                    validator: (v) => (v ?? '').trim().isEmpty
                                        ? s.tr(
                                            'Введите логин',
                                            'Логинро ворид кунед',
                                          )
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: s.loginLabel,
                                      prefixIcon:
                                          const Icon(Icons.person_outline),
                                      errorText: _fieldErrors['login'],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _passCtrl,
                                    enabled: !_busy,
                                    obscureText: _obscurePass,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.password
                                    ],
                                    onFieldSubmitted: (_) => _loginPassword(),
                                    validator: (v) => (v ?? '').isEmpty
                                        ? s.tr(
                                            'Введите пароль',
                                            'Рамзро ворид кунед',
                                          )
                                        : null,
                                    decoration: InputDecoration(
                                      labelText: s.passwordLabel,
                                      prefixIcon:
                                          const Icon(Icons.lock_outline),
                                      errorText: _fieldErrors['password'],
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(() =>
                                            _obscurePass = !_obscurePass),
                                        icon: Icon(_obscurePass
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton(
                                    onPressed: _busy ? null : _loginPassword,
                                    child: _busy
                                        ? const SizedBox(
                                            height: 20,
                                            width: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(s.signIn),
                                  ),
                                ],
                                if (widget.appState.mode == DataMode.mock) ...[
                                  const SizedBox(height: 18),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: context.altSurface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: context.hairline,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                s.demoBannerTitle,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                  fontSize: 12,
                                                  color: cs.onSurface,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            GestureDetector(
                                              onTap: _fillDemo,
                                              child: Text(
                                                s.fillDemo,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12,
                                                  color: cs.primary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _useOtp
                                              ? '${s.demoTeacherHint} (доступны 4 роли)'
                                              : 'ustod / Pass1234',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: context.inkSubtle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: context.infoBg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    Icons.explore_outlined,
                                    color: context.infoFg,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.tr3(
                                          'Подбираете курсы?',
                                          'Курс интихоб мекунед?',
                                          'Looking for a course?',
                                        ),
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                      Text(
                                        s.tr3(
                                          'Сравните учебные центры рядом и запишитесь на пробный урок',
                                          'Марказҳои таълимиро муқоиса кунед ва ба дарси санҷишӣ сабт шавед',
                                          'Compare nearby centers and book a trial lesson',
                                        ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.inkSubtle,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CatalogMapScreen(
                                    appState: widget.appState,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.map_outlined),
                              label: Text(s.browseCatalogGuest),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton.icon(
                        onPressed: _openServerSettings,
                        icon: Icon(
                          widget.appState.mode == DataMode.mock
                              ? Icons.science_outlined
                              : Icons.cloud_outlined,
                          size: 14,
                          color: context.inkSubtle,
                        ),
                        label: Text(
                          '${s.dataModeLabel}: ${widget.appState.mode == DataMode.mock ? 'Mock' : 'API'}',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.inkSubtle,
                          ),
                        ),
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

  Widget _heroFeaturePill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(LiniyaRadii.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}
