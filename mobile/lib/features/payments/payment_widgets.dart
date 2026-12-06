import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';

/// Сумма в сомони с учётом языка.
String money(AppStrings s, int dirams) =>
    Dirams.format(dirams, currencyLabel: s.somoniShort);

LiniyaStatus chargeStatusKind(ChargeStatus st) => switch (st) {
      ChargeStatus.unpaid => LiniyaStatus.pending,
      ChargeStatus.partial => LiniyaStatus.info,
      ChargeStatus.paid => LiniyaStatus.success,
      ChargeStatus.overdue => LiniyaStatus.danger,
    };

LiniyaStatus paymentStatusKind(PaymentStatus st) => switch (st) {
      PaymentStatus.awaitingCenter => LiniyaStatus.pending,
      PaymentStatus.awaitingCash => LiniyaStatus.pending,
      PaymentStatus.accepted => LiniyaStatus.info,
      PaymentStatus.reconciled => LiniyaStatus.success,
      PaymentStatus.rejected => LiniyaStatus.danger,
      PaymentStatus.reversed => LiniyaStatus.archived,
    };

IconData payMethodIcon(PayMethod m) => switch (m) {
      PayMethod.card => Icons.credit_card_outlined,
      PayMethod.p2p => Icons.swap_horiz_rounded,
      PayMethod.cash => Icons.payments_outlined,
      PayMethod.points => Icons.stars_outlined,
    };

class ChargeStatusPill extends StatelessWidget {
  const ChargeStatusPill(this.status, {super.key});

  final ChargeStatus status;

  @override
  Widget build(BuildContext context) => StatusPill(
        status: chargeStatusKind(status),
        label: L10n.of(context).chargeStatus(status),
      );
}

class PaymentStatusPill extends StatelessWidget {
  const PaymentStatusPill(this.status, {super.key});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) => StatusPill(
        status: paymentStatusKind(status),
        label: L10n.of(context).paymentStatus(status),
      );
}

/// Строка «подпись — значение» для сумм и реквизитов.
class LabeledRow extends StatelessWidget {
  const LabeledRow({
    super.key,
    required this.label,
    required this.value,
    this.strong = false,
    this.valueColor,
    this.valueKey,
  });

  final String label;
  final String value;
  final bool strong;
  final Color? valueColor;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(label,
                style: TextStyle(
                    fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              key: valueKey,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: strong ? LiniyaType.cardTitle : LiniyaType.body,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: valueColor ?? context.ink,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Блок строк начисления: база, скидка, к оплате, оплачено деньгами и баллами, остаток,
/// лишний остаток. Нулевые необязательные строки не показываются.
class ChargeLines extends StatelessWidget {
  const ChargeLines(this.charge, {super.key});

  final MonthlyCharge charge;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Column(
      children: [
        LabeledRow(label: s.baseAmount, value: money(s, charge.baseDirams)),
        if (charge.discountDirams > 0) ...[
          LabeledRow(
            label: charge.discountNote.isEmpty
                ? s.discountLine
                : '${s.discountLine} · ${charge.discountNote}',
            value: '-${money(s, charge.discountDirams)}',
          ),
          LabeledRow(label: s.dueAmount, value: money(s, charge.dueDirams)),
        ],
        LabeledRow(label: s.paidMoney, value: money(s, charge.paidMoneyDirams)),
        if (charge.paidPointsDirams > 0)
          LabeledRow(
              label: s.paidPoints, value: money(s, charge.paidPointsDirams)),
        if (charge.pendingDirams > 0)
          LabeledRow(label: s.pendingLine, value: money(s, charge.pendingDirams)),
        LabeledRow(
          label: s.remainingLine,
          value: money(s, charge.remainingDirams),
          strong: true,
          valueKey: const Key('chargeRemaining'),
        ),
        if (charge.overpaymentDirams > 0)
          LabeledRow(
            label: s.overpaymentLine,
            value: money(s, charge.overpaymentDirams),
            valueKey: const Key('chargeOverpayment'),
          ),
      ],
    );
  }
}

/// Карточка начисления за месяц.
class ChargeCard extends StatelessWidget {
  const ChargeCard({
    super.key,
    required this.charge,
    this.onTap,
    this.onPay,
    this.payLabel,
    this.showChild = true,
  });

  final MonthlyCharge charge;
  final VoidCallback? onTap;
  final VoidCallback? onPay;
  final String? payLabel;
  final bool showChild;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final group = charge.groupName.isEmpty ? s.groupFallback : charge.groupName;
    final subtitle = showChild && charge.childName.isNotEmpty
        ? '${charge.childName} · $group'
        : group;
    return LiniyaCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.month(charge.period),
                  style: TextStyle(
                      fontSize: LiniyaType.cardTitle,
                      fontWeight: FontWeight.w700,
                      color: context.ink),
                ),
              ),
              ChargeStatusPill(charge.status),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle,
              style: TextStyle(
                  fontSize: LiniyaType.caption, color: context.inkSubtle)),
          const SizedBox(height: 8),
          ChargeLines(charge),
          if (onPay != null && charge.isOpen) ...[
            const SizedBox(height: 10),
            LiniyaButton(
              key: Key('payCharge_${charge.id}'),
              label: payLabel ?? s.payAction,
              icon: Icons.payments_outlined,
              onPressed: onPay,
              expanded: true,
            ),
          ],
        ],
      ),
    );
  }
}

/// Локализованное сообщение об ошибке оплаты по коду API; прочее уходит в общий формат.
String paymentErrorMessage(Object e, AppStrings s) {
  if (e is ApiException) {
    switch (e.code) {
      case 'DUPLICATE_TX':
        return s.txNumberDuplicate;
      case 'INSUFFICIENT_POINTS':
        return s.tr3('Недостаточно баллов', 'Холҳо кифоя нест', 'Not enough points');
      case 'POINTS_EXCEED_DEBT':
        return s.tr3('Баллами нельзя оплатить больше долга по месяцу',
            'Бо холҳо аз қарзи моҳ зиёд пардохт намешавад',
            'Points cannot exceed the month debt');
      case 'AMOUNT_RANGE':
        return e.fields['amount'] == 'tooLarge' ? s.amountTooLarge : s.amountTooSmall;
      case 'METHOD_DISABLED':
        return s.methodDisabledHint;
      case 'REASON_REQUIRED':
        return s.reasonRequired;
      case 'SELF_RECONCILE_CONFIRM_REQUIRED':
        return s.selfReconcileBody;
      case 'INVALID_STATE':
        return s.tr3('Действие недоступно в текущем статусе платежа',
            'Амал дар ҳолати ҷорӣ дастнорас аст',
            'Not available in the current payment status');
    }
  }
  return formatUserError(e, s);
}

/// Заголовок экрана шага оплаты: текущая сумма и начисление, к которому относится платёж.
class ChargeHeader extends StatelessWidget {
  const ChargeHeader(this.charge, {super.key});

  final MonthlyCharge charge;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final group = charge.groupName.isEmpty ? s.groupFallback : charge.groupName;
    return LiniyaCard(
      child: Row(
        children: [
          Icon(Icons.event_note_outlined, color: context.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.month(charge.period)} · $group',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: LiniyaType.cardTitle,
                        color: context.ink)),
                if (charge.childName.isNotEmpty)
                  Text(charge.childName,
                      style: TextStyle(
                          fontSize: LiniyaType.caption, color: context.inkSubtle)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(s.remainingLine,
                  style: TextStyle(
                      fontSize: LiniyaType.caption, color: context.inkSubtle)),
              Text(money(s, charge.remainingDirams),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                      fontFeatures: LiniyaType.tabular)),
            ],
          ),
        ],
      ),
    );
  }
}
