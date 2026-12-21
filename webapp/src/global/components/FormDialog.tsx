/* Диалог с формой: заголовок, пояснение, поля, «Отмена» и действие. Проверки — на сервере (lib/submit-form): ошибки полей под полями,
   прочие — тостом, диалог остаётся открытым. locked — окно не закрывается мимо кнопки (показан пароль, BR-025). */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'

type Props = { open: boolean; busy: boolean; onClose: () => void; title: string; text?: string; locked?: boolean; children: ReactNode }

export function FormDialog({ open, busy, onClose, title, text, locked, children }: Props) {
  return (
    <Dialog open={open} onOpenChange={o => !o && !busy && !locked && onClose()}>
      <DialogContent
        className="max-h-[92dvh] overflow-y-auto [--dialog-p:--spacing(6)] sm:max-w-lg"
        showCloseButton={!locked}
        // клик в выпадающем календаре (он вне окна, в body) не закрывает диалог
        onInteractOutside={e => (locked || (e.target as Element | null)?.closest?.('.ant-picker-dropdown')) && e.preventDefault()}
        onEscapeKeyDown={e => locked && e.preventDefault()}
      >
        <DialogHeader>
          <DialogTitle className="text-base font-extrabold text-heading">{title}</DialogTitle>
          <DialogDescription className={text ? undefined : 'sr-only'}>{text ?? title}</DialogDescription>
        </DialogHeader>
        {children}
      </DialogContent>
    </Dialog>
  )
}

export function FormFooter({ busy, onCancel, submit, busyLabel, danger }: { busy: boolean; onCancel: () => void; submit: string; busyLabel?: string; danger?: boolean }) {
  const { t } = useTranslation()
  return (
    <DialogFooter>
      <Button type="button" variant="outline" size="lg" onClick={onCancel} disabled={busy}>
        {t('common.cancel')}
      </Button>
      <Button type="submit" size="lg" variant={danger ? 'destructive' : 'default'} disabled={busy}>
        {busy ? (busyLabel ?? t('common.saving')) : submit}
      </Button>
    </DialogFooter>
  )
}
