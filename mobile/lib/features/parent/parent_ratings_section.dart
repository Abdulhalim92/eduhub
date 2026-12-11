import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Оценки родителя: учебный центр и курс выбранного ребёнка (звёзды 1–5 + отзыв,
/// однократно). После отправки показывается выставленная оценка без изменения.
class ParentRatingsSection extends StatefulWidget {
  const ParentRatingsSection({
    super.key,
    required this.appState,
    required this.child,
  });

  final AppState appState;
  final ParentChildSummary child;

  @override
  State<ParentRatingsSection> createState() => _ParentRatingsSectionState();
}

class _ParentRatingsSectionState extends State<ParentRatingsSection> {
  List<ParentRating> _ratings = const [];
  bool _loading = true;
  bool _notAvailable = false;

  AppState get _app => widget.appState;
  String get _centerRef => 'center:${_app.session?.tenantId ?? 0}';
  String get _courseRef => 'course:${widget.child.groupName}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _app.listParentRatings();
      if (mounted) setState(() => _ratings = list);
    } catch (e) {
      if (mounted && e is ApiException && e.isNotAvailable) {
        setState(() => _notAvailable = true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  ParentRating? _ratingFor(String kind, String ref) {
    for (final r in _ratings) {
      if (r.targetKind == kind && r.targetRef == ref) return r;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final centerLabel = _app.session?.tenantName ?? '';
    final courseLabel = widget.child.groupName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Text(
          s.tr3('Оценка центра и курса', 'Баҳои марказ ва курс',
              'Rate center and course'),
          style: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_notAvailable)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                s.tr3('Оценки недоступны в режиме API.',
                    'Баҳоҳо дар ҳолати API дастрас нестанд.',
                    'Ratings are not available in API mode.'),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          )
        else ...[
          _RatingTile(
            key: const Key('ratingCenter'),
            icon: Icons.apartment_outlined,
            title: s.tr3('Учебный центр', 'Маркази таълимӣ', 'Center'),
            subtitle: centerLabel,
            existing: _ratingFor('center', _centerRef),
            onSubmit: (stars, comment) => _submit(
                'center', _centerRef, centerLabel, stars, comment),
          ),
          const SizedBox(height: 8),
          _RatingTile(
            key: const Key('ratingCourse'),
            icon: Icons.menu_book_outlined,
            title: s.tr3('Курс ребёнка', 'Курси фарзанд', "Child's course"),
            subtitle: courseLabel,
            existing: _ratingFor('course', _courseRef),
            onSubmit: (stars, comment) => _submit(
                'course', _courseRef, courseLabel, stars, comment),
          ),
        ],
      ],
    );
  }

  Future<void> _submit(String kind, String ref, String label, int stars,
      String comment) async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _app.submitParentRating(
        targetKind: kind,
        targetRef: ref,
        targetLabel: label,
        stars: stars,
        comment: comment,
      );
      await _load();
      messenger.showSnackBar(SnackBar(
        content: Text(s.tr3('Спасибо за оценку!', 'Ташаккур барои баҳо!',
            'Thanks for the rating!')),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }
}

class _RatingTile extends StatefulWidget {
  const _RatingTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.existing,
    required this.onSubmit,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final ParentRating? existing;
  final Future<void> Function(int stars, String comment) onSubmit;

  @override
  State<_RatingTile> createState() => _RatingTileState();
}

class _RatingTileState extends State<_RatingTile> {
  int _stars = 0;
  final _commentCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_stars < 1) return;
    setState(() => _busy = true);
    await widget.onSubmit(_stars, _commentCtrl.text);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    final rated = widget.existing;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(widget.icon, color: cs.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title,
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                      Text(widget.subtitle,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (rated != null) ...[
              _starsRow(rated.stars, null),
              if (rated.comment.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  rated.comment,
                  style: const TextStyle(
                      fontSize: 12, fontStyle: FontStyle.italic),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                s.tr3('Ваша оценка сохранена', 'Баҳои шумо сабт шуд',
                    'Your rating is saved'),
                style: TextStyle(fontSize: 11, color: context.successFg),
              ),
            ] else ...[
              _starsRow(_stars, (v) => setState(() => _stars = v)),
              const SizedBox(height: 8),
              TextField(
                controller: _commentCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: s.tr3('Отзыв (необязательно)', 'Шарҳ (ихтиёрӣ)',
                      'Review (optional)'),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  key: const Key('submitRating'),
                  onPressed: (_stars < 1 || _busy) ? null : _submit,
                  child: _busy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: cs.onPrimary),
                        )
                      : Text(s.tr3('Оценить', 'Баҳо додан', 'Rate')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _starsRow(int value, ValueChanged<int>? onTap) {
    return Row(
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(),
            padding: const EdgeInsets.symmetric(horizontal: 2),
            onPressed: onTap == null ? null : () => onTap(i),
            icon: Icon(
              i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
              color: context.warningFg,
              size: 28,
            ),
          ),
      ],
    );
  }
}
