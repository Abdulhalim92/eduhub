import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/api_error.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/billing_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import '../payments/payment_widgets.dart';

enum _Filter { needsAction, all, reconciled, closed }

/// Сверка платежей центра (CTR-FIN-070, CTR-FIN-090): внести наличные в кассу, сверить,
/// отклонить ожидающий платёж с причиной, сторнировать принятый или сверенный платёж.
/// Собственный платёж сверяется только с подтверждением «я проверил поступление».
class PaymentsReconcileScreen extends StatefulWidget {
  const PaymentsReconcileScreen({super.key, required this.appState});

  final AppState appState;

  @override
  State<PaymentsReconcileScreen> createState() => _PaymentsReconcileScreenState();
}

class _PaymentsReconcileScreenState extends State<PaymentsReconcileScreen> {
  List<ChargePayment> _all = const [];
  bool _loading = true;
  Object? _error;
  _Filter _filter = _Filter.needsAction;
  int _page = 1;
  bool _busy = false;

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
      final list = await widget.appState.payments.centerPayments();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _all = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _matches(ChargePayment p) => switch (_filter) {
        _Filter.needsAction =>
          p.status.isPending || p.status == PaymentStatus.accepted,
        _Filter.all => true,
        _Filter.reconciled => p.status == PaymentStatus.reconciled,
        _Filter.closed =>
          p.status == PaymentStatus.rejected || p.status == PaymentStatus.reversed,
      };

  Future<void> _act(Future<Object?> Function() job) async {
    if (_busy) return;
    final s = L10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await job();
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(s.actionDone)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(paymentErrorMessage(e, s))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _recordCash(ChargePayment p) async {
    final now = DateTime.now();
    final res = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _RecordCashDialog(
          initialCashier: 'Нигина Хасанова',
          initialShift: 'Смена ${now.day}.${now.month}, день'),
    );
    if (res == null || res.$1.isEmpty) return;
    await _act(() => widget.appState.payments
        .recordCash(p.id, cashier: res.$1, shift: res.$2));
  }

  Future<void> _reconcile(ChargePayment p) async {
    final s = L10n.of(context);
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      try {
        await widget.appState.payments.reconcile(p.id);
      } on ApiException catch (e) {
        if (e.code != 'SELF_RECONCILE_CONFIRM_REQUIRED') rethrow;
        if (!mounted) return;
        setState(() => _busy = false);
        final confirmed = await _confirmSelf();
        if (confirmed != true) return;
        setState(() => _busy = true);
        await widget.appState.payments.reconcile(p.id, selfConfirm: true);
      }
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(s.actionDone)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(paymentErrorMessage(e, s))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _confirmSelf() {
    final s = L10n.of(context);
    var checked = false;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.selfReconcileTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.selfReconcileBody),
              CheckboxListTile(
                key: const Key('selfConfirmCheck'),
                contentPadding: EdgeInsets.zero,
                value: checked,
                title: Text(s.selfReconcileCheck),
                onChanged: (v) => setLocal(() => checked = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            TextButton(
                key: const Key('selfConfirmOk'),
                onPressed: checked ? () => Navigator.pop(ctx, true) : null,
                child: Text(s.confirm)),
          ],
        ),
      ),
    );
  }

  /// Диалог с обязательной причиной. Возвращает текст или `null`.
  Future<String?> _askReason({required String title, String? hint}) {
    return showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(title: title, hint: hint),
    );
  }

  Future<void> _reject(ChargePayment p) async {
    final s = L10n.of(context);
    final reason = await _askReason(title: s.rejectDialogTitle);
    if (reason == null) return;
    await _act(() => widget.appState.payments.reject(p.id, reason));
  }

  Future<void> _reverse(ChargePayment p) async {
    final s = L10n.of(context);
    final reason =
        await _askReason(title: s.reverseDialogTitle, hint: s.reverseDialogHint);
    if (reason == null) return;
    await _act(() => widget.appState.payments.reverse(p.id, reason));
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final shown = [for (final p in _all) if (_matches(p)) p];
    final page = clampPage(_page, pageCount(shown.length, kPageSize));
    final span = pageSpan(page, shown.length, kPageSize);
    final rows = shown.isEmpty ? const <ChargePayment>[] : shown.sublist(span.from - 1, span.to);
    return Scaffold(
      appBar: AppBar(title: Text(s.reconcileTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in _Filter.values)
                  ChoiceChip(
                    key: Key('reconcileFilter_${f.name}'),
                    label: Text(switch (f) {
                      _Filter.needsAction => s.filterNeedsAction,
                      _Filter.all => s.filterAll,
                      _Filter.reconciled => s.filterReconciled,
                      _Filter.closed => s.filterClosed,
                    }),
                    selected: _filter == f,
                    onSelected: (_) => setState(() {
                      _filter = f;
                      _page = 1;
                    }),
                  ),
                if (_filter != _Filter.needsAction)
                  TextButton(
                    key: const Key('reconcileReset'),
                    onPressed: () => setState(() {
                      _filter = _Filter.needsAction;
                      _page = 1;
                    }),
                    child: Text(s.resetFilters),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loading && _all.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()))
            else if (_error != null && _all.isEmpty)
              EmptyState(
                title: formatUserError(_error!, s),
                scene: EmptyScene.wifiOff,
                actionLabel: s.retry,
                onAction: _load,
              )
            else if (shown.isEmpty)
              EmptyState(
                title: s.nothingToReconcile,
                scene: EmptyScene.checklist,
                actionLabel: _filter == _Filter.needsAction ? null : s.resetFilters,
                onAction: _filter == _Filter.needsAction
                    ? null
                    : () => setState(() => _filter = _Filter.needsAction),
              )
            else ...[
              for (final p in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PaymentRow(
                    payment: p,
                    busy: _busy,
                    onRecordCash: () => _recordCash(p),
                    onReconcile: () => _reconcile(p),
                    onReject: () => _reject(p),
                    onReverse: () => _reverse(p),
                  ),
                ),
              Paginator(
                page: page,
                total: shown.length,
                pageSize: kPageSize,
                onPageChanged: (v) => setState(() => _page = v),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.payment,
    required this.busy,
    required this.onRecordCash,
    required this.onReconcile,
    required this.onReject,
    required this.onReverse,
  });

  final ChargePayment payment;
  final bool busy;
  final VoidCallback onRecordCash;
  final VoidCallback onReconcile;
  final VoidCallback onReject;
  final VoidCallback onReverse;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final p = payment;
    final main = switch (p.status) {
      PaymentStatus.awaitingCash => (s.recordCash, onRecordCash, 'recordCash'),
      PaymentStatus.awaitingCenter ||
      PaymentStatus.accepted =>
        (s.reconcileAction, onReconcile, 'reconcile'),
      _ => null,
    };
    final canReject = p.status.isPending;
    final canReverse = p.status.isApplied;
    final details = [
      if (p.period.isNotEmpty) s.month(p.period),
      if (p.groupName.isNotEmpty) p.groupName,
      s.payMethodShort(p.method),
      if (p.method == PayMethod.p2p && p.txNo.isNotEmpty) '№ ${p.txNo} · ****${p.cardLast4}',
      if (p.method == PayMethod.cash && p.cashCode.isNotEmpty) '${s.cashCodeShort} ${p.cashCode}',
      if (p.selfReconciled) s.selfReconciledMark,
    ];
    return LiniyaCard(
      key: Key('reconcileRow_${p.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(p.childName.isEmpty ? '#${p.childId}' : p.childName,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: LiniyaType.cardTitle,
                        color: context.ink)),
              ),
              PaymentStatusPill(p.status),
            ],
          ),
          const SizedBox(height: 2),
          Text(details.join(' · '),
              style: TextStyle(fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
          Text(s.formatDateTime(p.createdAt),
              style: TextStyle(fontSize: LiniyaType.caption, color: context.inkSubtle)),
          if (p.rejectReason.isNotEmpty || p.reverseReason.isNotEmpty)
            Text('${s.reasonLabel}: ${p.rejectReason}${p.reverseReason}',
                style: TextStyle(fontSize: LiniyaType.caption, color: context.inkSubtle)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(money(s, p.totalDirams),
                    style: TextStyle(
                        fontSize: LiniyaType.sectionTitle,
                        fontWeight: FontWeight.w800,
                        color: context.ink,
                        fontFeatures: LiniyaType.tabular)),
              ),
              if (main != null)
                LiniyaButton(
                  key: Key('${main.$3}_${p.id}'),
                  label: main.$1,
                  onPressed: busy ? null : main.$2,
                ),
              if (canReject || canReverse)
                PopupMenuButton<String>(
                  key: Key('paymentMenu_${p.id}'),
                  icon: const Icon(Icons.settings_outlined),
                  enabled: !busy,
                  onSelected: (v) => v == 'reject' ? onReject() : onReverse(),
                  itemBuilder: (_) => [
                    if (canReject)
                      PopupMenuItem(
                          value: 'reject',
                          key: Key('menuReject_${p.id}'),
                          child: Text(s.rejectAction)),
                    if (canReverse)
                      PopupMenuItem(
                          value: 'reverse',
                          key: Key('menuReverse_${p.id}'),
                          child: Text(s.reverseAction)),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}


/// Диалог внесения наличных: контроллеры живут в State и освобождаются после закрытия.
class _RecordCashDialog extends StatefulWidget {
  const _RecordCashDialog(
      {required this.initialCashier, required this.initialShift});

  final String initialCashier;
  final String initialShift;

  @override
  State<_RecordCashDialog> createState() => _RecordCashDialogState();
}

class _RecordCashDialogState extends State<_RecordCashDialog> {
  late final TextEditingController _cashier =
      TextEditingController(text: widget.initialCashier);
  late final TextEditingController _shift =
      TextEditingController(text: widget.initialShift);

  @override
  void dispose() {
    _cashier.dispose();
    _shift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(s.recordCash),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              key: const Key('cashierField'),
              controller: _cashier,
              decoration: InputDecoration(labelText: s.cashierField)),
          const SizedBox(height: 8),
          TextField(
              key: const Key('shiftField'),
              controller: _shift,
              decoration: InputDecoration(labelText: s.shiftField)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        TextButton(
            key: const Key('recordCashOk'),
            onPressed: () => Navigator.pop(
                context, (_cashier.text.trim(), _shift.text.trim())),
            child: Text(s.confirm)),
      ],
    );
  }
}

/// Диалог с обязательной причиной (отказ, сторно).
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.hint != null) Text(widget.hint!),
          TextField(
            key: const Key('reasonField'),
            controller: _ctrl,
            decoration:
                InputDecoration(labelText: s.reasonLabel, errorText: _error),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        TextButton(
          key: const Key('reasonOk'),
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.isEmpty) {
              setState(() => _error = s.reasonRequired);
              return;
            }
            Navigator.pop(context, text);
          },
          child: Text(s.confirm),
        ),
      ],
    );
  }
}
