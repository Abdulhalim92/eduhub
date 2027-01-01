/* Чат (LRN-CHT-010, BR-049): контакты с общим центром, диалоги, сообщения только текстом. Телефонов нет. */

export type ChatRole = 'student' | 'parent' | 'teacher' | 'admin' | 'owner' | 'cashier'
export type ContactRole = { role: string; centerId: number; centerName: string }
export type Contact = { accountId: number; name: string; avatarUrl: string | null; roles: ContactRole[] | null }
export type Peer = { accountId: number; name: string; avatarUrl: string | null }
export type ChatMessage = { id: number; dialogId: number; text: string; mine: boolean; createdAt: string }
export type Dialog = { id: number; peer: Peer; lastMessage: ChatMessage | null; unread: number }
/** Сообщения по возрастанию id; hasMore — есть ещё в направлении выборки. */
export type MessagesPage = { items: ChatMessage[] | null; hasMore: boolean }
export type MessagesArgs = { did: number; before?: number; after?: number }
