// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// Only used for Docmost Cloud sign-up.
export function getHostnameUrl(_hostname: string): string {
  return "/";
}

export function exchangeTokenRedirectUrl(
  _hostname: string,
  _token: string,
): string {
  return "/";
}
