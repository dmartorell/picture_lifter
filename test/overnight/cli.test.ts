import { expect, it } from "vitest";
import { runCli } from "../../src/overnight/cli.js";

it("handles help without invoking GitHub", async () => {
  const output: string[] = [];
  await expect(runCli(["--help"], (line) => output.push(line))).resolves.toBe(0);
  expect(output.join(" ")).toContain("overnight");
});
