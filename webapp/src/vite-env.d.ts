/// <reference types="vite/client" />
/// <reference types="vite-plugin-pwa/client" />

interface ImportMetaEnv {
  /** Адрес api; по умолчанию /api (прокси Vite в разработке). */
  readonly VITE_API_URL?: string
  /** Адрес кабинетов платформы и центра (frontend/) — для владельца и администратора центра, вошедших в приложение. */
  readonly VITE_CABINET_URL?: string
}
