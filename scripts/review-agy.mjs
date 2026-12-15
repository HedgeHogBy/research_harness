#!/usr/bin/env node
/**
 * Streams a single review prompt through `agy --input-format stream-json --output-format stream-json`,
 * writes the NDJSON stream and stderr to the log file, prints live progress/text deltas to stdout,
 * and saves the final Markdown response on SUCCESS.
 */
import { spawn } from 'node:child_process';
import fs from 'node:fs';

function failUsage(msg) {
  process.stderr.write(`review-agy: ${msg}\n`);
  process.exit(2);
}

function parseArgs(argv) {
  const opts = { bin: '', prompt: '', out: '', log: '', timeout: 0, agyArgs: [] };
  let i = 0;
  while (i < argv.length) {
    const arg = argv[i];
    if (arg === '--') {
      opts.agyArgs = argv.slice(i + 1);
      break;
    }
    const next = argv[i + 1];
    if (next === undefined) {
      failUsage(`missing value for ${arg}`);
    }
    switch (arg) {
      case '--bin':
        opts.bin = next;
        break;
      case '--prompt':
        opts.prompt = next;
        break;
      case '--out':
        opts.out = next;
        break;
      case '--log':
        opts.log = next;
        break;
      case '--timeout': {
        const secs = Number(next);
        if (!Number.isFinite(secs) || secs < 0) {
          failUsage(`invalid --timeout: ${next}`);
        }
        opts.timeout = secs;
        break;
      }
      default:
        failUsage(`unknown option: ${arg}`);
    }
    i += 2;
  }

  if (!opts.bin || !opts.prompt || !opts.out || !opts.log) {
    failUsage('required: --bin, --prompt, --out, --log');
  }
  return opts;
}

const opts = parseArgs(process.argv.slice(2));
const promptText = fs.readFileSync(opts.prompt, 'utf8');
const logFd = fs.openSync(opts.log, 'w');

let logClosed = false;
function writeLog(text) {
  if (!logClosed) {
    fs.writeSync(logFd, text);
  }
}

function closeLog() {
  if (!logClosed) {
    logClosed = true;
    try {
      fs.closeSync(logFd);
    } catch {
      // Ignore close error on exit.
    }
  }
}

const child = spawn(opts.bin, opts.agyArgs, {
  stdio: ['pipe', 'pipe', 'pipe'],
});

child.stdin.on('error', () => {
  // Ignore EPIPE if the child exits before reading stdin.
});

let timedOut = false;
let timeoutHandle = null;
let killHandle = null;

if (opts.timeout > 0) {
  timeoutHandle = setTimeout(() => {
    timedOut = true;
    process.stderr.write(`[agy] timeout after ${opts.timeout}s; terminating process\n`);
    child.kill('SIGTERM');
    killHandle = setTimeout(() => {
      try {
        child.kill('SIGKILL');
      } catch {
        // Child already exited.
      }
    }, 5000);
    killHandle.unref();
  }, opts.timeout * 1000);
}

const forwardSignal = (sig) => {
  try {
    child.kill(sig);
  } catch {
    // Child already exited.
  }
};
process.on('SIGINT', forwardSignal);
process.on('SIGTERM', forwardSignal);

let finalResult = null;
let stdoutBuf = '';
let streamingText = false;

function handleLine(line) {
  if (!line) {
    return;
  }
  writeLog(`${line}\n`);

  let ev;
  try {
    ev = JSON.parse(line);
  } catch {
    process.stdout.write(`${line}\n`);
    return;
  }

  if (ev.event === 'init') {
    const id = ev.conversation_id || 'unknown';
    const model = ev.init?.model || 'default';
    const mode = ev.init?.permission_mode || 'unknown';
    process.stdout.write(`[agy] session ${id} (model=${model}, mode=${mode})\n`);
    return;
  }

  if (ev.event === 'step_update' && ev.step_update) {
    const u = ev.step_update;
    if (u.step_type === 'tool' && u.state === 'ERROR') {
      if (streamingText) {
        process.stdout.write('\n');
        streamingText = false;
      }
      const name = u.tool_name || u.tool_info?.name || 'tool';
      const rawMsg = u.tool_info?.error?.message || '';
      const firstLine = rawMsg.split(/\r?\n/)[0] || 'failed';
      process.stderr.write(`[agy] tool error: ${name}: ${firstLine}\n`);
      return;
    }
    if (u.step_type === 'tool' && u.state === 'DONE') {
      if (streamingText) {
        process.stdout.write('\n');
        streamingText = false;
      }
      const name = u.tool_name || u.tool_info?.name || 'tool';
      const dur = typeof u.duration_seconds === 'number' ? ` (${u.duration_seconds.toFixed(2)}s)` : '';
      process.stdout.write(`[agy] tool: ${name}${dur}\n`);
      return;
    }
    if (u.step_type === 'agent_response' && typeof u.text_delta === 'string' && u.text_delta.length > 0) {
      process.stdout.write(u.text_delta);
      streamingText = !u.text_delta.endsWith('\n');
      return;
    }
    return;
  }

  if (ev.event === 'result' && ev.result) {
    finalResult = ev.result;
    if (streamingText) {
      process.stdout.write('\n');
      streamingText = false;
    }
    const status = finalResult.status || 'UNKNOWN';
    const turns = finalResult.num_turns ?? '?';
    const tokens = finalResult.usage?.total_tokens ?? '?';
    process.stdout.write(`[agy] result: status=${status}, turns=${turns}, tokens=${tokens}\n`);
  }
}

child.stdout.setEncoding('utf8');
child.stdout.on('data', (chunk) => {
  stdoutBuf += chunk;
  let idx = stdoutBuf.indexOf('\n');
  while (idx !== -1) {
    const line = stdoutBuf.slice(0, idx).replace(/\r$/, '');
    stdoutBuf = stdoutBuf.slice(idx + 1);
    handleLine(line);
    idx = stdoutBuf.indexOf('\n');
  }
});

child.stdout.on('end', () => {
  const trailing = stdoutBuf.replace(/\r$/, '');
  stdoutBuf = '';
  if (trailing.length > 0) {
    handleLine(trailing);
  }
});

child.stderr.setEncoding('utf8');
child.stderr.on('data', (chunk) => {
  writeLog(chunk);
  process.stderr.write(chunk);
});

child.on('error', (err) => {
  if (timeoutHandle) clearTimeout(timeoutHandle);
  if (killHandle) clearTimeout(killHandle);
  closeLog();
  process.stderr.write(`[agy] failed to start ${opts.bin}: ${err.message}\n`);
  process.exit(1);
});

child.on('close', (code) => {
  if (timeoutHandle) clearTimeout(timeoutHandle);
  if (killHandle) clearTimeout(killHandle);
  closeLog();

  if (timedOut) {
    process.exit(142);
  }

  if (
    finalResult &&
    finalResult.status === 'SUCCESS' &&
    typeof finalResult.response === 'string' &&
    finalResult.response.trim().length > 0
  ) {
    const content = finalResult.response.endsWith('\n') ? finalResult.response : `${finalResult.response}\n`;
    fs.writeFileSync(opts.out, content, 'utf8');
    process.exit(code === 0 ? 0 : code || 1);
  }

  if (finalResult?.error) {
    process.stderr.write(`[agy] ${finalResult.status || 'ERROR'}: ${finalResult.error}\n`);
  } else if (finalResult) {
    const denied = Array.isArray(finalResult.denied_actions)
      ? finalResult.denied_actions
          .map((d) => d.display_name || d.action)
          .filter(Boolean)
          .join(', ')
      : '';
    const extra = denied ? ` (denied: ${denied})` : '';
    process.stderr.write(`[agy] finished with status=${finalResult.status || 'UNKNOWN'} and empty response${extra}\n`);
  }
  process.exit(code && code !== 0 ? code : 1);
});

const payload = JSON.stringify({ event: 'user', message: { content: promptText } });
child.stdin.write(`${payload}\n`);
child.stdin.end();
