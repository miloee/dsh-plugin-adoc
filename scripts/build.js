#!/usr/bin/env node
/**
 * Build client.js from client.template.js + the vendored Asciidoctor.js engine.
 *
 * The engine is embedded as base64 so the client bundle stays a single
 * self-contained file: no runtime fetch, no extra asset route, no CSP issue.
 */
import { readFileSync, writeFileSync, statSync, existsSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = dirname(dirname(fileURLToPath(import.meta.url)))
const enginePath = join(root, 'vendor', 'asciidoctor.script.js')
const templatePath = join(root, 'client.template.js')
const outPath = join(root, 'client.js')

if (!existsSync(enginePath)) {
  console.error('missing ' + enginePath)
  console.error('run: node scripts/fetch-engine.js  (or copy the built engine there)')
  process.exit(1)
}

const engine = readFileSync(enginePath, 'utf8')
const template = readFileSync(templatePath, 'utf8')
if (!template.includes('__ENGINE_B64__')) {
  console.error('client.template.js is missing the __ENGINE_B64__ placeholder')
  process.exit(1)
}

const b64 = Buffer.from(engine, 'utf8').toString('base64')
writeFileSync(outPath, template.replace('__ENGINE_B64__', b64))
console.log('client.js written:', statSync(outPath).size, 'bytes')
console.log('template      :', statSync(templatePath).size, 'bytes')
console.log('engine        :', engine.length, 'chars ->', b64.length, 'base64 chars')
