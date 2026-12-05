import 'package:flutter/material.dart';

import '../../app/tabbed_shell.dart';
import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../core/materials/file_picking.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'material_edit_screen.dart';
import 'material_versions_screen.dart';
import 'materials_item_tile.dart' show contentIcon;
import 'material_viewers.dart';

/// Карточка материала: содержимое по формату, описание, вложения, видимость и сведения
/// о версии. Открывается внутри вкладки «Материалы» (нижнее меню остаётся); правка — на весь экран.
class MaterialDetailScreen extends StatefulWidget {
  const MaterialDetailScreen({
    super.key,
    required this.appState,
    required this.itemId,
    this.pickFile = pickDeviceFile,
  });

  final AppState appState;
  final int itemId;

  /// Выбор файла для редактора (подменяется в тестах).
  final FilePickFn pickFile;

  @override
  State<MaterialDetailScreen> createState() => _MaterialDetailScreenState();
}

class _MaterialDetailScreenState extends State<MaterialDetailScreen> {
  MaterialDetail? _detail;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.appState.materials.detail(widget.itemId);
      if (mounted) setState(() => _detail = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    final d = _detail;
    if (d == null) return;
    final v = await pushFullScreen<MaterialVersion>(
      context,
      (_) => MaterialEditScreen(
          appState: widget.appState, detail: d, pickFile: widget.pickFile),
    );
    if (v != null && mounted) {
      final s = L10n.of(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.materialSaved(v.number))));
      _load();
    }
  }

  Future<void> _history() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => MaterialVersionsScreen(
            appState: widget.appState,
            itemId: widget.itemId,
            title: _detail?.item.title ?? '')));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final d = _detail;
    return Scaffold(
      appBar: AppBar(
        title: Text(d?.item.title ?? s.materialScreenTitle,
            overflow: TextOverflow.ellipsis),
        actions: [
          if (d != null) ...[
            IconButton(
                key: const Key('material-detail-history'),
                tooltip: s.historyTitle,
                onPressed: _history,
                icon: const Icon(Icons.history)),
            IconButton(
                key: const Key('material-detail-edit'),
                tooltip: s.actionEdit,
                onPressed: _edit,
                icon: const Icon(Icons.edit_outlined)),
          ],
        ],
      ),
      body: _body(s, d),
    );
  }

  Widget _body(AppStrings s, MaterialDetail? d) {
    if (_loading && d == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final err = _error;
    if (d == null && err != null) {
      final na = err is ApiException && err.isNotAvailable;
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (na)
            EmptyStateIllustration(
                key: const Key('material-not-available'),
                title: s.materialScreenTitle,
                subtitle: s.featureNotAvailable)
          else ...[
            Text(formatUserError(err, s),
                key: const Key('material-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: LiniyaColors.red700)),
            Center(child: TextButton(onPressed: _load, child: Text(s.retry))),
          ],
        ],
      );
    }
    if (d == null) return const SizedBox.shrink();
    final i = d.item;
    final now = DateTime.now();
    final visible = i.status == PublishStatus.published &&
        (i.openAt == null || !i.openAt!.isAfter(now));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Chip(
                  avatar: Icon(contentIcon(i), size: 16),
                  label: Text(s.formatLabel(i.format?.name ?? 'link'))),
              Chip(label: Text(s.publishStatusLabel(i.status.name))),
            ],
          ),
          const SizedBox(height: 8),
          _info(s.topicAndGroupLabel, '${d.topic.title} · ${d.topic.groupName}'),
          _info(
              s.visibilityLabel,
              [
                visible ? s.visibleNow : s.hiddenFromStudentsNow,
                if (i.openAt != null) s.opensOn(s.formatDate(i.openAt!)),
              ].join(' · ')),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            child: Text(
              s.updatedInfo(d.versionNumber, s.timeAgo(d.updatedAt, now),
                  d.updatedBy),
              key: const Key('material-version-info'),
              style: const TextStyle(fontSize: 12, color: LiniyaColors.slate500),
            ),
          ),
          MaterialViewer(item: i, content: d.content),
          if (d.content.description.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            _section(s.descriptionLabel),
            Text(d.content.description),
          ],
          if (d.content.attachments.isNotEmpty) ...[
            const SizedBox(height: 16),
            _section(s.attachmentsTitle),
            for (final a in d.content.attachments)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.attach_file),
                title: Text(a.name),
                subtitle:
                    a.sizeBytes == null ? null : Text(s.fileSize(a.sizeBytes!)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      );

  Widget _info(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 130,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 12, color: LiniyaColors.slate500))),
            Expanded(child: Text(value)),
          ],
        ),
      );
}
