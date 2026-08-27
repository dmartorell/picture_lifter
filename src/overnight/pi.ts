import { randomUUID } from "node:crypto";
import { createAgentSession, SessionManager } from "@earendil-works/pi-coding-agent";
import type { PiAttemptInput, PiAttemptResult, PiPort } from "./types.js";

type Session = {
  subscribe(listener: (event: unknown) => void): () => void;
  prompt(text: string): Promise<void>;
  abort?(): Promise<void>;
  sessionManager?: { getSessionId(): string };
};
type Factory = (options: { cwd: string; sessionManager: SessionManager }) => Promise<{ session: Session }>;

export class PiClient implements PiPort {
  constructor(private readonly create: Factory = async (options) => createAgentSession(options) as unknown as Promise<{ session: Session }>) {}

  async runAttempt(input: PiAttemptInput): Promise<PiAttemptResult> {
    const { session } = await this.create({ cwd: input.worktree.path, sessionManager: SessionManager.create(input.worktree.path) });
    let cost = 0;
    let physicalValidationRequired = false;
    let aborted = false;
    const unsubscribe = session.subscribe((event) => {
      const value = event as { type?: string; message?: { usage?: { cost?: { total?: number } }; content?: unknown } };
      if (value.type !== "message_end") return;
      const amount = value.message?.usage?.cost?.total;
      if (typeof amount === "number") {
        cost += amount;
        if (!aborted && cost >= input.remainingBudget) {
          aborted = true;
          void session.abort?.();
        }
      }
      const text = JSON.stringify(value.message?.content ?? "");
      physicalValidationRequired ||= /PHYSICAL_VALIDATION_REQUIRED:\s*true/i.test(text);
    });
    let agentError: string | undefined;
    try {
      await session.prompt(buildPrompt(input));
    } catch (error) {
      agentError = error instanceof Error ? error.message : String(error);
    } finally {
      unsubscribe();
    }
    return {
      cost: Math.min(cost, input.remainingBudget),
      sessionId: session.sessionManager?.getSessionId() ?? randomUUID(),
      ...(agentError === undefined ? {} : { agentError }),
      physicalValidationRequired,
    };
  }
}

export function buildPrompt(input: PiAttemptInput): string {
  return `Implement GitHub issue #${input.issue.number}: ${input.issue.title}\n\nIssue body and acceptance criteria:\n${input.issue.body}\n\nWork autonomously in the assigned worktree. Run the repository tests and typecheck, fix failures, and commit the implementation. Your final response must contain exactly one line in this form: PHYSICAL_VALIDATION_REQUIRED: true or PHYSICAL_VALIDATION_REQUIRED: false. physical validation means simulator checks are insufficient.`;
}
