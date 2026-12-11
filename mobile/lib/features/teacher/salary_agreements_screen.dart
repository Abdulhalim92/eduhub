import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/salary_calc.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Короткое описание условий оплаты для карточки договорённости.
String describeRateTerms(RateTerms t, AppStrings s) {
  final cur = s.somoniShort;
  switch (t.type) {
    case 'fixed':
      return s.rateFixed(Dirams.format(t.rateDirams, currencyLabel: cur));
    case 'perhead':
      return s.ratePerHead(Dirams.format(t.rateDirams, currencyLabel: cur));
    case 'revshare':
      return s.rateRevShare(
          t.percent, Dirams.format(t.lessonPriceDirams, currencyLabel: cur));
    default:
      return t.type;
  }
}

class _CenterCards {
  const _CenterCards(this.centerId, this.centerName, this.cards, this.groups,
      this.error);
  final int centerId;
  final String centerName;
  final List<RateCard> cards;
  final List<TeacherGroup> groups;
  final Object? error;
}

/// «Схема выплат»: ставки по паре «центр + курс» с переопределениями по филиалу и группе.
/// Центр выбирается выпадающим списком (по умолчанию текущий). Данные: схема (кеш 5 мин)
/// + группы (общий кеш) на центр, центры загружаются параллельно.
class SalaryAgreementsScreen extends StatefulWidget {
  const SalaryAgreementsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalaryAgreementsScreen> createState() => _SalaryAgreementsScreenState();
}

class _SalaryAgreementsScreenState extends State<SalaryAgreementsScreen> {
  List<_CenterCards>? _data;
  bool _loading = true;

  /// null — все мои центры; по умолчанию текущий.
  late int? _centerId = widget.appState.session?.tenantId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _loading = true);
    final t = widget.appState.teaching;
    final res = await Future.wait([
      for (final m in t.teacherMemberships())
        () async {
          try {
            final r = await Future.wait<Object>([
              t.rateCardsOf(m.tenantId, force: force),
              t.groupsOf(m.tenantId, force: force),
            ]);
            return _CenterCards(m.tenantId, m.tenantName,
                r[0] as List<RateCard>, r[1] as List<TeacherGroup>, null);
          } catch (e) {
            return _CenterCards(m.tenantId, m.tenantName, const [], const [], e);
          }
        }(),
    ]);
    if (!mounted) return;
    setState(() {
      _data = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final centers = widget.appState.centersForRole('teacher');
    final data = [
      for (final c in _data ?? const <_CenterCards>[])
        if (_centerId == null || c.centerId == _centerId) c,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.salaryAgreementsTitle)),
      body: RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (centers.length > 1) ...[
              DropdownButtonFormField<int?>(
                key: const Key('payCenterFilter'),
                initialValue: _centerId,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.apartment_outlined),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem<int?>(
                      value: null, child: Text(s.allMyCenters)),
                  for (final c in centers)
                    DropdownMenuItem<int?>(
                      value: c.tenantId,
                      child: Text(c.tenantName, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _centerId = v),
              ),
              const SizedBox(height: 12),
            ],
            Text(s.salaryAgreementsHint,
                style: TextStyle(color: context.inkSubtle)),
            const SizedBox(height: 12),
            if (_loading && _data == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final c in data) ..._section(s, c),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(AppStrings s, _CenterCards c) {
    String groupName(int id) {
      final m = c.groups.where((g) => g.id == id);
      return m.isEmpty ? '#$id' : m.first.name;
    }

    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Text(c.centerName,
            style:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      if (c.error != null)
        Card(
          child: ListTile(
            leading:
                Icon(Icons.error_outline, color: context.dangerFg),
            title: Text(formatUserError(c.error!, s)),
            trailing: TextButton(
                onPressed: () => _load(force: true), child: Text(s.retry)),
          ),
        )
      else if (c.cards.isEmpty)
        EmptyStateIllustration(
          title: s.salaryNoAgreements,
          subtitle: s.salaryNoAgreementsHint,
        )
      else
        for (final card in c.cards)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.course,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(describeRateTerms(card.terms, s)),
                  if (card.branchOverrides.isNotEmpty ||
                      card.groupOverrides.isNotEmpty) ...[
                    const Divider(height: 20),
                    for (final e in card.branchOverrides.entries)
                      _overrideRow(Icons.place_outlined, e.key,
                          describeRateTerms(e.value, s)),
                    for (final e in card.groupOverrides.entries)
                      _overrideRow(Icons.groups_outlined, groupName(e.key),
                          describeRateTerms(e.value, s)),
                  ],
                ],
              ),
            ),
          ),
    ];
  }

  Widget _overrideRow(IconData icon, String title, String terms) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: context.inkSubtle),
            const SizedBox(width: 6),
            Expanded(child: Text('$title: $terms')),
          ],
        ),
      );
}
