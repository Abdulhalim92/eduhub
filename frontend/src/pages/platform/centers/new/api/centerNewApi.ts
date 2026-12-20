/* «Подключить центр» (PLT-CTR-020): центр на бесплатном тарифе «Старт» и администратор с временным паролем — одной операцией.
   Проверки (название уникально, обязательные поля, логин) — на сервере. */
import { baseApi, centerListTags } from '@/api/baseApi'
import type { CenterDto } from '@/features/centers/api/types'

export interface ConnectCenterInput {
  name: string
  city: string
  owner: string
  phone: string
  /** Логин администратора: 4–32 символа, латиница, цифры, точка, дефис, подчёркивание. */
  adminLogin: string
}

/** Центр и данные для входа администратора: пароль временный, показывается один раз (BR-025). */
export interface ConnectCenterResult {
  center: CenterDto
  login: string
  password: string
}

export const centerNewApi = baseApi.injectEndpoints({
  endpoints: build => ({
    connectCenter: build.mutation<ConnectCenterResult, ConnectCenterInput>({
      query: body => ({ url: '/centers', method: 'POST', body }),
      invalidatesTags: [...centerListTags, 'CabinetCenters'],
    }),
    /** Свободно ли название (GET /centers/name-available) — подсказка под полем; окончательно проверяет POST /centers. */
    checkCenterName: build.query<boolean, string>({
      query: name => ({ url: '/centers/name-available', params: { name } }),
      transformResponse: (r: { available: boolean }) => r.available,
      keepUnusedDataFor: 5,
    }),
  }),
})

export const { useConnectCenterMutation, useCheckCenterNameQuery } = centerNewApi
