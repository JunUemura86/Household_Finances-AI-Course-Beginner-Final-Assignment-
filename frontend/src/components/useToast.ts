// 完了のお知らせ（「保存しました」など）を数秒だけ出す仕組み（D-3 3）
import { reactive } from 'vue'

export const toastState = reactive({ message: '', visible: false })

let timer: number | undefined

export function showToast(message: string): void {
  toastState.message = message
  toastState.visible = true
  window.clearTimeout(timer)
  timer = window.setTimeout(() => {
    toastState.visible = false
  }, 3000)
}
