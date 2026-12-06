// Máy chủ QA local: phục vụ bản build Web và chuyển mọi đường dẫn API sang wrangler dev,
// để giao diện và API cùng origin như khi chạy thật (cookie khôi phục phiên sau F5 hoạt động).
// Cách dùng: node qa-static-proxy.mjs <thư mục build web> [cổng web=8080] [cổng API=8787]
import { createServer, request as forward } from "node:http";
import { createReadStream, existsSync, statSync } from "node:fs";
import { extname, join, normalize, resolve } from "node:path";

const root = resolve(process.argv[2] ?? "");
const port = Number(process.argv[3] ?? 8080);
const apiPort = Number(process.argv[4] ?? 8787);
if (!existsSync(join(root, "index.html")))
  throw new Error("Thiếu index.html trong thư mục build.");
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".mjs": "text/javascript",
  ".json": "application/json",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".otf": "font/otf",
  ".ttf": "font/ttf",
  ".css": "text/css",
  ".map": "application/json",
};

createServer((req, res) => {
  const url = new URL(req.url ?? "/", "http://localhost");
  const clean = normalize(decodeURIComponent(url.pathname)).replace(
    /^([/\\])+/,
    "",
  );
  const file = join(root, clean || "index.html");
  const inside = file.startsWith(root);
  if (
    (req.method === "GET" || req.method === "HEAD") &&
    inside &&
    existsSync(file) &&
    statSync(file).isFile()
  ) {
    res.writeHead(200, {
      "Content-Type": types[extname(file)] ?? "application/octet-stream",
      "Cache-Control": "no-cache",
    });
    return req.method === "HEAD" ? res.end() : createReadStream(file).pipe(res);
  }
  if (
    req.method === "GET" &&
    (url.pathname === "/" ||
      (!url.pathname.startsWith("/auth") &&
        !url.pathname.startsWith("/web/") &&
        !url.pathname.match(
          /^\/(sync|management|devices|reports|staff|audit|directory|payroll|settings)/,
        )))
  ) {
    res.writeHead(200, {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-cache",
    });
    return createReadStream(join(root, "index.html")).pipe(res);
  }
  const upstream = forward(
    {
      host: "127.0.0.1",
      port: apiPort,
      path: req.url,
      method: req.method,
      headers: { ...req.headers, host: `localhost:${apiPort}` },
    },
    (r) => {
      res.writeHead(r.statusCode ?? 502, r.headers);
      r.pipe(res);
    },
  );
  upstream.on("error", () => {
    res.writeHead(502);
    res.end("API QA chưa chạy.");
  });
  req.pipe(upstream);
}).listen(port, "127.0.0.1", () =>
  console.log(`Web QA http://localhost:${port} → API :${apiPort}`),
);
