import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/finance/luhn.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'payment_draft.dart';
import 'payment_status_screen.dart';
import 'payment_widgets.dart';

/// Имитация формы эквайринга центра. Номер карты, срок и CVC живут только в полях формы:
/// не сохраняются, не логируются и дальше репозитория не уходят (только последние 4 цифры).
class CardCheckoutScreen extends StatefulWidget {
  const CardCheckoutScreen({super.key, required this.appState, required this.draft});

  final AppState appState;
  final PaymentDraft draft;

  @override
  State<CardCheckoutScreen> createState() => _CardCheckoutScreenState();
}

class _CardCheckoutScreenState extends State<CardCheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvc = TextEditingController();
  final _holder = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _number.dispose();
    _expiry.dispose();
    _cvc.dispose();
    _holder.dispose();
    super.dispose();
  }

  CardCheckout _card() => CardCheckout(
      number: _number.text,
      expiry: _expiry.text,
      cvc: _cvc.text,
      holder: _holder.text.trim());

  Future<void> _submit({String? threeDsCode}) async {
    if (_busy) return; // двойное нажатие не создаёт второй платёж
    if (!_form.currentState!.validate()) return;
    final s = L10n.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.appState.payments.payByCard(
        widget.draft.charge,
        amountDirams: widget.draft.moneyDirams,
        points: widget.draft.points,
        idempotencyKey: widget.draft.idempotencyKey,
        card: _card(),
        threeDsCode: threeDsCode,
      );
      if (!mounted) return;
      switch (r.outcome) {
        case CardOutcome.success:
          await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => PaymentStatusScreen(
                appState: widget.appState, payment: r.payment!),
          ));
        case CardOutcome.declined:
          widget.draft.renewKey();
          setState(() {
            _busy = false;
            _error = threeDsCode != null ? s.threeDsWrong : s.cardDeclined;
          });
        case CardOutcome.threeDsRequired:
          setState(() => _busy = false);
          final code = await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => const ThreeDsScreen()));
          if (code != null && mounted) await _submit(threeDsCode: code);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = paymentErrorMessage(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(s.cardTitle)),
      bottomNavigationBar: LiniyaActionBar(children: [
        LiniyaButton(
          key: const Key('cardPay'),
          label: s.payAmount(money(s, widget.draft.moneyDirams)),
          icon: Icons.lock_outline,
          expanded: true,
          loading: _busy,
          onPressed: _submit,
        ),
      ]),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ChargeHeader(widget.draft.charge),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('cardNumber'),
              controller: _number,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.creditCardNumber],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _CardNumberFormatter(),
              ],
              decoration: InputDecoration(
                  labelText: s.cardNumber,
                  prefixIcon: const Icon(Icons.credit_card_outlined)),
              validator: (v) => luhnValid(v ?? '') ? null : s.cardNumberInvalid,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('cardExpiry'),
                    controller: _expiry,
                    keyboardType: TextInputType.number,
                    inputFormatters: [_ExpiryFormatter()],
                    decoration: InputDecoration(labelText: s.cardExpiry),
                    validator: (v) =>
                        expiryValid(v ?? '', now) ? null : s.cardExpiryInvalid,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const Key('cardCvc'),
                    controller: _cvc,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration: InputDecoration(labelText: s.cardCvc),
                    validator: (v) => cvcValid(v ?? '') ? null : s.cardCvcInvalid,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('cardHolder'),
              controller: _holder,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: s.cardHolder),
              validator: (v) =>
                  (v ?? '').trim().length < 2 ? s.cardHolderInvalid : null,
            ),
            const SizedBox(height: 8),
            Text(s.cardNotStored,
                style: TextStyle(
                    fontSize: LiniyaType.caption, color: context.inkSubtle)),
            const SizedBox(height: 4),
            Text(s.cardDemoHint,
                key: const Key('cardDemoHint'),
                style: TextStyle(
                    fontSize: LiniyaType.caption, color: context.inkSubtle)),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!,
                    key: const Key('cardError'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Экран ввода кода 3-D Secure (имитация); возвращает введённый код.
class ThreeDsScreen extends StatefulWidget {
  const ThreeDsScreen({super.key});

  @override
  State<ThreeDsScreen> createState() => _ThreeDsScreenState();
}

class _ThreeDsScreenState extends State<ThreeDsScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.threeDsTitle)),
      bottomNavigationBar: LiniyaActionBar(children: [
        LiniyaButton(
          key: const Key('threeDsConfirm'),
          label: s.confirm,
          expanded: true,
          onPressed: _code.text.length == 6
              ? () => Navigator.of(context).pop(_code.text)
              : null,
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Icon(Icons.verified_user_outlined, size: 48, color: context.accent),
          const SizedBox(height: 12),
          Text(s.threeDsHint, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TextField(
            key: const Key('threeDsCode'),
            controller: _code,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(labelText: s.threeDsCodeField),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}

class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    final f = formatCardNumber(next.text);
    return TextEditingValue(
        text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) {
    var d = next.text.replaceAll(RegExp(r'\D'), '');
    if (d.length > 4) d = d.substring(0, 4);
    final f = d.length > 2 ? '${d.substring(0, 2)}/${d.substring(2)}' : d;
    return TextEditingValue(
        text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}
