// サーバーの API を呼ぶ共通の部品（D-4 1、D-7 1-3）
// - 住所の頭に /api を付け、JSON でやり取りする（D-4 1-1・1-2）。ファイルは FormData で送る（D-4 4-4）
// - 作る・直す・消すときは、なりすまし防止の合言葉（CSRF トークン）を付ける（D-4 1-4）
// - 401 が返ってきたら、ログイン画面に移る（D-4 1-5）
// - うまくいかなかったときは ApiError を投げる。画面はその中の日本語のメッセージを表示する

/** サーバーから届くエラーの1件（D-4 1-5）。field があれば、その項目の横に出す */
export interface ApiErrorItem {
  field?: string
  message: string
}

/** API がうまくいかなかったときのエラー */
export class ApiError extends Error {
  constructor(
    /** ステータスコード。サーバーにつながらなかったときは 0 */
    readonly status: number,
    readonly errors: ApiErrorItem[],
    /** サーバーから届いた中身（エラー以外の情報を使うとき） */
    readonly body: Record<string, unknown> | null = null,
  ) {
    super(errors.map((e) => e.message).join('\n'))
    this.name = 'ApiError'
  }

  /** 項目ごとのメッセージ（例：{ amount: '金額を入力してください' }） */
  fieldMessages(): Record<string, string> {
    const result: Record<string, string> = {}
    for (const e of this.errors) {
      if (e.field && !(e.field in result)) result[e.field] = e.message
    }
    return result
  }
}

/**
 * catch で受け取ったものを ApiError として返す。
 * ApiError でなければ、プログラムの間違いなので、そのまま投げ直す（画面で握りつぶさない）
 */
export function asApiError(e: unknown): ApiError {
  if (e instanceof ApiError) return e
  throw e
}

// サーバーがメッセージを返さなかったときに出す文（D-4 1-5 の「画面での扱い」）
const defaultMessages: Record<number, string> = {
  0: 'サーバーにつながりません。PC とアプリが起動しているか確かめてください',
  401: 'ログインしてください',
  404: '見つかりません',
  429: 'しばらく待ってからやり直してください',
  500: 'エラーが起きました',
}

function defaultMessage(status: number): string {
  return defaultMessages[status] ?? defaultMessages[500]
}

let csrfToken = ''

/** 合言葉を覚えておく（GET /api/session やログインの返事で受け取る） */
export function setCsrfToken(token: string): void {
  csrfToken = token
}

let unauthorizedHandler: () => void = () => {}

/** 401 が返ってきたときにすることを登録する（router が、ログイン画面に移る処理を登録する） */
export function onUnauthorized(handler: () => void): void {
  unauthorizedHandler = handler
}

type Method = 'GET' | 'POST' | 'PATCH' | 'PUT' | 'DELETE'

interface RequestOptions {
  /** 401 でもログイン画面に移らない（ログインの API 自身で使う） */
  skipUnauthorizedHandler?: boolean
}

export async function apiRequest<T>(
  method: Method,
  path: string,
  body?: unknown,
  options: RequestOptions = {},
): Promise<T> {
  const headers: Record<string, string> = { Accept: 'application/json' }
  // ファイルを送るとき（FormData）は、送り方（multipart）と区切りの印をブラウザに任せる
  const isForm = body instanceof FormData
  if (body !== undefined && !isForm) headers['Content-Type'] = 'application/json'
  if (method !== 'GET') headers['X-CSRF-Token'] = csrfToken

  let response: Response
  try {
    response = await fetch(`/api${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : isForm ? body : JSON.stringify(body),
      // 入館証（Cookie）を一緒に送る
      credentials: 'same-origin',
    })
  } catch {
    throw new ApiError(0, [{ message: defaultMessage(0) }])
  }

  // 204（消した）は中身がない
  if (response.status === 204) return undefined as T

  const data = (await response.json().catch(() => null)) as Record<string, unknown> | null

  if (!response.ok) {
    if (response.status === 401 && !options.skipUnauthorizedHandler) unauthorizedHandler()
    const errors = Array.isArray(data?.errors)
      ? (data.errors as ApiErrorItem[])
      : [{ message: defaultMessage(response.status) }]
    throw new ApiError(response.status, errors, data)
  }

  return data as T
}

export const api = {
  get: <T>(path: string, options?: RequestOptions) =>
    apiRequest<T>('GET', path, undefined, options),
  post: <T>(path: string, body?: unknown, options?: RequestOptions) =>
    apiRequest<T>('POST', path, body, options),
  patch: <T>(path: string, body?: unknown) => apiRequest<T>('PATCH', path, body),
  put: <T>(path: string, body?: unknown) => apiRequest<T>('PUT', path, body),
  delete: <T = void>(path: string, options?: RequestOptions) =>
    apiRequest<T>('DELETE', path, undefined, options),
}
