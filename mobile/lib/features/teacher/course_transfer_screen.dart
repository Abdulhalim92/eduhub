import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/course_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/teacher_cabinet_strings.dart';
import '../../state/app_state.dart';
import 'materials_form_screen.dart';

/// Экран «Передать в центр» (эскиз `TransferCenter`): что произойдёт, выбор
/// центра из тех, где преподаватель работает, кнопка «Передать». Правила не
/// менялись (BR-042): курс копируется в каталог выбранного центра, повторная
/// передача в тот же центр недоступна, автор остаётся прежним.
///
/// Закрывается обновлённым курсом или `null`.
class CourseTransferScreen extends StatefulWidget {
  const CourseTransferScreen({
    super.key,
    required this.appState,
    required this.course,
    required this.centers,
  });

  final AppState appState;
  final Course course;

  /// Центры преподавателя (`teacherMemberships`).
  final List<Membership> centers;

  @override
  State<CourseTransferScreen> createState() => _CourseTransferScreenState();
}

class _CourseTransferScreenState extends State<CourseTransferScreen> {
  int? _pickedCenterId;
  bool _saving = false;

  Course get _course => widget.course;

  bool _done(Membership m) =>
      _course.transfers.any((t) => t.centerId == m.tenantId) ||
      _course.transfers
          .any((t) => t.centerName.toLowerCase() == m.tenantName.toLowerCase());

  Future<void> _transfer() async {
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final c = await widget.appState
          .transferCourseToCenter(_course.id, _pickedCenterId!);
      if (mounted) Navigator.of(context).pop(c);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final picked =
        widget.centers.where((m) => m.tenantId == _pickedCenterId).firstOrNull;
    final centerName = picked?.tenantName ??
        (widget.centers.length == 1 ? widget.centers.first.tenantName : '…');
    return MaterialsFormScreen(
      title: s.transferToCenter,
      subtitle: _course.title,
      actions: [
        LiniyaButton(
          key: const Key('transfer-confirm-btn'),
          label: s.matTransferGo,
          icon: Icons.send_rounded,
          expanded: true,
          loading: _saving,
          onPressed: _pickedCenterId == null ? null : _transfer,
        ),
      ],
      children: [
        MaterialsFieldLabel(s.matTransferWhat),
        MaterialsNote(
          text: '${s.matTransferExplain(centerName)}\n'
              '${s.matTransferKept}',
        ),
        const SizedBox(height: 14),
        MaterialsFieldLabel(s.matTransferPickCenter),
        for (final m in widget.centers)
          MaterialsChoiceTile(
            key: ValueKey('transfer-center-${m.tenantId}'),
            title: m.tenantName,
            subtitle: _done(m) ? s.matTransferAlready : s.matTransferCatalogOf,
            selected: _pickedCenterId == m.tenantId,
            disabled: _done(m),
            onTap: () => setState(() => _pickedCenterId = m.tenantId),
          ),
        const SizedBox(height: 4),
        Text(
          s.matTransferFree,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
