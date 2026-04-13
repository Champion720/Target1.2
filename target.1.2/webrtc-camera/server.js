const http = require('http');
const fs = require('fs');
const path = require('path');
const { WebSocketServer } = require('ws');
const { networkInterfaces } = require('os');

// ── 可选：终端二维码 ──────────────────────────────────────────────────────────
let qrcode = null;
try { qrcode = require('qrcode-terminal'); } catch (_) {}

// ── HTTP 服务器 ───────────────────────────────────────────────────────────────
const httpServer = http.createServer((req, res) => {
  if (req.url === '/status') {
    res.writeHead(200, {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
    });
    res.end(JSON.stringify({ status: 'ok', version: '2.0' }));
    return;
  }

  let filePath = path.join(__dirname, req.url === '/' ? '/sender.html' : req.url);
  const ext = path.extname(filePath);
  const mimeTypes = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'application/javascript',
  };

  fs.readFile(filePath, (err, data) => {
    if (err) { res.writeHead(404); res.end('Not found'); return; }
    res.writeHead(200, { 'Content-Type': mimeTypes[ext] || 'text/plain' });
    res.end(data);
  });
});

// ── WebSocket 服务器 ──────────────────────────────────────────────────────────
const wss = new WebSocketServer({ server: httpServer });

let sender = null;
let receiver = null;

wss.on('connection', (ws) => {
  console.log('[服务器] 新连接接入');

  ws.on('message', (raw, isBinary) => {
    // ── 二进制帧（JPEG）：直接转发给接收方 ──
    if (isBinary) {
      if (receiver && receiver.readyState === 1) {
        receiver.send(raw);
      }
      return;
    }

    // ── JSON 控制消息 ──
    let msg;
    try { msg = JSON.parse(raw); } catch { return; }

    if (msg.type === 'register') {
      if (msg.role === 'sender') {
        sender = ws;
        console.log('[服务器] 发送方已注册');
        if (receiver) ws.send(JSON.stringify({ type: 'receiver_ready' }));
      } else if (msg.role === 'receiver') {
        receiver = ws;
        console.log('[服务器] 接收方已注册');
        if (sender) sender.send(JSON.stringify({ type: 'receiver_ready' }));
      }
    }
  });

  ws.on('close', () => {
    if (ws === sender) { sender = null; console.log('[服务器] 发送方断开'); }
    if (ws === receiver) { receiver = null; console.log('[服务器] 接收方断开'); }
  });

  ws.on('error', (err) => console.error('[服务器] WS 错误:', err.message));
});

// ── 启动 ─────────────────────────────────────────────────────────────────────
const PORT = 3000;
httpServer.listen(PORT, '0.0.0.0', () => {
  const nets = networkInterfaces();
  const localIPs = [];
  for (const name of Object.keys(nets)) {
    for (const net of nets[name]) {
      if (net.family === 'IPv4' && !net.internal) {
        localIPs.push({ name, address: net.address });
      }
    }
  }

  console.log('\n╔══════════════════════════════════════════════╗');
  console.log('║     CamView 低延迟推流服务器已启动           ║');
  console.log('╚══════════════════════════════════════════════╝\n');
  console.log(`   PC 发送端 (浏览器打开): http://localhost:${PORT}/sender.html\n`);

  if (localIPs.length === 0) {
    console.log('   ⚠️  未检测到局域网 IP，请手动查看本机 IP（运行 ipconfig）');
  } else {
    localIPs.forEach(({ name, address }) => {
      console.log(`   ────────────────────────────────────────`);
      console.log(`   网卡:        ${name}`);
      console.log(`   App IP:      ${address}   端口: ${PORT}`);

      if (qrcode) {
        console.log(`\n   扫码获取 IP 信息:`);
        qrcode.generate(`ws://${address}:${PORT}`, { small: true });
      }
      console.log('');
    });
  }

  console.log('   ⚠️  请确认手机与 PC 连接同一 WiFi');
  console.log('   ⚠️  如连接失败，请在 Windows 防火墙中放行 TCP 端口 3000\n');
});
