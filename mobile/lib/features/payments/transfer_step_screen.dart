import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import 'payment_draft.dart';
import 'payment_status_screen.dart';
import 'payment_widgets.dart';

/// Перевод p2p на кошелёк или карту сотрудника: реквизиты центра, назначение платежа,
/// затем номер транзакции, последние 4 цифры, дата и необязательный скриншот (CTR-FIN-060).
/// Номер транзакции уникален в центре (BR-033): дубль возвращает ошибку `DUPLICATE_TX`.
class TransferStepScreen extends StatefulWidget {
  const TransferStepScreen({super.key, required this.appState, required this.draft});

  final AppState appState;
  final PaymentDraft draft;

  @override
  State<TransferStepScreen> createState() => _TransferStepScreenState();
}

class _TransferStepScreenState extends State<TransferStepScreen> {
  final _form = GlobalKey<FormState>();
  final _tx = TextEditingController();
  final _last4 = TextEditingController();
  late DateTime _date = _today();
  bool _screenshot = false;
  bool _busy = false;
  String? _error;
  String? _txServerError;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _tx.dispose();
    _last4.dispose();
    super.dispose();
  }

  Future<void> _copy(String text) async {
    final s = L10n.of(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.copied)));
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // Буфер обмена недоступен: значение остаётся на экране.
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: _today(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _txServerError = null);
    if (!_form.currentState!.validate()) return;
    final s = L10n.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await widget.appState.payments.submitTransfer(
        widget.draft.charge,
        amountDirams: widget.draft.moneyDirams,
        points: widget.draft.points,
        idempotencyKey: widget.draft.idempotencyKey,
        txNo: _tx.text,
        cardLast4: _last4.text,
        transferDate: _date,
        hasScreenshot: _screenshot,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => PaymentStatusScreen(appState: widget.appState, payment: p),
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.code == 'DUPLICATE_TX') {
          _txServerError = s.txNumberDuplicate;
          _form.currentState?.validate();
        } else {
          _error = paymentErrorMessage(e, s);
        }
      });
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
    final charge = widget.draft.charge;
    final req = widget.draft.settings.requisites;
    final purpose = s.transferPurpose(
        charge.childName.isEmpty ? '—' : charge.childName, s.month(charge.period));
    return Scaffold(
      appBar: AppBar(title: Text(s.transferTitle)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ChargeHeader(charge),
            const SizedBox(height: 12),
            if (req != null)
              LiniyaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.requisites,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: LiniyaType.cardTitle,
                            color: context.ink)),
                    const SizedBox(height: 4),
                    _CopyRow(
                        label: s.recipient, value: req.recipient, onCopy: _copy),
                    _CopyRow(
                        label: s.accountOrWallet,
                        value: req.account,
                        onCopy: _copy,
                        rowKey: const Key('copyAccount')),
                    _CopyRow(
                        label: s.purposeLabel, value: purpose, onCopy: _copy),
                    LabeledRow(
                        label: s.amountLabel,
                        value: money(s, widget.draft.moneyDirams),
                        strong: true),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('txNo'),
              controller: _tx,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: s.txNumber),
              validator: (v) {
                if (_txServerError != null) return _txServerError;
                final n = (v ?? '').replaceAll(RegExp(r'\s'), '');
                return n.length < 4 ? s.txNumberInvalid : null;
              },
              onChanged: (_) {
                if (_txServerError != null) setState(() => _txServerError = null);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('cardLast4'),
              controller: _last4,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              decoration: InputDecoration(labelText: s.cardLast4Label),
              validator: (v) =>
                  RegExp(r'^\d{4}$').hasMatch(v ?? '') ? null : s.cardLast4Invalid,
            ),
            const SizedBox(height: 12),
            ListTile(
              key: const Key('transferDate'),
              contentPadding: EdgeInsets.zero,
              title: Text(s.transferDate),
              subtitle: Text(s.formatDate(_date)),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: _pickDate,
            ),
            SwitchListTile(
              key: const Key('screenshotSwitch'),
              contentPadding: EdgeInsets.zero,
              title: Text(_screenshot ? s.screenshotAttached : s.screenshotOptional),
              secondary: const Icon(Icons.image_outlined),
              value: _screenshot,
              onChanged: (v) => setState(() => _screenshot = v),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    key: const Key('transferError'),
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 16),
            LiniyaButton(
              key: const Key('transferSubmit'),
              label: s.sendTransferInfo,
              expanded: true,
              loading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
    this.rowKey,
  });

  final String label;
  final String value;
  final Future<void> Function(String) onCopy;
  final Key? rowKey;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: LiniyaType.caption, color: context.inkSubtle)),
                Text(value,
                    style: TextStyle(
                        fontWeight: FontWeight.w600, color: context.ink)),
              ],
            ),
          ),
          IconButton(
            key: rowKey,
            tooltip: s.copy,
            icon: const Icon(Icons.copy_outlined, size: 20),
            onPressed: () => onCopy(value),
          ),
        ],
      ),
    );
  }
}
