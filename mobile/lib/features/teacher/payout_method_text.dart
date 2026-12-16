import '../../core/salary/payout_mask.dart';
import '../../data/models/salary_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';

/// Подпись способа выплаты: «на карту •• 4417», «наличными в центре»,
/// «банковским переводом». Полный номер никогда не показывается.
String payoutMethodText(AppStrings s, SalaryPayout p) {
  switch (p.channel) {
    case PayoutChannel.card:
      return s.payoutToCard(maskRequisites(p.requisites)).trim();
    case PayoutChannel.cashCenter:
      return s.payoutCashAtCenter;
    case PayoutChannel.bankTransfer:
      return s.payoutBank(maskRequisites(p.requisites)).trim();
  }
}
