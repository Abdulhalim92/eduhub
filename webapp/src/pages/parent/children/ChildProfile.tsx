/* Профиль ребёнка в семье (SYS-ACC-050, BR-050, сценарий 27): имя, которым ребёнка зовут в приложении, и фото. ФИО в центре
   ведёт центр и здесь не меняется. Фото видят только ребёнок и его родители: центр, журнал, чат и истории урока его не показывают. */
import { ArrowLeft } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useChildProfileQuery, useConfirmChildPhotoMutation, useRequestChildPhotoMutation, useUpdateChildProfileMutation } from '@/pages/profile/api/profileApi'
import { NameForm } from '@/pages/profile/components/NameForm'
import { PhotoEditor } from '@/pages/profile/components/PhotoEditor'
import { uploadPhoto } from '@/pages/profile/lib/photo'

export function ChildProfile() {
  const { t } = useTranslation()
  const sid = Number(useParams().sid)
  const q = useChildProfileQuery(sid, { skip: !Number.isFinite(sid) })
  const [update] = useUpdateChildProfileMutation()
  const [requestPhoto] = useRequestChildPhotoMutation()
  const [confirmPhoto] = useConfirmChildPhotoMutation()

  return (
    <div className="flex flex-col gap-4">
      <Link to="/parent/children" className="flex items-center gap-1.5 self-start text-xs font-semibold text-brand hover:underline">
        <ArrowLeft className="size-4" aria-hidden />
        {t('parent.childProfile.back')}
      </Link>
      <Panel className="flex flex-col gap-4 p-5">
        {q.error && !q.data ? (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        ) : !q.data ? (
          <div className="h-40 animate-pulse rounded-xl bg-slate-100" aria-busy />
        ) : (
          <>
            <div>
              <h2 className="text-sm font-bold text-heading">{q.data.name}</h2>
              <p className="text-[11px] text-slate-500">{t('parent.childProfile.nameNote')}</p>
            </div>
            <PhotoEditor
              name={q.data.displayName || q.data.name}
              url={q.data.photoUrl}
              hint={t('parent.childProfile.photoHint')}
              onPick={file => uploadPhoto(file, r => requestPhoto({ sid, ...r }).unwrap(), fid => confirmPhoto({ sid, fid }).unwrap())}
            />
            <NameForm
              id="ch-name"
              label={t('parent.childProfile.displayName')}
              hint={t('parent.childProfile.displayNameHint')}
              value={q.data.displayName}
              onSave={n => update({ sid, displayName: n }).unwrap()}
            />
          </>
        )}
      </Panel>
    </div>
  )
}
