#!/usr/bin/env node
// Idempotent auto-patcher for GTAI-1/flow-mcp inside Arena.ai Linux Sandbox.
// Keeps upstream repo compatible with git pull while enabling:
// 1) 0.0.0.0:8787 bind + *.e2b.app Live Preview host allowlist + HEAD / health checks (src/server.ts)
// 2) Skipping xdg-open on headless/virtual-display Linux so Studio doesn't cover Flow Chrome on :99 (src/studio.ts)
// 3) Container-safe Chrome launch flags: --disable-dev-shm-usage and 1920x1080 window sizing (src/chrome.ts)

import fs from "node:fs";
import path from "node:path";

const repoDir = path.resolve(process.argv[2] ?? "/home/user/flow-mcp");

function patchFile(relPath, transform) {
  const full = path.join(repoDir, relPath);
  if (!fs.existsSync(full)) {
    console.warn(`[patch-flow-mcp] Skipped missing file: ${relPath}`);
    return;
  }
  const before = fs.readFileSync(full, "utf8");
  const after = transform(before);
  if (after !== before) {
    fs.writeFileSync(full, after, "utf8");
    console.log(`[patch-flow-mcp] Patched ${relPath}`);
  } else {
    console.log(`[patch-flow-mcp] Already up-to-date: ${relPath}`);
  }
}

// 1. Patch src/server.ts
patchFile("src/server.ts", (src) => {
  let out = src;

  // Allow *.e2b.app Live Preview Hosts alongside localhost/127.0.0.1
  if (!out.includes(".e2b.app")) {
    out = out.replace(
      /const allowedHosts\s*=\s*new Set\(\[[^\]]+\]\);/,
      `const allowedHosts = new Set([\`127.0.0.1:\${PORT}\`, \`localhost:\${PORT}\`, "127.0.0.1", "localhost"]);
  const isAllowedHost = (host: string) => {
    const h = host.split(":")[0] ?? "";
    return allowedHosts.has(host) || h.endsWith(".e2b.app");
  };`
    );
    out = out.replace(
      /!allowedHosts\.has\(req\.headers\.host\s*\?\?\s*""\)/g,
      `!isAllowedHost(req.headers.host ?? "")`
    );
  }

  // Support HEAD alongside GET on /api/health and / for Arena proxy health checks
  if (!out.includes("const isGet =")) {
    out = out.replace(
      `if (req.method === "GET" && url.pathname === "/api/health") return json(res, 200, { name: "flow-mcp" });`,
      `const isGet = req.method === "GET" || req.method === "HEAD";\n      if (isGet && url.pathname === "/api/health") return json(res, 200, { name: "flow-mcp" });`
    );
    out = out.replace(
      /if \(req\.method === "GET" && url\.pathname === "\/"\) \{\s*res\.writeHead\(([^)]+)\);\s*return res\.end\(([^;]+)\);\s*\}/,
      `if (isGet && url.pathname === "/") {\n        res.writeHead($1);\n        return res.end(req.method === "HEAD" ? undefined : $2);\n      }`
    );
  }

  // Bind to 0.0.0.0 (or FLOW_MCP_BIND) so Arena exposes port 8787 as a Live Preview
  if (out.includes(`server.listen(PORT, "127.0.0.1"`)) {
    out = out.replace(
      `server.listen(PORT, "127.0.0.1", () => ok(true));`,
      `server.listen(PORT, process.env.FLOW_MCP_BIND ?? "0.0.0.0", () => ok(true));`
    );
  }

  return out;
});

// 2. Patch src/studio.ts
patchFile("src/studio.ts", (src) => {
  if (src.includes(`process.platform === "darwin" || process.platform === "win32"`)) return src;
  return src.replace(
    /openUrl\(url\);/,
    `if (process.platform === "darwin" || process.platform === "win32") openUrl(url);`
  );
});

// 3. Patch src/chrome.ts
patchFile("src/chrome.ts", (src) => {
  if (src.includes("--disable-dev-shm-usage")) return src;
  return src.replace(
    `"--no-default-browser-check",`,
    `"--no-default-browser-check",\n      "--disable-dev-shm-usage",\n      "--window-position=0,0",\n      "--window-size=1920,1080",`
  );
});
