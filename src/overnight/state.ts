import { mkdir, readFile, rename, writeFile } from "node:fs/promises";
import { join } from "node:path";
import type { RunnerState } from "./types.js";

export class FileStateStore {
  private readonly file: string;
  constructor(directory = ".overnight-runner") { this.file = join(directory, "state.json"); }
  async load(): Promise<RunnerState> {
    try { return JSON.parse(await readFile(this.file, "utf8")) as RunnerState; }
    catch (error) { if ((error as NodeJS.ErrnoException).code === "ENOENT") return { issues: {} }; throw error; }
  }
  async save(state: RunnerState): Promise<void> {
    await mkdir(join(this.file, ".."), { recursive: true });
    const temporary = `${this.file}.tmp`;
    await writeFile(temporary, `${JSON.stringify(state, null, 2)}\n`, "utf8");
    await rename(temporary, this.file);
  }
}
