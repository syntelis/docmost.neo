// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

export const Feature = {
  ACCESS_OVERVIEW: "access:overview",
  AI: "ai",
  API_KEYS: "api:keys",
  ATTACHMENT_INDEXING: "attachment:indexing",
  AUDIT_LOGS: "audit:logs",
  BASES: "bases",
  BASE_TIMELINE: "base:timeline",
  COMMENT_RESOLUTION: "comment:resolution",
  CONFLUENCE_IMPORT: "import:confluence",
  DOCX_EXPORT: "export:docx",
  DOCX_IMPORT: "import:docx",
  INTEGRATIONS: "integrations",
  INTEGRATIONS_ADVANCED: "integrations:advanced",
  PAGE_VERIFICATION: "page:verification",
  PDF_IMPORT: "import:pdf",
  PERSONAL_SPACES: "spaces:personal",
  PUBLIC_SPACE_APPEARANCE: "public-space:appearance",
  SECURITY_SETTINGS: "security:settings",
  TEMPLATES: "templates",
} as const;
