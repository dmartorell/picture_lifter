import { GitClient } from "./git.js";
import { GitHubClient } from "./github.js";
import { PiClient } from "./pi.js";
import { Runner } from "./runner.js";

export async function runCli(args = process.argv.slice(2), output: (line: string) => void = console.log): Promise<number> {
  if (args.includes("--help") || args.includes("-h")) {
    output("overnight: process one ready GitHub issue with Pi\nUsage: npm run overnight");
    return 0;
  }
  try {
    const repositoryPath = process.cwd();
    await new Runner(new GitHubClient(), new GitClient(repositoryPath), new PiClient()).run();
    return 0;
  } catch (error) {
    console.error(`overnight runner infrastructure failure: ${error instanceof Error ? error.message : String(error)}`);
    return 1;
  }
}

if (import.meta.url === `file://${process.argv[1]}`) {
  process.exitCode = await runCli();
}
