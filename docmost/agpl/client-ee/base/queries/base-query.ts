// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { noMutation, noQuery } from "@/ee/_stub";

export function useBaseQuery(_pageId: string): any {
  return noQuery;
}

export function useConvertPageToBaseMutation(): any {
  return noMutation;
}
