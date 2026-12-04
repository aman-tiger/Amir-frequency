# Qonversion MCP write investigation — 2026-12-04

The owner repeatedly authorized a separate unpublished copy of screen Q9SgP3MO in Hum razz/cxm1PO8A and upload of the new design. Publishing, changing the live final_screen, prices and products are not included.

## Observed results

- Read tools succeed; account authorization includes screens:write.
- copy_screen returns a pending POST /v4/screens/Q9SgP3MO/copy, not a new screen.
- confirm_destructive_action returned `Action cancelled by user` twice, in under a second, despite explicit approval in chat.
- A subsequent reuse returned `Invalid or expired confirmation token`. That message does not distinguish expired, consumed or unknown tokens.
- A new list_screens read still showed the same four screens. No copy or upload was completed. Original Q9SgP3MO retained final_screen, modified status and its previous updated_at timestamp.
- No missing_scope or project_not_authorized response occurred. No credentials were downloaded or exposed.

## What the documentation establishes

[Qonversion MCP confirmation flow](https://documentation.qonversion.io/docs/mcp-server#what-do-you-see-when-a-change-waits): an organization connection parks all writes. A client supporting elicitation must display a form with **Approve this change**. Declining, dismissing or accepting without the checkbox produces `Action cancelled by user`. A client without elicitation uses chat consent; if it supports MCP sampling, only yes/y/confirm is accepted. Tokens are session-bound and single-use with a five-minute lifetime.

The runtime for this session specifies approval_policy=never. The installed CLI reports 0.171.0. [Its tagged source](https://github.com/openai/codex/blob/rust-v0.171.0/codex-rs/codex-mcp/src/elicitation.rs) shows a policy path returning Decline under Never unless the full-access form-input exception applies. [Issue 60158](https://github.com/openai/codex/issues/60158) reports similar automatic declines without UI. These support a client-side automatic-decline hypothesis; no wire-level trace establishing the exact active branch was available. Do not attribute the cancellations to the human pressing a button.

A plain AGENTS.md edit cannot change this runtime/server behavior. The owner's existing task approval is recorded so future agents must not repeat ordinary chat-consent requests. Required human forms must not be answered by the agent or bypassed by switching credentials/protocols.

Supported resolution: use a client/session that actually renders the form and accept it with the checkbox. A manual-confirmation policy such as on-request can be tested in a new session; it is not a guaranteed fix for every client version. This session's runtime policy cannot be changed from inside the task. No global Codex config or permission settings were modified.

## Separate layout API limitation

The official [Update a screen endpoint](https://documentation.qonversion.io/api-reference/screens/update-a-screen) documents a name-only request. The [Screens guide](https://documentation.qonversion.io/reference/v4/screens) says the layout and localization are authored through the dashboard editor. `draft.json` is therefore a local design reference, not a validated API upload body. Its compact JSON is about 156 KB; the account-level MCP documentation also caps a pending write body at 65,536 bytes. Do not retry this full body through update_screen.

The design must be transferred through the supported dashboard editor for this existing integration. The Browser skill is installed, but the required node_repl js tool was not available in this session after two discovery attempts, so no signed-in dashboard browser was controllable here. No cookie, token or credential-store extraction was attempted.
