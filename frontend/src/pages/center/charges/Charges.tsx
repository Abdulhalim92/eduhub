/* «Начисления» (CTR-FIN-050): месячные начисления ученикам на связку «ученик + группа», оплачено и долг.
   Ежемесячное начисление — по цене группы; исправление — с причиной; оплата баллами; перенос долга. */
import {
  ArrowRightLeft,
  Coins,
  PencilLine,
  Plus,
  RefreshCcw,
} from "lucide-react";
import { useState } from "react";
import { useTranslation } from "react-i18next";
import { FilterChip } from "@/components/filters";
import { Page } from "@/components/Page";
import { Pager } from "@/components/Pager";
import { Panel } from "@/components/Panel";
import type { RowAction } from "@/components/RowActions";
import { StatTile } from "@/components/StatTile";
import { StatusBadge } from "@/components/StatusBadge";
import { DataTable } from "@/components/table/DataTable";
import type { Column } from "@/components/table/types";
import { Button } from "@/components/ui/button";
import { useCabinet } from "@/features/cabinet/cabinet-context";
import { useNames } from "@/features/cabinet/use-names";
import { formatMoney } from "@/lib/format";
import { PAGE_SIZE } from "@/lib/pager";
import { currentPeriod, periodLabel } from "@/lib/period";
import { paginate, useUrlFilters } from "@/lib/use-url-filters";
import { useGetChargesQuery } from "./api/chargesApi";
import type { Charge } from "./api/types";
import { ChargeDialogs, type ChargeDialog } from "./components/ChargeDialogs";
import { Debtors } from "./components/Debtors";

const TABS = ["month", "debtors"] as const;

export function Charges() {
  const { t } = useTranslation();
  const { center } = useCabinet();
  const names = useNames();
  const f = useUrlFilters(
    { period: currentPeriod(), tab: "month" },
    { tab: TABS },
  );
  const tab = f.values.tab as (typeof TABS)[number];
  const query = useGetChargesQuery(
    { centerId: center?.id ?? 0, period: f.values.period },
    { skip: !center || tab !== "month" },
  );
  const [dialog, setDialog] = useState<ChargeDialog | null>(null);
  const items = query.data ?? [];
  const page = paginate(items, f.page, PAGE_SIZE);
  const sum = (k: "total" | "paid" | "outstanding") =>
    items.reduce((s, c) => s + c[k], 0);
  const writable = center?.status === "active";

  const columns: Column<Charge>[] = [
    {
      key: "student",
      header: t("charges.columns.student"),
      card: "title",
      cell: (c) => (
        <span className="font-semibold text-heading">
          {names.student(c.studentId)}
        </span>
      ),
    },
    {
      key: "group",
      header: t("charges.columns.group"),
      className: "text-slate-600",
      cell: (c) => names.group(c.groupId),
    },
    {
      key: "total",
      header: t("charges.columns.total"),
      align: "right",
      cell: (c) => <span className="tabular-nums">{formatMoney(c.total)}</span>,
    },
    {
      key: "paid",
      header: t("charges.columns.paid"),
      align: "right",
      cell: (c) => (
        <span className="tabular-nums text-emerald-700">
          {formatMoney(c.paid)}
        </span>
      ),
    },
    {
      key: "outstanding",
      header: t("charges.columns.outstanding"),
      align: "right",
      cell: (c) => (
        <span className="inline-flex items-center gap-2 tabular-nums">
          {c.overdue && (
            <StatusBadge tone="rose">{t("charges.overdue")}</StatusBadge>
          )}
          <span
            className={
              c.outstanding > 0 ? "font-bold text-heading" : "text-slate-400"
            }
          >
            {formatMoney(c.outstanding)}
          </span>
        </span>
      ),
    },
    {
      key: "source",
      header: t("charges.columns.source"),
      className: "max-w-48 whitespace-normal! text-slate-500",
      cell: (c) => (
        <>
          {t(`charges.sources.${c.source}`, { defaultValue: c.source })}
          {c.note && <div className="text-[11px] text-slate-400">{c.note}</div>}
        </>
      ),
    },
  ];

  const actions = (c: Charge): RowAction[] => [
    {
      label: t("charges.menu.correct"),
      hint: t("charges.menu.correctHint"),
      icon: PencilLine,
      onSelect: () => setDialog({ kind: "correct", charge: c }),
    },
    ...(c.outstanding > 0
      ? [
          {
            label: t("charges.menu.points"),
            hint: t("charges.menu.pointsHint"),
            icon: Coins,
            onSelect: () => setDialog({ kind: "points", charge: c }),
          },
        ]
      : []),
    ...(c.outstanding > 0
      ? [
          {
            label: t("charges.menu.transfer"),
            hint: t("charges.menu.transferHint"),
            icon: ArrowRightLeft,
            onSelect: () => setDialog({ kind: "transfer", charge: c }),
          },
        ]
      : []),
  ];

  const header = writable && (
    <div className="flex flex-wrap gap-2">
      <Button
        variant="outline"
        size="lg"
        onClick={() => setDialog({ kind: "generate" })}
      >
        <RefreshCcw aria-hidden />
        {t("charges.generate")}
      </Button>
      <Button size="lg" onClick={() => setDialog({ kind: "create" })}>
        <Plus aria-hidden />
        {t("charges.add")}
      </Button>
    </div>
  );

  return (
    <Page
      title={t("charges.title")}
      subtitle={t("charges.subtitle")}
      actions={header}
    >
      <div
        className="flex flex-wrap gap-2"
        role="group"
        aria-label={t("charges.tabs.label")}
      >
        {TABS.map((x) => (
          <FilterChip
            key={x}
            active={tab === x}
            onClick={() => f.set("tab", x)}
          >
            {t(`charges.tabs.${x}`)}
          </FilterChip>
        ))}
      </div>
      {tab === "debtors" && center && (
        <Debtors centerId={center.id} page={f.page} onPage={f.setPage} />
      )}
      {tab === "month" && (
        <>
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-3 sm:gap-4">
            <StatTile
              label={t("charges.tiles.total")}
              value={formatMoney(sum("total"))}
              sub={periodLabel(f.values.period)}
            />
            <StatTile
              label={t("charges.tiles.paid")}
              value={formatMoney(sum("paid"))}
              sub={t("charges.tiles.paidSub")}
            />
            <StatTile
              label={t("charges.tiles.outstanding")}
              value={formatMoney(sum("outstanding"))}
              sub={t("charges.tiles.outstandingSub", {
                count: items.filter((c) => c.overdue).length,
              })}
            />
          </div>
          <Panel className="flex min-h-80 flex-col overflow-hidden">
            <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
              <label className="flex items-center gap-2 text-xs text-slate-500">
                {t("charges.fields.period")}
                <input
                  type="month"
                  value={f.values.period}
                  onChange={(e) => f.set("period", e.target.value)}
                  className="rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs"
                />
              </label>
            </div>
            <div className="flex-1">
              <DataTable
                data={query.data ? page.items : undefined}
                columns={columns}
                rowKey={(c) => c.id}
                rowLabel={(c) =>
                  `${names.student(c.studentId)} · ${periodLabel(c.period)}`
                }
                error={query.error}
                onRetry={query.refetch}
                empty={{
                  text: t("charges.empty", {
                    period: periodLabel(f.values.period),
                  }),
                }}
                actions={writable ? actions : undefined}
              />
            </div>
            {page.total > 0 && (
              <Pager page={page.page} total={page.total} onPage={f.setPage} />
            )}
          </Panel>
        </>
      )}
      {center && (
        <ChargeDialogs
          dialog={dialog}
          centerId={center.id}
          period={f.values.period}
          onClose={() => setDialog(null)}
        />
      )}
    </Page>
  );
}
