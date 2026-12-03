// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import type {ILicenseInfo} from "@/ee/licence/types/license.types";

interface LicenseReminder {
  license: ILicenseInfo;
  reminder: {state: string; step?: string};
  dismiss: () => void;
}

// No license, so there is never a reminder to show.
export function useLicenseReminder(): LicenseReminder | null {
  return null;
}
