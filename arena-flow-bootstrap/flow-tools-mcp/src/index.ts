#!/usr/bin/env node
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  chromium,
  type Browser,
  type BrowserContext,
  type Frame,
  type Locator,
  type Page,
} from "playwright-core";
import { z } from "zod";
import fs from "node:fs";
import path from "node:path";
import os from "node:os";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const CDP_PORT = Number(process.env.FLOW_MCP_CDP_PORT ?? "9333");
const FLOW_HOME = process.env.FLOW_MCP_HOME ?? path.join(os.homedir(), ".flow-mcp");
const FLOW_OUTPUT_DIR = process.env.FLOW_MCP_OUTPUT ?? path.join(os.homedir(), "flow-mcp-out");
const RECIPES_DIR = path.join(FLOW_HOME, "tool-recipes");
const TOOLS_OUTPUT_DIR = path.join(FLOW_OUTPUT_DIR, "tools");
const SCHEMA_PATH = path.resolve(__dirname, "..", "schemas", "google-flow-tools.schema.json");

fs.mkdirSync(RECIPES_DIR, { recursive: true });
fs.mkdirSync(TOOLS_OUTPUT_DIR, { recursive: true });

let cachedBrowser: Browser | null = null;
let cachedToolsPage: Page | null = null;

// --- Koneksi ke Chrome milik GTAI-1/flow-mcp (CDP Port 9333) ---

async function ensureCdpReady(): Promise<void> {
  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 2000);
    const res = await fetch(`http://127.0.0.1:${CDP_PORT}/json/version`, {
      signal: controller.signal,
    });
    clearTimeout(timer);
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
  } catch {
    throw new Error(
      `Chrome Flow belum aktif di port ${CDP_PORT}. ` +
        `Panggil tool 'flow_status' (dari server MCP 'flow') terlebih dahulu agar GTAI-1/flow-mcp membuka Chrome dengan profil login Flow Anda, lalu ulangi perintah ini.`
    );
  }
}

async function getContext(): Promise<BrowserContext> {
  await ensureCdpReady();
  if (!cachedBrowser || !cachedBrowser.isConnected()) {
    cachedBrowser = await chromium.connectOverCDP(`http://127.0.0.1:${CDP_PORT}`);
  }
  const contexts = cachedBrowser.contexts();
  if (contexts.length === 0) {
    throw new Error("Chrome tidak memiliki BrowserContext aktif.");
  }
  return contexts[0];
}

function extractProjectRootUrl(pages: Page[]): string | null {
  for (const p of pages) {
    const url = p.url();
    const match = url.match(/https:\/\/(?:flow\.google\.com|labs\.google)\/(?:fx\/tools\/flow\/)?project\/([a-zA-Z0-9_-]+)/);
    if (match) {
      const origin = new URL(url).origin;
      if (url.includes("/fx/tools/flow/project/")) {
        return `${origin}/fx/tools/flow/project/${match[1]}?hl=en`;
      }
      return `${origin}/project/${match[1]}?hl=en`;
    }
  }
  for (const p of pages) {
    const url = p.url();
    if (url.includes("flow.google.com") || url.includes("labs.google")) {
      const u = new URL(url);
      u.searchParams.set("hl", "en");
      return u.toString();
    }
  }
  return null;
}

async function getToolsPage(createIfMissing = true): Promise<Page> {
  const ctx = await getContext();

  if (cachedToolsPage && !cachedToolsPage.isClosed()) {
    return cachedToolsPage;
  }

  for (const p of ctx.pages()) {
    try {
      const marker = await p.evaluate(
        () =>
          (window as unknown as Record<string, unknown>).__flowToolsTab === true ||
          window.name === "__flowToolsTab"
      );
      if (marker) {
        cachedToolsPage = p;
        return p;
      }
    } catch {
      // Abaikan tab yang sedang navigasi
    }
  }

  if (!createIfMissing) {
    throw new Error("Tab Flow Tools belum dibuka. Panggil 'flow_tools_open' terlebih dahulu.");
  }

  const projectUrl = extractProjectRootUrl(ctx.pages());
  if (!projectUrl) {
    throw new Error(
      "Belum ada proyek Google Flow yang terbuka di Chrome. Buka sebuah proyek di flow.google.com atau panggil 'flow_status' dari MCP 'flow' terlebih dahulu."
    );
  }

  const page = await ctx.newPage();
  await page
    .addInitScript(() => {
      window.name = "__flowToolsTab";
      (window as unknown as Record<string, unknown>).__flowToolsTab = true;
    })
    .catch(() => {});
  await page.goto(projectUrl, { waitUntil: "domcontentloaded", timeout: 45000 });
  await page.evaluate(() => {
    window.name = "__flowToolsTab";
    (window as unknown as Record<string, unknown>).__flowToolsTab = true;
  });
  cachedToolsPage = page;
  return page;
}

function resolveTargetFrame(page: Page, frameIndex?: number): Frame | Page {
  const frames = page.frames();
  if (typeof frameIndex === "number") {
    if (frameIndex < 0) return page;
    if (frames[frameIndex]) return frames[frameIndex];
    throw new Error(`frame_index ${frameIndex} tidak ditemukan. Total frame: ${frames.length}`);
  }
  // Auto-detect iframe tool jika ada iframe non-kosong selain frame utama
  const toolFrame = frames.find(
    (f, idx) =>
      idx > 0 &&
      f.url() &&
      !f.url().startsWith("about:blank") &&
      !f.url().includes("recaptcha") &&
      !f.url().includes("accounts.google.com")
  );
  return toolFrame ?? page;
}

function getRoleLocator(
  target: Frame | Page,
  role: string,
  name: string,
  exact = false,
  index = 0
): Locator {
  const loc = target.getByRole(role as Parameters<Page["getByRole"]>[0], {
    name,
    exact,
  });
  return loc.nth(index);
}

// --- Helper Validasi Skema dari schemas/google-flow-tools.schema.json ---

interface SchemaDoc {
  allOf?: Array<{
    oneOf?: Array<{
      properties?: {
        tool_id?: { const?: string };
        category?: { const?: string };
        ui_payload?: { $ref?: string };
      };
    }>;
  }>;
  $defs?: Record<
    string,
    {
      required?: string[];
      properties?: Record<string, { enum?: unknown[]; type?: string }>;
    }
  >;
}

function loadSchema(): SchemaDoc | null {
  try {
    if (!fs.existsSync(SCHEMA_PATH)) return null;
    return JSON.parse(fs.readFileSync(SCHEMA_PATH, "utf-8")) as SchemaDoc;
  } catch {
    return null;
  }
}

// --- Skema Step untuk Aksi UI ---

const StepSchema = z.discriminatedUnion("action", [
  z.object({
    action: z.literal("click_role"),
    role: z.string(),
    name: z.string(),
    exact: z.boolean().optional(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("click_text"),
    text: z.string(),
    exact: z.boolean().optional(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("click_selector"),
    selector: z.string(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("fill_role"),
    role: z.string(),
    name: z.string(),
    value: z.string(),
    exact: z.boolean().optional(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("fill_selector"),
    selector: z.string(),
    value: z.string(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("type_active"),
    text: z.string(),
    clear_first: z.boolean().optional(),
  }),
  z.object({
    action: z.literal("set_slider"),
    selector: z.string().optional(),
    role_name: z.string().optional(),
    value: z.number(),
    index: z.number().int().min(0).optional(),
  }),
  z.object({
    action: z.literal("upload_file"),
    file_path: z.string(),
    trigger_role: z.string().optional(),
    trigger_name: z.string().optional(),
    input_selector: z.string().optional(),
  }),
  z.object({
    action: z.literal("press_key"),
    key: z.string(),
  }),
  z.object({
    action: z.literal("wait_ms"),
    ms: z.number().int().min(50).max(60000),
  }),
  z.object({
    action: z.literal("wait_for_text"),
    text: z.string(),
    state: z.enum(["visible", "hidden"]).default("visible"),
    timeout_ms: z.number().int().min(500).max(120000).optional(),
  }),
  z.object({
    action: z.literal("scroll"),
    direction: z.enum(["down", "up"]),
    amount: z.number().int().min(50).max(5000).optional(),
  }),
]);

type UiStep = z.infer<typeof StepSchema>;

async function runUiSteps(
  page: Page,
  target: Frame | Page,
  steps: UiStep[]
): Promise<string[]> {
  const logs: string[] = [];
  await page.bringToFront();

  for (let i = 0; i < steps.length; i++) {
    const step = steps[i];
    switch (step.action) {
      case "click_role": {
        const loc = getRoleLocator(target, step.role, step.name, step.exact ?? false, step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.click({ timeout: 15000 });
        logs.push(`[${i + 1}] click_role(${step.role}, "${step.name}") OK`);
        break;
      }
      case "click_text": {
        const loc = target.getByText(step.text, { exact: step.exact ?? false }).nth(step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.click({ timeout: 15000 });
        logs.push(`[${i + 1}] click_text("${step.text}") OK`);
        break;
      }
      case "click_selector": {
        const loc = target.locator(step.selector).nth(step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.click({ timeout: 15000 });
        logs.push(`[${i + 1}] click_selector("${step.selector}") OK`);
        break;
      }
      case "fill_role": {
        const loc = getRoleLocator(target, step.role, step.name, step.exact ?? false, step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.click({ timeout: 15000 });
        await loc.fill(step.value, { timeout: 15000 });
        logs.push(`[${i + 1}] fill_role(${step.role}, "${step.name}") OK`);
        break;
      }
      case "fill_selector": {
        const loc = target.locator(step.selector).nth(step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.click({ timeout: 15000 });
        await loc.fill(step.value, { timeout: 15000 });
        logs.push(`[${i + 1}] fill_selector("${step.selector}") OK`);
        break;
      }
      case "type_active": {
        if (step.clear_first) {
          const mod = process.platform === "darwin" ? "Meta" : "Control";
          await page.keyboard.press(`${mod}+a`);
          await page.keyboard.press("Backspace");
        }
        await page.keyboard.type(step.text, { delay: 12 });
        logs.push(`[${i + 1}] type_active(${step.text.length} chars) OK`);
        break;
      }
      case "set_slider": {
        const loc = step.selector
          ? target.locator(step.selector).nth(step.index ?? 0)
          : target.getByRole("slider", { name: step.role_name }).nth(step.index ?? 0);
        await loc.scrollIntoViewIfNeeded().catch(() => {});
        await loc.evaluate((el, val) => {
          const input = el as HTMLInputElement;
          const nativeSetter = Object.getOwnPropertyDescriptor(
            window.HTMLInputElement.prototype,
            "value"
          )?.set;
          if (nativeSetter) {
            nativeSetter.call(input, String(val));
          } else {
            input.value = String(val);
          }
          input.dispatchEvent(new Event("input", { bubbles: true }));
          input.dispatchEvent(new Event("change", { bubbles: true }));
        }, step.value);
        logs.push(`[${i + 1}] set_slider(${step.value}) OK`);
        break;
      }
      case "upload_file": {
        const resolved = path.resolve(step.file_path.replace(/^~(?=$|\/|\\)/, os.homedir()));
        if (!fs.existsSync(resolved)) {
          throw new Error(`File tidak ditemukan: ${resolved}`);
        }
        if (step.input_selector) {
          await target.locator(step.input_selector).first().setInputFiles(resolved);
        } else if (step.trigger_name) {
          const [chooser] = await Promise.all([
            page.waitForEvent("filechooser", { timeout: 10000 }),
            getRoleLocator(target, step.trigger_role ?? "button", step.trigger_name, false, 0).click(),
          ]);
          await chooser.setFiles(resolved);
        } else {
          await target.locator('input[type="file"]').first().setInputFiles(resolved);
        }
        logs.push(`[${i + 1}] upload_file("${path.basename(resolved)}") OK`);
        break;
      }
      case "press_key": {
        await page.keyboard.press(step.key);
        logs.push(`[${i + 1}] press_key("${step.key}") OK`);
        break;
      }
      case "wait_ms": {
        await page.waitForTimeout(step.ms);
        logs.push(`[${i + 1}] wait_ms(${step.ms}) OK`);
        break;
      }
      case "wait_for_text": {
        const loc = target.getByText(step.text).first();
        await loc.waitFor({
          state: step.state,
          timeout: step.timeout_ms ?? 35000,
        });
        logs.push(`[${i + 1}] wait_for_text("${step.text}" -> ${step.state}) OK`);
        break;
      }
      case "scroll": {
        const delta = (step.direction === "down" ? 1 : -1) * (step.amount ?? 500);
        await page.mouse.wheel(0, delta);
        await page.waitForTimeout(300);
        logs.push(`[${i + 1}] scroll(${step.direction}) OK`);
        break;
      }
    }
  }
  return logs;
}

function interpolateTemplate<T>(obj: T, vars: Record<string, string>): T {
  if (typeof obj === "string") {
    return obj.replace(/\{\{([a-zA-Z0-9_]+)\}\}/g, (_, key: string) =>
      vars[key] !== undefined ? vars[key] : `{{${key}}}`
    ) as unknown as T;
  }
  if (Array.isArray(obj)) {
    return obj.map((item) => interpolateTemplate(item, vars)) as unknown as T;
  }
  if (obj && typeof obj === "object") {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(obj)) {
      out[k] = interpolateTemplate(v, vars);
    }
    return out as T;
  }
  return obj;
}

// --- Inisialisasi MCP Server ---

const server = new McpServer({
  name: "flow-tools-mcp",
  version: "1.0.0",
});

// 1. Validator Payload terhadap schemas/google-flow-tools.schema.json
server.tool(
  "flow_tools_validate",
  "Validasi payload kontrak UI terhadap schemas/google-flow-tools.schema.json (untuk 34 Template Tools Google Flow) sebelum dieksekusi.",
  {
    tool_id: z.string(),
    category: z.enum(["image", "video", "prompting", "experimental"]),
    execution_policy: z.object({
      runtime_type: z.enum(["generative_ai", "client_side_realtime", "hybrid_ai_tracking"]),
      underlying_model_hint: z.string().optional(),
      requires_credit_confirmation: z.boolean(),
    }),
    ui_payload: z.record(z.unknown()),
    post_action: z.object({
      save_to_flow_gallery: z.boolean(),
      download_local: z.boolean().optional(),
      output_alias: z.string().optional(),
    }),
  },
  async (args) => {
    const schema = loadSchema();
    if (!schema) {
      return {
        content: [
          {
            type: "text",
            text: `Peringatan: File ${SCHEMA_PATH} tidak ditemukan. Pastikan schemas/google-flow-tools.schema.json sudah disalin.`,
          },
        ],
      };
    }

    const oneOf = schema.allOf?.[0]?.oneOf ?? [];
    const matched = oneOf.find((item) => item.properties?.tool_id?.const === args.tool_id);
    if (!matched) {
      return {
        content: [
          {
            type: "text",
            text: JSON.stringify(
              {
                valid: false,
                error: `tool_id '${args.tool_id}' tidak terdaftar di schemas/google-flow-tools.schema.json (tab Templates). Untuk Community Tool, gunakan langsung flow_tools_open + flow_tools_inspect.`,
              },
              null,
              2
            ),
          },
        ],
      };
    }

    const errors: string[] = [];
    if (matched.properties?.category?.const !== args.category) {
      errors.push(
        `category harus '${matched.properties?.category?.const}', bukan '${args.category}'.`
      );
    }

    const ref = matched.properties?.ui_payload?.$ref ?? "";
    const defName = ref.replace("#/$defs/", "");
    const def = schema.$defs?.[defName];
    if (def?.required) {
      for (const reqField of def.required) {
        if (args.ui_payload[reqField] === undefined || args.ui_payload[reqField] === null) {
          errors.push(`ui_payload.${reqField} wajib diisi untuk '${args.tool_id}'.`);
        }
      }
    }
    if (def?.properties) {
      for (const [k, propSpec] of Object.entries(def.properties)) {
        const val = args.ui_payload[k];
        if (val !== undefined && propSpec.enum && !propSpec.enum.includes(val)) {
          errors.push(
            `ui_payload.${k} harus salah satu dari [${propSpec.enum.join(", ")}], bukan '${String(val)}'.`
          );
        }
      }
    }

    return {
      content: [
        {
          type: "text",
          text: JSON.stringify(
            {
              valid: errors.length === 0,
              tool_id: args.tool_id,
              schema_def: defName,
              requires_credit_confirmation: args.execution_policy.requires_credit_confirmation,
              errors,
            },
            null,
            2
          ),
        },
      ],
    };
  }
);

// 2. Membuka tab Tools & memilih tool tertentu
server.tool(
  "flow_tools_open",
  "Membuka menu Tools di Tab #2 Chrome (tanpa mengganggu Tab #1 All media milik flow-mcp) lalu membuka tool spesifik (Templates, Community, atau My Tools).",
  {
    tool_name: z.string().describe("Nama persis tool di Flow, mis. 'Scene Explorer', 'Grid Architect', 'Whisk', 'Character Arc'"),
    tab: z.enum(["Templates", "Community", "My Tools", "auto"]).default("auto"),
    force_reload_project: z.boolean().default(false),
  },
  async ({ tool_name, tab, force_reload_project }) => {
    const page = await getToolsPage(true);
    await page.bringToFront();

    if (force_reload_project) {
      const ctx = await getContext();
      const rootUrl = extractProjectRootUrl(ctx.pages());
      if (rootUrl) {
        await page.goto(rootUrl, { waitUntil: "domcontentloaded", timeout: 45000 });
        await page.evaluate(() => {
          window.name = "__flowToolsTab";
          (window as unknown as Record<string, unknown>).__flowToolsTab = true;
        }).catch(() => {});
      }
    }

    // Klik navigasi kiri "Tools" jika belum di halaman Tools
    const toolsNav = page
      .getByRole("link", { name: /^Tools$/i })
      .or(page.getByRole("button", { name: /^Tools$/i }))
      .or(page.getByText("Tools", { exact: true }));
    if ((await toolsNav.count()) > 0) {
      await toolsNav.first().click().catch(() => {});
      await page.waitForTimeout(1200);
    }

    // Pilih sub-tab jika diminta
    if (tab !== "auto") {
      const tabBtn = page
        .getByRole("tab", { name: tab, exact: false })
        .or(page.getByRole("button", { name: tab, exact: false }))
        .or(page.getByText(tab, { exact: true }));
      if ((await tabBtn.count()) > 0) {
        await tabBtn.first().click().catch(() => {});
        await page.waitForTimeout(1000);
      }
    }

    // Cari kartu tool; jika tidak langsung terlihat, scroll halaman bertahap
    let found = false;
    const cardLocator = page.getByText(tool_name, { exact: true }).or(page.getByText(tool_name, { exact: false }));
    for (let attempt = 0; attempt < 10; attempt++) {
      if ((await cardLocator.count()) > 0) {
        const firstVisible = cardLocator.first();
        await firstVisible.scrollIntoViewIfNeeded().catch(() => {});
        if (await firstVisible.isVisible().catch(() => false)) {
          await firstVisible.click({ timeout: 10000 });
          found = true;
          break;
        }
      }
      await page.mouse.wheel(0, 700);
      await page.waitForTimeout(450);
    }

    if (!found && tab === "auto") {
      // Coba klik tab Community lalu cari lagi
      const communityBtn = page
        .getByRole("tab", { name: /Community/i })
        .or(page.getByRole("button", { name: /Community/i }))
        .or(page.getByText("Community", { exact: true }));
      if ((await communityBtn.count()) > 0) {
        await communityBtn.first().click().catch(() => {});
        await page.waitForTimeout(1000);
        for (let attempt = 0; attempt < 10; attempt++) {
          if ((await cardLocator.count()) > 0) {
            const firstVisible = cardLocator.first();
            await firstVisible.scrollIntoViewIfNeeded().catch(() => {});
            if (await firstVisible.isVisible().catch(() => false)) {
              await firstVisible.click({ timeout: 10000 });
              found = true;
              break;
            }
          }
          await page.mouse.wheel(0, 700);
          await page.waitForTimeout(450);
        }
      }
    }

    await page.waitForTimeout(1800);
    await page.evaluate(() => {
      window.name = "__flowToolsTab";
      (window as unknown as Record<string, unknown>).__flowToolsTab = true;
    }).catch(() => {});
    const frames = page.frames().map((f, idx) => ({ index: idx, url: f.url() }));

    return {
      content: [
        {
          type: "text",
          text: JSON.stringify(
            {
              opened: found,
              tool_name,
              current_url: page.url(),
              frames,
              note: found
                ? "Tool berhasil dibuka. Panggil 'flow_tools_inspect' untuk membaca elemen kontrol live (tombol, input, slider, canvas) sebelum menjalankan aksi."
                : "Kartu tool tidak ditemukan otomatis. Panggil 'flow_tools_inspect' untuk melihat halaman Tools saat ini atau cari dengan nama persis yang tampil di layar.",
            },
            null,
            2
          ),
        },
      ],
    };
  }
);

// 3. Inspeksi DOM live (ariaSnapshot + canvas + sliders + file inputs)
server.tool(
  "flow_tools_inspect",
  "Memetakan struktur UI live (ariaSnapshot, iframe, canvas boundingBox, slider, dan input file) dari tool Google Flow yang sedang terbuka.",
  {
    frame_index: z
      .number()
      .int()
      .optional()
      .describe("Opsional: indeks frame (-1 untuk halaman utama, kosongkan untuk auto-detect iframe tool)"),
    max_chars: z.number().int().min(1000).max(40000).default(14000),
  },
  async ({ frame_index, max_chars }) => {
    const page = await getToolsPage(false);
    const target = resolveTargetFrame(page, frame_index);

    let aria = "";
    try {
      aria = await target.locator("body").ariaSnapshot();
    } catch (e) {
      aria = `Gagal mengambil ariaSnapshot: ${String(e)}`;
    }
    if (aria.length > max_chars) {
      aria = aria.slice(0, max_chars) + "\n... [dipotong karena terlalu panjang]";
    }

    const canvases = await target.evaluate(() => {
      return Array.from(document.querySelectorAll("canvas")).map((c, idx) => {
        const r = c.getBoundingClientRect();
        return {
          canvas_index: idx,
          width: Math.round(r.width),
          height: Math.round(r.height),
          x: Math.round(r.x),
          y: Math.round(r.y),
          visible: r.width > 10 && r.height > 10,
        };
      });
    });

    const sliders = await target.evaluate(() => {
      return Array.from(document.querySelectorAll('input[type="range"]')).map((el, idx) => {
        const inp = el as HTMLInputElement;
        return {
          slider_index: idx,
          id: inp.id || null,
          aria_label: inp.getAttribute("aria-label"),
          min: inp.min,
          max: inp.max,
          step: inp.step,
          value: inp.value,
        };
      });
    });

    const fileInputs = await target.evaluate(() => {
      return Array.from(document.querySelectorAll('input[type="file"]')).length;
    });

    const frames = page.frames().map((f, idx) => ({ index: idx, url: f.url() }));

    return {
      content: [
        {
          type: "text",
          text: JSON.stringify(
            {
              url: page.url(),
              frames,
              canvases,
              sliders,
              file_inputs_count: fileInputs,
              aria_snapshot: aria,
            },
            null,
            2
          ),
        },
      ],
    };
  }
);

// 4. Eksekutor aksi UI berurutan
server.tool(
  "flow_tools_act",
  "Menjalankan rangkaian aksi UI (klik, isi prompt, atur slider, upload file, tunggu hasil) di tool Flow yang sedang terbuka.",
  {
    steps: z.array(StepSchema).min(1),
    frame_index: z.number().int().optional(),
  },
  async ({ steps, frame_index }) => {
    const page = await getToolsPage(false);
    const target = resolveTargetFrame(page, frame_index);
    const logs = await runUiSteps(page, target, steps);
    return {
      content: [{ type: "text", text: logs.join("\n") }],
    };
  }
);

// 5. Helper menggambar di kanvas & orbit 3D/360
server.tool(
  "flow_tools_draw",
  "Menggambar sketsa/masking (normalized_points 0..1) atau menggeser kamera 3D/360/timeline di atas elemen <canvas> Flow Tools.",
  {
    mode: z.enum(["strokes", "orbit_drag", "drag_line"]),
    canvas_index: z.number().int().min(0).optional(),
    frame_index: z.number().int().optional(),
    strokes: z
      .array(
        z.object({
          normalized_points: z.array(z.tuple([z.number().min(0).max(1), z.number().min(0).max(1)])).min(2),
        })
      )
      .optional(),
    orbit_delta: z
      .object({
        delta_x_norm: z.number().min(-0.9).max(0.9),
        delta_y_norm: z.number().min(-0.9).max(0.9),
      })
      .optional(),
    drag_line: z
      .object({
        from: z.tuple([z.number().min(0).max(1), z.number().min(0).max(1)]),
        to: z.tuple([z.number().min(0).max(1), z.number().min(0).max(1)]),
      })
      .optional(),
  },
  async ({ mode, canvas_index, frame_index, strokes, orbit_delta, drag_line }) => {
    const page = await getToolsPage(false);
    const target = resolveTargetFrame(page, frame_index);
    await page.bringToFront();

    const canvases = target.locator("canvas");
    const count = await canvases.count();
    if (count === 0) {
      throw new Error("Tidak ada elemen <canvas> ditemukan di frame aktif.");
    }

    let chosenIndex = canvas_index ?? 0;
    if (canvas_index === undefined) {
      let maxArea = 0;
      for (let i = 0; i < count; i++) {
        const b = await canvases.nth(i).boundingBox();
        if (b && b.width * b.height > maxArea) {
          maxArea = b.width * b.height;
          chosenIndex = i;
        }
      }
    }

    const box = await canvases.nth(chosenIndex).boundingBox();
    if (!box || box.width < 10 || box.height < 10) {
      throw new Error(`Canvas indeks ${chosenIndex} tidak terlihat atau terlalu kecil.`);
    }

    const toPx = (nx: number, ny: number) => ({
      x: box.x + nx * box.width,
      y: box.y + ny * box.height,
    });

    if (mode === "strokes" && strokes) {
      for (const stroke of strokes) {
        const pts = stroke.normalized_points.map(([nx, ny]) => toPx(nx, ny));
        await page.mouse.move(pts[0].x, pts[0].y);
        await page.mouse.down();
        for (let i = 1; i < pts.length; i++) {
          await page.mouse.move(pts[i].x, pts[i].y, { steps: 10 });
        }
        await page.mouse.up();
        await page.waitForTimeout(120);
      }
      return {
        content: [{ type: "text", text: `Berhasil menggambar ${strokes.length} goresan di canvas[${chosenIndex}].` }],
      };
    }

    if (mode === "orbit_drag" && orbit_delta) {
      const start = toPx(0.5, 0.5);
      const end = toPx(0.5 + orbit_delta.delta_x_norm * 0.5, 0.5 + orbit_delta.delta_y_norm * 0.5);
      await page.mouse.move(start.x, start.y);
      await page.mouse.down();
      await page.mouse.move(end.x, end.y, { steps: 15 });
      await page.mouse.up();
      return {
        content: [{ type: "text", text: `Berhasil drag orbit 3D/360 di canvas[${chosenIndex}].` }],
      };
    }

    if (mode === "drag_line" && drag_line) {
      const start = toPx(drag_line.from[0], drag_line.from[1]);
      const end = toPx(drag_line.to[0], drag_line.to[1]);
      await page.mouse.move(start.x, start.y);
      await page.mouse.down();
      await page.mouse.move(end.x, end.y, { steps: 15 });
      await page.mouse.up();
      return {
        content: [{ type: "text", text: `Berhasil drag garis di canvas[${chosenIndex}].` }],
      };
    }

    throw new Error("Parameter mode dan data koordinat tidak cocok.");
  }
);

// 6. Simpan hasil ke Flow Gallery dan/atau Download ke ~/flow-mcp-out/tools/
server.tool(
  "flow_tools_collect",
  "Menyimpan output tool ke Flow Gallery dan/atau mengunduh hasilnya ke folder ~/flow-mcp-out/tools/ agar bisa dipakai ulang oleh flow-mcp.",
  {
    save_button_name: z.string().optional().describe("Nama tombol Save ke Flow Gallery, mis. 'Save to Gallery'"),
    download_button_name: z.string().optional().describe("Nama tombol Download/Export, mis. 'Download' atau 'Export'"),
    output_alias: z.string().optional().describe("Nama file lokal yang diinginkan tanpa ekstensi"),
    frame_index: z.number().int().optional(),
  },
  async ({ save_button_name, download_button_name, output_alias, frame_index }) => {
    const page = await getToolsPage(false);
    const target = resolveTargetFrame(page, frame_index);
    await page.bringToFront();

    const result: Record<string, unknown> = {};

    if (save_button_name) {
      const saveBtn = target
        .getByRole("button", { name: save_button_name, exact: false })
        .or(target.getByText(save_button_name, { exact: false }))
        .first();
      await saveBtn.click({ timeout: 15000 });
      await page.waitForTimeout(1500);
      result.saved_to_gallery = true;
    }

    if (download_button_name) {
      const dlBtn = target
        .getByRole("button", { name: download_button_name, exact: false })
        .or(target.getByText(download_button_name, { exact: false }))
        .first();
      const [download] = await Promise.all([
        page.waitForEvent("download", { timeout: 30000 }),
        dlBtn.click({ timeout: 15000 }),
      ]);
      const suggested = download.suggestedFilename() || "output.bin";
      const ext = path.extname(suggested) || ".bin";
      const safeName = (output_alias ?? path.basename(suggested, ext)).replace(/[^a-zA-Z0-9_-]+/g, "_");
      const finalPath = path.join(TOOLS_OUTPUT_DIR, `${safeName}-${Date.now()}${ext}`);
      await download.saveAs(finalPath);
      result.downloaded_path = finalPath;
    }

    return {
      content: [{ type: "text", text: JSON.stringify(result, null, 2) }],
    };
  }
);

// 7. Recipe Cache (Simpan & jalankan ulang resep selector yang sudah terbukti berhasil)
server.tool(
  "flow_tools_recipe_save",
  "Menyimpan resep langkah UI (dengan variabel {{nama_var}}) ke ~/.flow-mcp/tool-recipes/<tool_id>.json agar pemakaian berikutnya instan.",
  {
    tool_id: z.string().regex(/^[a-z0-9_-]+$/),
    tool_name: z.string(),
    tab: z.enum(["Templates", "Community", "My Tools", "auto"]).default("auto"),
    frame_index: z.number().int().optional(),
    steps: z.array(StepSchema).min(1),
    notes: z.string().optional(),
  },
  async (args) => {
    const filePath = path.join(RECIPES_DIR, `${args.tool_id}.json`);
    fs.writeFileSync(filePath, JSON.stringify(args, null, 2), "utf-8");
    return {
      content: [{ type: "text", text: `Resep '${args.tool_id}' disimpan ke ${filePath}` }],
    };
  }
);

server.tool(
  "flow_tools_recipe_list",
  "Melihat daftar resep tool Google Flow yang sudah terkalibrasi dan tersimpan di komputer ini.",
  {},
  async () => {
    const files = fs.readdirSync(RECIPES_DIR).filter((f) => f.endsWith(".json"));
    const recipes = files.map((f) => {
      const data = JSON.parse(fs.readFileSync(path.join(RECIPES_DIR, f), "utf-8"));
      return {
        tool_id: data.tool_id,
        tool_name: data.tool_name,
        tab: data.tab,
        steps_count: Array.isArray(data.steps) ? data.steps.length : 0,
      };
    });
    return {
      content: [{ type: "text", text: JSON.stringify(recipes, null, 2) }],
    };
  }
);

server.tool(
  "flow_tools_recipe_run",
  "Menjalankan resep tool yang sudah tersimpan dengan menyuntikkan nilai variabel {{...}}.",
  {
    tool_id: z.string().regex(/^[a-z0-9_-]+$/),
    variables: z.record(z.string()).default({}),
    open_tool_first: z.boolean().default(true),
  },
  async ({ tool_id, variables, open_tool_first }) => {
    const filePath = path.join(RECIPES_DIR, `${tool_id}.json`);
    if (!fs.existsSync(filePath)) {
      throw new Error(
        `Resep '${tool_id}' belum ada. Gunakan flow_tools_open -> flow_tools_inspect -> flow_tools_act terlebih dahulu, lalu simpan dengan flow_tools_recipe_save.`
      );
    }
    const recipe = JSON.parse(fs.readFileSync(filePath, "utf-8")) as {
      tool_name: string;
      frame_index?: number;
      steps: UiStep[];
    };

    const page = await getToolsPage(true);
    if (open_tool_first) {
      await page.bringToFront();
      const card = page.getByText(recipe.tool_name, { exact: true }).first();
      if ((await card.count()) === 0) {
        const toolsNav = page.getByText("Tools", { exact: true }).first();
        if ((await toolsNav.count()) > 0) {
          await toolsNav.click().catch(() => {});
          await page.waitForTimeout(1000);
        }
      }
      if ((await card.count()) > 0) {
        await card.scrollIntoViewIfNeeded().catch(() => {});
        await card.click({ timeout: 10000 });
        await page.waitForTimeout(1500);
      }
    }

    const hydratedSteps = interpolateTemplate(recipe.steps, variables);
    const target = resolveTargetFrame(page, recipe.frame_index);
    const logs = await runUiSteps(page, target, hydratedSteps);

    return {
      content: [{ type: "text", text: logs.join("\n") }],
    };
  }
);

async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

main().catch((err) => {
  console.error("flow-tools-mcp fatal error:", err);
  process.exit(1);
});
