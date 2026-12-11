import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Достижения ребёнка для родителя (req родитель #4): значки с прогрессом.
class ParentChildBadges extends StatefulWidget {
  const ParentChildBadges({super.key, required this.appState, required this.childId});

  final AppState appState;
  final int childId;

  @override
  State<ParentChildBadges> createState() => _ParentChildBadgesState();
}

class _ParentChildBadgesState extends State<ParentChildBadges> {
  List<AchievementBadge> _badges = const [];
  bool _loading = true;
  bool _notAvailable = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ParentChildBadges old) {
    super.didUpdateWidget(old);
    if (old.childId != widget.childId) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.appState.listChildBadges(widget.childId);
      if (mounted) setState(() => _badges = list);
    } catch (e) {
      if (mounted && e is ApiException && e.isNotAvailable) {
        setState(() => _notAvailable = true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final cs = Theme.of(context).colorScheme;
    if (_notAvailable) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Text(
              s.tr3('Достижения ребёнка', 'Дастовардҳои фарзанд',
                  "Child's achievements"),
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface),
            ),
            const Spacer(),
            if (!_loading)
              Text(
                '${_badges.where((b) => b.unlocked).length}/${_badges.length}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.accent),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_badges.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(s.tr3('Пока нет достижений.', 'Ҳоло дастовард нест.',
                  'No achievements yet.')),
            ),
          )
        else
          SizedBox(
            height: 120,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _badges.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _badgeCard(context, _badges[i]),
            ),
          ),
      ],
    );
  }

  Widget _badgeCard(BuildContext context, AchievementBadge b) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    achievementIcon(b.iconName),
                    size: 20,
                    color: b.unlocked ? context.accent : context.inkSubtle,
                  ),
                  const Spacer(),
                  if (b.unlocked)
                    Icon(Icons.verified, size: 16, color: context.accent),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                b.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Text(
                b.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11,
                    color: context.inkSubtle),
              ),
              const Spacer(),
              ClipRRect(
                borderRadius: BorderRadius.circular(LiniyaRadii.pill),
                child: LinearProgressIndicator(
                  value: b.progress.clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: context.altSurface,
                  color: context.accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
