/* Вход по телефону и SMS-коду (SYS-ACC-030, основной), по логину и паролю со сменой временного (SYS-ACC-010, запасной;
   сотрудник центра — преподаватель — входит через /auth/staff/*, ответ того же формата),
   кто вошёл (GET /me) и переключение центра и роли (POST /auth/membership, BR-035, BR-040). */
import { baseApi } from '@/api/baseApi'
import type { Me, OtpRequested, OtpResult, OtpSessionResponse, OtpVerifyResponse, PasswordSessionResponse, SignedIn } from './types'

const otpSignedIn = (r: OtpSessionResponse): SignedIn => ({
  session: {
    login: r.phone,
    name: r.name,
    role: r.role,
    roleLabel: r.roleLabel ?? '',
    centerId: r.tenantId,
    centerName: r.tenantName,
    studentId: r.studentId,
  },
  token: r.token,
  refreshToken: r.refreshToken ?? null,
})

/** Вход по паролю: признак временного пароля экран читает из ответа до сохранения сессии. */
export type PasswordSignedIn = SignedIn & { mustChange: boolean }

const passwordSignedIn = (r: PasswordSessionResponse): PasswordSignedIn => ({
  session: { login: r.login, name: r.name, role: r.role, roleLabel: r.roleLabel, centerId: r.centerId ?? 0, centerName: r.centerName ?? '' },
  token: r.token ?? null,
  refreshToken: r.refreshToken ?? null,
  mustChange: r.mustChange,
})

export const authApi = baseApi.injectEndpoints({
  endpoints: build => ({
    /** UNAUTHORIZED — одно сообщение для логина и пароля; LOCKED — 5 неудачных попыток; FORBIDDEN — доступ закрыт. */
    login: build.mutation<PasswordSignedIn, { login: string; password: string }>({
      query: body => ({ url: '/auth/login', method: 'POST', body }),
      transformResponse: passwordSignedIn,
    }),
    changePassword: build.mutation<PasswordSignedIn, { login: string; password: string; newPassword: string }>({
      query: body => ({ url: '/auth/password', method: 'POST', body }),
      transformResponse: passwordSignedIn,
    }),
    /** Вход сотрудника центра по логину, выданному центром (преподаватель). Ошибки — как у login. */
    staffLogin: build.mutation<PasswordSignedIn, { login: string; password: string }>({
      query: body => ({ url: '/auth/staff/login', method: 'POST', body }),
      transformResponse: passwordSignedIn,
    }),
    staffChangePassword: build.mutation<PasswordSignedIn, { login: string; password: string; newPassword: string }>({
      query: body => ({ url: '/auth/staff/password', method: 'POST', body }),
      transformResponse: passwordSignedIn,
    }),
    /** Код на телефон. LOCKED — код уже отправлен (раз в минуту) или номер заблокирован после 5 неверных вводов. */
    requestOtp: build.mutation<OtpRequested, string>({
      query: phone => ({ url: '/auth/otp/request', method: 'POST', body: { phone } }),
    }),
    /** Неверный, просроченный и чужой код — один ответ UNAUTHORIZED «Неверный код». */
    verifyOtp: build.mutation<OtpResult, { phone: string; code: string }>({
      query: body => ({ url: '/auth/otp/verify', method: 'POST', body }),
      transformResponse: (r: OtpVerifyResponse): OtpResult =>
        r.session ? { kind: 'signedIn', signedIn: otpSignedIn(r.session) } : { kind: 'choose', selectToken: r.selectToken ?? '', memberships: r.memberships ?? [] },
    }),
    /** Выбор центра и роли: при входе — с токеном выбора из verifyOtp, в профиле — с текущим токеном сессии. */
    selectMembership: build.mutation<SignedIn, { selectToken?: string; tenantId: number; role: string }>({
      query: ({ selectToken, tenantId, role }) => ({
        url: '/auth/membership',
        method: 'POST',
        headers: selectToken ? { Authorization: `Bearer ${selectToken}` } : undefined,
        body: { tenantId, role },
      }),
      transformResponse: otpSignedIn,
    }),
    me: build.query<Me, void>({
      query: () => '/me',
      providesTags: ['Me'],
    }),
  }),
})

export const {
  useLoginMutation,
  useChangePasswordMutation,
  useStaffLoginMutation,
  useStaffChangePasswordMutation,
  useRequestOtpMutation,
  useVerifyOtpMutation,
  useSelectMembershipMutation,
  useMeQuery,
} = authApi
