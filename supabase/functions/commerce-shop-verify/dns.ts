export type DnsAnswer = { type?: number; data?: string };

export function normalizeTxt(data: unknown): string {
  const raw = String(data || "").trim();
  if (!raw) return "";
  return raw.replace(/^"|"$/g, "").replace(/"\s+"/g, "");
}

export function hasExactTxt(answers: unknown, expected: string): boolean {
  if (!expected) return false;
  if (!Array.isArray(answers)) return false;
  return (answers as DnsAnswer[]).some((answer) =>
    Number(answer?.type) === 16 && normalizeTxt(answer?.data) === expected
  );
}
