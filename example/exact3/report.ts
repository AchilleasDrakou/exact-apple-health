import { healthStatus } from "local/health";
import { WRITE } from "./samples";

export type Report = {
  passed: number;
  failed: number;
  skipped: number;
  lines: { id: string; text: string }[];
  cursor: string;
};

export const newReport = (): Report => ({ passed: 0, failed: 0, skipped: 0, lines: [], cursor: "" });

/** The words, or the status and its message when the call did not answer "ok". */
export function told(answer: { status: string; message: string | null }, words: () => string): string {
  return answer.status === "ok" ? words() : `${answer.status} (${answer.message ?? ""})`;
}

export const num = (n: number | null) => (n === null ? "no data" : String(Math.round(n * 1000) / 1000));

export async function check(
  report: Report,
  id: string,
  name: string,
  expected: string,
  got: () => Promise<string>,
): Promise<void> {
  let actual: string;
  try {
    actual = await got();
  } catch (error) {
    const { code, message } = error as { code?: string; message?: string };
    actual = `threw ${code ?? ""} ${message ?? String(error)}`;
  }
  const pass = actual === expected;
  if (pass) report.passed += 1;
  else report.failed += 1;
  report.lines.push({
    id: `line-${id}`,
    text: pass ? `pass ${name}: ${actual}` : `FAIL ${name}: expected ${expected}, got ${actual}`,
  });
}

export function skip(report: Report, id: string, name: string, why: string): void {
  report.skipped += 1;
  report.lines.push({ id: `line-${id}`, text: `skip ${name}: ${why}` });
}

export async function writable(): Promise<Set<string>> {
  const status = await healthStatus({ read: [], write: WRITE });
  return new Set(status.writes.filter(row => row.write === "granted").map(row => row.type));
}
