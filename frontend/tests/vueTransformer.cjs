// .vue ファイルを Jest で読むための変換（D-8 2-5）
// Vue 本体に入っている変換の部品（vue/compiler-sfc）で、<script setup> と画面を描く部分を1つにまとめ、
// TypeScript で Jest が読める形（CommonJS）に変える。見た目（<style>）はテストでは使わないので読まない。
// （@vue/vue3-jest は TypeScript 6 だと画面を描く部分の読み込みが消えて動かなかったため、使わない）
const { parse, compileScript } = require('vue/compiler-sfc')
const ts = require('typescript')

module.exports = {
  process(source, filename) {
    const { descriptor } = parse(source, { filename })
    const script = compileScript(descriptor, { id: filename, inlineTemplate: true })
    const output = ts.transpileModule(script.content, {
      fileName: `${filename}.ts`,
      compilerOptions: {
        module: ts.ModuleKind.CommonJS,
        target: ts.ScriptTarget.ES2022,
        esModuleInterop: true,
      },
    })
    return { code: output.outputText }
  },
}
