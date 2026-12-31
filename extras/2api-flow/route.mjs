const IMAGE_TOOL = 'gemini_generate_image';
const ALLOWED_KEYS = new Set(['prompt', 'aspect_ratio', 'quality', 'images', 'output_path', 'backend']);
const QUALITY_TO_RES = Object.freeze({ auto: '2K', high: '2K', hd: '2K', standard: '1K' });
const BACKEND_DESC =
  "For text-only requests choose flow (default) or gemini (original Gemini App). All image inputs always use the original Gemini App backend, regardless of this setting.";

const isPlainObject = (v) => Boolean(v) && typeof v === 'object' && !Array.isArray(v);
const isNonEmptyStr = (v) => typeof v === 'string' && v.trim().length > 0;

function mcpError(message, extra = {}) {
  const res = { isError: true, content: [{ type: 'text', text: String(message) }] };
  if (extra.code !== undefined) res.code = extra.code;
  if (extra.generationCommitted !== undefined) res.generationCommitted = extra.generationCommitted;
  if (extra.generationCommitted) res._meta = {retryable:false,generationCommitted:true};
  return res;
}

function patchImageTool(tool) {
  const schema = isPlainObject(tool.inputSchema) ? tool.inputSchema : { type: 'object' };
  const props = isPlainObject(schema.properties) ? schema.properties : {};
  return {
    ...tool,
    description: "Text to image: Google Flow in local Chrome, one Nano Banana 3 original 2K, saved in the Flow project. With reference images or for edits: original Gemini App (up to 4 references, temporaryChat). Do not automatically retry after submission.",
    inputSchema: {
      ...schema,
      properties: {
        ...props,
        quality: { ...props.quality, description: 'Flow: auto, high, hd = original 2K. standard = 1K. Gemini App: account tier preference only.' },
        aspect_ratio: { ...props.aspect_ratio, description: 'Flow defaults to 1:1. Use 3:4 for portrait covers unless requested otherwise.' },
        backend: { type: 'string', enum: ['flow', 'gemini'], default: 'flow', description: BACKEND_DESC },
      },
    },
  };
}

const wrapToolsList = (tools) => (Array.isArray(tools) ? tools.map((t) => (t?.name === IMAGE_TOOL ? patchImageTool(t) : t)) : tools);

function getCurrentImageTool(native) {
  const list = typeof native.getTools === 'function' ? native.getTools() : native.tools;
  return Array.isArray(list) ? list.find((t) => t?.name === IMAGE_TOOL) || null : null;
}

function validateArgs(args, toolDef, flowConfigured = true) {
  if (!isPlainObject(args)) return { error: mcpError('Invalid arguments: expected an object.', { code: 'INVALID_ARGS' }) };
  for (const k of Object.keys(args)) {
    if (!ALLOWED_KEYS.has(k)) return { error: mcpError(`Unknown parameter: ${k}`, { code: 'UNKNOWN_PARAM' }) };
  }
  const backend = args.backend === undefined ? (flowConfigured ? 'flow' : 'gemini') : args.backend;
  if (backend !== 'flow' && backend !== 'gemini') {
    return { error: mcpError(`Invalid backend: ${String(backend)}`, { code: 'INVALID_BACKEND' }) };
  }
  if (backend === 'gemini') {
    const { backend: _drop, ...forwarded } = args;
    return { backend, forwarded };
  }
  if (!isNonEmptyStr(args.prompt)) return { error: mcpError('Invalid prompt: must be a non-empty string.', { code: 'INVALID_PROMPT' }) };
  const aspectRatio = args.aspect_ratio === undefined ? '1:1' : args.aspect_ratio;
  const allowedRatios = toolDef?.inputSchema?.properties?.aspect_ratio?.enum;
  if (typeof aspectRatio !== 'string' || (Array.isArray(allowedRatios) && !allowedRatios.includes(aspectRatio))) {
    return { error: mcpError(`Unsupported aspect_ratio: ${String(aspectRatio)}`, { code: 'INVALID_ASPECT_RATIO' }) };
  }
  const quality = args.quality === undefined ? 'auto' : args.quality;
  const resolution = typeof quality === 'string' && Object.hasOwn(QUALITY_TO_RES,quality) ? QUALITY_TO_RES[quality] : undefined;
  if (!resolution) return { error: mcpError(`Invalid quality: ${String(quality)}`, { code: 'INVALID_QUALITY' }) };

  const images = [];
  if (args.images !== undefined) {
    if (!Array.isArray(args.images) || args.images.length > 4) {
      return { error: mcpError('Invalid images: must be an array of at most 4 { path } items.', { code: 'INVALID_IMAGES' }) };
    }
    for (const item of args.images) {
      const keys = isPlainObject(item) ? Object.keys(item) : null;
      if (!keys || keys.length !== 1 || keys[0] !== 'path' || !isNonEmptyStr(item.path)) {
        return { error: mcpError('Invalid images item: each entry must be { path } with a non-empty string.', { code: 'INVALID_IMAGES' }) };
      }
      images.push(item.path);
    }
  }
  if (args.output_path !== undefined && !isNonEmptyStr(args.output_path)) {
    return { error: mcpError('Invalid output_path: must be a non-empty string.', { code: 'INVALID_OUTPUT_PATH' }) };
  }
  if (images.length) {
    const { backend: _ignored, ...forwarded } = args;
    return { backend: 'gemini', forwarded };
  }
  return { backend, payload: { prompt: args.prompt, aspectRatio, resolution, images, outputPath: args.output_path } };
}

export function withFlow(native, generate, { isFlowConfigured = () => true } = {}) {
  if (!native || typeof native !== 'object') throw new TypeError('withFlow requires a native toolHandlers object');
  if (typeof generate !== 'function') throw new TypeError('withFlow requires a generate function');

  return new Proxy(native, {
    get(target, prop) {
      if (prop === 'getTools') return () => wrapToolsList(target.getTools());
      if (prop === 'tools') return wrapToolsList(typeof target.getTools === 'function' ? target.getTools() : target.tools);
      if (prop === 'callTool') {
        return async (name, args, options) => {
          if (name !== IMAGE_TOOL) return target.callTool(name, args, options);
          const toolDef = getCurrentImageTool(target);
          if (!toolDef) return mcpError(`Tool ${IMAGE_TOOL} is currently disabled.`, { code: 'TOOL_DISABLED' });
          const parsed = validateArgs(args, toolDef, isFlowConfigured());
          if (parsed.error) return parsed.error;
          if (parsed.backend === 'gemini') return target.callTool(name, parsed.forwarded, options);
          try {
            return await generate(parsed.payload, options);
          } catch (err) {
            const msg = err && typeof err.message === 'string' && err.message ? err.message : String(err);
            return mcpError(msg, { code: err?.code, generationCommitted: err?.generationCommitted });
          }
        };
      }
      const val = Reflect.get(target, prop, target);
      return typeof val === 'function' ? val.bind(target) : val;
    },
  });
}
