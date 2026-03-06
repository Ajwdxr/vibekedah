# Supabase Setup Pack (Full, Backwards-Compatible)

Run in order from Supabase SQL Editor:

1. 00_extensions_and_helpers.sql
2. 01_core_schema.sql
3. 02_compat_alterations.sql
4. 03_showcase_social.sql
5. 04_certificates_and_hall_of_fame.sql
6. 05_forum_ai_likes.sql
7. 06_ketam_board.sql
8. 07_assistant_features.sql
9. 08_optional_modules.sql
10. 09_storage_and_storage_rls.sql
11. 10_realtime_publication.sql

All files are idempotent-oriented (`if not exists`, `drop policy if exists` + recreate).
## Option B: one-shot execution

Run ll_in_one.sql in Supabase SQL Editor as a single query:

- supabase/sql/setup_pack/all_in_one.sql

This file is merged from the same ordered setup-pack sources and deduplicates only repeated create extension if not exists pgcrypto; statements.
