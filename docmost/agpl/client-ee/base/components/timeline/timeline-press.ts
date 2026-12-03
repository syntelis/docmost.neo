// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// The timeline view is not in this build, so no event comes from it.
export function isTimelinePress(_event: unknown): boolean {
  return false;
}
