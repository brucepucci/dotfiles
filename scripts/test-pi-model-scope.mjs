// Check the rendered defaults, then exercise Pi's resolver without credentials or network.
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { PI_PACKAGE_DIR } from "./lib/pi-package-dir.mjs";

const settings = JSON.parse(readFileSync(process.argv[2], "utf8"));
const provider = "openrouter";
const expected = [
  ["mistralai/mistral-5-flash", "max"],
  ["openai/gpt-6.2-sol", "medium"],
  ["anthropic/claude-opus-5.6", "high"],
];
assert.equal(settings.defaultProvider, provider);
assert.equal(settings.defaultModel, expected[0][0]);
assert.equal(settings.defaultThinkingLevel, "medium");
assert.deepEqual(settings.enabledModels, expected.map(([id, level]) =>
  `${provider}/${id.slice(0, -1)}[${id.at(-1)}]:${level}`));

const modulePath = join(PI_PACKAGE_DIR, "dist/core/model-resolver.js");
if (!existsSync(modulePath)) {
  console.log("SKIP: Pi resolver not installed; rendered model settings checked");
  process.exit(0);
}
const { resolveModelScopeFromModels } = await import(pathToFileURL(modulePath).href);
const models = expected.flatMap(([id]) => [id, `${id}:batch`])
  .map((id) => ({ provider, id, name: id }));
const resolve = (available) => resolveModelScopeFromModels(settings.enabledModels, available)
  .scopedModels.map(({ model, thinkingLevel }) => [model.id, thinkingLevel]);
assert.deepEqual(resolve(models), expected);
for (const [missing] of expected) {
  assert.deepEqual(resolve(models.filter(({ id }) => id !== missing)),
    expected.filter(([id]) => id !== missing), `${missing} must not fall back to a variant`);
}
console.log("PASS: Pi resolves the ordered scope and skips unavailable models");
