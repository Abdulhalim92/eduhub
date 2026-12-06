import 'package:flutter/material.dart';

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

    CatalogBranch? activeBranch;
    if (branches.isNotEmpty) {
      final hit = branches.where((b) => b.id == _selectedBranchId);
      activeBranch = hit.isNotEmpty ? hit.first : branches.first;
    }

    final leads = widget.appState.trialLeads;

    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: s.tr(
                'Поиск центра, района или курса',
                'Ҷустуҷӯи марказ, ноҳия ё курс',
              ),
              prefixIcon: const Icon(Icons.search),
            ),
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
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final item in const [
                  (null, 'Любой возраст'),
                  (7, '6–9 лет'),
                  (11, '10–13 лет'),
                  (15, '14–18 лет'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(item.$2),
                      selected: _ageFilter == item.$1,
                      onSelected: (_) => setState(() => _ageFilter = item.$1),
                    ),
                  ),
              ],
            ),
          ),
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
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            ...branches.map(
              (b) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: b.id == activeBranch?.id
                          ? LiniyaColors.success600
                          : (isDark
                              ? LiniyaColors.darkBorder
                              : LiniyaColors.slate200),
                      width: b.id == activeBranch?.id ? 1.8 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _selectedBranchId = b.id),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.centerName,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              if (b.verified)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: LiniyaColors.success50,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.verified,
                                        size: 13,
                                        color: LiniyaColors.success700,
                                      ),
                                      SizedBox(width: 3),
                                      Text(
                                        'Проверен',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: LiniyaColors.success800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${b.branchName} · ${b.address} · ${_formatDistance(b)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? LiniyaColors.darkSubtext
                                  : LiniyaColors.slate500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              ...b.directions.map(
                                (d) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? LiniyaColors.darkCanvas
                                        : LiniyaColors.brandSubtle,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    d,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? LiniyaColors.darkText
                                          : LiniyaColors.brandDark,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.star_rounded,
                                      size: 17,
                                      color: Colors.amber.shade700,
                                    ),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        '${b.rating} (${b.reviewsCount}) · от ${Dirams.format(b.minPriceDirams, currencyLabel: s.somoniShort)}',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: cs.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: () => _openLeadSheet(b),
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  backgroundColor: LiniyaColors.success600,
                                ),
                                child: Text(s.tr('Пробный урок', 'Санҷишӣ')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (leads.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                s.tr('Мои заявки на пробный урок', 'Дархостҳои ман'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              ...leads.map(
                (lead) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: LiniyaColors.success50,
                        child: Icon(
                          Icons.event_note_outlined,
                          color: LiniyaColors.success700,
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
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: LiniyaColors.success50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          lead.status == 'new' ? 'Отправлена' : lead.status,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: LiniyaColors.success800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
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
            color: isDark ? LiniyaColors.darkBorder : LiniyaColors.slate200,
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
    return HeroImageBanner(
      imageAsset: LiniyaAssets.heroCampus,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${branch.centerName} · ${branch.branchName}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: LiniyaColors.success600,
                  borderRadius: BorderRadius.circular(12),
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
            style: const TextStyle(fontSize: 12, color: LiniyaColors.slate200),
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
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Text(
                'от ${Dirams.format(branch.minPriceDirams, currencyLabel: s.somoniShort)}/мес',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: onBookTrial,
                style: ElevatedButton.styleFrom(
                  backgroundColor: LiniyaColors.success600,
                  minimumSize: const Size(0, 40),
                ),
                icon: const Icon(Icons.event_available, size: 18),
                label: Text(s.bookTrial),
              ),
            ],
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
              style:
                  const TextStyle(fontSize: 12, color: LiniyaColors.slate500),
            ),
            if (_err != null) ...[
              const SizedBox(height: 10),
              Text(
                _err!,
                style:
                    const TextStyle(fontSize: 13, color: LiniyaColors.red700),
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
