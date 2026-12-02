// 金額などの数字の入力を読み取る小さな関数

/**
 * 全角の数字・カンマ・マイナス・小数点を半角にし、空白を取り除く
 * 例：「５，０００」→「5,000」、「－１９８０」→「-1980」、「０．４７５」→「0.475」
 */
export function toHalfWidthNumber(text: string): string {
  return text
    .replace(/[０-９]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0xfee0))
    .replace(/[，、]/g, ',')
    .replace(/[－ー−‐―]/g, '-')
    .replace(/[．。]/g, '.')
    .replace(/[\s　]/g, '')
}

/** 入力された文字を整数にする。数でなければ null（全角でも読める） */
export function parseInteger(text: string): number | null {
  const cleaned = toHalfWidthNumber(text).replaceAll(',', '')
  return /^-?\d+$/.test(cleaned) ? Number(cleaned) : null
}
