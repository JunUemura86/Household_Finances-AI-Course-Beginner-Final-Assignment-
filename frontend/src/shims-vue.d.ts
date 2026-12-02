// .vue のファイルを TypeScript から読み込めるようにする
declare module '*.vue' {
  import type { DefineComponent } from 'vue'
  const component: DefineComponent<object, object, unknown>
  export default component
}

// CSS のファイルを読み込めるようにする（webpack の css-loader が読む）
declare module '*.css'
