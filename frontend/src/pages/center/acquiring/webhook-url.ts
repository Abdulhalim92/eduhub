/* Адрес webhook для шлюза эквайринга: адрес api + /acquiring/webhooks/<token>. */
export const webhookUrl = (token: string) => new URL(`${(import.meta.env.VITE_API_URL ?? '/api').replace(/\/$/, '')}/acquiring/webhooks/${token}`, window.location.origin).toString()
