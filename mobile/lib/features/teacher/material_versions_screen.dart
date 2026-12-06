import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../app/widgets.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/material_content_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';

/// История версий материала и восстановление выбранной. Восстановление создаёт новую версию.
class MaterialVersionsScreen extends StatefulWidget {
  const MaterialVersionsScreen({
    super.key,
    required this.appState,
    required this.itemId,
    required this.title,
  });

  final AppState appState;
  final int itemId;
  final String title;

  @override
  State<MaterialVersionsScreen> createState() => _MaterialVersionsScreenState();
}

class _MaterialVersionsScreenState extends State<MaterialVersionsScreen> {
  List<MaterialVersion> _versions = const [];
  bool _loading = true;
  bool _busy = false;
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
      final v = await widget.appState.materials.versions(widget.itemId);
      if (mounted) setState(() => _versions = v);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore(MaterialVersion v) async {
    final s = L10n.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.restoreVersion),
        content: Text(s.restoreConfirmBody(v.number)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
              key: const Key('restore-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.restore)),
        ],
      ),
    );
    if (ok != true || !mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.appState.materials.restoreVersion(widget.itemId, v.number);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.versionRestored(v.number))));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.historyTitle)),
      body: _body(s),
    );
  }

  Widget _body(AppStrings s) {
    if (_loading && _versions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final err = _error;
    if (err != null && _versions.isEmpty) {
      final na = err is ApiException && err.isNotAvailable;
      return ListView(padding: const EdgeInsets.all(16), children: [
        if (na)
          EmptyStateIllustration(
              title: s.historyTitle, subtitle: s.featureNotAvailable)
        else ...[
          Text(formatUserError(err, s), textAlign: TextAlign.center),
          Center(child: TextButton(onPressed: _load, child: Text(s.retry))),
        ],
      ]);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(s.historyKeepHint,
            style: const TextStyle(fontSize: 12, color: LiniyaColors.slate500)),
        const SizedBox(height: 8),
        for (var k = 0; k < _versions.length; k++) _tile(s, _versions[k], k == 0),
      ],
    );
  }

  Widget _tile(AppStrings s, MaterialVersion v, bool current) {
    final lines = <String>[
      if (v.restoredFrom != null) s.restoredFromLabel(v.restoredFrom!),
      if (v.restoredFrom == null && v.changed.isNotEmpty)
        s.changedFieldsLine(v.changed),
      if (v.restoredFrom == null && v.changed.isEmpty) s.versionInitial,
      if (v.note.isNotEmpty) v.note,
    ];
    return Card(
      key: ValueKey('version-${v.number}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(s.versionLabel(v.number),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                if (current) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                        color: LiniyaColors.success50,
                        borderRadius: BorderRadius.circular(10)),
                    child: Text(s.currentVersionBadge,
                        style: const TextStyle(
                            fontSize: 11, color: LiniyaColors.success700)),
                  ),
                ],
              ],
            ),
            Text('${s.formatDateTime(v.savedAt)} · ${v.author}',
                style: const TextStyle(
                    fontSize: 12, color: LiniyaColors.slate500)),
            for (final l in lines) Text(l),
            if (!current)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: ValueKey('restore-${v.number}'),
                  onPressed: _busy ? null : () => _restore(v),
                  icon: const Icon(Icons.restore, size: 18),
                  label: Text(s.restoreVersion),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
