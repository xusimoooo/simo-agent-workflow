import { hasFlowConfig, upstreamImport, runFlow } from './flow.mjs'
import { withFlow } from './route.mjs'
const {runMcpCli}=await upstreamImport('cli.js')
const {createMcpAuthManager}=await upstreamImport('auth.js')
const {createMcpFeatureSettingsStore}=await upstreamImport('settings.js')
const {createMcpToolHandlers,parseMcpNativeYoutubeEnv}=await upstreamImport('tools.js')
const env=process.env
const authManager=createMcpAuthManager({env})
const enableYoutube=parseMcpNativeYoutubeEnv(env.GEMINI_MCP_NATIVE_YOUTUBE)
const profile='antigravity'
const featureSettings=createMcpFeatureSettingsStore({profile,youtubeDefault:enableYoutube,env})
const native=createMcpToolHandlers({authManager,enableYoutube,featureSettings})

// T3 keeps account cards alive in the transcript. Only explicit actions should
// start a tool call. Leave the buttons and user-initiated OAuth polling intact.
export function manualAccountPanel(html) {
  if (!html.includes("name: 'gemini-app-account'")) return html
  return html
    .replace(/  async function triggerAutoRefreshQuota\(\) \{[\s\S]*?(?=  function scheduleNextPoll\(\) \{)/,
      '  function scheduleAutoRefresh() {}\n  function onViewResume() {}\n\n')
    .replace(/    const accountChanged = state\.signedIn && [^\n]+\n[\s\S]*?(?=\n  \}\n\n  async function callTool\()/,
      '    // Wait for a manual refresh instead of issuing extra tools/call requests.')
    .replace(/      bootstrapTimer = setTimeout\(\(\) => \{\n        bootstrapTimer = null;[\s\S]*?\n      \}, 150\);/,
      '      // T3 delivers the saved tool result, even when the card is reopened.')
    .replace('if (!agy || !agy.supported) return null;', [
      "if (!agy) return el('button', { type: 'button', class: 'sm', disabled: state.busy,",
      "      onclick: onRefreshAntigravityRouting }, 'Antigravity · ' + t('refresh'));",
      '    if (!agy.supported) return null;',
    ].join('\n'))
}
const readResource = native.readResource.bind(native)
native.readResource = (uri) => {
  const result = readResource(uri)
  if (uri === 'ui://gemini-app/account.html') {
    for (const item of result?.contents ?? []) {
      if (item.uri === uri && typeof item.text === 'string') item.text = manualAccountPanel(item.text)
    }
  }
  return result
}
export const toolHandlers=withFlow(native,runFlow,{isFlowConfigured:hasFlowConfig})
export function serve(){ return runMcpCli(['--profile',profile],{authManager,toolHandlers}) }
