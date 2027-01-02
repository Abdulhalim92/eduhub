/* Выход с подтверждением: случайное нажатие на телефоне не должно выкидывать на экран входа (вход заново — по SMS-коду). */
import { LogOut } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { FormDialog } from '@/global/components/FormDialog'

export function LogoutButton({ onLogout }: { onLogout: () => void }) {
  const { t } = useTranslation()
  const [asking, setAsking] = useState(false)
  return (
    <>
      <Button variant="outline" size="lg" className="w-full text-rose-600 sm:w-auto sm:self-start" onClick={() => setAsking(true)}>
        <LogOut aria-hidden />
        {t('profile.logout')}
      </Button>
      <FormDialog open={asking} busy={false} onClose={() => setAsking(false)} title={t('profile.logoutConfirm.title')} text={t('profile.logoutConfirm.text')}>
        <DialogFooter>
          <Button variant="outline" size="lg" onClick={() => setAsking(false)}>
            {t('common.cancel')}
          </Button>
          <Button variant="destructive" size="lg" onClick={onLogout}>
            {t('profile.logout')}
          </Button>
        </DialogFooter>
      </FormDialog>
    </>
  )
}
