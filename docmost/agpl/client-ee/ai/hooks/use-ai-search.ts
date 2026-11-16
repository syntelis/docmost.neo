// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

// Stable no-ops: the search dialog lists them as effect dependencies.
function noop(..._args: any[]): void {}
const idle: any = {
  mutate: noop,
  reset: noop,
  clearStreaming: noop,
  data: undefined,
  error: null,
  isPending: false,
  streamingAnswer: "",
  streamingSources: [],
};

export function useAiSearch(): any {
  return idle;
}
