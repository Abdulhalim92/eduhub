import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { AuthLayout } from '@/pages/auth/components/AuthLayout'

export function NotFound() {
  const { t } = useTranslation()
  return (
    <AuthLayout title={t('notFound.title')} subtitle={t('notFound.text')}>
      <Button asChild size="lg" className="w-full">
        <Link to="/">{t('notFound.home')}</Link>
      </Button>
    </AuthLayout>
  )
}
