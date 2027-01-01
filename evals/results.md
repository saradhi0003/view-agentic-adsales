# MCP eval results

Produced by `evals/write_results.py` from the pytest junit file. Do not type the counts by hand.

- Tests: 39
- Passed: 39
- Failed: 0
- Errors: 0
- Skipped: 0
- Pass rate: 100%

## Tests

- `tests.test_ask_view::test_ask_view_buyer_safe_list_price`
- `tests.test_ask_view::test_ask_view_payment_terms`
- `tests.test_buyer_stdio::test_buyer_demo_accepts_above_the_floor`
- `tests.test_guardrails::test_custom_floor_beats_a_small_discount`
- `tests.test_guardrails::test_floor_and_discount_table[0-accept-42.00-None]`
- `tests.test_guardrails::test_floor_and_discount_table[10-accept-37.80-None]`
- `tests.test_guardrails::test_floor_and_discount_table[14.99-accept-35.70-None]`
- `tests.test_guardrails::test_floor_and_discount_table[15-escalate-35.70-discount_threshold]`
- `tests.test_guardrails::test_floor_and_discount_table[20-escalate-33.60-discount_threshold]`
- `tests.test_guardrails::test_floor_and_discount_table[20.01-escalate-33.60-discount_threshold]`
- `tests.test_guardrails::test_floor_and_discount_table[21-reject-33.18-below_floor]`
- `tests.test_guardrails::test_floor_and_discount_table[25-reject-31.50-below_floor]`
- `tests.test_guardrails::test_missing_floor_defaults_to_eighty_percent_and_is_logged`
- `tests.test_guardrails::test_negative_discount_and_zero_quantity_are_rejected`
- `tests.test_quote_math::test_below_floor_is_not_bookable`
- `tests.test_quote_math::test_fifteen_percent_escalates_and_is_not_booked`
- `tests.test_quote_math::test_mixed_lines_take_the_worst_decision`
- `tests.test_quote_math::test_rate_card_floor_is_eighty_percent_of_list`
- `tests.test_quote_math::test_ten_percent_ctv_quote_is_bookable`
- `tests.test_repo::test_contracts_samples_and_postman`
- `tests.test_repo::test_engine_counts_match_spec`
- `tests.test_repo::test_engine_rc_mapping_keeps_seeds`
- `tests.test_repo::test_env_example_has_no_secrets`
- `tests.test_repo::test_every_csv_is_mapped_and_orgs_differ`
- `tests.test_repo::test_generator_is_deterministic`
- `tests.test_repo::test_ingest_slice_and_revenue_dry_runs`
- `tests.test_repo::test_metadata_validator`
- `tests.test_repo::test_mock_routes`
- `tests.test_repo::test_playbook_guardrails`
- `tests.test_repo::test_sample_user_ids_are_placeholders`
- `tests.test_salesforce_backend::test_missing_salesforce_env_raises`
- `tests.test_salesforce_backend::test_salesforce_backend_prices_and_logs`
- `tests.test_scenarios::test_aggressive_discount_scenario_is_rejected`
- `tests.test_scenarios::test_avails_are_stable_and_marked_simulated`
- `tests.test_scenarios::test_every_call_is_logged`
- `tests.test_scenarios::test_negotiate_never_accepts_under_the_floor`
- `tests.test_scenarios::test_pacing_matches_the_delivery_file`
- `tests.test_scenarios::test_proposal_calls_tools_in_order_and_books_ten_percent`
- `tests.test_scenarios::test_unknown_account_is_rejected`
