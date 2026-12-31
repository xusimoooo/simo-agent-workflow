import {runFlow} from './flow.mjs'
const mode = process.argv[2] || 'check'
if (!['check','prepare'].includes(mode)) throw new Error('check | prepare')
try{console.log(await runFlow({aspectRatio:'3:4'},{},mode))}catch(e){console.error(e.message);process.exitCode=1}
