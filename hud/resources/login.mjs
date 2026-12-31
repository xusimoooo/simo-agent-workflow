import { createRequire } from 'node:module';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const HOME = os.homedir();
const here = path.dirname(new URL(import.meta.url).pathname);

function resolveAuthModule() {
  const candidates = [
    process.env.AICM_AUTH_JS,
    path.join(here, 'cli/extensions/mcp/auth.js'),
    path.join(HOME, '.local/opt/node/lib/node_modules/gemini-app-cli/extensions/mcp/auth.js'),
    path.join(HOME, '.local/opt/node/lib/node_modules/mcp-gemini-app/extensions/mcp/auth.js'),
    '/opt/homebrew/lib/node_modules/gemini-app-cli/extensions/mcp/auth.js',
    '/opt/homebrew/lib/node_modules/mcp-gemini-app/extensions/mcp/auth.js',
    '/usr/local/lib/node_modules/gemini-app-cli/extensions/mcp/auth.js',
    '/usr/local/lib/node_modules/mcp-gemini-app/extensions/mcp/auth.js',
  ].filter(Boolean);
  for (const c of candidates) {
    if (fs.existsSync(c)) return c;
  }
  throw new Error('Missing mcp-gemini-app / gemini-app-cli auth.js');
}

const { createMcpAuthManager } = await import(pathToFileURL(resolveAuthModule()).href);
const acceptTerms = process.argv.includes('--accept-terms');
const auth = createMcpAuthManager();
await auth.login({ acceptTerms, input: process.stdin, output: process.stderr });
