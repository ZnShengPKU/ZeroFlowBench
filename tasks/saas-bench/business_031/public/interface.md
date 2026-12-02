# Public GUI interface

Use the terminal command `python -m flowbench.adapters.business_rpc TOOL JSON_ARGUMENTS`.
Available operations: `browser_apps {}`, `browser_open {"app":"hrms|bigcapital|twenty","path":"/"}`, `browser_snapshot {}`, `browser_screenshot {}`, `browser_click {"selector":"CSS or Playwright selector"}`, `browser_fill {"selector":"...","value":"..."}`, `browser_press {"selector":"...","key":"Enter"}`, `browser_select {"selector":"...","value":"..."}`.
The snapshot returns an accessibility tree and visible form-control identifiers. Screenshots are base64 PNG. All browser operations act on one persistent browser page. Use browser_apps to obtain actual app URLs. Credentials and task requirements are in instruction.md. Only ordinary GUI actions are available; world databases and the verifier are private.
