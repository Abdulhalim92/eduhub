/* «Настройки платформы»: ключ-значение с допустимыми ключами (Q-040). Проверка значения и запись в журнал — на сервере. */
import { baseApi } from '@/api/baseApi'

export interface PlatformSetting {
  key: string
  label: string
  value: string
  default: string
}

export const settingsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getSettings: build.query<PlatformSetting[], void>({
      query: () => '/settings',
      transformResponse: (r: { items: PlatformSetting[] | null }) => r.items ?? [],
      providesTags: ['Settings'],
    }),
    setSetting: build.mutation<PlatformSetting, { key: string; value: string }>({
      query: ({ key, value }) => ({ url: `/settings/${encodeURIComponent(key)}`, method: 'PUT', body: { value } }),
      invalidatesTags: ['Settings', 'Audit'],
    }),
  }),
})

export const { useGetSettingsQuery, useSetSettingMutation } = settingsApi
