/* Новое подключение: адрес webhook и ключ подписи. Ключ показывается один раз — окно закрывается только кнопкой «Готово». */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { FormDialog } from '@/global/components/FormDialog'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import type { Connection } from '../api/types'
import { webhookUrl } from '../webhook-url'

export function SecretDialog({ connection, onClose }: { connection: Connection | null; onClose: () => void }) {
  const { t } = useTranslation()
  const copy = async (value: string) => {
    try {
      await navigator.clipboard.writeText(value)
      toast.success(t('access.copied'))
    } catch {
      toast.error(t('access.copyFailed'))
    }
  }
  const row = (label: string, value: string) => (
    <div className="flex flex-col gap-1">
      <div className="flex items-center justify-between">
        <span className="text-[11px] font-semibold text-slate-500">{label}</span>
        <button type="button" onClick={() => copy(value)} className="text-[11px] font-semibold text-brand hover:underline">
          {t('access.copy')}
        </button>
      </div>
      <code className="rounded-lg bg-slate-50 px-3 py-2 font-mono text-xs break-all text-heading">{value}</code>
    </div>
  )
  return (
    <FormDialog open={!!connection} busy={false} locked onClose={onClose} title={t('acquiring.secretTitle')} text={t('acquiring.secretText')}>
      {connection && (
        <div className="flex flex-col gap-4">
          {row(t('acquiring.webhook'), webhookUrl(connection.token))}
          {connection.secret && row(t('acquiring.secret'), connection.secret)}
          <p className="text-[11px] text-amber-700">{t('acquiring.secretOnce')}</p>
          <DialogFooter>
            <Button size="lg" onClick={onClose}>
              {t('access.done')}
            </Button>
          </DialogFooter>
        </div>
      )}
    </FormDialog>
  )
}
