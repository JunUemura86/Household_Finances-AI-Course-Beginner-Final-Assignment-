// 日本語の変換を確定する Enter では送信しない（D-8 2-5、NF-13）
import { preventImeEnter } from '@/utils/ime'

function enter(init: KeyboardEventInit & { keyCode?: number }): KeyboardEvent {
  const event = new KeyboardEvent('keydown', { key: 'Enter', cancelable: true, ...init })
  if (init.keyCode !== undefined) Object.defineProperty(event, 'keyCode', { value: init.keyCode })
  return event
}

describe('preventImeEnter', () => {
  test('変換中（isComposing）の Enter は、送信を止める', () => {
    const event = enter({ isComposing: true })
    preventImeEnter(event)
    expect(event.defaultPrevented).toBe(true)
  })

  test('Safari などの変換確定（keyCode 229）の Enter も、送信を止める', () => {
    const event = enter({ keyCode: 229 })
    preventImeEnter(event)
    expect(event.defaultPrevented).toBe(true)
  })

  test('ふつうの Enter は止めない（送信できる）', () => {
    const event = enter({ keyCode: 13 })
    preventImeEnter(event)
    expect(event.defaultPrevented).toBe(false)
  })
})
