// SPDX-License-Identifier: AGPL-3.0-only
// Stand-in for a module of Docmost's enterprise web app, which this build
// leaves out. It keeps the names the AGPL code imports; see README.md.

import { Navigate } from "react-router-dom";

// Enterprise pages: there is nothing to show, so go home.
export function Unavailable() {
  return <Navigate to="/" replace />;
}

// Enterprise components: render nothing.
export function Nothing(_props: any): null {
  return null;
}

// Enterprise queries and mutations: no data, never pending.
export const noQuery: any = { data: undefined, isLoading: false, isError: true };
export const noMutation: any = {
  mutate() {},
  async mutateAsync() {},
  isPending: false,
};

// Enterprise API calls (settings prefetches): nothing to fetch.
export async function nothingToFetch(..._args: any[]): Promise<any> {
  return null;
}
