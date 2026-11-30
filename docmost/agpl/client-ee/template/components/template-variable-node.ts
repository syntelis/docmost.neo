// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { TemplateVariableNode } from "@docmost/editor-ext";

// The template editor is not part of this build. The AGPL node keeps pages
// that contain template variables readable. It has no insert command, so the
// "Variable" menu entries stay disabled.
export const EditableTemplateVariable = TemplateVariableNode;

declare module "@tiptap/core" {
  interface Commands<ReturnType> {
    editableTemplateVariable: {
      insertTemplateVariable: () => ReturnType;
    };
  }
}
