// SPDX-License-Identifier: AGPL-3.0-only
// Docmost's Dockerfile copies dist/ of this package; nothing imports it.
const fs = require("fs");
fs.mkdirSync("dist", { recursive: true });
fs.writeFileSync("dist/index.server.js", "module.exports = {};\n");
fs.writeFileSync("dist/index.server.d.ts", "export {};\n");
