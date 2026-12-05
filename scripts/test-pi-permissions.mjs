// Send tool-call events to the installed permission extension. No tool, model,
// user config, or installer runs. The package is optional (not installed in CI).
import assert from "node:assert/strict";
import { existsSync, mkdirSync, readFileSync, realpathSync, symlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { PI_PACKAGE_DIR } from "./lib/pi-package-dir.mjs";

const [home, extensionDir] = process.argv.slice(2);
const physicalHome = realpathSync.native(home);
const agentDir = join(home, ".pi/agent");
assert.equal(process.env.HOME, home, "preserve the smoke test's HOME alias");
assert.notEqual(home, physicalHome, "use both HOME spellings in the fixture");
assert.equal(process.env.PI_CODING_AGENT_DIR, agentDir);
const { permission } = JSON.parse(readFileSync(join(agentDir, "extensions/pi-permission-system/config.json"), "utf8"));
assert.equal(permission["*"], "ask");
assert.equal(permission.external_directory_read, "ask", "outside reads need canonical containment or approval");
// The extension resolves one winning rule across all path spellings. Keep
// these deny-only (apart from the write fallback) until it can exempt targets
// independently of their aliases. Check this even without the npm package.
for (const [pattern, decision] of Object.entries(permission.path_read)) {
	assert.equal(decision, "deny", `path_read ${pattern} must not override a deny`);
}
for (const [pattern, decision] of Object.entries(permission.path_write)) {
	assert.equal(decision, pattern === "*" ? "ask" : "deny", `path_write ${pattern} must not override a deny`);
}
for (const location of [".ssh", ".ssh/*", ".pi/agent/auth.json", ".pi/agent/mcp-oauth", ".pi/agent/mcp-oauth/*", ".zsh/secrets.zsh"]) {
	for (const root of ["~", physicalHome]) {
		const pattern = join(root, location);
		assert.equal(permission.path_read[pattern], "deny", `missing read deny for ${pattern}`);
		assert.equal(permission.path_write[pattern], "deny", `missing write deny for ${pattern}`);
	}
}
const worktreeGitArgs = [
	"--no-optional-locks -c core.fsmonitor=false status",
	"--no-optional-locks -c core.fsmonitor=false status --short",
	"--no-pager --no-optional-locks -c core.fsmonitor=false diff --no-ext-diff --no-textconv",
];
const stagedDiffArgs = "--no-pager --no-optional-locks -c core.fsmonitor=false diff --no-ext-diff --no-textconv --cached";
const readOnlyGitArgs = [stagedDiffArgs, "--no-pager log --oneline -10"];
const offlineGit = (args) => `git --no-lazy-fetch ${args}`;
const allowedGit = readOnlyGitArgs.map(offlineGit);
const askingGit = [
	...worktreeGitArgs.map(offlineGit), // Worktree inspection can run clean filters even offline.
	...[...worktreeGitArgs, ...readOnlyGitArgs].map((args) => `git ${args}`),
];
const bashAllows = Object.keys(permission.bash).filter((command) => permission.bash[command] === "allow");
assert.deepEqual(bashAllows.sort(), [...allowedGit].sort(), "only offline staged diff and log are allowed");

const manifest = join(extensionDir, "package.json");
if (!existsSync(manifest) || !existsSync(join(PI_PACKAGE_DIR, "dist/index.js"))) {
	console.log("  ok  Pi permission policy installed; behavior checks skipped (Pi or extension not installed)");
	process.exit(0);
}
const { pi: { extensions: [entry] }, version } = JSON.parse(readFileSync(manifest, "utf8"));
const { createEventBus, SessionManager } = await import(pathToFileURL(join(PI_PACKAGE_DIR, "dist/index.js")));
const { loadExtensions } = await import(pathToFileURL(join(PI_PACKAGE_DIR, "dist/core/extensions/loader.js")));
const cwd = join(physicalHome, "permission-fixtures/project");
const outside = join(home, "permission-fixtures/other");
const skill = join(home, ".agents/skills/code-review"); // real symlink made by apply
const credentialFiles = [
	".ssh/custom-key", ".zsh/secrets.zsh", ".pi/agent/auth.json", ".pi/agent/mcp-oauth/provider/token.json",
];
for (const dir of [cwd, outside, join(home, ".ssh"), join(agentDir, "mcp-oauth/provider")]) {
	mkdirSync(dir, { recursive: true });
}
for (const file of [join(cwd, "notes.md"), join(cwd, ".env.local"), join(cwd, ".env.example"),
	join(outside, "notes.md"), join(home, ".ssh/custom-key.pub"), join(skill, "reference.md"),
	...credentialFiles.map((file) => join(home, file))]) {
	writeFileSync(file, "fake fixture\n");
}
symlinkSync(join(outside, "notes.md"), join(cwd, "outside-link"));
symlinkSync(join(home, ".ssh/custom-key"), join(cwd, "key-link"));

const events = createEventBus();
const decisions = [];
events.on("permissions:decision", (decision) => decisions.push(decision));
const { extensions, errors, runtime } = await loadExtensions([join(extensionDir, entry)], cwd, events);
assert.deepEqual(errors, []);
assert.equal(extensions.length, 1);
const { handlers } = extensions[0];
const tools = ["read", "write", "edit", "grep", "find", "ls", "bash", "Agent"];
runtime.getAllTools = () => tools.map((name) => ({ name }));
runtime.getActiveTools = () => tools;
runtime.setActiveTools = () => {};
const ctx = {
	cwd, hasUI: false, isProjectTrusted: () => true,
	ui: { setStatus() {} },
	sessionManager: SessionManager.inMemory(cwd),
};
const emit = async (type, input = {}) => {
	const callbacks = handlers.get(type);
	assert.equal(callbacks?.length, 1, `missing ${type} hook`);
	return await callbacks[0]({ type, ...input }, ctx);
};

await emit("session_start", { reason: "startup" });
try {
	const stagedDiff = offlineGit(stagedDiffArgs);
	const cases = [
		["allow", "read", { path: "notes.md" }],
		["allow", "grep", { path: ".", pattern: "fixture" }],
		["allow", "find", { path: ".", pattern: "*.md" }],
		["allow", "ls", {}],
		["allow", "read", { path: join(skill, "SKILL.md") }],
		["allow", "read", { path: join(skill, "reference.md") }],
		["allow", "read", { path: realpathSync.native(join(skill, "reference.md")) }],
		...allowedGit.map((command) => ["allow", "bash", { command }]),
		...askingGit.map((command) => ["ask", "bash", { command }]),
		["ask", "write", { path: "new.md", content: "new" }],
		["ask", "edit", { path: "notes.md", edits: [{ oldText: "fake", newText: "new" }] }],
		["ask", "write", { path: join(skill, "reference.md"), content: "new" }],
		["ask", "read", { path: "outside-link" }],
		["ask", "write", { path: join(outside, "notes.md"), content: "new" }],
		["ask", "read", { path: join(home, "gh/skills/skills/in-progress/not-selected/SKILL.md") }],
		["ask", "bash", { command: `${stagedDiff} > report.txt` }],
		["ask", "bash", { command: `${stagedDiff} && git add notes.md` }],
		["ask", "bash", { command: "git push" }],
		["ask", "bash", { command: "chezmoi apply" }],
		["ask", "bash", { command: "npm test" }],
		["ask", "Agent", { task: "inspect" }],
		["deny", "read", { path: ".env.example" }],
		["deny", "write", { path: ".env.example", content: "new" }],
		["deny", "read", { path: join(home, ".ssh/custom-key.pub") }],
		["deny", "write", { path: join(home, ".ssh/custom-key.pub"), content: "new" }],
		["deny", "read", { path: ".env.local" }],
		["deny", "edit", { path: ".env.local", edits: [{ oldText: "fake", newText: "new" }] }],
		["deny", "bash", { command: "head .env.local" }],
		...credentialFiles.flatMap((file) => [home, physicalHome].flatMap((root) => [
			["deny", "read", { path: join(root, file) }],
			["deny", "write", { path: join(root, file), content: "new" }],
		])),
		["deny", "read", { path: "key-link" }],
	];
	for (const [expected, toolName, input] of cases) {
		const label = `${toolName} ${JSON.stringify(input)}`;
		decisions.length = 0;
		const result = await emit("tool_call", { toolName, input, toolCallId: "policy-fixture" });
		assert.equal(Boolean(result?.block), expected !== "allow", `${label}: ${JSON.stringify(result)}`);
		if (expected !== "allow") {
			// Without a UI, asks block instead of prompting; distinguish that
			// from a non-overridable policy deny via the extension's event.
			assert.equal(decisions.at(-1)?.resolution,
				expected === "ask" ? "confirmation_unavailable" : "policy_deny", label);
		}
	}
	assert.deepEqual(await emit("input", { text: "/skill:code-review" }), { action: "continue" });
	console.log(`  ok  Pi permission decisions (${cases.length} tool calls and skill selection, extension ${version})`);
} finally {
	await emit("session_shutdown");
}
