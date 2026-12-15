import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/salary/salary_calc.dart';
import '../../core/salary/scheme_entries.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_profile_strings.dart';
import '../../state/app_state.dart';
import 'salary_statement_blocks.dart';
import 'teacher_admin_chat.dart';

/// Текст правила расчёта для условий оплаты.
String schemeRuleText(AppStrings s, RateTerms t) {
  switch (t.type) {
    case 'fixed':
      return s.schemeFixedRule(statementMoney(s, t.rateDirams));
    case 'perhead':
      return s.schemePerHeadRule(statementMoney(s, t.rateDirams));
    case 'revshare':
      return s.schemeRevShareRule(
          t.percent,
          t.lessonPriceDirams > 0
              ? statementMoney(s, t.lessonPriceDirams)
              : '');
    default:
      return t.type;
  }
}

/// «Схема выплат»: только просмотр (CTR-PAY-010). Схему задаёт администратор
/// центра; здесь видно, по какой схеме оплачивается каждый курс, филиал и группа.
class SalarySchemeScreen extends StatefulWidget {
  const SalarySchemeScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<SalarySchemeScreen> createState() => _SalarySchemeScreenState();
}

class _SalarySchemeScreenState extends State<SalarySchemeScreen> {
  List<SchemeEntry>? _entries;
  Object? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    final centerId = widget.appState.session?.tenantId;
    if (centerId == null) return;
    final ticket = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final t = widget.appState.teaching;
      final r = await Future.wait<Object>([
        t.rateCardsOf(centerId, force: force),
        t.groupsOf(centerId, force: force),
      ]);
      if (!mounted || ticket != _request) return;
      final cards = r[0] as List<RateCard>;
      final groups = r[1] as List<TeacherGroup>;
      setState(() => _entries = buildSchemeEntries(cards, {
            for (final g in groups) g.id: g.name,
          }));
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() => _error = e);
    } finally {
      if (mounted && ticket == _request) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LiniyaMintHeader(
            title: s.schemeButton,
            subtitle: widget.appState.session?.tenantName,
            onBack: () => Navigator.of(context).maybePop(),
          ),
          Expanded(child: _body(s)),
        ],
      ),
    );
  }

  Widget _body(AppStrings s) {
    final entries = _entries;
    if (_loading && entries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries == null) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            key: const Key('schemeError'),
            card: false,
            scene: EmptyScene.wifiOff,
            title: formatUserError(_error ?? '', s),
            actionLabel: s.retry,
            onAction: () => _load(force: true),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          Container(
            key: const Key('schemeNote'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.successBg.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(s.schemeViewOnlyNote,
                style: TextStyle(
                    fontSize: 13, height: 1.4, color: context.inkSubtle)),
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            EmptyState(
              key: const Key('schemeEmpty'),
              card: false,
              scene: EmptyScene.notebook,
              title: s.salaryNoAgreements,
              hint: s.salaryNoAgreementsHint,
            )
          else
            PaginatedSection<SchemeEntry>(
              items: entries,
              itemBuilder: (context, e, i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SchemeCard(entry: e, index: i),
              ),
            ),
          const SizedBox(height: 4),
          LiniyaButton.secondary(
            key: const Key('schemeWriteAdmin'),
            label: s.writeToAdmin,
            icon: Icons.chat_bubble_outline_rounded,
            expanded: true,
            onPressed: () => openAdminChat(context, widget.appState),
          ),
        ],
      ),
    );
  }
}

class _SchemeCard extends StatelessWidget {
  const _SchemeCard({required this.entry, required this.index});

  final SchemeEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final label = switch (entry.scope) {
      SchemeScope.group => entry.name,
      SchemeScope.branch => s.schemeScopeBranch(entry.name),
      SchemeScope.course => s.schemeScopeCourse(entry.name),
    };
    return LiniyaCard(
      key: Key('schemeCard-$index'),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CourseCover(
                  subject: '${entry.name} ${entry.course}',
                  size: 44,
                  radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.schemeTitle(entry.terms.type),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: context.ink)),
                    Text(label,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: context.successFg)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(status: LiniyaStatus.success, label: s.schemeActive),
            ],
          ),
          const SizedBox(height: 8),
          Text(schemeRuleText(s, entry.terms),
              style: TextStyle(
                  fontSize: 14, height: 1.4, color: context.inkSubtle)),
        ],
      ),
    );
  }
}
