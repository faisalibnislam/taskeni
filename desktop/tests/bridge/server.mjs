// A stand-in for the web app, for the bridge smoke test: serves index.html on http://localhost:3100
// (an origin the shell's capability allows) and appends every POST /report body to the log file.
//   node tests/bridge/server.mjs <log file>
import { createServer } from 'node:http';
import { appendFileSync, readFileSync, writeFileSync } from 'node:fs';

const log = process.argv[2] || 'bridge.log';
writeFileSync(log, '');
const page = readFileSync(new URL('./index.html', import.meta.url));
createServer((req, res) => {
  if (req.method === 'POST' && req.url === '/report') {
    let body = '';
    req.on('data', (c) => { body += c; });
    req.on('end', () => { appendFileSync(log, body.replace(/\n/g, ' ') + '\n'); res.end('ok'); });
    return;
  }
  res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' });
  res.end(page);
}).listen(3100, '127.0.0.1', () => console.log(`bridge test page on http://localhost:3100, log ${log}`));
