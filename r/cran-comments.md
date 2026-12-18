## Resubmission / update

Version 0.2.1 replaces 0.2.0 (still in the incoming queue) and fixes a cache
bug, adds examples to all exported functions, and quotes software/API names
in the DESCRIPTION.

## R CMD check results

0 errors | 0 warnings | 1 note

* This is a new submission.

## Notes for reviewers

* Functions that call the 'BPS' Web API need a personal API key, so their
  examples are wrapped in `\dontrun{}` (they cannot run without a key).
  Tests use recorded fixtures and never access the network.
* The response cache is written only to `tools::R_user_dir("bpstidy", "cache")`
  (or a directory chosen by the user) and can be removed with `bps_cache_clear()`.
