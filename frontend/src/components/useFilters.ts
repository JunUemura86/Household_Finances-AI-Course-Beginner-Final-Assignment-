// 画面をまたいで覚えておく選択（名義の切り替え・表示する月）
import { reactive } from 'vue'
import { monthOf, today } from '@/utils/date'

export const filters = reactive({
  /** null なら夫婦合計 */
  memberId: null as number | null,
  /** 家計簿の画面で表示する月 */
  month: monthOf(today()),
})
