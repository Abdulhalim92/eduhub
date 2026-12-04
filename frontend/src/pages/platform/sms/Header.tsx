/* «Начислить пакет SMS» (PLT-SMS-020): сначала центр, затем диалог начисления (тот же, что в реестре центров). Заблокированных центров в списке нет (BR-012). */
import { MessageSquarePlus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Field } from '@/components/Field'
import { inputClass } from '@/components/form-styles'
import { Button } from '@/components/ui/button'
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog'
import type { CenterDto } from '@/features/centers/api/types'
import { SmsAccrueDialog } from '@/features/sms/SmsAccrueDialog'
import { useGetCentersQuery } from '@/pages/platform/centers/api/centersApi'

export function Header() {
  const { t } = useTranslation()
  const [picking, setPicking] = useState(false)
  const [centerId, setCenterId] = useState('')
  const [center, setCenter] = useState<CenterDto | null>(null)
  const { data } = useGetCentersQuery({ page: 1, pageSize: 100 }, { skip: !picking })
  const centers = (data?.items ?? []).filter(c => c.status === 'active')

  return (
    <>
      <Button size="lg" onClick={() => setPicking(true)}>
        <MessageSquarePlus aria-hidden />
        {t('smsBilling.accrue')}
      </Button>
      <Dialog open={picking} onOpenChange={setPicking}>
        <DialogContent className="[--dialog-p:--spacing(6)] sm:max-w-md">
          <DialogHeader>
            <DialogTitle className="text-base font-extrabold text-heading">{t('smsBilling.pickTitle')}</DialogTitle>
            <DialogDescription>{t('smsBilling.pickText')}</DialogDescription>
          </DialogHeader>
          <Field label={t('smsBilling.pickCenter')} htmlFor="sms-center">
            <select id="sms-center" value={centerId} onChange={e => setCenterId(e.target.value)} className={inputClass()}>
              <option value="">{data ? t('smsBilling.pickPlaceholder') : t('smsBilling.pickLoading')}</option>
              {centers.map(c => (
                <option key={c.id} value={c.id}>
                  {c.name} · {c.city}
                </option>
              ))}
            </select>
          </Field>
          <DialogFooter>
            <Button variant="outline" size="lg" onClick={() => setPicking(false)}>
              {t('common.cancel')}
            </Button>
            <Button
              size="lg"
              disabled={!centerId}
              onClick={() => {
                setCenter(centers.find(c => String(c.id) === centerId) ?? null)
                setPicking(false)
                setCenterId('')
              }}
            >
              {t('smsBilling.pickNext')}
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
      <SmsAccrueDialog center={center} onClose={() => setCenter(null)} />
    </>
  )
}
