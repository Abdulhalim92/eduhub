import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../data/models/journal_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// Вкладка «Группы»: назначенные группы и замены, ростер (без телефонов/долгов), бюджет баллов и материалы (LRN-TCH-030, LRN-TCH-040).
class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final groups = appState.groups;

    if (groups.isEmpty) {
      return const Center(
        child: Text(
          'Назначенных групп пока нет',
          style: TextStyle(color: LiniyaColors.slate500),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: appState.refreshTeacherWorkspace,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: groups.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final g = groups[i];
          return Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.of(ctx).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupDetailScreen(
                    appState: appState,
                    group: g,
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: LiniyaColors.heading,
                            ),
                          ),
                        ),
                        if (g.isSubstitution)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: LiniyaColors.amber50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Замена',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LiniyaColors.amber700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${g.course} · ${g.branch}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: LiniyaColors.slate500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _pill(
                          Icons.schedule,
                          '${g.scheduleLabel} · ${g.startTime}–${g.endTime}',
                        ),
                        const SizedBox(width: 8),
                        _pill(
                          Icons.people_outline,
                          '${g.membersCount}/${g.capacity}',
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.chevron_right,
                          color: LiniyaColors.slate500,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _pill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: LiniyaColors.slate50,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: LiniyaColors.slate200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: LiniyaColors.brandDark),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: LiniyaColors.slate700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Детали группы: ученики (без телефонов и долгов), бюджет баллов, материалы урока.
class GroupDetailScreen extends StatefulWidget {
  const GroupDetailScreen({
    super.key,
    required this.appState,
    required this.group,
  });

  final AppState appState;
  final TeacherGroup group;

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  PointBudget? _budget;
  List<LessonMaterial> _materials = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final b = await widget.appState.getPointBudget(widget.group.id);
      final mats = await widget.appState.listMaterials(widget.group.id);
      if (mounted) {
        setState(() {
          _budget = b;
          _materials = mats;
        });
      }
    } catch (_) {
      // Игнорируем отсутствие бюджета, если он ещё не задан
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addMaterialDialog() async {
    final s = L10n.of(context);
    final titleCtrl = TextEditingController();
    final metaCtrl = TextEditingController(text: 'PDF · Учебный файл');
    var kind = 'pdf';
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(s.attachMaterial),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    err!,
                    style: const TextStyle(
                      color: LiniyaColors.red700,
                      fontSize: 12,
                    ),
                  ),
                ),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Название материала',
                  hintText: 'Конспект урока: функции',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: kind,
                decoration: const InputDecoration(labelText: 'Тип'),
                items: const [
                  DropdownMenuItem(value: 'pdf', child: Text('PDF-документ')),
                  DropdownMenuItem(value: 'slides', child: Text('Презентация')),
                  DropdownMenuItem(value: 'video', child: Text('Видео-урок')),
                  DropdownMenuItem(value: 'plan', child: Text('План занятия')),
                ],
                onChanged: (v) {
                  if (v != null) setDlg(() => kind = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: metaCtrl,
                decoration: const InputDecoration(
                  labelText: 'Описание / ссылка',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.appState.addMaterial(
                    groupId: widget.group.id,
                    title: titleCtrl.text,
                    kind: kind,
                    urlOrSize: metaCtrl.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _load();
                } on ApiException catch (e) {
                  setDlg(() => err = e.message);
                }
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    metaCtrl.dispose();
  }

  IconData _materialIcon(String kind) {
    switch (kind) {
      case 'video':
        return Icons.play_circle_outline;
      case 'slides':
        return Icons.slideshow_outlined;
      case 'plan':
        return Icons.fact_check_outlined;
      default:
        return Icons.picture_as_pdf_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final g = widget.group;

    return Scaffold(
      appBar: AppBar(title: Text(g.name)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.course,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: LiniyaColors.heading,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${g.branch} · ${g.scheduleLabel}, ${g.startTime}–${g.endTime}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: LiniyaColors.slate500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Шкала оценок: ${g.gradeScale}-балльная',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: LiniyaColors.brandDark,
                          ),
                        ),
                        if (_budget != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: LiniyaColors.emerald50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${s.budgetLabel} (${_budget!.period == 'week' ? 'неделя' : 'месяц'})',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: LiniyaColors.emerald800,
                                  ),
                                ),
                                Text(
                                  '${_budget!.remaining} / ${_budget!.amount}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: LiniyaColors.emerald800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.materialsTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: LiniyaColors.heading,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _addMaterialDialog,
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(s.attachMaterial),
                    ),
                  ],
                ),
                Card(
                  child: _materials.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Материалы пока не прикреплены',
                            style: TextStyle(color: LiniyaColors.slate500),
                          ),
                        )
                      : Column(
                          children: _materials
                              .map((m) => ListTile(
                                    leading: Icon(
                                      _materialIcon(m.kind),
                                      color: LiniyaColors.brand,
                                    ),
                                    title: Text(m.title),
                                    subtitle: Text(m.urlOrSize),
                                  ))
                              .toList(),
                        ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${s.groupStudents} (${g.students.length})',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: LiniyaColors.heading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.privacyHint,
                  style: const TextStyle(
                    fontSize: 12,
                    color: LiniyaColors.slate500,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: g.students
                        .map((st) => ListTile(
                              leading: CircleAvatar(
                                backgroundColor: LiniyaColors.brandSubtle,
                                child: Text(
                                  st.name.isNotEmpty ? st.name[0] : '?',
                                  style: const TextStyle(
                                    color: LiniyaColors.brandDark,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              title: Text(
                                st.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: LiniyaColors.emerald50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${st.coin} б.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: LiniyaColors.emerald800,
                                  ),
                                ),
                              ),
                            ))
                        .toList(),
                  ),
                ),
              ],
            ),
    );
  }
}
