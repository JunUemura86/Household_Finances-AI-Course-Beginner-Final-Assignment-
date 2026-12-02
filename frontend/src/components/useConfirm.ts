// アプリの中の確認画面を出すための仕組み（D-3 3、NF-14）
// ブラウザの confirm() は使わない
import { reactive } from 'vue'

interface ConfirmState {
  open: boolean
  message: string
  okLabel: string
  danger: boolean
  resolve: ((ok: boolean) => void) | null
}

export const confirmState = reactive<ConfirmState>({
  open: false,
  message: '',
  okLabel: 'OK',
  danger: false,
  resolve: null,
})

/** 確認画面を出し、押されたボタンを true（OK）/ false（やめる）で返す */
export function confirmDialog(
  message: string,
  options: { okLabel?: string; danger?: boolean } = {},
): Promise<boolean> {
  return new Promise((resolve) => {
    confirmState.open = true
    confirmState.message = message
    confirmState.okLabel = options.okLabel ?? 'OK'
    confirmState.danger = options.danger ?? false
    confirmState.resolve = resolve
  })
}

export function answerConfirm(ok: boolean): void {
  confirmState.resolve?.(ok)
  confirmState.open = false
  confirmState.resolve = null
}
