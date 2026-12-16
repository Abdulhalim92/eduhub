/* Таблица-список для всех экранов: страница передаёт только данные, столбцы и действия строки.
   Здесь — всё общее: загрузка (скелет), ошибка с «Повторить», пусто с «Сбросить фильтры», меню ⚙ и главная кнопка строки,
   приглушение прежней выдачи при смене фильтра. На узком экране вместо таблицы — карточки из тех же столбцов (ui-principles). */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Fact, ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { QueryError } from '@/global/components/QueryError'
import { RowActions, type RowAction } from '@/global/components/RowActions'
import { dataTableClass } from '@/global/components/table-styles'
import { MQ, useMediaQuery } from '@/global/hooks/use-media-query'
import { cn } from '@/lib/utils'
import type { Column } from './types'

type DataTableProps<T> = {
  /** undefined — данные ещё грузятся. */
  data: T[] | undefined
  columns: Column<T>[]
  rowKey: (row: T) => string | number
  /** Как назвать строку для экранных чтецов и меню («Действия: Центр Перспектива»). */
  rowLabel: (row: T) => string
  error?: unknown
  onRetry?: () => void
  /** Пусто: текст и, если что-то отфильтровано, «Сбросить фильтры». */
  empty?: { text: string; onReset?: () => void }
  /** Пункты меню ⚙ строки; пустой массив — меню нет. */
  actions?: (row: T) => RowAction[]
  /** Главная кнопка строки (ui-principles: одно главное действие + меню). */
  primaryAction?: (row: T) => ReactNode
  /** Клик по строке (например, открыть центр в реестре). */
  onRowClick?: (row: T) => void
  /** Показана прежняя выдача, новая грузится — строки приглушены. */
  refreshing?: boolean
  /** С какой ширины показывать таблицу; уже — карточки. По умолчанию — от 1280 px. */
  tableFrom?: keyof typeof MQ
  skeletonRows?: number
  /** Доп. классы таблицы (например, плотные ячейки, когда столбцов много). */
  className?: string
  /** Выбор строк галочками (массовые действия). Галочка в шапке выбирает все доступные строки страницы. */
  selection?: Selection<T>
}

export type Selection<T> = {
  selected: ReadonlySet<string | number>
  onChange: (next: Set<string | number>) => void
  /** Строку можно выбрать (например, только счета, ожидающие оплаты). По умолчанию — любую. */
  canSelect?: (row: T) => boolean
  /** Подпись галочки строки для экранных чтецов. */
  label: (row: T) => string
  /** Подпись галочки в шапке. */
  allLabel: string
}

export function DataTable<T>(props: DataTableProps<T>) {
  const { t } = useTranslation()
  const wide = useMediaQuery(MQ[props.tableFrom ?? 'xl'])
  const { data, error, onRetry, empty, skeletonRows = 5 } = props

  if (error && !data) return <QueryError error={error} onRetry={() => onRetry?.()} />
  if (!data)
    return wide ? <TableSkeleton columns={props.columns.length + (hasActions(props) ? 1 : 0) + (props.selection ? 1 : 0)} rows={skeletonRows} /> : <ListSkeleton cards />
  if (!data.length) return <ListEmpty text={empty?.text ?? t('common.pager.empty')} onReset={empty?.onReset} />
  return wide ? <TableView {...props} data={data} /> : <CardsView {...props} data={data} />
}

const hasActions = <T,>(p: DataTableProps<T>) => !!p.actions || !!p.primaryAction

const checkbox = 'size-5 sm:size-4 shrink-0 cursor-pointer accent-brand disabled:cursor-not-allowed disabled:opacity-40'

/** Галочка строки: выбирает только эту строку; клик по ней не открывает строку. */
function RowCheck<T>({ row, rowKey, selection }: { row: T; rowKey: (row: T) => string | number; selection: Selection<T> }) {
  const id = rowKey(row)
  const can = selection.canSelect?.(row) ?? true
  return (
    <input
      type="checkbox"
      className={checkbox}
      aria-label={selection.label(row)}
      disabled={!can}
      checked={can && selection.selected.has(id)}
      onClick={e => e.stopPropagation()}
      onChange={e => {
        const next = new Set(selection.selected)
        if (e.target.checked) next.add(id)
        else next.delete(id)
        selection.onChange(next)
      }}
    />
  )
}

/** Галочка в шапке: все доступные для выбора строки страницы. */
function AllCheck<T>({ data, rowKey, selection }: { data: T[]; rowKey: (row: T) => string | number; selection: Selection<T> }) {
  const ids = data.filter(r => selection.canSelect?.(r) ?? true).map(rowKey)
  const all = ids.length > 0 && ids.every(id => selection.selected.has(id))
  return (
    <input
      type="checkbox"
      className={checkbox}
      aria-label={selection.allLabel}
      disabled={!ids.length}
      checked={all}
      onChange={e => selection.onChange(e.target.checked ? new Set([...selection.selected, ...ids]) : new Set([...selection.selected].filter(id => !ids.includes(id))))}
    />
  )
}
const alignClass = { left: '', right: 'text-right', center: 'text-center' } as const

/** Кнопка строки и меню ⚙. Клик по ним не открывает строку. */
function RowControls<T>({ row, actions, primaryAction, rowLabel }: { row: T } & Pick<DataTableProps<T>, 'actions' | 'primaryAction' | 'rowLabel'>) {
  const { t } = useTranslation()
  const items = actions?.(row) ?? []
  return (
    <div className="flex items-center justify-end gap-2" onClick={e => e.stopPropagation()}>
      {primaryAction?.(row)}
      {items.length > 0 && <RowActions label={t('common.actionsFor', { name: rowLabel(row) })} actions={items} />}
    </div>
  )
}

function TableView<T>(p: DataTableProps<T> & { data: T[] }) {
  const { t } = useTranslation()
  return (
    <div className="overflow-x-auto">
      <table className={cn(dataTableClass, p.className, 'transition-opacity', p.refreshing && 'opacity-60')} aria-busy={p.refreshing}>
        <thead>
          <tr>
            {p.selection && (
              <th scope="col" className="w-10">
                <AllCheck data={p.data} rowKey={p.rowKey} selection={p.selection} />
              </th>
            )}
            {p.columns.map(c => (
              <th key={c.key} scope="col" className={cn(alignClass[c.align ?? 'left'], c.headerClassName)}>
                {c.header}
              </th>
            ))}
            {hasActions(p) && (
              <th scope="col" className="text-right">
                {t('common.actions')}
              </th>
            )}
          </tr>
        </thead>
        <tbody className="divide-y divide-slate-100 text-slate-700">
          {p.data.map(row => (
            <tr
              key={p.rowKey(row)}
              onClick={p.onRowClick && (() => p.onRowClick!(row))}
              className={cn('transition hover:bg-slate-50', p.onRowClick && 'cursor-pointer')}
            >
              {p.selection && (
                <td className="w-10 py-3.5">
                  <RowCheck row={row} rowKey={p.rowKey} selection={p.selection} />
                </td>
              )}
              {p.columns.map(c => (
                <td key={c.key} className={cn('py-3.5', alignClass[c.align ?? 'left'], c.className)}>
                  {c.cell(row)}
                </td>
              ))}
              {hasActions(p) && (
                <td className="py-3.5 text-right">
                  <RowControls row={row} actions={p.actions} primaryAction={p.primaryAction} rowLabel={p.rowLabel} />
                </td>
              )}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

/** Карточка: вверху — столбец title и меню, ниже — остальные столбцы «подпись: значение», внизу — главная кнопка. */
function CardsView<T>(p: DataTableProps<T> & { data: T[] }) {
  const title = p.columns.find(c => c.card === 'title')
  const facts = p.columns.filter(c => c.card !== 'title' && c.card !== 'hidden')
  return (
    <ul className={cn('divide-y divide-slate-100 text-slate-700 transition-opacity', p.refreshing && 'opacity-60')} aria-busy={p.refreshing}>
      {p.data.map(row => (
        <li key={p.rowKey(row)}>
          <article
            aria-label={p.rowLabel(row)}
            onClick={p.onRowClick && (() => p.onRowClick!(row))}
            className={cn('flex flex-col gap-3 px-4 py-4 text-xs transition hover:bg-slate-50 sm:px-6', p.onRowClick && 'cursor-pointer')}
          >
            <div className="flex items-start justify-between gap-3">
              {p.selection && (
                <div className="pt-0.5">
                  <RowCheck row={row} rowKey={p.rowKey} selection={p.selection} />
                </div>
              )}
              <div className="min-w-0 flex-1">{title?.cell(row)}</div>
              {p.actions && <RowControls row={row} actions={p.actions} rowLabel={p.rowLabel} />}
            </div>
            {facts.length > 0 && (
              <dl className="grid grid-cols-2 gap-x-4 gap-y-3 sm:grid-cols-3">
                {facts.map(c => (
                  <Fact key={c.key} label={c.header}>
                    {c.cell(row)}
                  </Fact>
                ))}
              </dl>
            )}
            {p.primaryAction && <RowControls row={row} primaryAction={p.primaryAction} rowLabel={p.rowLabel} />}
          </article>
        </li>
      ))}
    </ul>
  )
}

function TableSkeleton({ columns, rows }: { columns: number; rows: number }) {
  return (
    <div className="overflow-x-auto" aria-busy>
      <table className={dataTableClass}>
        <tbody>
          {Array.from({ length: rows }, (_, i) => (
            <tr key={i} data-testid="skeleton-row">
              {Array.from({ length: columns }, (_, j) => (
                <td key={j} className="py-4">
                  <div className="h-3 animate-pulse rounded bg-slate-100" />
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}
