// Format only what changed versus git HEAD, in the style the surrounding code already uses.
//
// For JS files with no prettier config (scpbackend tests/, django/): stdin is the buffer text,
// argv[2] the file path, argv[3] prettier's index.mjs. stdout is the formatted text; a non-zero
// exit makes conform apply nothing.
//
// Style (indent width, quotes, semicolons) comes from the file's HEAD version, or for a file
// not in HEAD from its tracked siblings in the same directory. Lines unchanged since HEAD keep
// their committed formatting; a file with no HEAD version is formatted whole.
import { execFileSync } from 'node:child_process'
import { appendFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'

const [file, prettierPath] = process.argv.slice(2)
const text = readFileSync(0, 'utf8')
const prettier = await import(prettierPath)
const dir = path.dirname(path.resolve(file))
// nvim hands formatters LF text without a BOM; compare against HEAD the same way
const normalize = (s) => s.replace(/^\uFEFF/, '').replace(/\r\n/g, '\n')
const JS = /\.(jsx?|mjs|cjs|tsx?)$/

const git = (...args) => execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], maxBuffer: 1 << 28 })
const tryGit = (...args) => { try { return git(...args) } catch { return null } }

const root = tryGit('rev-parse', '--show-toplevel')?.trim()
if (!root) { process.stdout.write(text); process.exit(0) }
const headRaw = tryGit('show', `HEAD:${path.relative(root, path.resolve(file))}`)
const head = headRaw === null ? null : normalize(headRaw)

function siblings() {
  for (let d = dir; d.startsWith(root); d = path.dirname(d)) {
    const files = (tryGit('ls-files', '--full-name', '--', d) ?? '').split('\n')
      .filter((f) => JS.test(f) && !f.includes('.min.') && path.dirname(path.join(root, f)) === d)
      .slice(0, 30)
    if (files.length) return files.map((f) => normalize(readFileSync(path.join(root, f), 'utf8')))
    if (d === root) break
  }
  return []
}

function detectStyle(sources) {
  let two = 0, four = 0, tabs = 0, single = 0, double = 0, semis = 0, lines = 0
  for (const src of sources) {
    for (const line of src.split('\n')) {
      if (!line.trim() || /^\s*\*/.test(line)) continue
      lines++
      const lead = /^( *|\t*)/.exec(line)[1]
      if (lead.startsWith('\t')) tabs++
      else if (lead.length === 2) two++
      else if (lead.length === 4) four++
      if (/;\s*$/.test(line)) semis++
    }
    single += (src.match(/(?<![\w\\])'[^'\n]*'/g) ?? []).length
    double += (src.match(/(?<![\w\\])"[^"\n]*"/g) ?? []).length
  }
  if (!lines) return null
  return {
    useTabs: tabs > two + four,
    tabWidth: four > two ? 4 : 2,
    singleQuote: single >= double,
    semi: semis >= lines * 0.1,
    printWidth: 120,
    trailingComma: 'es5',
  }
}

// 0-based [startLine, endLine) ranges of `text` that differ from `base`, from git's own diff.
function changedRanges(base, current) {
  const tmp = mkdtempSync(path.join(tmpdir(), 'jsfmt-'))
  try {
    writeFileSync(path.join(tmp, 'a'), base)
    writeFileSync(path.join(tmp, 'b'), current)
    let out = ''
    try { execFileSync('git', ['diff', '--no-index', '-U0', 'a', 'b'], { cwd: tmp, encoding: 'utf8' }) } catch (e) { out = e.stdout }
    const count = current.split('\n').length
    return [...out.matchAll(/^@@ -\S+ \+(\d+)(?:,(\d+))? @@/gm)].map(([, s, n]) => {
      const start = Number(s), len = n === undefined ? 1 : Number(n)
      // pure deletion: reformat the neighbouring lines
      return len === 0 ? [Math.max(0, start - 1), Math.min(count, start + 1)] : [start - 1, start - 1 + len]
    })
  } finally {
    rmSync(tmp, { recursive: true, force: true })
  }
}

const style = detectStyle(head === null ? siblings() : [head])
if (process.env.JSFMT_DEBUG) appendFileSync(process.env.JSFMT_DEBUG, JSON.stringify({file, cwd: process.cwd(), root, headNull: head === null, headLen: head?.length, ranges: head === null ? null : changedRanges(head, text), style}) + '\n')
if (!style) { process.stdout.write(text); process.exit(0) }
const options = { filepath: file, ...style }

// prettier's range formatting keeps the range's first-line indentation, so shift the changed
// lines to where the line above puts them: same depth, one deeper after an opener, one
// shallower when the range starts with a closer.
function reindent(lines, startLine, endLine) {
  const unit = style.useTabs ? '\t' : ' '.repeat(style.tabWidth)
  const leading = (s) => /^\s*/.exec(s)[0]
  let above = startLine - 1
  while (above >= 0 && !lines[above].trim()) above--
  const first = lines.slice(startLine, endLine).find((l) => l.trim())
  if (above < 0 || first === undefined) return lines
  let want = leading(lines[above])
  if (/(\{|\(|\[|=>)\s*$/.test(lines[above])) want += unit
  if (/^\s*[}\])]/.test(first)) want = want.slice(unit.length)
  const have = leading(first)
  if (have === want) return lines
  return lines.map((l, i) => {
    if (i < startLine || i >= endLine || !l.trim()) return l
    return want + (l.startsWith(have) ? l.slice(have.length) : l.trimStart())
  })
}

if (head === null) {
  process.stdout.write(await prettier.format(text, options))
} else {
  let out = text
  for (const [startLine, endLine] of changedRanges(head, text).reverse()) {
    const lines = reindent(out.split('\n'), startLine, endLine)
    const rangeStart = lines.slice(0, startLine).join('\n').length + (startLine ? 1 : 0)
    const rangeEnd = lines.slice(0, endLine).join('\n').length
    out = await prettier.format(lines.join('\n'), { ...options, rangeStart, rangeEnd })
  }
  process.stdout.write(out)
}
