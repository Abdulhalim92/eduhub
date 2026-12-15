import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../core/materials/file_picking.dart';
import '../../core/materials/material_content_logic.dart';
import '../../data/models/material_content_models.dart';
import '../../data/models/material_models.dart';
import '../../l10n/app_strings.dart';
import '../../state/app_state.dart';
import 'materials_dialogs.dart' show pickOpenDate;
import 'note_editor_field.dart';

/// Правка материала (открывается в навигаторе вкладки, нижнее меню видно). Название, тип, ссылка или файл,
/// конспект, описание, вложения, тема и группа, статус, дата открытия и пометка к версии.
/// Выход с несохранёнными правками требует подтверждения. Возвращает созданную версию.
class MaterialEditScreen extends StatefulWidget {
  const MaterialEditScreen({
    super.key,
    required this.appState,
    required this.detail,
    this.pickFile = pickDeviceFile,
  });

  final AppState appState;
  final MaterialDetail detail;
  final FilePickFn pickFile;

  @override
  State<MaterialEditScreen> createState() => _MaterialEditScreenState();
}

class _MaterialEditScreenState extends State<MaterialEditScreen> {
  late final MaterialEdit _initial =
      MaterialEdit.fromItem(widget.detail.item, widget.detail.content);
  late final _title = TextEditingController(text: _initial.title);
  late final _url = TextEditingController(text: _initial.url);
  late final _description =
      TextEditingController(text: _initial.content.description);
  late final _body = TextEditingController(text: _initial.content.body);
  final _note = TextEditingController();
  late MaterialFormat _format = _initial.format;
  late PublishStatus _status = _initial.status;
  late DateTime? _openAt = _initial.openAt;
  late int _topicId = _initial.topicId;
  late List<MaterialAttachment> _attachments = _initial.content.attachments;
  late int? _fileSize = _initial.content.fileSizeBytes;
  List<Topic> _topics = const [];
  bool _saving = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _url, _description, _body, _note]) {
      c.addListener(_changed);
    }
    _loadTopics();
  }

  @override
  void dispose() {
    for (final c in [_title, _url, _description, _body, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadTopics() async {
    try {
      final t = await widget.appState.materials.topics();
      if (mounted) setState(() => _topics = t);
    } catch (_) {
      // Без списка тем остаётся текущая: перенос недоступен, правка не блокируется.
    }
  }

  MaterialEdit _current() => MaterialEdit(
        title: _title.text,
        format: _format,
        url: _url.text,
        content: _initial.content.copyWith(
          description: _description.text,
          body: _body.text,
          attachments: _attachments,
          fileSizeBytes: _fileSize,
          clearFileSize: _fileSize == null,
        ),
        status: _status,
        openAt: _openAt,
        topicId: _topicId,
        note: _note.text,
      );

  bool get _dirty => _current() != _initial;

  Future<void> _confirmLeave() async {
    final s = L10n.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.unsavedTitle),
        content: Text(s.unsavedBody),
        actions: [
          TextButton(
              key: const Key('unsaved-stay'),
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.stay)),
          FilledButton(
              key: const Key('unsaved-leave'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.leave)),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  Future<void> _pickMain() async {
    final p = await widget.pickFile(_format);
    if (p == null || !mounted) return;
    setState(() {
      _url.text = p.name;
      _fileSize = p.sizeBytes;
    });
  }

  Future<void> _addAttachment() async {
    final p = await widget.pickFile(MaterialFormat.link);
    if (p == null || !mounted) return;
    setState(() => _attachments = [
          ..._attachments,
          MaterialAttachment(name: p.name, sizeBytes: p.sizeBytes),
        ]);
  }

  Future<void> _pickDate() async {
    final d = await pickOpenDate(context, initial: _openAt);
    if (d != null && mounted) setState(() => _openAt = d);
  }

  Future<void> _save() async {
    final s = L10n.of(context);
    setState(() => _submitted = true);
    final edit = _current();
    if (validateMaterialEdit(edit).isNotEmpty) return;
    setState(() => _saving = true);
    try {
      final v = await widget.appState.materials
          .saveContent(widget.detail.item.id, edit);
      if (mounted) Navigator.pop(context, v);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(formatUserError(e, s))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final issues =
        _submitted ? validateMaterialEdit(_current()) : const <MaterialField, MaterialIssue>{};
    String? err(MaterialField f) =>
        issues[f] == null ? null : s.materialIssue(issues[f]!.name);
    final isNote = _format == MaterialFormat.note;
    final isLink =
        _format == MaterialFormat.link || _format == MaterialFormat.video;
    final dirty = _dirty;
    return PopScope(
      canPop: !dirty || _saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.editMaterialTitle),
          leading: IconButton(
            key: const Key('material-edit-close'),
            icon: const Icon(Icons.close),
            onPressed: () => dirty ? _confirmLeave() : Navigator.pop(context),
          ),
          actions: [
            TextButton(
              key: const Key('material-edit-save'),
              onPressed: (_saving || !dirty) ? null : _save,
              child: Text(s.save),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('edit-title'),
              controller: _title,
              decoration: InputDecoration(
                  labelText: s.titleLabel, errorText: err(MaterialField.title)),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final f in MaterialFormat.values)
                  ChoiceChip(
                    key: ValueKey('edit-format-${f.name}'),
                    label: Text(s.formatLabel(f.name)),
                    selected: _format == f,
                    onSelected: (_) => setState(() => _format = f),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (isNote)
              NoteEditorField(
                  controller: _body, errorText: err(MaterialField.body))
            else if (isLink)
              TextField(
                key: const Key('edit-url'),
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                    labelText: s.linkLabel, errorText: err(MaterialField.url)),
              )
            else ...[
              TextField(
                key: const Key('edit-url'),
                controller: _url,
                decoration: InputDecoration(
                    labelText: s.fileNameLabel,
                    errorText: err(MaterialField.url)),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('edit-pick-file'),
                  onPressed: _pickMain,
                  icon: const Icon(Icons.upload_file),
                  label: Text(s.pickFile),
                ),
              ),
              if (_fileSize != null)
                Text(s.fileSize(_fileSize!),
                    style: TextStyle(
                        fontSize: 12, color: context.inkSubtle)),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit-description'),
              controller: _description,
              minLines: 2,
              maxLines: 5,
              decoration: InputDecoration(
                  labelText: s.descriptionLabel,
                  errorText: err(MaterialField.description)),
            ),
            const SizedBox(height: 12),
            Text(s.attachmentsTitle,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            for (var k = 0; k < _attachments.length; k++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.attach_file),
                title: Text(_attachments[k].name),
                trailing: IconButton(
                  key: ValueKey('attachment-remove-$k'),
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() =>
                      _attachments = [..._attachments]..removeAt(k)),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('edit-add-attachment'),
                onPressed: _addAttachment,
                icon: const Icon(Icons.add),
                label: Text(s.pickFile),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              key: const Key('edit-topic'),
              initialValue: _topics.any((t) => t.id == _topicId) ? _topicId : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: s.topicAndGroupLabel),
              items: [
                for (final t in _topics)
                  DropdownMenuItem(
                      value: t.id,
                      child: Text('${t.groupName} · ${t.title}',
                          overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _topicId = v ?? _topicId),
            ),
            const SizedBox(height: 12),
            Text(s.statusFilterLabel,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            Wrap(
              spacing: 8,
              children: [
                for (final st in PublishStatus.values)
                  ChoiceChip(
                    key: ValueKey('edit-status-${st.name}'),
                    label: Text(s.publishStatusLabel(st.name)),
                    selected: _status == st,
                    onSelected: (_) => setState(() => _status = st),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const Key('edit-open-at'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(s.openAtLabel),
              subtitle:
                  Text(_openAt == null ? s.openAtNone : s.formatDate(_openAt!)),
              onTap: _pickDate,
              trailing: _openAt == null
                  ? null
                  : IconButton(
                      key: const Key('edit-open-at-clear'),
                      tooltip: s.clearDate,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _openAt = null),
                    ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit-note'),
              controller: _note,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.changeNoteLabel),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('material-edit-save-bottom'),
              onPressed: (_saving || !dirty) ? null : _save,
              child: _saving
                  ? SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    )
                  : Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
