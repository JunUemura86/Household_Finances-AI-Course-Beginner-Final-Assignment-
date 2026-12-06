// 画面の部品のテスト（Jest・Vue Test Utils：D-8 2-5）の設定
// .ts は ts-jest（tsconfig.jest.json で Jest が読める形に変換）、.vue は tests/vueTransformer.cjs で読む
module.exports = {
  testEnvironment: 'jsdom', // ブラウザの代わり
  testEnvironmentOptions: { customExportConditions: ['node', 'node-addons'] },
  testMatch: ['<rootDir>/tests/**/*.spec.ts'],
  moduleFileExtensions: ['ts', 'js', 'vue', 'json'],
  transform: {
    '^.+\\.ts$': ['ts-jest', { tsconfig: '<rootDir>/tsconfig.jest.json' }],
    // .vue は Vue 本体の変換の部品と TypeScript で読む（tests/vueTransformer.cjs）
    '^.+\\.vue$': '<rootDir>/tests/vueTransformer.cjs',
  },
  moduleNameMapper: {
    '^@/(.*)$': '<rootDir>/src/$1',
    '\\.css$': '<rootDir>/tests/styleStub.js', // 見た目のファイルはテストでは読まない
  },
}
