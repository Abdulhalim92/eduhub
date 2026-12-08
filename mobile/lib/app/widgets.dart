import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/error/error_formatter.dart';
import '../core/materials/material_pdf.dart';
import '../data/models/journal_models.dart';
import '../data/models/role_models.dart';
import '../features/shared/pdf_view_screen.dart';
import '../l10n/app_strings.dart';
import '../state/app_state.dart';
import 'design/components.dart';
import 'design/empty_state.dart';
import 'theme.dart';

/// Реестр локальных фонов и рисунков приложения (assets/images/).
class LiniyaAssets {
  LiniyaAssets._();

  static const String loginBg = 'assets/images/login_bg.jpg';
  static const String heroCampus = 'assets/images/hero_campus.jpg';
  static const String bgAbstract = 'assets/images/bg_abstract.jpg';
  static const String illusStudy = 'assets/images/illus_study.png';
  static const String coursePython = 'assets/images/course_python.jpg';
  static const String courseEnglish = 'assets/images/course_english.jpg';
  static const String courseMath = 'assets/images/course_math.jpg';
  static const String roleStudent = 'assets/images/role_student.jpg';
  static const String coverChess = 'assets/images/cover_chess_board.jpg';
  static const String coverLibrary = 'assets/images/cover_library_shelf.jpg';
  static const String coverClassroom = 'assets/images/cover_classroom.jpg';
  static const String coverCode = 'assets/images/cover_code_laptop.jpg';
  static const String coverBooks = 'assets/images/cover_books_stack.jpg';

  /// Подбирает обложку по названию курса или группы.
  static String coverForCourse(String courseOrGroup) {
    final lower = courseOrGroup.toLowerCase();
    if (lower.contains('python') ||
        lower.contains('web') ||
        lower.contains('html') ||
        lower.contains('js') ||
        lower.contains('code')) {
      return coursePython;
    }
    if (lower.contains('информат') || lower.contains('scratch')) {
      return coverCode;
    }
    if (lower.contains('шахмат') ||
        lower.contains('chess') ||
        lower.contains('робот')) {
      return coverChess;
    }
    if (lower.contains('русск') ||
        lower.contains('литер') ||
        lower.contains('чтени')) {
      return coverLibrary;
    }
    if (lower.contains('подгот') || lower.contains('экзам')) {
      return coverBooks;
    }
    if (lower.contains('алгебр') ||
        lower.contains('матем') ||
        lower.contains('нцт') ||
        lower.contains('физ')) {
      return courseMath;
    }
    if (lower.contains('english') ||
        lower.contains('лингв') ||
        lower.contains('язык') ||
        lower.contains('ielts')) {
      return courseEnglish;
    }
    return coverClassroom;
  }
}

/// Атмосферная баннер-карточка с фоновым изображением и градиентным оверлеем.
class HeroImageBanner extends StatelessWidget {
  const HeroImageBanner({
    super.key,
    required this.imageAsset,
    required this.child,
    this.borderRadius = 16,
    this.padding = const EdgeInsets.all(18),
    this.overlayColors = const [
      LiniyaColors.scrimDeep,
      LiniyaColors.scrimMid,
      LiniyaColors.scrimSoft,
    ],
  });

  final String imageAsset;
  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final List<Color> overlayColors;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              imageAsset,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: LiniyaColors.sidebar,
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: overlayColors,
                ),
              ),
            ),
          ),
          Padding(
            padding: padding,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Карточка-панель сводки дашборда: радиус 16, тонкая граница, мягкая тень.
class SummaryPanel extends StatelessWidget {
  const SummaryPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) =>
      LiniyaCard(padding: padding, child: child);
}

/// Мягкий фоновый слой страницы с изображением и адаптивной полупрозрачной вуалью.
class SoftPageBackdrop extends StatelessWidget {
  const SoftPageBackdrop({
    super.key,
    required this.imageAsset,
    required this.child,
    this.veilOpacity = 0.88,
  });

  final String imageAsset;
  final Widget child;
  final double veilOpacity;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final topColor = Theme.of(context).brightness == Brightness.dark
        ? LiniyaColors.darkCanvas
        : LiniyaColors.sidebar;
    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            imageAsset,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(color: bg),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  topColor.withValues(alpha: 0.72),
                  bg.withValues(alpha: veilOpacity),
                  bg.withValues(alpha: 0.96),
                ],
                stops: const [0.0, 0.36, 1.0],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// KPI-плитка: скруглённая тональная карточка со значением акцента,
/// значком и подписью.
class StatKpiTile extends StatelessWidget {
  const StatKpiTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      constraints: const BoxConstraints(minHeight: 94),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: context.altSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 22,
                height: 1.15,
                fontWeight: FontWeight.w800,
                color: context.accent,
                fontFeatures: LiniyaType.tabular,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Icon(icon, size: 16, color: context.inkSubtle),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              color: context.inkSubtle,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Пустое состояние с нарисованной сценой (тонкая обёртка над [EmptyState]).
class EmptyStateIllustration extends StatelessWidget {
  const EmptyStateIllustration({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.scene = EmptyScene.book,
  });

  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EmptyScene scene;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      title: title,
      hint: subtitle,
      scene: scene,
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: onAction != null ? Icons.add : null,
    );
  }
}

/// Мини-диаграмма доходов/начислений без сторонних графических библиотек.
class SalaryBarChart extends StatelessWidget {
  const SalaryBarChart({
    super.key,
    required this.values,
    required this.labels,
  });

  final List<int> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxVal = values.fold<int>(1, (m, v) => v > m ? v : m);
    return SizedBox(
      height: 136,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(values.length, (i) {
          final ratio = (values[i] / maxVal).clamp(0.12, 1.0);
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${(values[i] / 100).round()} с.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? LiniyaColors.onScrimMint
                          : LiniyaColors.brandDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: ratio,
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 34),
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(8),
                              bottom: Radius.circular(4),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                LiniyaColors.success600,
                                LiniyaColors.brand,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    i < labels.length ? labels[i] : '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark
                          ? LiniyaColors.darkSubtext
                          : LiniyaColors.slate500,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// Кнопка центра уведомлений в AppBar с бейджем количества непрочитанных.
class NotificationsBellButton extends StatelessWidget {
  const NotificationsBellButton({
    super.key,
    required this.appState,
    required this.onOpen,
  });

  final AppState appState;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final unread = appState.unreadNotificationsCount;
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onOpen,
      tooltip: s.notificationsTitle,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_outlined),
          if (unread > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$unread',
                  style: TextStyle(
                    color: cs.onPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Адаптивная оболочка навигации: NavigationBar для смартфонов (<720px) и NavigationRail для планшетов.
class AdaptiveScaffoldShell extends StatelessWidget {
  const AdaptiveScaffoldShell({
    super.key,
    required this.appBar,
    required this.body,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
    this.floatingActionButton,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final useRail = width >= 720;

    if (!useRail) {
      return Scaffold(
        appBar: appBar,
        body: body,
        floatingActionButton: floatingActionButton,
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(top: BorderSide(color: context.hairline)),
          ),
          // Подписи меню не должны ломаться по слогам при крупном шрифте.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.1,
            child: NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: onDestinationSelected,
              destinations: destinations,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: selectedIndex,
            onDestinationSelected: onDestinationSelected,
            labelType: NavigationRailLabelType.all,
            destinations: destinations
                .map(
                  (d) => NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon ?? d.icon,
                    label: Text(d.label),
                  ),
                )
                .toList(),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Открывает интерактивный просмотр учебного материала (конспект, слайды, видео).
Future<void> showMaterialPreviewSheet(
  BuildContext context,
  LessonMaterial material, {
  VoidCallback? onOpened,
}) {
  onOpened?.call();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _MaterialPreviewSheet(material: material),
  );
}

class _MaterialPreviewSheet extends StatefulWidget {
  const _MaterialPreviewSheet({required this.material});

  final LessonMaterial material;

  @override
  State<_MaterialPreviewSheet> createState() => _MaterialPreviewSheetState();
}

class _MaterialPreviewSheetState extends State<_MaterialPreviewSheet> {
  int _pageIndex = 0;
  bool _playing = false;
  double _videoProgress = 0.25;

  IconData _iconForKind(String kind) {
    switch (kind) {
      case 'video':
        return Icons.play_circle_outline;
      case 'slides':
        return Icons.slideshow_outlined;
      case 'plan':
        return Icons.fact_check_outlined;
      case 'text':
        return Icons.article_outlined;
      default:
        return Icons.picture_as_pdf_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final m = widget.material;
    final cs = Theme.of(context).colorScheme;
    final pages = m.pages.isNotEmpty
        ? m.pages
        : [
            m.textContent.isNotEmpty
                ? m.textContent
                : (m.summary.isNotEmpty
                    ? m.summary
                    : 'Материал «${m.title}» (${m.urlOrSize}) готов к изучению и повторению темы урока.'),
          ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: context.infoBg,
                  child: Icon(_iconForKind(m.kind), color: context.infoFg),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        m.urlOrSize,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (m.attachmentName.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: const Icon(Icons.attach_file, size: 15),
                  label: Text(
                    m.attachmentName,
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
            if (m.summary.isNotEmpty && m.kind != 'text') ...[
              const SizedBox(height: 12),
              Text(
                m.summary,
                style: TextStyle(
                  fontSize: 13,
                  color: context.ink,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (m.kind == 'video')
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: LiniyaColors.ink900,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton.filled(
                          onPressed: () => setState(() => _playing = !_playing),
                          style: IconButton.styleFrom(
                            backgroundColor: LiniyaColors.success600,
                          ),
                          icon: Icon(
                            _playing ? Icons.pause : Icons.play_arrow_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _playing
                                    ? s.tr3(
                                        'Воспроизведение видео-разбора',
                                        'Пахши видеодарс',
                                        'Playing lesson video',
                                      )
                                    : s.tr3(
                                        'Нажмите Play для просмотра',
                                        'Барои тамошо Play-ро пахш кунед',
                                        'Press Play to watch',
                                      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Slider(
                                value: _videoProgress,
                                onChanged: (v) =>
                                    setState(() => _videoProgress = v),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Text(
                      pages[_pageIndex],
                      style: const TextStyle(
                        color: LiniyaColors.slate200,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              )
            else if (m.kind == 'text')
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.altSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: context.hairline,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.tr3('Текстовый конспект', 'Конспекти матнӣ',
                              'Text note'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.successFg,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            final body = m.textContent.isNotEmpty
                                ? m.textContent
                                : pages.join('\n\n');
                            Clipboard.setData(ClipboardData(text: body));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(s.tr3('Текст скопирован',
                                    'Матн нусхабардорӣ шуд', 'Copied')),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 15),
                          label: Text(
                            s.tr3('Копировать', 'Нусха', 'Copy'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      m.textContent.isNotEmpty
                          ? m.textContent
                          : pages.join('\n\n'),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.altSurface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: context.hairline,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Страница ${_pageIndex + 1} из ${pages.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.successFg,
                          ),
                        ),
                        if (pages.length > 1)
                          Row(
                            children: [
                              IconButton(
                                onPressed: _pageIndex > 0
                                    ? () => setState(() => _pageIndex--)
                                    : null,
                                icon: const Icon(Icons.chevron_left),
                                visualDensity: VisualDensity.compact,
                              ),
                              IconButton(
                                onPressed: _pageIndex < pages.length - 1
                                    ? () => setState(() => _pageIndex++)
                                    : null,
                                icon: const Icon(Icons.chevron_right),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      pages[_pageIndex],
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            if (m.kind == 'pdf' || m.kind == 'slides') ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('open-material-pdf'),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(s.tr3('Открыть как PDF', 'Кушодани PDF', 'Open as PDF')),
                onPressed: () => openPdfView(
                  context,
                  title: m.title,
                  builder: () => buildMaterialPdfFromAssets(
                    title: m.title,
                    subtitle: m.urlOrSize,
                    sections: _materialPdfSections(m),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// Текстовые разделы материала для mock-PDF: постранично либо единым конспектом.
List<MaterialPdfSection> _materialPdfSections(LessonMaterial m) {
  final sections = <MaterialPdfSection>[];
  if (m.summary.trim().isNotEmpty) {
    sections.add(MaterialPdfSection(text: m.summary));
  }
  if (m.pages.isNotEmpty) {
    for (var i = 0; i < m.pages.length; i++) {
      sections.add(MaterialPdfSection(label: 'Страница ${i + 1}', text: m.pages[i]));
    }
  } else if (m.textContent.trim().isNotEmpty) {
    sections.add(MaterialPdfSection(text: m.textContent));
  }
  return sections;
}

/// Карточка оценки качества проведённого урока 1–5 звёзд (LRN-PRN-040).
class NpsRatingCard extends StatefulWidget {
  const NpsRatingCard({
    super.key,
    required this.appState,
    required this.pending,
  });

  final AppState appState;
  final LessonNpsPending pending;

  @override
  State<NpsRatingCard> createState() => _NpsRatingCardState();
}

class _NpsRatingCardState extends State<NpsRatingCard> {
  int _stars = 0;
  final _commentCtrl = TextEditingController();
  bool _submitting = false;
  String? _err;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    if (_stars < 1) return;
    setState(() {
      _submitting = true;
      _err = null;
    });
    try {
      await widget.appState.submitLessonNps(
        lessonId: widget.pending.id,
        stars: _stars,
        comment: _commentCtrl.text,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _stars <= 3
                  ? s.tr(
                      'Спасибо за отзыв! Обращение передано директору центра.',
                      'Ташаккур! Фикри шумо ба директори марказ фиристода шуд.',
                    )
                  : s.tr(
                      'Спасибо за оценку урока!',
                      'Ташаккур барои баҳодиҳӣ!',
                    ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _err = formatUserError(e, s));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.warningBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.star_rounded,
                    color: context.warningFg,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.rateLessonTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        '${widget.pending.lessonTitle} · ${widget.pending.teacherName}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (idx) {
                final val = idx + 1;
                final active = val <= _stars;
                return IconButton(
                  onPressed:
                      _submitting ? null : () => setState(() => _stars = val),
                  tooltip: '$val',
                  icon: Icon(
                    active ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 32,
                    color: active ? context.warningFg : context.inkSubtle,
                  ),
                );
              }),
            ),
            if (_stars > 0) ...[
              if (_stars <= 3)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    s.tr(
                      'Оценка 1–3 будет автоматически передана директору центра для улучшения качества.',
                      'Баҳои 1–3 ба директори марказ барои беҳтар кардани сифат фиристода мешавад.',
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: context.warningFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              TextField(
                controller: _commentCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: s.tr(
                    'Комментарий (необязательно)',
                    'Шарҳ (ихтиёрӣ)',
                  ),
                ),
              ),
              if (_err != null) ...[
                const SizedBox(height: 6),
                Text(
                  _err!,
                  style: TextStyle(fontSize: 12, color: context.dangerFg),
                ),
              ],
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: _submitting
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cs.onPrimary,
                          ),
                        )
                      : Text(s.tr('Отправить оценку', 'Фиристодани баҳо')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Модальная форма добавления материала урока/группы (PDF, Текст/конспект, Видео, Слайды, План) без dart:io.
Future<LessonMaterial?> showAddMaterialSheet(
  BuildContext context,
  AppState appState, {
  required int groupId,
  int? lessonId,
}) {
  return showModalBottomSheet<LessonMaterial>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _AddMaterialSheet(
      appState: appState,
      groupId: groupId,
      lessonId: lessonId,
    ),
  );
}

class _AddMaterialSheet extends StatefulWidget {
  const _AddMaterialSheet({
    required this.appState,
    required this.groupId,
    this.lessonId,
  });

  final AppState appState;
  final int groupId;
  final int? lessonId;

  @override
  State<_AddMaterialSheet> createState() => _AddMaterialSheetState();
}

class _AddMaterialSheetState extends State<_AddMaterialSheet> {
  final _titleCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  final _textCtrl = TextEditingController();
  String _kind = 'pdf';
  String _pickedFileName = '';
  bool _saving = false;
  String? _err;

  static const _sampleFiles = {
    'pdf': ['Конспект_урока.pdf (1.8 МБ)', 'Сборник_задач.pdf (2.4 МБ)'],
    'video': ['Видеоразбор_темы.mp4 (18 МБ)', 'https://youtu.be/lesson-demo'],
    'slides': ['Презентация_слайды.pptx (3.2 МБ)'],
    'plan': ['План_занятия_45мин.docx (420 КБ)'],
    'text': <String>[],
  };

  @override
  void dispose() {
    _titleCtrl.dispose();
    _urlCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = L10n.of(context);
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      final created = await widget.appState.addMaterial(
        groupId: widget.groupId,
        lessonId: widget.lessonId,
        title: _titleCtrl.text,
        kind: _kind,
        urlOrSize: _urlCtrl.text,
        textContent: _textCtrl.text,
        attachmentName: _pickedFileName,
      );
      if (mounted) Navigator.pop(context, created);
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
    final presets = _sampleFiles[_kind] ?? const <String>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.attachMaterial,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ('pdf', 'PDF'),
                ('text', s.tr3('Текст', 'Матн', 'Text')),
                ('video', s.tr3('Видео', 'Видео', 'Video')),
                ('slides', s.tr3('Слайды', 'Слайдҳо', 'Slides')),
                ('plan', s.tr3('План', 'Нақша', 'Plan')),
              ].map((item) {
                return ChoiceChip(
                  label: Text(item.$2),
                  selected: _kind == item.$1,
                  onSelected: _saving
                      ? null
                      : (_) => setState(() {
                            _kind = item.$1;
                            _pickedFileName = '';
                          }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: s.tr3('Название материала', 'Номи мавод', 'Title'),
                hintText: _kind == 'text'
                    ? s.tr3('Например: Памятка к теме урока',
                        'Масалан: Қайдҳои дарс', 'Lesson summary note')
                    : s.tr3('Например: Конспект урока 8',
                        'Масалан: Конспекти дарси 8', 'Lesson 8 notes'),
              ),
            ),
            const SizedBox(height: 10),
            if (_kind == 'text') ...[
              TextField(
                controller: _textCtrl,
                minLines: 4,
                maxLines: 7,
                decoration: InputDecoration(
                  labelText: s.tr3('Текст заметки / конспекта',
                      'Матни конспект ё супориш', 'Note / lesson text'),
                  hintText: s.tr3(
                    'Правила, примеры кода, формулы и шаги для учеников...',
                    'Қоидаҳо, мисолҳо ва тавсияҳо барои донишҷӯён...',
                    'Key rules, examples, and steps for students...',
                  ),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 10),
            ] else ...[
              TextField(
                controller: _urlCtrl,
                decoration: InputDecoration(
                  labelText: _kind == 'video'
                      ? s.tr3('Ссылка на видео или длительность',
                          'Пайванди видео', 'Video URL or duration')
                      : s.tr3('Размер, описание или ссылка', 'Андоза ё пайванд',
                          'File size or link'),
                  hintText: _kind == 'video'
                      ? 'https://youtu.be/... или Видео · 12 мин'
                      : 'PDF · 1.5 МБ',
                ),
              ),
              if (presets.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  s.tr3(
                    'Прикрепить файл с устройства (демо):',
                    'Интихоби файл аз дастгоҳ (демо):',
                    'Pick device file (demo):',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.inkSubtle,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: presets.map((sample) {
                    final selected = _pickedFileName == sample;
                    return ActionChip(
                      avatar: Icon(
                        selected ? Icons.check_circle : Icons.attach_file,
                        size: 16,
                        color: selected ? context.successFg : context.accent,
                      ),
                      label: Text(sample, style: const TextStyle(fontSize: 12)),
                      onPressed: () {
                        setState(() {
                          _pickedFileName = sample.split(' ').first;
                          if (_urlCtrl.text.trim().isEmpty) {
                            _urlCtrl.text = sample;
                          }
                          if (_titleCtrl.text.trim().isEmpty) {
                            _titleCtrl.text =
                                sample.split('.').first.replaceAll('_', ' ');
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 10),
            ],
            if (_err != null) ...[
              Text(
                _err!,
                style: TextStyle(fontSize: 12, color: context.dangerFg),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: Text(s.cancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: cs.onPrimary,
                            ),
                          )
                        : Text(s.save),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Карточка ленты урока (Class Story в стиле ClassDojo, без прямого чата учитель-родитель).
class ClassStoryCard extends StatelessWidget {
  const ClassStoryCard({
    super.key,
    required this.post,
    required this.onToggleLike,
    this.onOpenMaterial,
  });

  final ClassStoryPost post;
  final VoidCallback onToggleLike;
  final VoidCallback? onOpenMaterial;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: context.infoBg,
                  child: Icon(
                    Icons.auto_stories_outlined,
                    size: 18,
                    color: context.infoFg,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: cs.onSurface,
                        ),
                      ),
                      Text(
                        post.groupName,
                        style: TextStyle(
                          fontSize: 11,
                          color: context.inkSubtle,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onToggleLike();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor:
                        post.likedByMe ? context.dangerFg : context.inkSubtle,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(
                    post.likedByMe ? Icons.favorite : Icons.favorite_border,
                    size: 17,
                  ),
                  label: Text('${post.reactionsCount}'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              post.title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              post.body,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: context.ink,
              ),
            ),
            if (post.attachmentLabel.isNotEmpty) ...[
              const SizedBox(height: 8),
              ActionChip(
                avatar: const Icon(Icons.attach_file, size: 15),
                label: Text(
                  post.attachmentLabel,
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: onOpenMaterial ?? () {},
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Электронный QR-пропуск ученика для быстрого чек-ина на входе в учебный центр.
Future<void> showQrPassSheet(
  BuildContext context, {
  required String studentName,
  required String qrToken,
  String? groupName,
}) {
  final s = L10n.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: ctx.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.qrPassTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              groupName != null && groupName.isNotEmpty
                  ? '$studentName · $groupName'
                  : studentName,
              style: TextStyle(
                fontSize: 13,
                color: ctx.inkSubtle,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: ctx.hairline),
              ),
              child: CustomPaint(
                size: const Size(148, 148),
                painter: _DeterministicQrPainter(qrToken),
              ),
            ),
            const SizedBox(height: 10),
            SelectableText(
              qrToken,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: qrToken));
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(s.tr3('Код пропуска скопирован',
                              'Рамзи QR нусхабардорӣ шуд', 'QR code copied')),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(s.tr3('Копировать код', 'Нусха', 'Copy code')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(s.close),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _DeterministicQrPainter extends CustomPainter {
  _DeterministicQrPainter(this.seed);

  final String seed;

  @override
  void paint(Canvas canvas, Size size) {
    const grid = 15;
    final cell = size.width / grid;
    final paint = Paint()..color = LiniyaColors.ink900;
    var hash =
        seed.codeUnits.fold<int>(17, (h, c) => (h * 31 + c) & 0x7fffffff);

    bool isFinder(int r, int c) {
      final topLeft = r < 4 && c < 4;
      final topRight = r < 4 && c >= grid - 4;
      final botLeft = r >= grid - 4 && c < 4;
      return topLeft || topRight || botLeft;
    }

    for (var r = 0; r < grid; r++) {
      for (var c = 0; c < grid; c++) {
        bool fill;
        if (isFinder(r, c)) {
          final lr = r >= grid - 4 ? r - (grid - 4) : r;
          final lc = c >= grid - 4 ? c - (grid - 4) : c;
          fill = lr == 0 ||
              lr == 3 ||
              lc == 0 ||
              lc == 3 ||
              (lr == 1 && lc == 1) ||
              (lr == 2 && lc == 2);
        } else {
          hash = (hash * 1103515245 + 12345) & 0x7fffffff;
          fill = (hash % 3) != 0;
        }
        if (fill) {
          canvas.drawRect(
            Rect.fromLTWH(c * cell + 0.5, r * cell + 0.5, cell - 1, cell - 1),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DeterministicQrPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

/// Защищённый чат «Родитель <-> Администратор центра» (без прямого контакта с преподавателем, LRN-TCH-040).
Future<void> showCenterChatSheet(
  BuildContext context,
  AppState appState, {
  String childName = 'Алишер Рахимов',
  List<String> children = const [],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _CenterChatSheet(
      appState: appState,
      childName: childName,
      children: children,
    ),
  );
}

class _CenterChatSheet extends StatefulWidget {
  const _CenterChatSheet({
    required this.appState,
    required this.childName,
    this.children = const [],
  });

  final AppState appState;
  final String childName;

  /// Список детей родителя (для выбора, с кем из центров вести переписку).
  /// Пусто — селектор не показывается (например, у администратора).
  final List<String> children;

  @override
  State<_CenterChatSheet> createState() => _CenterChatSheetState();
}

class _CenterChatSheetState extends State<_CenterChatSheet> {
  final _ctrl = TextEditingController();
  bool _sending = false;
  String? _err;
  late String _selectedChild;

  @override
  void initState() {
    super.initState();
    _selectedChild = widget.childName;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_ctrl.text.trim().isEmpty) return;
    setState(() {
      _sending = true;
      _err = null;
    });
    try {
      final text = _ctrl.text;
      _ctrl.clear();
      await widget.appState.sendCenterChatMessage(
        text: text,
        childName: _selectedChild,
      );
    } catch (e) {
      if (mounted) _err = formatUserError(e, widget.appState.strings);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AnimatedBuilder(
      animation: widget.appState,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final isAdmin = widget.appState.session?.role == 'center_admin' ||
            widget.appState.session?.role == 'owner';
        final showSelector = !isAdmin && widget.children.length > 1;
        // Родитель видит переписку только по выбранному ребёнку/центру.
        final msgs = showSelector
            ? widget.appState.centerChats
                .where((m) => m.childName == _selectedChild)
                .toList()
            : widget.appState.centerChats;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: SizedBox(
            height: 440,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.hairline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.chatWithCenter,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                Text(
                  s.tr3(
                    'Обращения обрабатывает администратор центра (преподаватель защищён от ЛС)',
                    'Муроҷиатҳоро маъмури марказ баррасӣ мекунад',
                    'Handled by center admin (teacher stays protected from DMs)',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: context.inkSubtle,
                  ),
                ),
                if (showSelector) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DropdownButton<String>(
                      key: const Key('chatChildSelector'),
                      value: widget.children.contains(_selectedChild)
                          ? _selectedChild
                          : widget.children.first,
                      isDense: true,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final name in widget.children)
                          DropdownMenuItem(value: name, child: Text(name)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedChild = v);
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Expanded(
                  child: ListView.builder(
                    itemCount: msgs.length,
                    itemBuilder: (_, i) {
                      final m = msgs[i];
                      final isMine = isAdmin
                          ? m.senderRole == 'admin'
                          : m.senderRole == 'parent';
                      return Align(
                        alignment: isMine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          constraints: const BoxConstraints(maxWidth: 290),
                          decoration: BoxDecoration(
                            color: isMine ? cs.primary : context.altSurface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${m.parentName} · ${m.childName}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isMine
                                      ? cs.onPrimary.withValues(alpha: 0.78)
                                      : context.inkSubtle,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                m.text,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isMine ? cs.onPrimary : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (_err != null) ...[
                  Text(
                    _err!,
                    style: TextStyle(fontSize: 12, color: context.dangerFg),
                  ),
                  const SizedBox(height: 4),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: s.tr3(
                            'Написать администратору...',
                            'Ба маъмур нависед...',
                            'Message center admin...',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Диалог сдачи домашнего задания (ученик или родитель за ребёнка без телефона).
Future<bool?> showSubmitHomeworkDialog(
  BuildContext context,
  AppState appState,
  HomeworkItem hw,
) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _SubmitHomeworkDialog(appState: appState, hw: hw),
  );
}

class _SubmitHomeworkDialog extends StatefulWidget {
  const _SubmitHomeworkDialog({required this.appState, required this.hw});

  final AppState appState;
  final HomeworkItem hw;

  @override
  State<_SubmitHomeworkDialog> createState() => _SubmitHomeworkDialogState();
}

class _SubmitHomeworkDialogState extends State<_SubmitHomeworkDialog> {
  late final TextEditingController _answerCtrl;
  String _attachment = '';
  bool _saving = false;
  String? _err;

  Future<void> _pickAttachment({required bool image}) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await FilePicker.pickFiles(
        type: image ? FileType.image : FileType.any,
        withData: false, // содержимое не читаем: запоминаем имя и размер.
      );
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      final size = f.size > 0 ? ' · ${s.fileSize(f.size)}' : '';
      setState(() => _attachment = '${f.name}$size');
    } catch (_) {
      messenger.showSnackBar(SnackBar(
        content: Text(s.tr3('Не удалось выбрать файл', 'Файл интихоб нашуд',
            'Could not pick a file')),
      ));
    }
  }

  @override
  void initState() {
    super.initState();
    _answerCtrl = TextEditingController(text: widget.hw.answerText);
    _attachment = widget.hw.attachmentLabel;
  }

  @override
  void dispose() {
    _answerCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _err = null;
    });
    try {
      await widget.appState.submitHomework(
        homeworkId: widget.hw.id,
        answerText: _answerCtrl.text,
        attachmentLabel: _attachment,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = formatUserError(e, widget.appState.strings);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(
        s.tr3('Сдать домашнее задание', 'Супоридани вазифа', 'Submit homework'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.hw.subject} · ${widget.hw.topic}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              widget.hw.description,
              style: TextStyle(fontSize: 12, color: context.inkSubtle),
            ),
            if (_err != null) ...[
              const SizedBox(height: 8),
              Text(
                _err!,
                style: TextStyle(fontSize: 12, color: context.dangerFg),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _answerCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: s.tr3(
                  'Ответ или комментарий к решению',
                  'Ҷавоб ё шарҳи ҳал',
                  'Answer or solution note',
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              s.tr3('Прикрепить решение', 'Иловаи ҳал', 'Attach solution'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('hwAttachFile'),
                  onPressed: _saving ? null : () => _pickAttachment(image: false),
                  icon: const Icon(Icons.attach_file, size: 16),
                  label: Text(s.tr3('Файл', 'Файл', 'File')),
                ),
                OutlinedButton.icon(
                  key: const Key('hwAttachPhoto'),
                  onPressed: _saving ? null : () => _pickAttachment(image: true),
                  icon: const Icon(Icons.photo_camera_outlined, size: 16),
                  label: Text(s.tr3('Фото', 'Акс', 'Photo')),
                ),
              ],
            ),
            if (_attachment.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.description_outlined,
                      size: 16, color: context.infoFg),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _attachment,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: s.tr3('Убрать', 'Тоза', 'Remove'),
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => setState(() => _attachment = ''),
                    icon: const Icon(Icons.close, size: 16),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: Text(s.cancel),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _submit,
          child: Text(
            _saving
                ? s.loading
                : s.tr3('Отправить ДЗ', 'Фиристодани вазифа', 'Submit HW'),
          ),
        ),
      ],
    );
  }
}

/// Анимированное кольцо прогресса для KPI (уровень XP, посещаемость, пульс центра).
class AnimatedProgressRing extends StatelessWidget {
  const AnimatedProgressRing({
    super.key,
    required this.progress,
    required this.centerText,
    this.caption = '',
    this.size = 64,
    this.strokeWidth = 6.5,
    this.color = LiniyaColors.success600,
    this.trackColor,
  });

  final double progress;
  final String centerText;
  final String caption;
  final double size;
  final double strokeWidth;
  final Color color;
  final Color? trackColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final clamped = progress.clamp(0.0, 1.0);
    final effectiveTrack = trackColor ?? context.hairline;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clamped),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, val, _) {
              return CustomPaint(
                painter: _ProgressRingPainter(
                  progress: val,
                  color: color,
                  trackColor: effectiveTrack,
                  strokeWidth: strokeWidth,
                ),
                child: Center(
                  child: Text(
                    centerText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: size * 0.22,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (caption.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: context.inkSubtle,
            ),
          ),
        ],
      ],
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor;
}

/// Точка активности для визуальной ленты посещаемости/поведения.
class ActivityPulseItem {
  const ActivityPulseItem({
    required this.label,
    required this.status, // present | late | absent | excused
    this.tooltip = '',
  });

  final String label;
  final String status;
  final String tooltip;
}

/// Визуальная тепловая лента последних занятий (для родителя и ученика).
class ActivityPulseStrip extends StatelessWidget {
  const ActivityPulseStrip({
    super.key,
    required this.title,
    required this.items,
  });

  final String title;
  final List<ActivityPulseItem> items;

  Color _bgFor(String status) {
    switch (status) {
      case 'present':
        return LiniyaColors.success600;
      case 'late':
        return LiniyaColors.amber700;
      case 'absent':
        return LiniyaColors.red600;
      default:
        return LiniyaColors.brand;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.timeline_rounded,
                  size: 18,
                  color: cs.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                Text(
                  '${items.length} ${s.tr3('ур.', 'дарс', 'les.')}',
                  style: TextStyle(
                    fontSize: 11,
                    color: context.inkSubtle,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: items.map((item) {
                  final color = _bgFor(item.status);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Tooltip(
                      message: item.tooltip.isNotEmpty
                          ? item.tooltip
                          : '${item.label}: ${item.status}',
                      child: Column(
                        children: [
                          Container(
                            width: 34,
                            height: 28,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Icon(
                                item.status == 'present'
                                    ? Icons.check
                                    : (item.status == 'late'
                                        ? Icons.schedule
                                        : (item.status == 'absent'
                                            ? Icons.close
                                            : Icons.event_note)),
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: context.inkSubtle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                _legendDot(context, LiniyaColors.success600,
                    s.tr3('Был', 'Ҳозир', 'Present')),
                _legendDot(context, LiniyaColors.amber700,
                    s.tr3('Опоздал', 'Дер омад', 'Late')),
                _legendDot(context, LiniyaColors.red600,
                    s.tr3('Пропуск', 'Ғоиб', 'Absent')),
                _legendDot(context, LiniyaColors.brand,
                    s.tr3('Уважит.', 'Узрнок', 'Excused')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 10, color: context.inkSubtle),
        ),
      ],
    );
  }
}

/// Участник еженедельного рейтинга группы.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.name,
    required this.xp,
    this.isSelf = false,
  });

  final String name;
  final int xp;
  final bool isSelf;
}

/// Карточка Топ-рейтинга группы по XP.
class LeaderboardCard extends StatelessWidget {
  const LeaderboardCard({
    super.key,
    required this.title,
    required this.entries,
  });

  final String title;
  final List<LeaderboardEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final sorted = List<LeaderboardEntry>.from(entries)
      ..sort((a, b) => b.xp.compareTo(a.xp));
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.emoji_events_outlined,
                  size: 18,
                  color: context.warningFg,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...sorted.take(5).toList().asMap().entries.map((item) {
              final rank = item.key + 1;
              final e = item.value;
              final medalColor = switch (rank) {
                1 => context.warningFg,
                2 => context.inkSubtle,
                3 => isDark ? LiniyaColors.accent300 : LiniyaColors.bronze,
                _ => context.infoFg,
              };
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: e.isSelf ? context.successBg : context.altSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: e.isSelf ? context.accent : context.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '#$rank',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: medalColor,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        e.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              e.isSelf ? FontWeight.w800 : FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${e.xp} XP',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: context.accent,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// Модальная карточка-сертификат достижения ученика.
Future<void> showBadgeCertificateSheet(
  BuildContext context, {
  required AchievementBadge badge,
  required String studentName,
  required IconData icon,
}) {
  final s = L10n.of(context);
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      final pct = (badge.progress * 100).round().clamp(0, 100);
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: badge.unlocked ? ctx.successBg : ctx.altSurface,
                    border: Border.all(
                      color: badge.unlocked ? ctx.accent : ctx.hairline,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 36,
                    color: badge.unlocked ? ctx.successFg : ctx.inkSubtle,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                badge.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                badge.subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: ctx.inkSubtle,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: badge.unlocked ? ctx.successBg : ctx.warningBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      badge.unlocked
                          ? s.tr3(
                              'Сертификат подтверждён · $studentName',
                              'Сертификат тасдиқ шуд · $studentName',
                              'Verified Achievement · $studentName',
                            )
                          : s.tr3(
                              'Прогресс до открытия: $pct%',
                              'Пешрафт то кушодан: $pct%',
                              'Unlock progress: $pct%',
                            ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: badge.unlocked ? ctx.successFg : ctx.warningFg,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                      child: LinearProgressIndicator(
                        value: badge.progress.clamp(0.0, 1.0),
                        minHeight: 6,
                        color: badge.unlocked ? ctx.accent : ctx.warningFg,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (badge.unlocked) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    final shareText =
                        'Достижение «${badge.title}» в «Линия» — $studentName (${badge.subtitle})';
                    Clipboard.setData(ClipboardData(text: shareText))
                        .then<void>(
                      (_) {},
                      onError: (_, __) {},
                    );
                    Navigator.pop(ctx);
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          s.tr3(
                            'Текст сертификата скопирован',
                            'Матни сертификат нусхабардорӣ шуд',
                            'Achievement text copied',
                          ),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: Text(
                    s.tr3('Поделиться достижением', 'Мубодилаи дастовард',
                        'Share achievement'),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.close),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Иконка достижения по имени (единый маппинг для ученика и родителя).
IconData achievementIcon(String name) {
  switch (name) {
    case 'fire':
      return Icons.local_fire_department_outlined;
    case 'code':
      return Icons.code_rounded;
    case 'quiz':
      return Icons.quiz_outlined;
    default:
      return Icons.emoji_events_outlined;
  }
}
