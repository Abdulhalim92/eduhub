/* Обёртка экранов родителя: список детей, выбор ребёнка (переключатель при двух и больше детях) и состояния — загрузка,
   ошибка, нет детей, «Ребёнок не найден». Содержимое перемонтируется по sid: данные одного ребёнка не мелькают у другого. */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty } from '@/global/components/list-states'
import { useMyChildrenQuery } from '../api/parentApi'
import { ChildContext, useChildParam } from '../lib/child'

export function ChildGate({ children }: { children: ReactNode }) {
  const { t } = useTranslation()
  const q = useMyChildrenQuery()
  const { child, notFound, select } = useChildParam(q.data)

  if (q.error && !q.data)
    return (
      <Panel>
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      </Panel>
    )
  if (!q.data) return <div className="h-14 animate-pulse rounded-2xl bg-white/70" aria-busy />
  const list = q.data
  if (list.length === 0)
    return (
      <Panel>
        <ListEmpty text={t('parent.noChildren')} />
      </Panel>
    )
  if (notFound || !child)
    return (
      <Panel className="flex flex-col items-center gap-3 py-10 text-center">
        <p className="text-sm font-semibold text-heading">{t('parent.notFound')}</p>
        <Button variant="outline" onClick={() => select(list[0].studentId)}>
          {t('parent.showChild', { name: list[0].name })}
        </Button>
      </Panel>
    )

  return (
    <div className="flex flex-col gap-4">
      {list.length > 1 ? (
        <div className="-mx-1 overflow-x-auto px-1 [scrollbar-width:none]">
          <Segmented
            label={t('parent.pickChild')}
            value={String(child.studentId)}
            options={list.map(c => ({ value: String(c.studentId), label: c.name.split(' ')[0] }))}
            onChange={v => select(Number(v))}
          />
        </div>
      ) : null}
      <div className="flex items-center justify-between gap-2 px-1">
        <div className="min-w-0">
          <div className="truncate text-sm font-bold text-heading">{child.name}</div>
          <div className="truncate text-[11px] text-slate-500">
            {child.group ? `${child.group.name} · ${child.centerName}` : child.centerName}
          </div>
        </div>
        {child.status !== 'active' && <StatusBadge tone="rose">{t('parent.blocked')}</StatusBadge>}
      </div>
      <ChildContext.Provider value={child}>
        <div key={child.studentId} className="flex flex-col gap-4">
          {children}
        </div>
      </ChildContext.Provider>
    </div>
  )
}
