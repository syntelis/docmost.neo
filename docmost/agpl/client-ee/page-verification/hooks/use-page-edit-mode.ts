// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { useAtom } from "jotai";
import { currentPageEditModeAtom } from "@/features/editor/atoms/editor-atoms.ts";
import { PageEditMode } from "@/features/user/types/user.types.ts";

// Without page verification no page is locked: the edit mode is the one the
// user picks, as in Docmost before 0.98.
export function usePageEditMode(_pageId?: string) {
  const [editMode, setEditMode] = useAtom(currentPageEditModeAtom);
  return {
    editMode,
    changeEditMode: (mode: PageEditMode) => setEditMode(mode),
    isCheckingLock: false,
    isLocked: false,
    verificationUnavailable: false,
    retryVerification: () => {},
    retryingVerification: false,
  };
}

// No verification lock to check or keep in sync.
export function usePageEditLockCheck(_pageId?: string): void {}
export function usePageEditLockSync(_pageId?: string): void {}

// Edits are never held back for a lock check.
const alwaysPublish = () => true;
export function usePageSyncPermission(_pageId?: string): () => boolean {
  return alwaysPublish;
}
