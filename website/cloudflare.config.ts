import { defineConfig, triggers } from "cf/config";

// Tosun Bar's website: the landing page.
// Static assets only (free, cached, not counted as Worker requests).
export default defineConfig({
	worker: {
		name: "tosun-bar-site",
		compatibilityDate: "2026-08-22",
		assets: {
			htmlHandling: "auto-trailing-slash",
			notFoundHandling: "404-page",
		},
		triggers: [
			// DNS: a proxied AAAA 100:: record for github.com/tanguc/tosun-bar.
			triggers.fetch({ pattern: "github.com/tanguc/tosun-bar/*", zone: "github.com/tanguc" }),
		],
	},
});
