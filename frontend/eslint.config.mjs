// 書き間違いを見つける ESLint の設定（D-7 2-6）
import pluginVue from 'eslint-plugin-vue'
import { defineConfigWithVueTs, vueTsConfigs } from '@vue/eslint-config-typescript'
import skipFormatting from '@vue/eslint-config-prettier/skip-formatting'

export default defineConfigWithVueTs(
  { name: 'app/files', files: ['**/*.{ts,vue}'] },
  // webpack.config.js は webpack が決まった書き方（require）で読むので、対象から外す
  { ignores: ['node_modules/**', 'webpack.config.js'] },
  pluginVue.configs['flat/recommended'],
  vueTsConfigs.recommended,
  // Jest の設定と、テストで .vue を読む変換（tests/*.cjs）は、Node の決まった書き方（require）で書く
  { files: ['**/*.cjs'], rules: { '@typescript-eslint/no-require-imports': 'off' } },
  // 書き方（字下げ・空白）は Prettier に任せる
  skipFormatting,
)
