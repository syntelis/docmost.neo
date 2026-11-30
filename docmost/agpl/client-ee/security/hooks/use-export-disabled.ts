// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// Export can only be switched off with the enterprise security settings,
// which this build does not include: it is never disabled.
export function useExportDisabled(..._args: any[]): {
  exportDisabled: boolean;
  exportDisabledLabel: string | null;
} {
  return { exportDisabled: false, exportDisabledLabel: null };
}
