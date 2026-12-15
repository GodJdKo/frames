// A text element on a board can hold a little Markdown, so text pasted with its look keeps it:
// headings, bold, italic, struck-through and code words, links, lists and quotes.
// Away from editing the marks are not shown, only the look they give. Same rules as the Mac (BoardText.swift).

const marks = /\*\*\S|__\S|~~\S|`[^`\n]+`|\[[^\]\n]+\]\(https?:\/\/|^#{1,3} |^\s*[-*+] |^\s*\d+[.)] |^> |(^|[^\w*])\*[^\s*]/m

/** Whether the text uses any of the marks this understands. */
export const hasMarks = (text: string) => marks.test(text)

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')

const inline = /\*\*(?=\S)(.+?)(?<=\S)\*\*|__(?=\S)(.+?)(?<=\S)__|~~(?=\S)(.+?)(?<=\S)~~|`([^`\n]+)`|\[([^\]\n]+)\]\((https?:\/\/[^)\s]+)\)|(?<![*\w])\*(?=[^\s*])([^*\n]+?)(?<=\S)\*(?![*\w])|(?<![_\w])_(?=[^\s_])([^_\n]+?)(?<=\S)_(?![_\w])/g

function parse(text: string): string {
  let out = '', cursor = 0
  for (const m of text.matchAll(inline)) {
    out += esc(text.slice(cursor, m.index))
    if (m[1] ?? m[2]) out += `<b>${parse(m[1] ?? m[2])}</b>`
    else if (m[3]) out += `<s>${parse(m[3])}</s>`
    else if (m[4]) out += `<code>${esc(m[4])}</code>`
    else if (m[5]) out += `<u>${parse(m[5])}</u>`
    else if (m[7] ?? m[8]) out += `<i>${parse(m[7] ?? m[8])}</i>`
    cursor = m.index! + m[0].length
  }
  return out + esc(text.slice(cursor))
}

/** The text as HTML, lines kept apart by "\n" (shown with white-space: pre-wrap). */
export function boardTextHTML(text: string): string {
  return text.split('\n').map(line => {
    const heading = /^(#{1,3}) /.exec(line)
    if (heading) return `<span class="bt-h${heading[1].length}">${parse(line.slice(heading[0].length))}</span>`
    const quote = /^> ?/.exec(line)
    if (quote) return `<i>${parse(line.slice(quote[0].length))}</i>`
    const item = /^(\s*)[-*+] (\[[ xX]\] )?/.exec(line)
    if (item) return esc(item[1]) + (item[2] ? (item[2][1] === ' ' ? '☐ ' : '☑ ') : '• ') + parse(line.slice(item[0].length))
    return parse(line)
  }).join('\n')
}
