// ログイン（API-14〜16、D-4 3-1）
import { reactive } from 'vue'
import { api, ApiError, setCsrfToken } from './client'

interface SessionResponse {
  logged_in: boolean
  csrf_token: string
}

/** ログインしているか。checked は、サーバーに一度確かめたか */
export const sessionState = reactive({ checked: false, loggedIn: false })

function apply(response: SessionResponse): void {
  setCsrfToken(response.csrf_token)
  sessionState.loggedIn = response.logged_in
  sessionState.checked = true
}

/** API-14：ログインしているかをサーバーに確かめる。合言葉もここで受け取る */
export async function fetchSession(): Promise<boolean> {
  apply(await api.get<SessionResponse>('/session'))
  return sessionState.loggedIn
}

/** API-15：パスワードを確かめてログインする。間違い（422）・ロック中（429）は ApiError を投げる */
export async function login(password: string): Promise<void> {
  const send = () =>
    api.post<SessionResponse>('/session', { password }, { skipUnauthorizedHandler: true })
  try {
    apply(await send())
  } catch (e) {
    // 401 は合言葉が古いとき（画面を開いたまま入館証の期限が切れたなど）。合言葉を取り直して1回だけやり直す
    if (!(e instanceof ApiError) || e.status !== 401) throw e
    await fetchSession()
    apply(await send())
  }
}

/** API-16：ログアウトする */
export async function logout(): Promise<void> {
  try {
    await api.delete('/session', { skipUnauthorizedHandler: true })
  } finally {
    // サーバーに届かなくても、画面の上ではログアウトした状態にする
    sessionState.loggedIn = false
    sessionState.checked = false
  }
}

/** 401 が返ってきたときに呼ぶ。ログインしていない状態にする */
export function markLoggedOut(): void {
  sessionState.loggedIn = false
}
