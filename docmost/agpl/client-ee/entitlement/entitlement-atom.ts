// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { atom, type PrimitiveAtom } from "jotai";

// No entitlements. Not atom(null): without strictNullChecks that picks
// jotai's read-only overload.
export const entitlementAtom: PrimitiveAtom<Record<string, any>> = atom<
  Record<string, any>
>({});
