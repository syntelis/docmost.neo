// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// Printing is only blocked when export is switched off, which this build
// cannot do (see use-export-disabled.ts).
export function useDisablePrint(_reason: string | null | undefined): void {}

export function usePrintBlockReason(): string | null {
  return null;
}
