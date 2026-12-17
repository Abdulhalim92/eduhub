/* Группы с низкой заполненностью (занято меньше половины мест — решает сервер) со ссылкой на страницу группы. */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { groupUrl } from '@/features/cabinet/group-url'
import type { LowFillGroup } from '../api/types'

export function LowFill({ items }: { items: LowFillGroup[] }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <Panel className="flex flex-col gap-3 p-5" aria-labelledby="lowfill-title">
      <h2 id="lowfill-title" className="text-sm font-bold text-heading">
        {t('dashboard.lowFill')}
      </h2>
      {items.length === 0 ? (
        <p className="text-xs text-slate-400">{t('dashboard.lowFillEmpty')}</p>
      ) : (
        <ul className="flex flex-col gap-3">
          {items.map(g => (
            <li key={g.id} className="text-xs">
              <div className="flex items-center justify-between gap-2">
                <Link to={groupUrl(g.id, search)} className="truncate font-semibold text-heading hover:text-brand">
                  {g.name}
                </Link>
                <span className="shrink-0 text-amber-600 tabular-nums">
                  {g.members}/{g.capacity}
                </span>
              </div>
              <div className="text-[11px] text-slate-500">
                {g.branch} · {g.teacher}
              </div>
              <ProgressBar pct={(g.members / g.capacity) * 100} barClassName="bg-amber-500" />
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}
