// ログインのあとに戻る先として使ってよい住所か（D-3 1）
// このアプリの中の住所（/ で始まる）だけを許し、ほかのサイト（//example.com など）へは移らない
export function safeRedirect(value: unknown): string {
  return typeof value === 'string' && value.startsWith('/') && !value.startsWith('//') ? value : '/'
}
