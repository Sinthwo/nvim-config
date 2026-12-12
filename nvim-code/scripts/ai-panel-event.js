// Private, per-panel notification bridge. Never writes prompt or response text.
const fs = require('fs');
const family = process.argv[2];
const file = process.argv[3];
if (!file || !['codex', 'claude'].includes(family)) process.exit(0);
function emit(event) {
  try { fs.appendFileSync(file, JSON.stringify({ event }) + '\n', { encoding: 'utf8', mode: 0o600 }); } catch (_) {}
}
if (family === 'codex') {
  try { if (JSON.parse(process.argv[4] || '{}').type === 'agent-turn-complete') emit('complete'); } catch (_) {}
} else {
  let input = '';
  process.stdin.setEncoding('utf8');
  process.stdin.on('data', chunk => { if (input.length < 1048576) input += chunk; });
  process.stdin.on('end', () => {
    try {
      const event = JSON.parse(input).hook_event_name;
      if (event === 'UserPromptSubmit') emit('working');
      else if (event === 'Stop') emit('complete');
      else if (event === 'PermissionRequest' || event === 'Notification') emit('attention');
      else if (event === 'StopFailure') emit('failed');
    } catch (_) {}
  });
}
