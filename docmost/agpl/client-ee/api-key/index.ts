// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

export type IApiKey = any;
export { nothingToFetch as getApiKeys } from "@/ee/_stub";
