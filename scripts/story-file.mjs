// File transport for reports and suites larger than the OS argument limit.
// Validation, search, generation and replay all run in the same MoonBit build.
import {readFileSync} from 'node:fs';
import {analyze} from '../_build/js/release/build/web/bridge/bridge.js';

try {
  const [mode, file, ...args] = process.argv.slice(2);
  const replay = mode === '--replay';
  if (!['--states','--generate','--replay'].includes(mode) || !file ||
      args.length < Number(replay) || args.length > Number(replay)+1) {
    throw Error('Usage: --states|--generate FILE [LIMIT] or --replay FILE SUITE [LIMIT]');
  }
  const tests = replay ? readFileSync(args.shift(),'utf8') : '';
  const budget = args[0] ?? '10000';
  if (!/^[1-9][0-9]*$/.test(budget) || Number(budget)>100000) throw Error('limit must be 1..100000');
  const output = analyze(mode,readFileSync(file,'utf8'),Number(budget),tests);
  const result = JSON.parse(output);
  const code = result.version === 1 ? 0 : {OK:0, ISSUES:1, INVALID:2, UNKNOWN:3}[result.status];
  if (code === undefined) throw Error('Unrecognized engine response');
  console.log(output);
  process.exitCode = code;
} catch (e) {
  console.log(JSON.stringify({status:'INVALID',error:e.message}));
  process.exitCode=2;
}
