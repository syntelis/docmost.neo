// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import type {VerificationStatus} from "@/ee/page-verification/types/page-verification.types";

// Nothing is verified here, so these only have to answer for the unused case.
export function getStatusLabel(
  _status: VerificationStatus,
  _t: (key: string) => string,
): string {
  return "";
}

export function getStatusCssColor(_status: VerificationStatus): undefined {
  return undefined;
}
