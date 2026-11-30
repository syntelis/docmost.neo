// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { atom, type PrimitiveAtom } from "jotai";

// No verified pages in this build, so none is ever unlocked. (The cast: with
// strictNullChecks off, TypeScript reads atom(null) as a read-only atom; at
// runtime it is a writable one.)
export const unlockedVerifiedPageIdAtom = atom<string | null>(
  null,
) as unknown as PrimitiveAtom<string | null>;
