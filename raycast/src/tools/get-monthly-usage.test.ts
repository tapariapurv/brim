import { getLocalUsage } from "../utils/local-report";
import getMonthlyUsage from "./get-monthly-usage";

jest.mock("../utils/local-report", () => ({
  ...jest.requireActual("../utils/local-report"),
  getLocalUsage: jest.fn(),
}));
jest.mock("@raycast/api", () => ({ environment: { supportPath: "" } }), { virtual: true });

const day = (date: string, cost: number) => ({
  date,
  inputTokens: 1,
  outputTokens: 2,
  cacheCreationTokens: 0,
  cacheReadTokens: 0,
  totalTokens: 3,
  totalCost: cost,
  modelBreakdowns: [
    { modelName: "m", inputTokens: 1, outputTokens: 2, cacheCreationTokens: 0, cacheReadTokens: 0, cost },
  ],
});

it("counts only the requested days of a month", async () => {
  (getLocalUsage as jest.Mock).mockResolvedValue({
    daily: [
      day("2025-11-30", 1),
      day("2025-12-01", 2),
      day("2025-12-09", 4),
      day("2025-12-10", 8),
      day("2025-12-11", 16),
    ],
  });
  await expect(getMonthlyUsage({ since: "20251209", until: "20251210" })).resolves.toMatchObject({
    month: "2025-12",
    totalCost: 12,
    totalTokens: 6,
    modelBreakdowns: [{ modelName: "m", totalTokens: 6, totalCost: 12 }],
  });
});
