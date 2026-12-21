/* «Готово» после подключения (BR-025): логин и временный пароль администратора показываются один раз, с копированием.
   Отсюда — на страницу нового центра. */
import { Check, ChevronRight, Copy, ShieldAlert } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import type { ConnectCenterResult } from '../api/centerNewApi'

export function Connected({ result, onOpen }: { result: ConnectCenterResult; onOpen: () => void }) {
  const { t } = useTranslation()
  const copy = async (value: string) => {
    try {
      await navigator.clipboard.writeText(value)
      toast.success(t('access.copied'))
    } catch {
      toast.error(t('access.copyFailed'))
    }
  }
  const row = (label: string, value: string, copyLabel: string) => (
    <div className="flex items-center gap-3 rounded-xl border border-slate-200 bg-slate-50 p-4">
      <div className="min-w-0 flex-1">
        <div className="text-[10px] font-semibold tracking-wide text-slate-500 uppercase">{label}</div>
        <div className="mt-1 font-mono text-base font-bold break-all text-heading">{value}</div>
      </div>
      <Button variant="outline" size="sm" onClick={() => copy(value)} aria-label={copyLabel}>
        <Copy aria-hidden />
        {t('access.copy')}
      </Button>
    </div>
  )
  const { center, login, password } = result
  return (
    <Panel className="mx-auto w-full max-w-xl p-6 text-center sm:p-8">
      <div className="mx-auto grid size-14 place-items-center rounded-full bg-emerald-100 text-emerald-700" aria-hidden>
        <Check className="size-7" />
      </div>
      <h1 className="mt-4 text-xl font-extrabold tracking-tight text-heading">{t('centerNew.connected.title', { name: center.name })}</h1>
      <p className="mx-auto mt-1.5 max-w-md text-xs text-slate-500">{t('centerNew.connected.text')}</p>
      <div className="mt-6 flex flex-col gap-3 text-left">
        {row(t('centerNew.connected.login'), login, t('access.copyLogin'))}
        {row(t('centerNew.connected.password'), password, t('access.copyPassword'))}
        <p className="flex items-start gap-2 rounded-xl border border-amber-200 bg-amber-50 p-3 text-xs text-amber-800" role="note">
          <ShieldAlert className="mt-0.5 size-4 shrink-0" aria-hidden />
          {t('centerNew.connected.warning')}
        </p>
      </div>
      <div className="mt-6 grid grid-cols-1 gap-3 sm:grid-cols-2">
        <Button variant="outline" size="lg" onClick={() => copy(t('centerNew.connected.copyAllText', { name: center.name, login, password }))}>
          <Copy aria-hidden />
          {t('centerNew.connected.copyAll')}
        </Button>
        <Button size="lg" onClick={onOpen}>
          {t('centerNew.connected.open')}
          <ChevronRight aria-hidden />
        </Button>
      </div>
    </Panel>
  )
}
