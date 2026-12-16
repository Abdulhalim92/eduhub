/* «Как это работает»: заявка → модерация → публикация на карте. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'

export function Steps() {
  const { t } = useTranslation()
  return (
    <ol className="grid grid-cols-1 gap-4 md:grid-cols-3">
      {(['fill', 'check', 'publish'] as const).map((k, i) => (
        <Panel key={k} className="flex gap-3 p-5" aria-label={t(`branches.steps.${k}.title`)}>
          <span className="flex size-7 shrink-0 items-center justify-center rounded-full bg-brand-light text-xs font-extrabold text-brand">{i + 1}</span>
          <div>
            <div className="text-sm font-bold text-heading">{t(`branches.steps.${k}.title`)}</div>
            <p className="mt-1 text-[11px] leading-relaxed text-slate-500">{t(`branches.steps.${k}.text`)}</p>
          </div>
        </Panel>
      ))}
    </ol>
  )
}
