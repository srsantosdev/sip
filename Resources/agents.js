// Instala ou remove os hooks do Sip nas ferramentas encontradas.
// Uso: osascript -l JavaScript agents.js install|uninstall <home>
// Só mexe em entradas que contêm MARK. Faz backup antes de alterar arquivos do usuário.
ObjC.import("Foundation");

const MARK = ".sip/sip-hook";
const fm = $.NSFileManager.defaultManager;
const command = (action) => `[ ! -x "$HOME/${MARK}" ] || "$HOME/${MARK}" ${action}`;

const exists = (path) => fm.fileExistsAtPath($(path));
const read = (path) => {
  const text = $.NSString.stringWithContentsOfFileEncodingError($(path), $.NSUTF8StringEncoding, null);
  if (text.isNil()) throw new Error("não foi possível ler " + path);
  return text.js;
};
function write(path, text) {
  const mode = exists(path) ? fm.attributesOfItemAtPathError($(path), null).objectForKey($("NSFilePosixPermissions")) : null;
  fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError($($(path).stringByDeletingLastPathComponent), true, $(), null);
  if (!$(text).writeToFileAtomicallyEncodingError($(path), true, $.NSUTF8StringEncoding, null)) {
    throw new Error("não foi possível gravar " + path);
  }
  if (mode) fm.setAttributesOfItemAtPathError($({ NSFilePosixPermissions: mode }), $(path), null);
}
function remove(path) {
  if (exists(path)) fm.removeItemAtPathError($(path), null);
}

// events: { NomeDoEvento: "start" | "touch" | "stop" }
const entries = (events, make) => Object.keys(events).map((name) => [name, make(command(events[name]))]);
const nested = (cmd) => ({ hooks: [{ type: "command", command: cmd, timeout: 5 }] });
const flat = (cmd) => ({ command: cmd });

function merge(rawPath, install, list, initial) {
  const path = $(rawPath).stringByResolvingSymlinksInPath.js;
  if (!exists(path) && !install) return;
  const before = exists(path) ? read(path) : null;
  const config = before && before.trim() ? JSON.parse(before) : initial;
  const hooks = config.hooks || {};

  for (const name of Object.keys(hooks)) {
    if (!Array.isArray(hooks[name])) throw new Error("formato inesperado em " + path);
    const kept = hooks[name].filter((entry) => !JSON.stringify(entry).includes(MARK));
    if (kept.length === hooks[name].length) continue;
    if (kept.length) hooks[name] = kept;
    else delete hooks[name];
  }
  if (install) {
    // Sempre no fim, para não deslocar os hooks que já existem.
    for (const [name, entry] of list) (hooks[name] = hooks[name] || []).push(entry);
    config.hooks = hooks;
  }

  const indent = (before && (before.match(/^([ \t]+)"/m) || [])[1]) || "  ";
  const after = JSON.stringify(config, null, indent) + (before === null || before.endsWith("\n") ? "\n" : "");
  if (after === before) return;
  if (before !== null) {
    const backup = path + ".sip-backup-" + new Date().toISOString().replace(/[:.]/g, "-");
    if (!fm.copyItemAtPathToPathError($(path), $(backup), null)) throw new Error("não foi possível criar o backup de " + path);
  }
  write(path, after);
}

const own = (path, install, text) => (install ? write(path, text) : remove(path));

const CLAUDE = {
  UserPromptSubmit: "start", PostToolUse: "touch",
  Stop: "stop", StopFailure: "stop", Interrupt: "stop", SessionEnd: "stop",
};
const CODEX = { UserPromptSubmit: "start", PostToolUse: "touch", Stop: "stop", Interrupt: "stop" };
const CURSOR = { beforeSubmitPrompt: "start", postToolUse: "touch", stop: "stop", sessionEnd: "stop" };
const GROK = {
  UserPromptSubmit: "start", PostToolUse: "touch", Stop: "stop", StopFailure: "stop", SessionEnd: "stop",
};

const OPENCODE = `// Gerado pelo Sip: avisa quando uma tarefa começa e termina.
import { mkdirSync, renameSync, rmSync, utimesSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const dir = join(process.env.HOME || homedir(), ".sip", "sessions");
const active = new Set();
const name = (id) => String(id).replace(/[^A-Za-z0-9]/g, "-").slice(0, 100);

function signal(id, running) {
  if (!id) return;
  const file = join(dir, name(id));
  try {
    if (!running) {
      active.delete(id);
      rmSync(file, { force: true });
    } else if (active.has(id)) {
      utimesSync(file, new Date(), new Date());
    } else {
      active.add(id);
      mkdirSync(dir, { recursive: true });
      const temp = join(dir, "." + name(id) + "." + process.pid);
      writeFileSync(temp, process.pid + " " + Date.now() / 1000);
      renameSync(temp, file);
    }
  } catch {
    active.delete(id); // recria no próximo sinal
  }
}

function handle(type, data) {
  const id = data?.sessionID;
  if (type === "session.status") signal(id, data.status?.type !== "idle");
  else if (type === "session.execution.started") signal(id, true);
  else if (/^session\\.(idle|error|execution\\.(succeeded|failed|interrupted))$/.test(type)) signal(id, false);
  else if (type === "session.deleted") signal(id ?? data?.info?.id, false);
  else if (active.has(id) && /tool|message\\.part\\.updated/.test(type)) signal(id, true);
}

export default {
  id: "sip",
  // OpenCode 1
  server: async () => ({ event: async ({ event }) => handle(event.type, event.properties) }),
  // OpenCode 2
  setup: async (ctx) => {
    if (typeof ctx?.event?.subscribe !== "function") return async () => {};
    const controller = new AbortController();
    (async () => {
      for await (const event of ctx.event.subscribe({ signal: controller.signal })) handle(event.type, event.data);
    })().catch(() => {});
    return async () => controller.abort();
  },
};
`;

function run([action, home]) {
  const install = action === "install";
  const tools = [
    ["Claude Code", ".claude", (d) => merge(d + "/settings.json", install, entries(CLAUDE, nested), {})],
    ["Codex", ".codex", (d) => merge(d + "/hooks.json", install, entries(CODEX, nested), {})],
    ["Cursor", ".cursor", (d) => merge(d + "/hooks.json", install, entries(CURSOR, flat), { version: 1 })],
    ["OpenCode", ".config/opencode", (d) => own(d + "/plugins/sip.js", install, OPENCODE)],
    ["Grok Build", ".grok", (d) => own(d + "/hooks/sip.json", install,
      JSON.stringify({ hooks: Object.fromEntries(entries(GROK, (cmd) => [nested(cmd)])) }, null, 2) + "\n")],
  ];
  const result = { ok: [], failed: [] };
  for (const [name, dir, apply] of tools) {
    if (!exists(home + "/" + dir)) continue;
    try {
      apply(home + "/" + dir);
      result.ok.push(name);
    } catch (error) {
      result.failed.push(name + ": " + error.message);
    }
  }
  return JSON.stringify(result);
}
