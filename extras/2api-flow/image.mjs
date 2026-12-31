#!/usr/bin/env node
// The CLI uses the same handlers as the MCP, including feature gates and routing.
import {toolHandlers} from './adapter.mjs'
import {readFileSync} from 'node:fs'
try {
  const args=JSON.parse(readFileSync(0,'utf8'))
  const result=await toolHandlers.callTool('gemini_generate_image',args)
  console.log(result.content.filter(c=>c.type==='text').map(c=>c.text).join('\n'))
  if(result.isError)process.exitCode=1
} catch(e) { console.error(e.message);process.exitCode=1 }
finally {toolHandlers.dispose()}
