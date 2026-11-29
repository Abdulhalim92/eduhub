/* Действия в шапке реестра: зарегистрировать новый центр. */
import { Plus } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'

export function Header() {
  const { t } = useTranslation()
  return (
    <Button asChild size="lg">
      <Link to="/platform/centers/new">
        <Plus aria-hidden />
        {t('centers.register')}
      </Link>
    </Button>
  )
}
