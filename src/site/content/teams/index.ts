import type { FeaturePage } from "../types";
import marketing from "./marketing";
import design from "./design";
import development from "./development";
import agencies from "./agencies";

/** Team (use-case) pages in menu order. */
export const TEAMS: FeaturePage[] = [marketing, design, development, agencies];
