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
const installed = readFileSync(join(agentDir, "extensions/pi-permission-system/config.json"), "utf8");
const source = new URL("../dot_pi/agent/extensions/private_pi-permission-system/config.json", import.meta.url);
assert.equal(installed, readFileSync(source, "utf8"), "policy must be installed without rendering");
const { permission } = JSON.parse(installed);
assert.equal(permission["*"], "ask");
assert.equal(permission.external_directory_read, "allow");
// Last matching pattern wins: put the write fallback before the shared denies.
assert.ok(Object.values(permission.path_read).every((action) => action === "deny"));
assert.deepEqual(Object.entries(permission.path_write), [["*", "ask"], ...Object.entries(permission.path_read)]);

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
const unselectedSkill = join(home, "gh/skills/skills/in-progress/not-selected/SKILL.md");
assert.ok(existsSync(unselectedSkill));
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
	const allowedShell = [
		"cat notes.md", `cat '${join(outside, "notes.md")}'`, "rg fixture .", `rg fixture '${outside}'`,
		"ls -la", "git status --short", "git diff", "git diff --cached", "git log --oneline -10",
	];
	const askingShell = [
		"cat notes.md > report.txt", `cat notes.md >> '${join(outside, "notes.md")}'`,
		"rm notes.md", "rm -rf .", "find . -name '*.md' -delete", "sed -i '' 's/fake/real/' notes.md",
		"rg --pre sh fixture .", "rg --pre=sh fixture .", "rg --hostname-bin=tool fixture .",
		"git diff --output=report.txt", "git log --output=report.txt", "git diff && git add notes.md",
		"git commit -m test", "git push", "chezmoi apply", "npm test",
	];
	const cases = [
		["allow", "read", { path: "notes.md" }],
		["allow", "read", { path: "outside-link" }],
		["allow", "grep", { path: outside, pattern: "fixture" }],
		["allow", "find", { path: outside, pattern: "*.md" }],
		["allow", "ls", { path: outside }],
		["allow", "read", { path: join(skill, "SKILL.md") }],
		["allow", "read", { path: join(skill, "reference.md") }],
		["allow", "read", { path: unselectedSkill }],
		...allowedShell.map((command) => ["allow", "bash", { command }]),
		...askingShell.map((command) => ["ask", "bash", { command }]),
		["ask", "write", { path: "new.md", content: "new" }],
		["ask", "edit", { path: "notes.md", edits: [{ oldText: "fake", newText: "new" }] }],
		["ask", "write", { path: join(skill, "reference.md"), content: "new" }],
		["ask", "write", { path: join(outside, "notes.md"), content: "new" }],
		["ask", "Agent", { task: "inspect" }],
		["deny", "read", { path: ".env.example" }],
		["deny", "write", { path: ".env.example", content: "new" }],
		["deny", "read", { path: join(home, ".ssh/custom-key.pub") }],
		["deny", "write", { path: join(home, ".ssh/custom-key.pub"), content: "new" }],
		["deny", "read", { path: ".env.local" }],
		["deny", "edit", { path: ".env.local", edits: [{ oldText: "fake", newText: "new" }] }],
		["deny", "bash", { command: "head .env.local" }],
		["deny", "bash", { command: "cat notes.md > .env.local" }],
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
