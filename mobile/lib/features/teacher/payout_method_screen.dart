import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/salary/payout_mask.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'salary_payout_section.dart' show channelLabel;

/// «Способ получения»: карта, наличные в центре или банковский перевод
/// (BR-054). В системе хранится только маска реквизитов («•• 4417»): полный
/// номер не сохраняется, не показывается и не логируется. Способ задаёт сам
/// преподаватель, центр выплачивает по нему в конце месяца.
class PayoutMethodScreen extends StatefulWidget {
  const PayoutMethodScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<PayoutMethodScreen> createState() => _PayoutMethodScreenState();
}

class _PayoutMethodScreenState extends State<PayoutMethodScreen> {
  late PayoutChannel _channel;
  late final TextEditingController _field;
  late String
      _shown; // что показало поле при открытии: маска сохранённых реквизитов
  bool _invalid = false;
  bool _saving = false;

  TeacherPayoutMethod get _saved => widget.appState.payoutMethod;

  @override
  void initState() {
    super.initState();
    _channel = _saved.channel;
    _shown = _maskFieldFor(_channel);
    _field = TextEditingController(text: _shown);
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  /// Маска сохранённых реквизитов для канала; для другого канала поле пустое.
  String _maskFieldFor(PayoutChannel c) {
    if (c != _saved.channel) return '';
    return c == PayoutChannel.card
        ? maskedCardField(_saved.requisites)
        : maskRequisites(_saved.requisites);
  }

  bool get _needsField => _channel != PayoutChannel.cashCenter;

  void _pick(PayoutChannel c) {
    if (c == _channel) return;
    setState(() {
      _channel = c;
      _invalid = false;
      _shown = _maskFieldFor(c);
      _field.text = _shown;
    });
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    String requisites = '';
    if (_needsField) {
      final text = _field.text;
      if (isUnchangedMask(text, _shown)) {
        requisites = maskRequisites(_saved.requisites);
      } else if (isValidNewRequisites(text,
          card: _channel == PayoutChannel.card)) {
        requisites = maskRequisites(text);
      } else {
        setState(() => _invalid = true);
        return;
      }
    }
    setState(() => _saving = true);
    await widget.appState.setPayoutMethod(
        TeacherPayoutMethod(channel: _channel, requisites: requisites));
    if (!mounted) return;
    setState(() => _saving = false);
    messenger.showSnackBar(SnackBar(content: Text(s.payoutMethodSaved)));
    nav.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final card = _channel == PayoutChannel.card;
    final storedMask = maskRequisites(_saved.requisites);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.payoutMethodButton,
            subtitle: s.payoutMethodSub,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              children: [
                Text(s.payoutMethodLead,
                    style: TextStyle(fontSize: 14, color: context.inkSubtle)),
                const SizedBox(height: 12),
                _option(
                  PayoutChannel.card,
                  Icons.account_balance_wallet_outlined,
                  s,
                  _saved.channel == PayoutChannel.card && storedMask.isNotEmpty
                      ? storedMask
                      : s.payoutCardSubEmpty,
                ),
                _option(PayoutChannel.cashCenter, Icons.apartment_outlined, s,
                    s.payoutCashSub),
                _option(PayoutChannel.bankTransfer, Icons.description_outlined,
                    s, s.payoutBankSub),
                if (_needsField) ...[
                  const SizedBox(height: 4),
                  Text(card ? s.cardNumberLabel : s.accountNumberLabel,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: context.inkSubtle)),
                  const SizedBox(height: 6),
                  TextField(
                    key: const Key('payoutRequisites'),
                    controller: _field,
                    keyboardType: TextInputType.number,
                    autocorrect: false,
                    enableSuggestions: false,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9•\s]')),
                      LengthLimitingTextInputFormatter(24),
                    ],
                    onTap: () {
                      // Маска нередактируема по частям: первое касание очищает поле для нового номера.
                      if (isUnchangedMask(_field.text, _shown)) {
                        setState(() => _field.clear());
                      }
                    },
                    decoration: InputDecoration(
                      errorText: _invalid
                          ? (card
                              ? s.payoutCardInvalid
                              : s.payoutAccountInvalid)
                          : null,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Container(
                  key: const Key('payoutMaskNote'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.blueBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(s.payoutMaskNote,
                      style: TextStyle(
                          fontSize: 12, height: 1.4, color: context.blueFg)),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: LiniyaButton(
                key: const Key('savePayoutMethod'),
                label: s.save,
                expanded: true,
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _option(
      PayoutChannel c, IconData icon, AppStrings s, String subtitle) {
    final on = c == _channel;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: on,
        inMutuallyExclusiveGroup: true,
        child: LiniyaCard(
          key: Key('payoutOption-${c.apiValue}'),
          onTap: () => _pick(c),
          radius: 20,
          color: on ? context.successBg.withValues(alpha: 0.6) : null,
          borderColor: on ? context.accent : null,
          child: Row(
            children: [
              LiniyaIconBox(icon: icon),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(channelLabel(s, c),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: context.ink)),
                    Text(subtitle,
                        style:
                            TextStyle(fontSize: 13, color: context.inkSubtle)),
                  ],
                ),
              ),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: on ? context.accent : Colors.transparent,
                  border: Border.all(color: context.accent, width: 2),
                ),
                child: on
                    ? Icon(Icons.check_rounded,
                        size: 14,
                        color: Theme.of(context).colorScheme.onPrimary)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
