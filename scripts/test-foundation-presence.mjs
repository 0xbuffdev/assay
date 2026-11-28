import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cp, mkdtemp, rename, rm, symlink } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const files = [
  "tests/conformance.test.ts",
  "tests/adversarial.test.ts",
  "tests/resources.test.ts",
  "tests/expanded-conformance.test.ts",
  "tests/expanded-resources.test.ts",
  "tests/consumer/consumer.mjs",
  "tests/consumer/consumer.ts.txt",
  "tests/consumer/version-vectors.mjs",
  "tests/consumer/standalone-assessments.mjs",
];

// Probe an isolated copy, not the maintainer's working tree.
const workspace = await mkdtemp(path.join(tmpdir(), "assay-presence-"));
try {
  for (const entry of [
    ".github",
    "docs",
    "scripts",
    "src",
    "tests",
    "AGENTS.md",
    "README.md",
    "LICENSE",
    "COPYRIGHT.md",
    "CONTRIBUTING.md",
    "CODE_OF_CONDUCT.md",
    "SECURITY.md",
    "CHANGELOG.md",
    "package.json",
    "pnpm-lock.yaml",
    "biome.json",
    "tsconfig.json",
    "tsconfig.build.json",
    "tsdown.config.ts",
    "vitest.config.ts",
  ]) {
    await cp(path.join(root, entry), path.join(workspace, entry), { recursive: true });
  }
  // Only the installed authoring toolchain is shared; the guard reads copied sources.
  await symlink(path.join(root, "node_modules"), path.join(workspace, "node_modules"), "junction");

  const foundation = () => {
    const result = spawnSync(process.execPath, ["scripts/check-foundation.mjs"], {
      cwd: workspace,
      encoding: "utf8",
    });
    assert.ifError(result.error);
    return result;
  };

  const baseline = foundation();
  assert.equal(baseline.status, 0, baseline.stderr);
  for (const file of files) {
    const original = path.join(workspace, file);
    const hidden = `${original}.presence-probe`;
    await rename(original, hidden);
    try {
      const result = foundation();
      assert.equal(result.status, 1, `Missing suite must fail: ${file}`);
      assert.ok(result.stderr.includes(`Missing required file: ${file}`), result.stderr);
    } finally {
      await rename(hidden, original);
    }
  }
  assert.equal(foundation().status, 0, "Foundation must pass after restoring all fixtures");
  console.log("Mandatory suite and consumer fixture omission probes passed");
} finally {
  await rm(workspace, { recursive: true, force: true });
}
