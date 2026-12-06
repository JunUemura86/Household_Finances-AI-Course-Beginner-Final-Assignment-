// 用語の説明ボタン（ⓘ）と「Claude に聞く」（D-8 2-5、F-36）
import { mount } from '@vue/test-utils'
import HelpButton from '@/components/HelpButton.vue'
import { glossary } from '@/glossary/terms'

// 説明の枠は <body> の直下に出る（Teleport）ので、document から探す
const panel = () => document.body.querySelector('.help-panel')

describe('HelpButton', () => {
  let wrapper: ReturnType<typeof mount>

  beforeEach(() => {
    wrapper = mount(HelpButton, { props: { term: 'principal' }, attachTo: document.body })
  })

  afterEach(() => {
    wrapper.unmount()
    jest.restoreAllMocks()
  })

  test('ⓘ を押すと説明が開き、用語の名前と説明が出る', async () => {
    expect(panel()).toBeNull()

    await wrapper.get('button.help-button').trigger('click')

    expect(panel()?.textContent).toContain(glossary.principal.title)
    expect(panel()?.textContent).toContain(glossary.principal.body[0])
  })

  test('✕ で閉じる', async () => {
    await wrapper.get('button.help-button').trigger('click')
    ;(panel()?.querySelector('.close-button') as HTMLButtonElement).click()
    await wrapper.vm.$nextTick()

    expect(panel()).toBeNull()
  })

  test('枠の外を押すと閉じる。枠の中を押しても閉じない', async () => {
    await wrapper.get('button.help-button').trigger('click')

    panel()?.dispatchEvent(new Event('pointerdown', { bubbles: true }))
    await wrapper.vm.$nextTick()
    expect(panel()).not.toBeNull()

    document.body.dispatchEvent(new Event('pointerdown', { bubbles: true }))
    await wrapper.vm.$nextTick()
    expect(panel()).toBeNull()
  })

  test('「Claude に聞く」で、質問文がコピーされ、質問文の入ったリンクが新しいタブで開く', async () => {
    const execCommand = jest.fn().mockReturnValue(true)
    Object.defineProperty(document, 'execCommand', { value: execCommand, configurable: true })
    const open = jest.spyOn(window, 'open').mockImplementation(() => null)

    await wrapper.get('button.help-button').trigger('click')
    ;(panel()?.querySelector('.claude-button') as HTMLButtonElement).click()

    const question = `「${glossary.principal.title}」とは何ですか。超初心者にも分かりやすく、例を使って教えてください。`
    expect(execCommand).toHaveBeenCalledWith('copy')
    expect(open).toHaveBeenCalledWith(
      `https://claude.ai/new?q=${encodeURIComponent(question)}`,
      '_blank',
      'noopener',
    )
  })
})
