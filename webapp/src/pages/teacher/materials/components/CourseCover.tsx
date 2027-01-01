/* Обложка курса: картинка по ссылке хранилища или нейтральная заглушка с иконкой. */
import { BookOpen } from 'lucide-react'
import { useState } from 'react'
import { cn } from '@/lib/utils'
import { coverUrl } from '../../lib/courses'

export function CourseCover({ cover, className }: { cover: string; className?: string }) {
  const url = coverUrl(cover)
  const [broken, setBroken] = useState(false)
  return (
    <div className={cn('flex shrink-0 items-center justify-center overflow-hidden bg-brand-light text-brand', className)}>
      {url && !broken ? <img src={url} alt="" loading="lazy" className="size-full object-cover" onError={() => setBroken(true)} /> : <BookOpen className="size-6" aria-hidden />}
    </div>
  )
}
