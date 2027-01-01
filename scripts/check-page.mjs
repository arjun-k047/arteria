// Grades every recording with the grader inside build/arteria.html, and fails unless it agrees byte for byte
// with results/tax and with the summaries that scripts/check-recordings.sh left in build.
import { readFileSync } from 'node:fs'

const text = path => readFileSync(path, 'utf8')
const html = text('build/arteria.html')
const data = JSON.parse(html.match(/<script type="application\/json" id="data">(.*?)<\/script>/s)[1])
const wasm = new WebAssembly.Module(Buffer.from(data.wasm, 'base64'))

let failed = false
function expect(what, ok) {
  if (ok) return
  failed = true
  console.error(`FAIL: ${what}`)
}

expect('the grader asks for nothing from outside', WebAssembly.Module.imports(wasm).length === 0)
expect('the page holds the current suite', data.suite === text('suites/tax.toml'))
expect('the page holds recordings', data.recordings.length > 0)

for (const { name, answers, judgements } of data.recordings) {
  const e = new WebAssembly.Instance(wasm, {}).exports
  e.__wasm_call_ctors?.()
  const inputs = [data.suite, answers, judgements].flatMap(input => {
    const bytes = new TextEncoder().encode(input)
    const at = e.blood_alloc(Math.max(bytes.length, 1), 16) >>> 0
    new Uint8Array(e.memory.buffer, at, bytes.length).set(bytes)
    return [at, bytes.length]
  })
  const size = e.grade(...inputs, 0, 0) >>> 0
  const at = e.blood_alloc(size, 16) >>> 0
  e.grade(...inputs, at, size)
  const reply = JSON.parse(new TextDecoder().decode(new Uint8Array(e.memory.buffer, at, size)))
  expect(`${name}: no error, got ${reply.error}`, reply.error === null)
  expect(`${name}: same verdicts as results/tax`, `${JSON.stringify(reply.results)}\n` === text(`results/tax/${name}.json`))
  expect(`${name}: same summary as arteria-regrade`, reply.summary === text(`build/check-recordings/${name}.txt`))
}
if (failed) process.exit(1)
console.log(`ok: the page grades ${data.recordings.length} recordings the same as arteria-regrade`)
