import 'package:flutter/material.dart';

import '../../app/design/design.dart';
import '../../app/theme.dart';
import '../../core/error/error_formatter.dart';
import '../../data/models/billing_models.dart';
import '../../data/models/role_models.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/payment_strings.dart';
import '../../state/app_state.dart';
import '../payments/amount_step_screen.dart';
import '../payments/charge_detail_screen.dart';
import '../payments/charge_picker_screen.dart';
import '../payments/payment_status_screen.dart';
import '../payments/payment_widgets.dart';
import '../payments/receipt_screen.dart';

/// Вкладка «Оплаты» родителя: помесячные начисления по ученику и группе, платежи и квитанции
/// (CTR-FIN-020…070). Платформа деньги не принимает: платёж фиксируется и сверяется центром.
class ParentPaymentsTab extends StatefulWidget {
  const ParentPaymentsTab({super.key, required this.appState});

  final AppState appState;

  @override
  State<ParentPaymentsTab> createState() => _ParentPaymentsTabState();
}

enum _Seg { charges, payments, receipts }

enum _ChargeFilter { all, open, paid }

class _ParentPaymentsTabState extends State<ParentPaymentsTab> {
  _Seg _seg = _Seg.charges;

  /// Подпись сегмента в одну строку: на узком экране сжимается, а не переносится.
  Widget _segLabel(String text) => Text(text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: const TextStyle(fontSize: 13));
  _ChargeFilter _filter = _ChargeFilter.all;
  int? _childId;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    widget.appState.payments.refresh();
  }

  void _resetPaging() => _page = 1;

  bool get _hasFilters => _filter != _ChargeFilter.all || _childId != null;

  void _startPayment() {
    final open = [
      for (final c in widget.appState.payments.charges)
        if (c.isOpen) c,
    ];
    final next = open.length == 1
        ? AmountStepScreen(appState: widget.appState, charge: open.first)
        : ChargePickerScreen(appState: widget.appState);
    // Мастер оплаты — поверх нижнего меню (на корневом навигаторе).
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute<void>(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState.payments,
      builder: (context, _) => _content(context, L10n.of(context)),
    );
  }

  Widget _content(BuildContext context, AppStrings s) {
    final svc = widget.appState.payments;
    final children = widget.appState.parentChildren;
    final allCharges = svc.charges;
    final openCount = allCharges.where((c) => c.isOpen).length;

    final charges = [
      for (final c in allCharges)
        if ((_childId == null || c.childId == _childId) &&
            (_filter == _ChargeFilter.all ||
                (_filter == _ChargeFilter.open && c.isOpen) ||
                (_filter == _ChargeFilter.paid && !c.isOpen)))
          c,
    ];
    final payments = [
      for (final p in svc.payments)
        if (_childId == null || p.childId == _childId) p,
    ];
    final receipts = [
      for (final r in svc.receipts)
        if (_childId == null ||
            children.any((c) => c.id == _childId && c.name == r.childName))
          r,
    ];

    final List<Widget> rows;
    final int total;
    switch (_seg) {
      case _Seg.charges:
        total = charges.length;
        rows = [
          for (final c in _slice(charges))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ChargeCard(
                charge: c,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ChargeDetailScreen(
                        appState: widget.appState, chargeId: c.id))),
                onPay: () => Navigator.of(context, rootNavigator: true).push(
                    MaterialPageRoute<void>(
                        builder: (_) => AmountStepScreen(
                            appState: widget.appState, charge: c))),
              ),
            ),
        ];
      case _Seg.payments:
        total = payments.length;
        rows = [
          for (final p in _slice(payments))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PaymentTile(
                payment: p,
                showChild: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => PaymentStatusScreen(
                        appState: widget.appState, payment: p))),
              ),
            ),
        ];
      case _Seg.receipts:
        total = receipts.length;
        rows = [
          for (final r in _slice(receipts))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ReceiptTile(receipt: r),
            ),
        ];
    }

    return RefreshIndicator(
      onRefresh: svc.refresh,
      child: ListView(
        primary: false,
        padding: const EdgeInsets.all(16),
        children: [
          LiniyaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.toPay,
                    style: TextStyle(
                        fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
                const SizedBox(height: 4),
                Text(money(s, svc.remainingTotal),
                    key: const Key('totalDue'),
                    style: TextStyle(
                        fontSize: LiniyaType.kpi,
                        fontWeight: FontWeight.w800,
                        color: context.ink,
                        fontFeatures: LiniyaType.tabular)),
                const SizedBox(height: 4),
                Text('${s.openCharges}: $openCount',
                    style: TextStyle(
                        fontSize: LiniyaType.caption + 1, color: context.inkSubtle)),
                if (svc.overpaymentTotal > 0)
                  Text(
                      '${s.overpaymentTotalLabel}: ${money(s, svc.overpaymentTotal)}',
                      key: const Key('overpaymentTotal'),
                      style: TextStyle(
                          fontSize: LiniyaType.caption + 1,
                          color: context.inkSubtle)),
                const SizedBox(height: 12),
                LiniyaButton(
                  key: const Key('payStart'),
                  label: s.payAction,
                  icon: Icons.payments_outlined,
                  expanded: true,
                  onPressed: openCount == 0 ? null : _startPayment,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<_Seg>(
            segments: [
              ButtonSegment(
                  value: _Seg.charges,
                  label: _segLabel(s.segCharges)),
              ButtonSegment(
                  value: _Seg.payments,
                  label: _segLabel(s.segPayments)),
              ButtonSegment(
                  value: _Seg.receipts,
                  label: _segLabel(s.segReceipts)),
            ],
            showSelectedIcon: false,
            selected: {_seg},
            onSelectionChanged: (sel) => setState(() {
              _seg = sel.first;
              _resetPaging();
            }),
          ),
          const SizedBox(height: 8),
          _filters(context, s, children),
          const SizedBox(height: 8),
          if (svc.error != null && !svc.loaded)
            EmptyState(
              title: formatUserError(svc.error!, s),
              scene: EmptyScene.wifiOff,
              actionLabel: s.retry,
              onAction: svc.refresh,
            )
          else if (svc.loading && !svc.loaded)
            const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()))
          else if (total == 0)
            _empty(s)
          else ...[
            ...rows,
            Paginator(
              page: clampPage(_page, pageCount(total, kPageSize)),
              total: total,
              pageSize: kPageSize,
              onPageChanged: (p) => setState(() => _page = p),
            ),
          ],
        ],
      ),
    );
  }

  List<T> _slice<T>(List<T> all) {
    final page = clampPage(_page, pageCount(all.length, kPageSize));
    final span = pageSpan(page, all.length, kPageSize);
    return all.isEmpty ? <T>[] : all.sublist(span.from - 1, span.to);
  }

  Widget _empty(AppStrings s) {
    switch (_seg) {
      case _Seg.charges:
        return EmptyState(
            title: s.noChargesTitle,
            hint: s.noChargesHint,
            scene: EmptyScene.checklist,
            actionLabel: _hasFilters ? s.resetFilters : null,
            onAction: _hasFilters
                ? () => setState(() {
                      _filter = _ChargeFilter.all;
                      _childId = null;
                      _resetPaging();
                    })
                : null);
      case _Seg.payments:
        return EmptyState(title: s.noPaymentsTitle, hint: s.noPaymentsHint);
      case _Seg.receipts:
        return EmptyState(title: s.noReceiptsTitle, hint: s.noReceiptsHint);
    }
  }

  Widget _filters(BuildContext context, AppStrings s, List<ParentChildSummary> kids) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_seg == _Seg.charges)
          for (final f in _ChargeFilter.values)
            ChoiceChip(
              key: Key('filter_${f.name}'),
              label: Text(switch (f) {
                _ChargeFilter.all => s.all,
                _ChargeFilter.open => s.toPay,
                _ChargeFilter.paid => s.chargeStatus(ChargeStatus.paid),
              }),
              selected: _filter == f,
              onSelected: (_) => setState(() {
                _filter = f;
                _resetPaging();
              }),
            ),
        if (kids.length > 1)
          for (final k in kids)
            ChoiceChip(
              key: Key('child_${k.id}'),
              label: Text(k.name.split(' ').first),
              selected: _childId == k.id,
              onSelected: (v) => setState(() {
                _childId = v ? k.id : null;
                _resetPaging();
              }),
            ),
        if (_hasFilters)
          TextButton(
            key: const Key('resetFilters'),
            onPressed: () => setState(() {
              _filter = _ChargeFilter.all;
              _childId = null;
              _resetPaging();
            }),
            child: Text(s.resetFilters),
          ),
      ],
    );
  }
}

class _ReceiptTile extends StatelessWidget {
  const _ReceiptTile({required this.receipt});

  final PaymentReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final s = L10n.of(context);
    final r = receipt;
    final method = r.method == null ? r.methodLabel : s.payMethodShort(r.method!);
    final extra = [
      method,
      if (r.cashierName.isNotEmpty) '${s.cashierLabel}: ${r.cashierName}',
      if (r.shiftLabel.isNotEmpty) r.shiftLabel,
    ].join(' · ');
    return LiniyaCard(
      key: Key('receiptTile_${r.id}'),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ReceiptScreen(receipt: r))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.receiptNumber,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: LiniyaType.cardTitle,
                        color: context.ink)),
              ),
              StatusPill(
                  status: paymentStatusKind(r.status),
                  label: s.paymentStatus(r.status)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
              '${r.childName}${r.groupName.isEmpty ? '' : ' · ${r.groupName}'}${r.period.isEmpty ? '' : ' · ${s.month(r.period)}'}',
              style: TextStyle(fontSize: LiniyaType.caption + 1, color: context.ink)),
          Text('$extra · ${s.formatDateTime(r.paidAt)}',
              style: TextStyle(fontSize: LiniyaType.caption, color: context.inkSubtle)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(s.receiptNotFiscal,
                    style: TextStyle(
                        fontSize: LiniyaType.caption, color: context.inkSubtle)),
              ),
              Text(money(s, r.originalAmountDirams),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: context.ink,
                      fontFeatures: LiniyaType.tabular)),
            ],
          ),
        ],
      ),
    );
  }
}
