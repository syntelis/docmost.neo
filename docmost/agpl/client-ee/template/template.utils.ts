// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

export function applyTemplateToPage(..._args: any[]): boolean {
  return false;
}

// Templates are not part of this build: content stays as it is.
export function withoutUploadPlaceholders<T>(content: T): T {
  return content;
}
