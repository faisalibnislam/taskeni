/*
 * The design system is plain JS, so TypeScript infers every destructured prop as required.
 * TSX pages outside the generated views use these loosely typed handles instead.
 */
import type { ComponentType, CSSProperties } from "react";
import { DS as RawDS } from "@/ds";

type Loose = ComponentType<Record<string, unknown>>;

export const DS = RawDS as unknown as {
  Button: Loose;
  Checkbox: Loose;
  Icon: Loose;
  Input: Loose;
  ProgressBar: Loose;
  Select: Loose;
  Spinner: Loose;
  Textarea: Loose;
  fieldShellStyle: (o: { size?: "md" | "lg"; focused?: boolean; invalid?: boolean; disabled?: boolean; hover?: boolean }) => CSSProperties;
};
