import { execFile } from 'node:child_process'
import { existsSync, readFileSync, realpathSync, constants } from 'node:fs'
import { open, readFile, mkdir, writeFile } from 'node:fs/promises'
import { homedir, tmpdir } from 'node:os'
import { dirname, join, basename } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const home = homedir()
export const upstream = dirname(realpathSync(join(home,'.local/bin/mcp-gemini-app')))
export const upstreamImport = name => import(pathToFileURL(join(upstream,name)).href)
const {preflightGeneratedImageOutputPath,saveGeneratedImageFile} = await upstreamImport('tools.js')
const {decodeImageBytes} = await upstreamImport('../../src/image-input.mjs')
const configPath = join(here, 'flow.config.json')
export function hasFlowConfig() {
  return existsSync(configPath)
}
function readFlowConfig() {
  if (!existsSync(configPath)) {
    throw fail('FLOW_CONFIG', `未配置 Google Flow：请参考 ${join(here, 'flow.config.example.json')} 创建 ${configPath}`)
  }
  const parsed = JSON.parse(readFileSync(configPath, 'utf8'))
  if (!parsed?.account || !parsed?.profile) {
    throw fail('FLOW_CONFIG', `${configPath} 缺少 account 或 profile 字段`)
  }
  return parsed
}
const storage = join(home,'.local/state/2api-flow')
const projectFile = join(storage, 'project.json')
const fail = (code,msg,committed=false)=>Object.assign(new Error(msg),{code,generationCommitted:committed})
const formats = {jpg:'image/jpeg',jpeg:'image/jpeg',png:'image/png',gif:'image/gif',webp:'image/webp'}
const validProject = id => typeof id === 'string' && /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id)

async function imageFile(path) {
  const file = await open(path,constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK)
  try {
    const s = await file.stat()
    if (!s.isFile() || s.size > 20 * 1024 * 1024) throw fail('BAD_IMAGE','只支持不超过 20 MiB 的普通图片文件')
    const bytes = await file.readFile()
    const mime = formats[path.split('.').pop().toLowerCase()]
    if (!mime) throw fail('BAD_IMAGE','只支持 JPEG/PNG/GIF/WebP 文件')
    return decodeImageBytes(bytes,mime)
  } finally { await file.close() }
}

async function projectID(config) {
  try {
    const saved = JSON.parse(await readFile(projectFile,'utf8'))
    if (!validProject(saved.id) || saved.account !== config.account) throw fail('FLOW_PROJECT','Flow 项目和账号配置不符')
    return saved.id
  } catch(e) { if(e.code !== 'ENOENT') throw e }
}
async function chrome(job,signal) {
  const messages = []
  let error, reply
  await new Promise(resolve=>{
    const proc = execFile(join(here,'.build/flow-chrome'),[],{signal, timeout:197000, maxBuffer:128*1024},(err,stdout,stderr)=>{
      error=err
      reply = stdout
      resolve()
    })
    proc.stdin.on('error',()=>{})
    proc.stdin.end(JSON.stringify(job))
    proc.stderr.on('data',s=>process.stderr.write('[Flow] '+s))
  })
  for (const line of (reply||'').trim().split('\n').filter(Boolean)) {
    try { messages.push(JSON.parse(line)) } catch { error = fail('INVALID_REPLY','Flow 响应中断，先检查项目中的结果') }
  }
  const created=messages.find(m=>m.created)
  if (created && validProject(created.created)) await writeFile(projectFile, JSON.stringify({account:job.account,id:created.created})+'\n',{flag:'wx',mode:0o600})
  const last=messages.at(-1), savedLink = messages.findLast(m=>m.editor)?.editor || ''
  const committed = messages.some(m=>m.committed==='yes')
  if (error || last?.error || !last?.status) {
    const detail=last?.error || (error?.killed?'等待超时':error?.message) || '没有收到 Flow 的结果'
    throw fail('FLOW_FAILED', (last?.stage || 'Flow')+' · '+detail+(committed?'。本次可能已生成，勿自动重试。'+savedLink:''),committed)
  }
  return last
}

export async function runFlow({prompt='',aspectRatio='1:1',resolution='2K',images=[],outputPath}={}, {signal}={},mode='generate'){
  signal?.throwIfAborted()
  if (Buffer.byteLength(prompt)>32768 || prompt.includes('\0')) throw fail('BAD_PROMPT','提示词过长或含无效字符')
  if(outputPath) preflightGeneratedImageOutputPath(outputPath)
  if(!['generate','check','prepare'].includes(mode) && !/^recover:[a-f0-9-]{36}$/.test(mode))throw fail('BAD_MODE','无效的 Flow 操作')
  if(!['check','prepare'].includes(mode) && !prompt.trim())throw fail('BAD_PROMPT','提示词为空')
  if (images.length) throw fail('BAD_IMAGE','带参考图的请求应交给原 Gemini App，不允许上传至 Flow')
  const config = readFlowConfig()
  await mkdir(storage,{recursive:true,mode:0o700})
  const project=await projectID(config)
  const result=await chrome({account:config.account,profile:config.profile,project,mode,prompt,aspectRatio,resolution,images:[]},signal)
  if(!mode.startsWith('recover:') && mode!=='generate')return result
  return await deliver(result,{aspectRatio,resolution,outputPath})
}

export function verifySize({width,height},aspectRatio,resolution) {
  const [w,h]=aspectRatio.split(':').map(Number)
  const pixels=width*height
  const expected=resolution==='2K'?4_194_304:1_048_576
  if (Math.abs(width/height/(w/h)-1)>.025 || Math.abs(pixels/expected-1)>.18) {
    throw fail('SIZE_MISMATCH',`Flow 原图 ${width}×${height} 未达到 ${aspectRatio} ${resolution}，已停止交付`,true)
  }
}

async function deliver(result,{aspectRatio,resolution,outputPath}) {
  try {
    if(!result.file || basename(result.file)!==result.file)throw fail('BAD_DOWNLOAD','无效的下载文件名',true)
    const original=join(home,'Downloads',result.file)
    const {data,mimeType,width,height}=await imageFile(original)
    verifySize({width,height},aspectRatio,resolution)
    const path=outputPath?await saveGeneratedImageFile(data,mimeType,outputPath,join(tmpdir(),'gemini-app-images')):original
    const content=[{type:'text',text:`Generated image saved to: ${path}\nDimensions: ${width}x${height} (${mimeType}, ${data.length} bytes)\nModel: Google Flow · Nano Banana 3 · ${aspectRatio} · ${resolution} (original)\nAsset: ${result.editor}`}]
    if(data.length<=512*1024)content.push({type:'image',data:data.toString('base64'),mimeType})
    return {content,_meta:{path,width,height,mimeType,bytes:data.length,backend:'flow',model:'nano-banana-3',resolution,editor:result.editor}}
  } catch(err) { throw fail(err.code||'SAVE_FAILED',err.message+'。Flow 已生成，请勿重复提交。'+result.editor,true) }
}
