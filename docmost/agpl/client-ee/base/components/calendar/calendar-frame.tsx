// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// No base calendars in this build, so no calendar event is ever dragged.
export function isCalendarEventDrag(_event: Event): boolean {
  return false;
}
