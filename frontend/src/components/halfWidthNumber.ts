// 数字の入力欄に付ける仕組み（v-half-width-number）
// 入力欄から離れたときに、全角の数字を半角に書き換える
// 入力中に書き換えると日本語入力の変換を邪魔するので、離れたときにする
import type { Directive } from 'vue'
import { toHalfWidthNumber } from '@/utils/number'

export const vHalfWidthNumber: Directive<HTMLInputElement> = {
  mounted(el) {
    el.addEventListener('blur', () => {
      const converted = toHalfWidthNumber(el.value)
      if (converted !== el.value) {
        el.value = converted
        // v-model にも書き換えた値を伝える
        el.dispatchEvent(new Event('input'))
      }
    })
  },
}
