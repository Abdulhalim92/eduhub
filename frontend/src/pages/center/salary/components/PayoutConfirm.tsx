/* Подтверждение отметки выплаты зарплаты за месяц (CTR-PAY-030): сумму считает сервер по той же формуле, что в ведомости.
   Повтор за тот же месяц сервер отклоняет; кнопка заблокирована до ответа, двойного нажатия нет. Отменить отметку нельзя. */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog'
import { Button } from '@/components/ui/button'
import { formatMoney } from '@/lib/format'
import { periodLabel } from '@/lib/period'
import { useMarkPayoutMutation } from '../api/salaryApi'
import type { PayrollRow } from './payroll'

type Props = { row: PayrollRow | null; centerId: number; period: string; teacher: (id: number) => string; onClose: () => void }

export function PayoutConfirm({ row, centerId, period, teacher, onClose }: Props) {
  const { t } = useTranslation()
  const [mark, { isLoading }] = useMarkPayoutMutation()

  const confirm = async () => {
    if (!row) return
    try {
      const p = await mark({ centerId, teacherId: row.teacherId, period }).unwrap()
      toast.success(t('salary.payout.done', { name: teacher(row.teacherId), amount: formatMoney(p.amount) }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
    onClose()
  }

  return (
    <AlertDialog open={!!row} onOpenChange={open => !open && !isLoading && onClose()}>
      <AlertDialogContent>
        {row && (
          <>
            <AlertDialogHeader>
              <AlertDialogTitle>{t('salary.payout.title')}</AlertDialogTitle>
              <AlertDialogDescription asChild>
                <div className="flex flex-col gap-2 text-xs">
                  <p className="font-semibold text-heading">
                    {teacher(row.teacherId)} · {periodLabel(period)} · {formatMoney(row.net)}
                  </p>
                  <p>{t('salary.payout.formula')}</p>
                  <p>{t('salary.payout.final')}</p>
                </div>
              </AlertDialogDescription>
            </AlertDialogHeader>
            <AlertDialogFooter>
              <AlertDialogCancel disabled={isLoading}>{t('common.cancel')}</AlertDialogCancel>
              {/* не AlertDialogAction: он закрывает диалог сразу, а нужно дождаться ответа сервера */}
              <Button onClick={confirm} disabled={isLoading}>
                {isLoading ? t('common.saving') : t('salary.payout.confirm', { amount: formatMoney(row.net) })}
              </Button>
            </AlertDialogFooter>
          </>
        )}
      </AlertDialogContent>
    </AlertDialog>
  )
}
