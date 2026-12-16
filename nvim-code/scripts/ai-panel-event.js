// Private, per-panel notification bridge. Never writes prompt or response text.
const fs = require('fs');
const path = require('path');
const os = require('os');
const family = process.argv[2];
const file = process.argv[3];
if (!file || !['codex', 'claude', 'claude-status'].includes(family)) process.exit(0);
function emit(event, extra = {}) {
  try { fs.appendFileSync(file, JSON.stringify({ event, ...extra }) + '\n', { encoding: 'utf8', mode: 0o600 }); } catch (_) {}
}
function codexUsage(id) {
  if (typeof id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)) return;
  const home = process.env.CODEX_HOME || path.join(os.homedir(), '.codex');
  // Find only the exact session ID; never select a different session by date or cwd.
  function find(dir, depth) {
    let entries;
    try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch (_) { return; }
    for (const entry of entries) {
      if (entry.isFile() && entry.name.endsWith('-' + id + '.jsonl')) return path.join(dir, entry.name);
    }
    if (!depth) return;
    for (const entry of entries.filter(e => e.isDirectory()).sort((a, b) => b.name.localeCompare(a.name))) {
      const found = find(path.join(dir, entry.name), depth - 1);
      if (found) return found;
    }
  }
  const target = find(path.join(home, 'sessions'), 3) || find(path.join(home, 'archived_sessions'), 0);
  if (!target) return;
  let fd;
  try {
    fd = fs.openSync(target, 'r');
    const size = fs.fstatSync(fd).size;
    const length = Math.min(size, 2 * 1024 * 1024);
    const data = Buffer.alloc(length);
    fs.readSync(fd, data, 0, length, size - length);
    const lines = data.toString('utf8').split('\n');
    if (length < size) lines.shift(); // The first line can be incomplete.
    for (let i = lines.length - 1; i >= 0; i--) {
      let record; try { record = JSON.parse(lines[i]); } catch (_) { continue; }
      const payload = record && record.payload;
      const total = payload && payload.type === 'token_count' && payload.info && payload.info.total_token_usage;
      if (total && Number.isSafeInteger(total.total_tokens) && total.total_tokens >= 0) {
        emit('usage', { tokens: total.total_tokens, kind: 'total' });
        return;
      }
    }
  } catch (_) {} finally { if (fd !== undefined) try { fs.closeSync(fd); } catch (_) {} }
}
if (family === 'codex') {
  try {
    const data = JSON.parse(process.argv[4] || '{}');
    if (data.type === 'agent-turn-complete') { emit('complete', { clear_usage: true }); codexUsage(data['thread-id']); }
  } catch (_) {}
} else {
  let input = '';
  process.stdin.setEncoding('utf8');
  process.stdin.on('data', chunk => { if (input.length < 1048576) input += chunk; });
  process.stdin.on('end', () => {
    try {
      const data = JSON.parse(input);
      if (family === 'claude-status') {
        const context = data.context_window;
        if (context && context.current_usage && Number.isSafeInteger(context.total_input_tokens) && context.total_input_tokens >= 0) {
          emit('usage', { tokens: context.total_input_tokens, kind: 'context' });
          process.stdout.write('Input context: ' + context.total_input_tokens + ' tokens');
        } else { emit('usage_unavailable'); process.stdout.write('Input context: unavailable'); }
        return;
      }
      const event = data.hook_event_name;
      if (event === 'UserPromptSubmit') emit('working');
      else if (event === 'Stop') emit('complete');
      else if (event === 'PermissionRequest' || event === 'Notification') emit('attention');
      else if (event === 'StopFailure') emit('failed');
    } catch (_) {}
  });
}
