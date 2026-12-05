import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/finance/charge_logic.dart';
import '../../core/net/network_error.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'method_step_screen.dart';
import 'payment_draft.dart';
import 'payment_status_screen.dart';
import 'payment_widgets.dart';

/// Баллы ребёнка (или ученика) для оплаты.
int coinsFor(AppState app, MonthlyCharge c) {
  if (app.session?.role == 'student') return app.studentDashboard?.coins ?? 0;
  for (final ch in app.parentChildren) {
    if (ch.id == c.childId) return ch.coins;
  }
  return 0;
}

/// Шаг 2 оплаты: сумма (весь остаток или своя) и необязательные баллы (CTR-FIN-030).
/// [pointsOnly] — ученик платит только баллами; деньги платит родитель.
class AmountStepScreen extends StatefulWidget {
  const AmountStepScreen({
    super.key,
    required this.appState,
    required this.charge,
    this.pointsOnly = false,
  });

  final AppState appState;
  final MonthlyCharge charge;
  final bool pointsOnly;

  @override
  State<AmountStepScreen> createState() => _AmountStepScreenState();
}

class _AmountStepScreenState extends State<AmountStepScreen> {
  late Future<CenterPaymentSettings?> _settings;
  final _custom = TextEditingController();
  bool _fullRemainder = true;
  bool _usePoints = false;
  int _points = 0;
  bool _busy = false;
  String? _error;
  String _idempotencyKey = generateUuid();

  @override
  void initState() {
    super.initState();
    _settings = _load();
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  /// `null` — на сервере нет настроек центра (режим API): остаётся оплата баллами.
  Future<CenterPaymentSettings?> _load() async {
    try {
      return await widget.appState.payments.settingsFor(widget.charge);
    } on ApiException catch (e) {
      if (e.isNotAvailable) return null;
      rethrow;
    }
  }

  Future<void> _payPointsOnly(int points) async {
    if (_busy) return;
    final s = L10n.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await widget.appState.payments.payWithPoints(widget.charge,
          points: points, idempotencyKey: _idempotencyKey);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) =>
            PaymentStatusScreen(appState: widget.appState, payment: p),
      ));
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
    return Scaffold(
      appBar: AppBar(title: Text(s.amountTitle)),
      body: FutureBuilder<CenterPaymentSettings?>(
        future: _settings,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: EmptyState(
                title: paymentErrorMessage(snap.error!, s),
                scene: EmptyScene.wifiOff,
                actionLabel: s.retry,
                onAction: () => setState(() => _settings = _load()),
              ),
            );
          }
          return _body(context, s, snap.data);
        },
      ),
    );
  }

  Widget _body(BuildContext context, AppStrings s, CenterPaymentSettings? settings) {
    final charge = widget.charge;
    final remaining = charge.remainingDirams;
    final rate = settings?.diramsPerPoint ?? 0;
    final coins = coinsFor(widget.appState, charge);
    final maxPts = rate > 0
        ? maxPointsFor(remainingDirams: remaining, coins: coins, diramsPerPoint: rate)
        : coins;
    final points = _usePoints ? _points.clamp(0, maxPts) : 0;
    final pointsDirams = points * rate;
    final fullMoney = remaining > pointsDirams ? remaining - pointsDirams : 0;
    final parsed = parseMoneyInput(_custom.text);
    final amount = _fullRemainder ? fullMoney : (parsed ?? -1);
    final pointsOnly = widget.pointsOnly || settings == null;
    final canPointsOnly = points > 0 && (pointsOnly || fullMoney == 0);

    String? amountError;
    if (!pointsOnly && !_fullRemainder && !canPointsOnly) {
      if (parsed == null) {
        amountError = _custom.text.isEmpty ? null : s.amountInvalid;
      } else {
        final problem = validateMoneyAmount(parsed);
        amountError = switch (problem) {
          AmountProblem.tooSmall => s.amountTooSmall,
          AmountProblem.tooLarge => s.amountTooLarge,
          null => null,
        };
      }
    }
    final overpay = amount > 0
        ? overpaymentForPayment(
            remainingDirams: remaining, pointsDirams: pointsDirams, moneyDirams: amount)
        : 0;
    final moneyOk = amount > 0 && validateMoneyAmount(amount) == null;
    final canContinue = !pointsOnly && moneyOk && !_busy;

    final Widget? action = canPointsOnly
        ? LiniyaButton(
            key: const Key('payPointsOnly'),
            label: s.payWithPointsAction,
            icon: Icons.stars_outlined,
            expanded: true,
            loading: _busy,
            onPressed: () => _payPointsOnly(points),
          )
        : (!pointsOnly
            ? LiniyaButton(
                key: const Key('amountContinue'),
                label: s.continueAction,
                expanded: true,
                onPressed: canContinue
                    ? () {
                        final draft = PaymentDraft(
                          charge: charge,
                          settings: settings,
                          moneyDirams: amount,
                          points: points,
                        );
                        Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => MethodStepScreen(
                              appState: widget.appState, draft: draft),
                        ));
                      }
                    : null,
              )
            : null);

    final list = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ChargeHeader(charge),
        const SizedBox(height: 12),
        if (settings == null && !widget.pointsOnly)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(s.featureNotAvailable,
                style: TextStyle(color: context.inkSubtle)),
          ),
        if (!pointsOnly) ...[
          LiniyaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioListTile<bool>(
                  key: const Key('amountFull'),
                  contentPadding: EdgeInsets.zero,
                  value: true,
                  groupValue: _fullRemainder,
                  onChanged: (v) => setState(() => _fullRemainder = true),
                  title: Text(s.fullRemainder),
                  subtitle: Text(money(s, fullMoney),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                RadioListTile<bool>(
                  key: const Key('amountCustom'),
                  contentPadding: EdgeInsets.zero,
                  value: false,
                  groupValue: _fullRemainder,
                  onChanged: (v) => setState(() => _fullRemainder = false),
                  title: Text(s.customAmount),
                ),
                if (!_fullRemainder)
                  TextField(
                    key: const Key('amountField'),
                    controller: _custom,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: s.amountField,
                      errorText: amountError,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                if (overpay > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(s.overpayWarn(money(s, overpay)),
                        key: const Key('overpayWarning'),
                        style: TextStyle(
                            fontSize: LiniyaType.caption + 1,
                            color: context.inkSubtle)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (maxPts > 0)
          LiniyaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  key: const Key('usePoints'),
                  contentPadding: EdgeInsets.zero,
                  value: _usePoints,
                  title: Text(widget.pointsOnly ? s.payWithPointsAction : s.usePoints),
                  subtitle: Text(rate > 0
                      ? s.pointsAvailable(coins, money(s, rate))
                      : '$coins'),
                  onChanged: (v) => setState(() {
                    _usePoints = v;
                    if (v && _points == 0) _points = maxPts;
                  }),
                ),
                if (_usePoints) ...[
                  if (maxPts > 1)
                    Slider(
                      key: const Key('pointsSlider'),
                      min: 1,
                      max: maxPts.toDouble(),
                      divisions: maxPts - 1,
                      label: '$points',
                      value: points.clamp(1, maxPts).toDouble(),
                      onChanged: (v) => setState(() => _points = v.round()),
                    ),
                  Text(
                    '${s.pointsSpend(points)}${rate > 0 ? ' = ${money(s, pointsDirams)}' : ''}',
                    key: const Key('pointsSummary'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(s.pointsLimitHint,
                      style: TextStyle(
                          fontSize: LiniyaType.caption, color: context.inkSubtle)),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        if (!pointsOnly && moneyOk)
          LiniyaCard(
            child: Column(
              children: [
                LabeledRow(label: s.summaryMoney, value: money(s, amount)),
                if (pointsDirams > 0)
                  LabeledRow(label: s.summaryPoints, value: money(s, pointsDirams)),
                LabeledRow(
                    label: s.summaryTotal,
                    value: money(s, amount + pointsDirams),
                    strong: true),
              ],
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!,
                key: const Key('amountError'),
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
      ],
    );
    return Column(
      children: [
        Expanded(child: list),
        if (action != null) LiniyaActionBar(children: [action]),
      ],
    );
  }
}
