// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// The AGPL code reads the seat numbers of a license this build never has.
export interface ILicenseInfo {
  seatCount?: number;
  seatLimitExceeded?: boolean;
  [key: string]: any;
}
