// 文字をコピーする（「Claude に聞く」で使う：F-36）
// 家の Wi-Fi の中では HTTP で開くため、新しいコピーの仕組み（HTTPS のときだけ使える）が
// 使えないことがある。そのときは古い仕組みでコピーする
export function copyText(text: string): void {
  if (navigator.clipboard && window.isSecureContext) {
    navigator.clipboard.writeText(text).catch(() => copyWithTextarea(text))
    return
  }
  copyWithTextarea(text)
}

function copyWithTextarea(text: string): void {
  const textarea = document.createElement('textarea')
  textarea.value = text
  textarea.setAttribute('readonly', '')
  textarea.style.position = 'fixed'
  textarea.style.opacity = '0'
  document.body.appendChild(textarea)
  textarea.select()
  try {
    document.execCommand('copy')
  } finally {
    document.body.removeChild(textarea)
  }
}
