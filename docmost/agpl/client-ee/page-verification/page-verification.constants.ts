// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import type {VerificationStatus} from "@/ee/page-verification/types/page-verification.types";

// No status counts as verified, so a search result never shows the badge.
export const VERIFIED_STATUSES: VerificationStatus[] = [];
