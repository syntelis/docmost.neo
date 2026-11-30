// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { atom } from "jotai";

// No announcement banners in this build: they take no height.
export const announcementBannersHeightAtom = atom(0);
