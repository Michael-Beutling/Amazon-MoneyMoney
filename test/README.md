# Offline test harness

MoneyMoney runs `amazon-bestellungen.lua` with libxml2 HTML + XPath and **no
JavaScript**. This harness loads the real plugin under LuaJIT and calls its
globals against saved or synthetic HTML so selectors can be adjusted without a
live login.

## Prerequisites

```sh
brew install luajit luarocks
luarocks --lua-version=5.1 install xmlua   # libxml2 binding
luarocks --lua-version=5.1 install md5    # real MD5 for transaction-ID tests
```

Rocks install into `~/.luarocks` for Lua 5.1 (LuaJIT). `test/run.sh` sets the
module paths.

## Running tests

```sh
./test/run.sh test/selftest.lua
./test/run.sh test/test_parse.lua
for test_file in test/test_*.lua; do ./test/run.sh "$test_file"; done
```

### Catalog

| Area | Tests |
|------|-------|
| Host shim and HTML parser | `selftest.lua`, `test_parse.lua`, `test_html_encoding.lua`, `test_akamai_interstitial.lua` |
| Login / WAF / cookie import | `test_aws_waf_softblock.lua`, `test_claim_collect_signin.lua`, `test_claim_collect_amazon_markup_2026.lua`, `test_login_otp_reprompt_and_stage.lua`, `test_login_passkey_password_fallback.lua`, `test_cookie_import.lua` |
| Account discovery and attributes | `test_list_accounts.lua`, `test_account_attributes.lua`, `test_account_switcher.lua`, `test_emit_account_key.lua` |
| Account setup and initial sync | `test_account_setup_no_harvest.lua`, `test_initial_sync_*.lua`, `test_full_refresh.lua`, `test_full_reimport.lua`, `test_empty_emit_misaligned.lua` |
| Sub-account scheduling | `test_sub_account_scan_refresh.lua`, `test_mix_scan_round_robin.lua`, `test_realign_scan_priority.lua`, `test_preserve_incomplete_scan_login.lua` |
| Order-list and Business harvest | `test_order_filter_scan.lua`, `test_scan_filters_months.lua`, `test_business_*.lua`, `test_ab_order_history.lua` |
| Amazon Business Analytics | `test_aba_*.lua` |
| Invoice PDFs | `test_invoice_*.lua` (Zuordnung/Split: `test_invoice_pdf_assign.lua`) |
| Details and incomplete-refresh | `test_details_rescan.lua`, `test_missing_order_date_backoff.lua`, `test_order_date_parsing.lua`, `test_diagnostics_debug.lua`, `test_business_unloadable_order_details.lua`, `test_incomplete_refresh_dummy.lua`, `test_emit_no_dummies.lua`, `test_login_nil_page.lua` |
| Transactions, refunds, returns | `test_transaction_fields.lua`, `test_summary_adjustments.lua`, `test_prime_shipping_pairing.lua`, `test_refund_reimport.lua`, `test_storno_omit.lua`, `test_partial_return.lua`, `test_full_return_retained_shipping.lua`, `test_floating_ausgleich.lua`, `test_messagelist.lua`, `test_ledger_modes.lua`, `test_transaction_ids.lua`, `test_cancelled_item_and_summary_grossup.lua` |
| Conformity and schema | `test_conformity_regressions.lua`, `test_schema_upgrade_load.lua` |

Wildcards mean every matching `test/test_*.lua`. The loop above is the source of
truth for a full run.

## Captured pages

Automated tests use synthetic, anonymized HTML in the test files. Real Amazon
pages may live locally in `test/pages/` (gitignored — personal data, never
commit).

Save **raw server HTML**, not the post-JavaScript DOM:

- View Source (`Cmd+Option+U`), then save
- Or DevTools → Network → document request → Response
- Avoid „Save Page As → Complete“

Sanity check: real order numbers and product titles appear as plain text. Empty
shells with mostly scripts mean client-side rendering; the plugin cannot parse
those as-is.

## Files

- `mm_shim.lua` — host shim; `HTML(content)` NodeSet; `loadPlugin(path)` sandbox
- `test_parse.lua` — parser regressions on synthetic HTML
- `selftest.lua` — shim smoke test
- `skeleton.py` — HTML structure explorer for new layouts
- `run.sh` — luajit launcher with module paths

## Layout pointers

See `../CLAUDE.md` for architecture. Short reminders:

- Order list cards are encrypted; codes stay in `data-csa-c-slot-id`
- Order details are plaintext `data-component` pages
- Business Analytics: fixtures under `test/fixtures/`
- **Invoice PDFs** (user feature *Dokumente abrufen*): business portal POST
  `/b2b/invoices/transactions/{groupId}` needs **input** CSRF
  (`anti-csrftoken-a2z`; meta → 403); `groupId` from `pageContext`, not the
  business customer id. Personal: popover → `/documents/download/…/invoice.pdf`;
  unloadable order-details must not hit the popover (HTTP 400/403 abort the
  host). Fixtures under `test/fixtures/` are synthetic; naming/split use host
  `PDF():text()` (shim: `pdftotext`). See README *Rechnungen (Dokumente)*.

## Constraint

`amazon-bestellungen.lua` must remain a single self-contained file. The harness
loads it and calls globals; it does not split the plugin.
