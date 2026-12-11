import 'package:flutter/material.dart';

import '../../app/design/paginated_list.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/error_formatter.dart';
import '../../core/geo/haversine.dart';
import '../../core/money/dirams.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Интерактивный каталог проверенных учебных центров на карте города (LRN-CAT-010, BR-017, CTR-CRM-010).
/// Доступен как в гостевом режиме со стартового экрана, так и в кабинетах Родителя / Ученика.
class CatalogMapScreen extends StatefulWidget {
  const CatalogMapScreen({
    super.key,
    required this.appState,
    this.embedded = false,
  });

  final AppState appState;
  final bool embedded;

  @override
  State<CatalogMapScreen> createState() => _CatalogMapScreenState();
}

class _CatalogMapScreenState extends State<CatalogMapScreen> {
  String _query = '';
  String? _selectedDirection;
  int? _ageFilter;
  String _sortBy = 'distance'; // distance | date
  int? _selectedBranchId;
  bool _loading = false;
  String? _loadError;

  // Координаты центра Душанбе (для демо-позиции пользователя)
  final double _userLat = 38.5710;
  final double _userLng = 68.7810;

  static const _directions = [
    'IT и Python',
    'Математика / НЦТ',
    'Английский',
    'Робототехника',
    'IELTS / TOEFL',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.appState.catalogBranches.isEmpty) {
      _load();
    } else {
      _selectedBranchId = widget.appState.catalogBranches.first.id;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      await widget.appState.loadCatalogBranches(
        direction: _selectedDirection,
        childAge: _ageFilter,
      );
      if (mounted &&
          widget.appState.catalogBranches.isNotEmpty &&
          !widget.appState.catalogBranches
              .any((b) => b.id == _selectedBranchId)) {
        _selectedBranchId = widget.appState.catalogBranches.first.id;
      }
    } catch (e) {
      if (mounted) {
        _loadError = formatUserError(e, widget.appState.strings);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDistance(CatalogBranch b) {
    final m = distanceMeters(_userLat, _userLng, b.lat, b.lng);
    if (m < 1000) return '${m.round()} м';
    return '${(m / 1000).toStringAsFixed(1)} км';
  }

  Future<void> _openLeadSheet(CatalogBranch branch) async {
    final created = await showModalBottomSheet<TrialLead>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _TrialLeadSheet(
        appState: widget.appState,
        branch: branch,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Заявка на пробный урок отправлена (${created.centerName} · ${created.direction})',
          ),
        ),
      );
    }
  }

  int get _extraFilterCount =>
      (_ageFilter != null ? 1 : 0) + (_sortBy != 'distance' ? 1 : 0);

  Future<void> _openFilterSheet() async {
    final s = L10n.of(context);
    var tempSort = _sortBy;
    var tempAge = _ageFilter;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.viewPaddingOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tr3('Фильтры и сортировка', 'Филтр ва мураттабсозӣ',
                          'Filters & sorting'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setSheet(() {
                      tempSort = 'distance';
                      tempAge = null;
                    }),
                    child: Text(s.tr3('Сбросить', 'Тоза кардан', 'Reset')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                s.tr3('Сортировка', 'Мураттабсозӣ', 'Sort by'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(
                        s.tr3('По расстоянию', 'Аз рӯи масофа', 'By distance')),
                    selected: tempSort == 'distance',
                    showCheckmark: false,
                    onSelected: (_) => setSheet(() => tempSort = 'distance'),
                  ),
                  ChoiceChip(
                    label: Text(s.tr3(
                        'По дате набора', 'Аз рӯи сана', 'By intake date')),
                    selected: tempSort == 'date',
                    showCheckmark: false,
                    onSelected: (_) => setSheet(() => tempSort = 'date'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                s.tr3('Возраст ученика', 'Синни хонанда', 'Student age'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in const [
                    (null, 'Любой возраст'),
                    (7, '6–9 лет'),
                    (11, '10–13 лет'),
                    (15, '14–18 лет'),
                  ])
                    FilterChip(
                      label: Text(item.$2),
                      selected: tempAge == item.$1,
                      onSelected: (_) => setSheet(() => tempAge = item.$1),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _sortBy = tempSort;
                    _ageFilter = tempAge;
                  });
                  Navigator.pop(ctx);
                },
                child: Text(s.tr3('Применить', 'Татбиқ кардан', 'Apply')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openLeadsSheet(List<TrialLead> leads) async {
    final s = L10n.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                s.tr('Мои заявки на пробный урок', 'Дархостҳои ман'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              for (final lead in leads)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: ctx.successBg,
                        child: Icon(
                          Icons.event_note_outlined,
                          color: ctx.successFg,
                        ),
                      ),
                      title: Text(
                        '${lead.centerName} · ${lead.direction}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${lead.childName} (${lead.childAge} л.) · ${lead.preferredTime} · ${lead.branchName}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ctx.successBg,
                          borderRadius:
                              BorderRadius.circular(LiniyaRadii.pill),
                        ),
                        child: Text(
                          lead.status == 'new' ? 'Отправлена' : lead.status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: ctx.successFg,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final branches = widget.appState.catalogBranches.where((b) {
      if (_selectedDirection != null &&
          !b.directions.contains(_selectedDirection)) {
        return false;
      }
      if (_ageFilter != null &&
          (_ageFilter! < b.ageMin || _ageFilter! > b.ageMax)) {
        return false;
      }
      if (_query.trim().isNotEmpty) {
        final q = _query.trim().toLowerCase();
        return b.centerName.toLowerCase().contains(q) ||
            b.branchName.toLowerCase().contains(q) ||
            b.district.toLowerCase().contains(q) ||
            b.address.toLowerCase().contains(q) ||
            b.directions.any((d) => d.toLowerCase().contains(q));
      }
      return true;
    }).toList();

    // Сортировка: по расстоянию или по ближайшей дате набора.
    branches.sort((a, b) {
      if (_sortBy == 'date') {
        final da = a.nextIntakeDate;
        final db = b.nextIntakeDate;
        if (da == null && db == null) return 0;
        if (da == null) return 1; // без даты — в конец
        if (db == null) return -1;
        return da.compareTo(db);
      }
      return distanceMeters(_userLat, _userLng, a.lat, a.lng)
          .compareTo(distanceMeters(_userLat, _userLng, b.lat, b.lng));
    });

    CatalogBranch? activeBranch;
    if (branches.isNotEmpty) {
      final hit = branches.where((b) => b.id == _selectedBranchId);
      activeBranch = hit.isNotEmpty ? hit.first : branches.first;
    }

    final leads = widget.appState.trialLeads;
    final extraFilters = _extraFilterCount;

    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'Поиск центра, района или курса',
                      'Ҷустуҷӯи марказ, ноҳия ё курс',
                    ),
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('catalog-filters-btn'),
                onPressed: _openFilterSheet,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor:
                      extraFilters > 0 ? context.infoBg : cs.surface,
                ),
                icon: Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: extraFilters > 0 ? context.infoFg : context.ink,
                ),
                label: Text(
                  extraFilters > 0
                      ? '${s.tr3('Фильтры', 'Филтрҳо', 'Filters')} ($extraFilters)'
                      : s.tr3('Фильтры', 'Филтрҳо', 'Filters'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: extraFilters > 0 ? context.infoFg : context.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(s.all),
                    selected: _selectedDirection == null,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _selectedDirection = null),
                  ),
                ),
                ..._directions.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(d),
                      selected: _selectedDirection == d,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _selectedDirection = _selectedDirection == d ? null : d;
                      }),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (leads.isNotEmpty) ...[
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                onTap: () => _openLeadsSheet(leads),
                leading: CircleAvatar(
                  backgroundColor: context.successBg,
                  child: Icon(
                    Icons.event_note_outlined,
                    color: context.successFg,
                  ),
                ),
                title: Text(
                  s.tr('Мои заявки на пробный урок', 'Дархостҳои ман'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${leads.first.centerName} · ${leads.first.childName}'
                  '${leads.length > 1 ? ' (+${leads.length - 1})' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: context.inkSubtle),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.successBg,
                        borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                      ),
                      child: Text(
                        '${leads.length}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: context.successFg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right, color: context.inkSubtle),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_loading && branches.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_loadError != null && branches.isEmpty)
            EmptyStateIllustration(
              title: s.tr('Не удалось загрузить каталог', 'Феҳрист бор нашуд'),
              subtitle: _loadError!,
              actionLabel: s.retry,
              onAction: _load,
            )
          else ...[
            _DushanbeMapCard(
              branches: branches,
              selectedBranchId: activeBranch?.id,
              isDark: isDark,
              onSelectBranch: (b) => setState(() => _selectedBranchId = b.id),
            ),
            const SizedBox(height: 12),
            if (activeBranch != null)
              _ActiveBranchCard(
                branch: activeBranch,
                distanceLabel: _formatDistance(activeBranch),
                onBookTrial: () => _openLeadSheet(activeBranch!),
              )
            else
              EmptyStateIllustration(
                title: s.tr('Центры не найдены', 'Марказҳо ёфт нашуданд'),
                subtitle: s.tr(
                  'Сбросьте фильтры по направлению или возрасту.',
                  'Филтрҳоро тоза кунед.',
                ),
              ),
            const SizedBox(height: 16),
            Text(
              '${s.tr('Все филиалы на карте', 'Ҳамаи филиалҳо')} (${branches.length})',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            PaginatedSection(
              items: branches,
              resetKey: '$_selectedDirection|$_ageFilter|${_query.trim()}',
              itemBuilder: (context, b, _) {
                final selected = b.id == activeBranch?.id;
                final coverAsset =
                    LiniyaAssets.coverForCourse(b.directions.join(' '));
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(LiniyaRadii.card),
                      side: BorderSide(
                        color: selected ? cs.primary : context.hairline,
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(LiniyaRadii.card),
                      onTap: () => setState(() => _selectedBranchId = b.id),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.asset(
                                    coverAsset,
                                    width: 58,
                                    height: 58,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 58,
                                      height: 58,
                                      color: context.altSurface,
                                      child: Icon(
                                        Icons.school_outlined,
                                        color: context.accent,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              b.centerName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w800,
                                                color: cs.onSurface,
                                              ),
                                            ),
                                          ),
                                          if (b.verified) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: context.successBg,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        LiniyaRadii.pill),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.verified,
                                                    size: 13,
                                                    color: context.successFg,
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    'Проверен',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: context.successFg,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${b.branchName} · ${b.address} · ${_formatDistance(b)}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: context.inkSubtle,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.event_outlined,
                                            size: 14,
                                            color: context.infoFg,
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              b.nextIntakeDate != null
                                                  ? s.tr3(
                                                      'Набор с ${s.formatDate(b.nextIntakeDate!)}',
                                                      'Қабул аз ${s.formatDate(b.nextIntakeDate!)}',
                                                      'Intake from ${s.formatDate(b.nextIntakeDate!)}')
                                                  : s.tr3(
                                                      'Набор открыт',
                                                      'Қабул кушода',
                                                      'Open enrollment'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: context.infoFg,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                ...b.directions.map(
                                  (d) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.infoBg,
                                      borderRadius: BorderRadius.circular(
                                          LiniyaRadii.pill),
                                    ),
                                    child: Text(
                                      d,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: context.infoFg,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Divider(height: 1, color: context.hairline),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 18,
                                        color: LiniyaColors.accent500,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          '${b.rating} (${b.reviewsCount}) · от ${Dirams.format(b.minPriceDirams, currencyLabel: s.somoniShort)}',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: cs.onSurface,
                                            fontFeatures: LiniyaType.tabular,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (b.offersTrial)
                                  ElevatedButton(
                                    onPressed: () => _openLeadSheet(b),
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(0, 38),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                      ),
                                    ),
                                    child: Text(s.tr('Пробный урок', 'Санҷишӣ')),
                                  )
                                else
                                  Text(
                                    s.tr3('Без пробного', 'Бе дарси санҷишӣ',
                                        'No trial'),
                                    style: TextStyle(
                                        fontSize: 11, color: context.inkSubtle),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(title: Text(s.catalogTitle)),
      body: body,
    );
  }
}

class _DushanbeMapCard extends StatelessWidget {
  const _DushanbeMapCard({
    required this.branches,
    required this.selectedBranchId,
    required this.isDark,
    required this.onSelectBranch,
  });

  final List<CatalogBranch> branches;
  final int? selectedBranchId;
  final bool isDark;
  final ValueChanged<CatalogBranch> onSelectBranch;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 230,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: context.hairline,
          ),
        ),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1.0,
              maxScale: 2.5,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  return Stack(
                    children: [
                      CustomPaint(
                        size: Size(w, h),
                        painter: _CityMapPainter(isDark: isDark),
                      ),
                      // Позиция пользователя (условный центр Душанбе)
                      Positioned(
                        left: w * 0.48 - 10,
                        top: h * 0.48 - 10,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.25),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: Colors.blue.shade600,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      ...branches.map((b) {
                        final selected = b.id == selectedBranchId;
                        final left = (b.mapX * w - 58).clamp(8.0, w - 124.0);
                        final top = (b.mapY * h - 18).clamp(8.0, h - 42.0);
                        return Positioned(
                          left: left,
                          top: top,
                          child: GestureDetector(
                            onTap: () => onSelectBranch(b),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? LiniyaColors.success600
                                    : LiniyaColors.sidebar,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white,
                                  width: selected ? 2.2 : 1.4,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.22),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.location_on,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    b.centerName,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.58),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Душанбе · Проверенные центры',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CityMapPainter extends CustomPainter {
  const _CityMapPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = isDark ? LiniyaColors.mapDarkLand : LiniyaColors.mapLand;
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Парки и кварталы
    final parkPaint = Paint()
      ..color = isDark ? LiniyaColors.mapDarkPark : LiniyaColors.mapPark;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.42, size.height * 0.14, 70, 44),
        const Radius.circular(12),
      ),
      parkPaint,
    );

    // Река Душанбинка
    final riverPaint = Paint()
      ..color = isDark ? LiniyaColors.mapDarkWater : LiniyaColors.mapWater
      ..strokeWidth = 14
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final river = Path()
      ..moveTo(size.width * 0.36, 0)
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.45,
        size.width * 0.38,
        size.height,
      );
    canvas.drawPath(river, riverPaint);

    // Основные магистрали (пр. Рудаки, Айни, Карабаева)
    final roadPaint = Paint()
      ..color = isDark ? LiniyaColors.mapDarkRoad : LiniyaColors.surface
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(0, size.height * 0.48),
      Offset(size.width, size.height * 0.50),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.56, 0),
      Offset(size.width * 0.52, size.height),
      roadPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.14, size.height * 0.25),
      Offset(size.width * 0.85, size.height * 0.72),
      roadPaint..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant _CityMapPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _ActiveBranchCard extends StatelessWidget {
  const _ActiveBranchCard({
    required this.branch,
    required this.distanceLabel,
    required this.onBookTrial,
  });

  final CatalogBranch branch;
  final String distanceLabel;
  final VoidCallback onBookTrial;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cover = branch.directions.isNotEmpty
        ? LiniyaAssets.coverForCourse(branch.directions.join(' '))
        : LiniyaAssets.heroCampus;
    return HeroImageBanner(
      imageAsset: cover,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${branch.centerName} · ${branch.branchName}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 14, color: LiniyaColors.accent300),
                    const SizedBox(width: 3),
                    Text(
                      '${branch.rating}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: LiniyaColors.success600,
                  borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                ),
                child: Text(
                  distanceLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            branch.description,
            style: const TextStyle(fontSize: 12, color: LiniyaColors.onScrimMint),
          ),
          const SizedBox(height: 10),
          Text(
            '${branch.address} · ${branch.scheduleSummary} · Возраст ${branch.ageMin}–${branch.ageMax} л.',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(
                  'от ${Dirams.format(branch.minPriceDirams, currencyLabel: s.somoniShort)}/мес',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontFeatures: LiniyaType.tabular,
                  ),
                ),
                if (branch.offersTrial)
                  ElevatedButton.icon(
                    onPressed: onBookTrial,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: LiniyaColors.brandBright,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.event_available, size: 18),
                    label: Text(s.bookTrial),
                  )
                else
                  Text(
                    s.tr3('Без пробного урока', 'Бе дарси санҷишӣ', 'No trial'),
                    style: const TextStyle(
                        fontSize: 12, color: LiniyaColors.onScrimMint),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrialLeadSheet extends StatefulWidget {
  const _TrialLeadSheet({
    required this.appState,
    required this.branch,
  });

  final AppState appState;
  final CatalogBranch branch;

  @override
  State<_TrialLeadSheet> createState() => _TrialLeadSheetState();
}

class _TrialLeadSheetState extends State<_TrialLeadSheet> {
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController(text: '12');
  late final TextEditingController _phoneCtrl;
  String _preferredTime = 'Будни после 15:00';
  late String _direction;
  bool _saving = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _direction = widget.branch.directions.first;
    _phoneCtrl = TextEditingController(
      text: widget.appState.session?.phone ?? '+992 ',
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      final lead = await widget.appState.submitTrialLead(
        branchId: widget.branch.id,
        childName: _nameCtrl.text,
        childAge: int.tryParse(_ageCtrl.text.trim()) ?? 0,
        direction: _direction,
        preferredTime: _preferredTime,
        phone: _phoneCtrl.text,
      );
      if (mounted) Navigator.pop(context, lead);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _err = formatUserError(e, s);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        18,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${s.bookTrial}: ${widget.branch.centerName}',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.branch.branchName} · ${widget.branch.address}',
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            if (_err != null) ...[
              const SizedBox(height: 10),
              Text(
                _err!,
                style: TextStyle(fontSize: 13, color: context.dangerFg),
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _direction,
              decoration: const InputDecoration(labelText: 'Направление'),
              items: widget.branch.directions
                  .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _direction = v);
              },
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Имя ребёнка',
                      hintText: 'Тимур',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _ageCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Возраст',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: s.phoneLabel,
                hintText: s.phoneHint,
              ),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _preferredTime,
              decoration: const InputDecoration(labelText: 'Удобное время'),
              items: const [
                DropdownMenuItem(
                  value: 'Будни после 15:00',
                  child: Text('Будни после 15:00'),
                ),
                DropdownMenuItem(
                  value: 'Утро (09:00–12:00)',
                  child: Text('Утро (09:00–12:00)'),
                ),
                DropdownMenuItem(
                  value: 'Выходные (Сб/Вс)',
                  child: Text('Выходные (Сб/Вс)'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _preferredTime = v);
              },
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: LiniyaColors.success600,
              ),
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(s.tr('Отправить заявку', 'Фиристодани дархост')),
            ),
          ],
        ),
      ),
    );
  }
}
