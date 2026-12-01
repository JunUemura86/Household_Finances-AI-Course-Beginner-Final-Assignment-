// 日本語入力で、変換を確定する Enter では送信しない（NF-13）
// フォームの keydown.enter に付けて使う
export function preventImeEnter(event: KeyboardEvent): void {
  if (event.isComposing || event.keyCode === 229) {
    event.preventDefault()
  }
}
