/* «Профиль центра»: карточка, показатели, тариф и лимиты, баланс на платформе. Курсы — useGetCenterCoursesQuery (features/cabinet). */
import { baseApi } from '@/api/baseApi'
import type { Profile, ProfileResponse, ProfileUsage } from './types'

/** Метки лимитов. Сервер без меток по лимитам отдаёт только флаг центра nearLimit (BR-021) — тогда «у лимита» самый загруженный лимит (worst). */
const usageOf = ({ center: c, usage }: ProfileResponse): ProfileUsage[] =>
  usage ?? c.usage.map(u => ({ ...u, near: c.nearLimit && u.key === c.worst.key, full: u.used >= u.limit }))

export const profileApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getProfile: build.query<Profile, number>({
      query: centerId => `/centers/${centerId}/profile`,
      transformResponse: (r: ProfileResponse): Profile => ({ center: r.center, profile: r.profile, usage: usageOf(r), ledger: r.ledger ?? null }),
      // пополнение баланса и смена тарифа на платформе меняют профиль (CTR-PRF-010, критерий 4)
      providesTags: (_r, _e, id) => ['Cabinet', { type: 'Center', id }, { type: 'Finance', id }],
    }),
  }),
})

export const { useGetProfileQuery } = profileApi
