import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Экран входа (SYS-ACC-030 — основной вход по SMS-коду; SYS-ACC-010 — запасной по логину и паролю).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _useOtp = true;
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePass = true;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.appState.requestOtp(_phoneCtrl.text);
      setState(() => _codeSent = true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.appState.verifyOtp(_phoneCtrl.text, _codeCtrl.text);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginPassword() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.appState.loginWithPassword(_loginCtrl.text, _passCtrl.text);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fillDemo() {
    setState(() {
      _error = null;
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
            children: [
              RadioListTile<DataMode>(
                value: DataMode.mock,
                groupValue: mode,
                title: const Text('Mock (автономно)'),
                onChanged: (v) => setDialogState(() => mode = v!),
              ),
              RadioListTile<DataMode>(
                value: DataMode.api,
                groupValue: mode,
                title: const Text('Go Backend API'),
                onChanged: (v) => setDialogState(() => mode = v!),
              ),
              if (mode == DataMode.api) ...[
                const SizedBox(height: 8),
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
    return Scaffold(
      backgroundColor: LiniyaColors.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: LiniyaColors.sidebar,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.school_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.appName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: LiniyaColors.heading,
                                    ),
                                  ),
                                  Text(
                                    s.appSubtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: LiniyaColors.slate500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          IconButton(
                            onPressed: _openServerSettings,
                            tooltip: s.dataModeLabel,
                            icon: Icon(
                              widget.appState.mode == DataMode.mock
                                  ? Icons.science_outlined
                                  : Icons.cloud_outlined,
                              color: LiniyaColors.brandDark,
                            ),
                          ),
                          ActionChip(
                            label: Text(
                              widget.appState.locale == AppLocale.ru
                                  ? 'RU'
                                  : 'TJ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: LiniyaColors.brandDark,
                              ),
                            ),
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: LiniyaColors.slate200),
                            onPressed: widget.appState.toggleLocale,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            s.loginTitle,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: LiniyaColors.heading,
                            ),
                          ),
                          const SizedBox(height: 14),
                          SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(value: true, label: Text(s.otpTab)),
                              ButtonSegment(
                                  value: false, label: Text(s.passwordTab)),
                            ],
                            selected: {_useOtp},
                            onSelectionChanged: _busy
                                ? null
                                : (sel) => setState(() {
                                      _useOtp = sel.first;
                                      _error = null;
                                    }),
                          ),
                          const SizedBox(height: 16),
                          if (_error != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: LiniyaColors.red50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: LiniyaColors.red200),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: LiniyaColors.red700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (_useOtp) ...[
                            TextField(
                              controller: _phoneCtrl,
                              enabled: !_codeSent && !_busy,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: s.phoneLabel,
                                hintText: s.phoneHint,
                                prefixIcon: const Icon(Icons.phone_outlined),
                              ),
                            ),
                            if (_codeSent) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _codeCtrl,
                                enabled: !_busy,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: s.otpCodeLabel,
                                  hintText: '1234',
                                  prefixIcon: const Icon(Icons.sms_outlined),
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
                                  : Text(_codeSent ? s.verifyCode : s.sendCode),
                            ),
                            if (_codeSent) ...[
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => setState(() {
                                          _codeSent = false;
                                          _codeCtrl.clear();
                                          _error = null;
                                        }),
                                child: Text(s.changePhone),
                              ),
                            ],
                          ] else ...[
                            TextField(
                              controller: _loginCtrl,
                              enabled: !_busy,
                              decoration: InputDecoration(
                                labelText: s.loginLabel,
                                prefixIcon: const Icon(Icons.person_outline),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passCtrl,
                              enabled: !_busy,
                              obscureText: _obscurePass,
                              decoration: InputDecoration(
                                labelText: s.passwordLabel,
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                      () => _obscurePass = !_obscurePass),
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
                                color: LiniyaColors.slate50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: LiniyaColors.slate300,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          s.demoBannerTitle,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                            color: LiniyaColors.heading,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      GestureDetector(
                                        onTap: _fillDemo,
                                        child: Text(
                                          s.fillDemo,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                            color: LiniyaColors.brand,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _useOtp
                                        ? s.demoTeacherHint
                                        : 'ustod / Pass1234',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: LiniyaColors.slate500,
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
