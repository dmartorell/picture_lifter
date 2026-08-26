import { mkdtemp, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { expect, it } from "vitest";
import { FileStateStore } from "../../src/overnight/state.js";

it("atomically saves and loads runner state", async () => {
  const directory = await mkdtemp(join(tmpdir(), "overnight-state-"));
  const store = new FileStateStore(directory);
  const state = { activeIssueNumber: 4, issues: { "4": { outcome: "running" as const, attempts: [] } } };
  await store.save(state);
  await expect(store.load()).resolves.toEqual(state);
  await expect(readFile(join(directory, "state.json.tmp"))).rejects.toThrow();
});
