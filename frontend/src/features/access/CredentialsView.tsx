/* Выданные логин и временный пароль с копированием (BR-025): пароль показан один раз, окно закрывается только кнопкой «Готово». */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'

export function CredentialsView({ creds, onDone }: { creds: { login: string; password: string }; onDone: () => void }) {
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
    <>
      <dt className="text-slate-500">{label}</dt>
      <dd className="font-mono font-semibold break-all text-heading">{value}</dd>
      <dd>
        <button type="button" onClick={() => copy(value)} aria-label={copyLabel} className="text-[11px] font-semibold text-brand hover:underline">
          {t('access.copy')}
        </button>
      </dd>
    </>
  )
  return (
    <div className="flex flex-col gap-4">
      <dl className="grid grid-cols-[5rem_1fr_auto] items-center gap-x-3 gap-y-3 rounded-xl border border-slate-200 bg-slate-50 p-4 text-xs">
        {row(t('access.login'), creds.login, t('access.copyLogin'))}
        {row(t('access.password'), creds.password, t('access.copyPassword'))}
      </dl>
      <p className="text-[11px] text-amber-700">{t('access.once')}</p>
      <DialogFooter>
        <Button size="lg" onClick={onDone}>
          {t('access.done')}
        </Button>
      </DialogFooter>
    </div>
  )
}
