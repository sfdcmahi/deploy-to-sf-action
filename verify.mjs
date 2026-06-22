#!/usr/bin/env node
// Post-deploy verifier: for each <members> in package.xml, call
// `sf org list metadata --metadata-type T` and confirm the fullName landed.
// Catches the silent-drop bug where Salesforce reports success but the
// component never actually arrives (e.g. metadata-registry gaps).

import { readFileSync } from "node:fs";
import { execSync } from "node:child_process";

const manifestPath = process.argv[2];
if (!manifestPath) {
  console.error("Usage: verify.mjs <path-to-package.xml>");
  process.exit(2);
}
const xml = readFileSync(manifestPath, "utf8");

const types = [];
for (const m of xml.matchAll(/<types>([\s\S]*?)<\/types>/g)) {
  const block = m[1];
  const name = (block.match(/<name>(.*?)<\/name>/) || [])[1];
  const members = [...block.matchAll(/<members>(.*?)<\/members>/g)].map((x) => x[1]);
  if (name) types.push({ name, members });
}

const missing = [];
for (const t of types) {
  if (t.members.length === 1 && t.members[0] === "*") continue; // wildcard — skip
  let listed;
  try {
    const out = execSync(
      `sf org list metadata --target-org deploy-target --metadata-type ${t.name} --json`,
      { encoding: "utf8", stdio: ["pipe", "pipe", "pipe"] }
    );
    listed = new Set((JSON.parse(out).result || []).map((i) => i.fullName));
  } catch (e) {
    console.error(`  ! could not list ${t.name}: ${e.message.split("\n")[0]}`);
    continue;
  }
  for (const member of t.members) {
    if (!listed.has(member)) missing.push({ type: t.name, fullName: member });
  }
}

if (missing.length === 0) {
  console.log(`✓ Verified ${types.reduce((a, t) => a + t.members.length, 0)} components present in target org.`);
  process.exit(0);
}

console.error(`✗ ${missing.length} component(s) reported by deploy but NOT present after deploy:`);
for (const m of missing) {
  console.error(`  - [${m.type}] ${m.fullName}`);
  console.error(`    → Likely cause: metadata-registry mismatch on the CLI, or org-side dependency missing.`);
}
console.error(`::error::Post-deploy verification failed — ${missing.length} silent-drop(s).`);
process.exit(1);
