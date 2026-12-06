// Naive UI の色・文字の設定（D-1、D-3 4）。base.css の色と同じ値にそろえる
import type { GlobalThemeOverrides } from 'naive-ui'

export const themeOverrides: GlobalThemeOverrides = {
  common: {
    primaryColor: '#2f5d8a', // 落ち着いた青（base.css の --color-primary）
    primaryColorHover: '#244a6e',
    primaryColorPressed: '#244a6e',
    primaryColorSuppl: '#244a6e',
    successColor: '#1e8e3e', // 収入は緑
    warningColor: '#d9822b', // 予算の 80% を超えたら黄色
    errorColor: '#c62828', // 予算オーバー・マイナスは赤
    textColorBase: '#1f2933',
    borderRadius: '8px',
    fontFamily:
      "-apple-system, BlinkMacSystemFont, 'Hiragino Sans', 'Hiragino Kaku Gothic ProN', 'Noto Sans JP', 'Yu Gothic UI', sans-serif",
    fontSize: '16px', // 本文は 16px 以上（NF-02）
  },
  // 大きいサイズ（size="large"）のボタンは、指で押しやすい高さ 44px にする（NF-02）
  Button: { heightLarge: '44px', fontSizeLarge: '16px' },
  Radio: { buttonHeightLarge: '44px', fontSizeLarge: '15px' },
}
