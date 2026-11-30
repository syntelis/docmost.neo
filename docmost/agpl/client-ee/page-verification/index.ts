// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

export {
  Nothing as PageVerificationBadge,
  Nothing as PageVerificationMenuItem,
  Nothing as PageVerificationModal,
} from "@/ee/_stub";
export {
  usePageEditLockSync,
  usePageEditMode,
} from "@/ee/page-verification/hooks/use-page-edit-mode";
