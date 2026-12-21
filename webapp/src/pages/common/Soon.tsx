/* Раздел, который переносится из мобильного приложения на следующих этапах (NFR-CLI-020): честная заглушка вместо демо-данных. */
import { Hourglass } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { useScreen } from '@/app/route-handle'
import { Panel } from '@/global/components/Panel'

export function Soon() {
  const { t } = useTranslation()
  const screen = useScreen()
  return (
    <Panel className="flex flex-col items-center gap-3 px-6 py-12 text-center">
      <span className="flex size-12 items-center justify-center rounded-2xl bg-brand-subtle text-brand" aria-hidden>
        <Hourglass className="size-6" />
      </span>
      <h2 className="text-base font-bold text-heading">{t('soon.title')}</h2>
      <p className="max-w-sm text-sm text-slate-500">{t('soon.text', { name: screen ? t(screen.title) : '' })}</p>
    </Panel>
  )
}
