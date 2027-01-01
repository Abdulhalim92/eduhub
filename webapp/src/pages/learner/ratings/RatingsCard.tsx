/* Карточка «Оценки» на главной ученика и родителя (LRN-PRN-040, BR-051): центр и курс группы — выставленные звёзды или
   «Оценить». Курс — только если к группе прикреплён курс (courseId); занятия оцениваются в расписании. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { RateDialog } from './RateDialog'
import { Stars } from './Stars'
import { ratingOf, type RateAction, type RateTarget, type Rating } from './types'

type Props = {
  ratings: { data?: Rating[]; error?: unknown }
  center: { id: number; name: string }
  course: { id: number; title: string } | null
  action: RateAction
}

export function RatingsCard({ ratings, center, course, action }: Props) {
  const { t } = useTranslation()
  const [target, setTarget] = useState<RateTarget | null>(null)
  if (!ratings.data) return null
  const rows: RateTarget[] = [{ kind: 'center', id: center.id, title: center.name }, ...(course ? [{ kind: 'course' as const, id: course.id, title: course.title }] : [])]

  return (
    <Panel className="flex flex-col gap-3 p-4 sm:p-5">
      <div>
        <h2 className="text-sm font-bold text-heading">{t('ratings.cardTitle')}</h2>
        <p className="text-[11px] text-slate-500">{t('ratings.cardHint')}</p>
      </div>
      <ul className="flex flex-col divide-y divide-slate-100">
        {rows.map(r => {
          const mine = ratingOf(ratings.data, r.kind, r.id)
          return (
            <li key={r.kind} className="flex flex-wrap items-center justify-between gap-2 py-2.5">
              <div className="min-w-0">
                <div className="text-[11px] font-semibold text-slate-500">{t(`ratings.kind.${r.kind}`)}</div>
                <div className="truncate text-sm font-semibold text-heading">{r.title}</div>
              </div>
              {mine ? (
                <span className="flex flex-col items-end gap-0.5">
                  <Stars stars={mine.stars} />
                  <span className="text-[11px] text-slate-500">{t('ratings.done')}</span>
                </span>
              ) : (
                <Button variant="outline" onClick={() => setTarget(r)}>
                  {t('ratings.rate')}
                </Button>
              )}
            </li>
          )
        })}
      </ul>
      {target && <RateDialog target={target} action={action} onClose={() => setTarget(null)} />}
    </Panel>
  )
}
