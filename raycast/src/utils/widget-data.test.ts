import type { SummaryUsageReport } from "../types/usage-types";
import type { BrimAgent } from "./brim-agents";
import {
  agentIconPath,
  currentTotals,
  dailyTotals,
  limitStatus,
  nextReset,
  tightestLimits,
  widgetLimits,
} from "./widget-data";

jest.mock("@raycast/api", () => ({ Color: {} }), { virtual: true });

const now = new Date(2026, 11, 17, 12);
const inHours = (hours: number) => new Date(now.getTime() + hours * 3600_000).toISOString();

const agent = (id: string, name: string, limits: [string, number | null, string | null][]): BrimAgent => ({
  id,
  name,
  plan: null,
  stale: false,
  limits: limits.map(([label, utilization, resetsAt]) => ({
    key: label.toLowerCase(),
    label,
    utilization,
    value: utilization === null ? "3 resets" : null,
    resetsAt,
    windowHours: 5,
  })),
});

const agents = [
  agent("codex@2", "ChatGPT · b@example.com", [["Session", 0, inHours(1)]]),
  agent("claude@1", "Claude · a@example.com", [
    ["Resets", null, null],
    ["Session", 11, inHours(3)],
    ["Weekly", 45, inHours(90)],
  ]),
];

describe("widget limits", () => {
  it("keeps the saved order, drops non-percent rows and hides the account", () => {
    expect(widgetLimits(agents).map(({ agent, label }) => `${agent} ${label}`)).toEqual([
      "ChatGPT Session",
      "Claude Session",
      "Claude Weekly",
    ]);
  });

  it("tells two accounts of one provider apart without the full address", () => {
    const two = [
      agent("claude@1", "Claude · a@example.com", [["Session", 1, null]]),
      agent("claude@2", "Claude · Work", [["Session", 2, null]]),
    ];
    expect(widgetLimits(two).map(({ agent }) => agent)).toEqual(["Claude · a", "Claude · Work"]);
  });

  it("picks each agent's most used limit in the agents' order", () => {
    expect(tightestLimits(agents).map(({ id }) => id)).toEqual(["codex@2:session", "claude@1:weekly"]);
  });

  it("counts down to the soonest reset of a limit in use", () => {
    expect(nextReset(widgetLimits(agents), now.getTime())?.id).toBe("claude@1:session");
    expect(nextReset(widgetLimits(agents), now.getTime() + 100 * 3600_000)).toBeUndefined();
  });

  it("sums up the limits in one status", () => {
    const limits = widgetLimits(agents);
    expect(limitStatus(limits, now)).toEqual({
      title: "All Limits Healthy",
      subtitle: "Highest is Claude Weekly at 45%",
    });
    const high = limits.map((limit, index) => ({ ...limit, percent: [100, 75, 10][index], resetsAt: null }));
    expect(limitStatus(high, now)).toEqual({ title: "ChatGPT Session Used Up", subtitle: "1 more running high" });
    expect(limitStatus(high.slice(1), now).title).toBe("Claude Session at 75%");
  });

  it("falls back to Brim's icon for an unknown agent", () => {
    expect(agentIconPath("claude")).toBe("agents/claude.svg");
    expect(agentIconPath("new")).toBe("extension-icon.png");
  });
});

describe("widget usage", () => {
  const row = { totalCost: 2, totalTokens: 10 };
  const report = {
    daily: [{ date: "2026-12-15", ...row }],
    weekly: [{ week: "2026-12-14", ...row }],
    monthly: [{ month: "2026-11", ...row }],
  } as unknown as SummaryUsageReport;

  it("never passes off an older period as the current one", () => {
    const { today, week, month } = currentTotals(report, now);
    expect([today.cost, week.cost, month.cost]).toEqual([0, 2, 0]);
  });

  it("fills days without usage with zero", () => {
    expect(dailyTotals(report, 4, now).map(({ cost }) => cost)).toEqual([0, 2, 0, 0]);
  });
});
