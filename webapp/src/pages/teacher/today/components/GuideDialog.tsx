/* «Как работать в кабинете» (по образцу today_guide_sheet.dart мобильного приложения): четыре коротких шага по разделам
   кабинета. Описывает только то, что есть в Web-приложении. Внизу — «Написать администратору». */
import { BookOpen, CirclePlay, Repeat, Users } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { FormDialog } from '@/global/components/FormDialog'
import { WriteAdmin } from '@/pages/chats/components/WriteAdmin'

const STEPS = [
  { key: 'lesson', icon: CirclePlay },
  { key: 'groups', icon: Users },
  { key: 'materials', icon: BookOpen },
  { key: 'centers', icon: Repeat },
] as const

export function GuideButton() {
  const { t } = useTranslation()
  const [open, setOpen] = useState(false)
  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="self-start text-xs font-semibold text-brand hover:underline">
        {t('teacher.guide.link')}
      </button>
      <FormDialog open={open} busy={false} onClose={() => setOpen(false)} title={t('teacher.guide.title')}>
        <ol className="flex flex-col gap-3">
          {STEPS.map(({ key, icon: Icon }, i) => (
            <li key={key} className="flex gap-3">
              <span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-brand-subtle text-brand">
                <Icon className="size-[18px]" aria-hidden />
              </span>
              <div className="min-w-0">
                <div className="text-sm font-bold text-heading">
                  {i + 1}. {t(`teacher.guide.${key}.title`)}
                </div>
                <p className="mt-0.5 text-xs leading-relaxed text-slate-600">{t(`teacher.guide.${key}.body`)}</p>
              </div>
            </li>
          ))}
        </ol>
        <div className="mt-4 flex items-center justify-between gap-3 rounded-xl bg-slate-50 p-3">
          <p className="text-xs text-slate-600">{t('teacher.guide.help')}</p>
          <WriteAdmin base="/teacher/chats" className="shrink-0" onDone={() => setOpen(false)} />
        </div>
        <DialogFooter>
          <Button size="lg" onClick={() => setOpen(false)}>
            {t('teacher.guide.ok')}
          </Button>
        </DialogFooter>
      </FormDialog>
    </>
  )
}
