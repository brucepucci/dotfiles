// Check the rendered defaults, then exercise Pi offline with a dummy key.
import assert from "node:assert/strict";
import { copyFileSync, existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { PI_PACKAGE_DIR } from "./lib/pi-package-dir.mjs";

const settings = JSON.parse(readFileSync(process.argv[2], "utf8"));
const provider = "openrouter";
const expected = [
  ["deepseek/deepseek-v4.1-flash-1214", "max"],
  ["openai/gpt-6.2-sol", "medium"],
  ["anthropic/claude-opus-5.6", "high"],
];
assert.equal(settings.defaultProvider, provider);
assert.equal(settings.defaultModel, expected[0][0]);
assert.equal(settings.defaultThinkingLevel, "max");
assert.deepEqual(settings.enabledModels, expected.map(([id, level]) =>
  `${provider}/${id.slice(0, -1)}[${id.at(-1)}]:${level}`));

if (!existsSync(join(PI_PACKAGE_DIR, "package.json"))) {
  console.log("SKIP: Pi not installed; rendered model settings checked");
  process.exit(0);
}
const { resolveModelScopeFromModels } = await import(
  pathToFileURL(join(PI_PACKAGE_DIR, "dist/core/model-resolver.js")).href);
const { RpcClient } = await import(
  pathToFileURL(join(PI_PACKAGE_DIR, "dist/modes/rpc/rpc-client.js")).href);
const models = expected.flatMap(([id]) => [id, `${id}:batch`])
  .map((id) => ({ provider, id, name: id }));
const scopeFrom = (available) => resolveModelScopeFromModels(settings.enabledModels, available)
  .scopedModels.map(({ model, thinkingLevel }) => [model.id, thinkingLevel]);
assert.deepEqual(scopeFrom(models), expected);
for (const [missing] of expected) {
  assert.deepEqual(scopeFrom(models.filter(({ id }) => id !== missing)),
    expected.filter(([id]) => id !== missing), `${missing} must not fall back to a variant`);
}
console.log("PASS: Pi resolves the ordered scope and skips unavailable models");

const home = mkdtempSync(join(tmpdir(), "pi-model-scope-"));
const pi = new RpcClient({
  cliPath: resolve(PI_PACKAGE_DIR, "dist/cli.js"),
  cwd: home,
  env: { HOME: home, OPENROUTER_API_KEY: "test-only" },
  args: ["--agent-dir", home, "--offline", "--no-session", "--no-approve", "--no-extensions", "--no-skills"],
});
try {
  copyFileSync(process.argv[2], join(home, "settings.json"));
  await pi.start();
  const check = (state, [id, level]) => {
    assert.equal(state?.model?.provider, provider);
    assert.equal(state.model.id, id);
    assert.equal(state.thinkingLevel, level, `effective thinking level for ${id}`);
  };
  check(await pi.getState(), expected[0]);
  for (const target of [...expected.slice(1), expected[0]]) {
    const state = await pi.cycleModel();
    assert.ok(state?.isScoped, "Pi must cycle within the configured scope");
    check(state, target);
  }
  console.log("PASS: Pi starts and cycles with the requested thinking levels");
} finally {
  await pi.stop();
  rmSync(home, { recursive: true, force: true });
}
