// Render both spellings: the extension expands ~ in rules but resolves
// symlinks and filesystem case only on the access side of the match.
import { realpathSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";

function canonicalPath(path) {
	try {
		return realpathSync.native(path);
	} catch (error) {
		// A fresh HOME may not have these stores yet. Match the gate's
		// resolution of the existing ancestor plus the missing tail.
		const parent = dirname(path);
		if (parent === path || !["ENOENT", "ENOTDIR"].includes(error.code)) throw error;
		return join(canonicalPath(parent), basename(path));
	}
}

const home = resolve(process.argv[2]);
const denies = new Set(["*.env", "*.env.*"]);
for (const [location, recursive] of [
	[".zsh/secrets.zsh", false],
	[".pi/agent/auth.json", false],
	[".pi/agent/mcp-oauth", true],
	[".ssh", true],
]) {
	for (const path of [`~/${location}`, canonicalPath(join(home, location))]) {
		if (/[*?]/.test(path)) throw new Error(`Pi credential path contains a wildcard: ${path}`);
		denies.add(path);
		if (recursive) denies.add(join(path, "*"));
	}
}
console.log(JSON.stringify([...denies]));
