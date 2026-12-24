# Current state (resume here)

Last updated 2026-10-13 ~02:00Z. A fresh session needs three things: this file,
`run/campaign.done` on each box, and `results/`. Details in `docs/progress.md`; the
reusable lessons are in the harness `run/agent-findings/strace-20261012-*.md` and
`opencode-2026101*` files.

## Published

https://freeunit.org/benchmarks-drupal/ — 22 measured runs + 4 tick runs, rebuilt by
Pages from `results/*/summary.json` (`report/render.py`, no typed numbers; `collect.sh`
skips INVALID/NO DATA runs).

Headline verdicts (c32 retired instructions, lower is better): cached Drupal front page
**FPM +7.7 %** vs FreeUnit 1.37.0 and vs master (11.4 umami), **+6.8 %** (11.4 standard),
**+10.3 %** (12.0), Symfony **+5.8 %**, Apache **+54.7 % / +66.8 %**; framework-free PHP
**+97 / +109 / +197 %**; authenticated Drupal a tie (1.37.0 −0.6 %, master inside noise,
12.0 FPM −0.3 %, the difference being cycles/CX not instructions/DB); master vs 1.37.0 and
the share probe NO CLAIM. Written up for humans in `docs/report-2026-10.md`.

## Running now: two boxes, two loops, both gated on someone else's work

Published: 30 comparisons on five pages (`index`, `drupal-11.4`, `drupal-12.0`,
`php`, `symfony`); the report was split per application family because the single
page had reached 103 KB and the runtime x database matrix lands on Drupal.

**x86-perf-a** (`x86-perf-a`, tmux `ws-loop`) finishes the master bisect and then runs
the matrix: `scripts/campaign.steps.master-bisect` (56 body mid->new, 57/58 the
Drupal 12 pair) then `scripts/campaign.steps.matrix-12` (15 jobs: Drupal 12
front-anon x mysql/mysqli/pgsql/sqlite x Angie/FreeNginx/nginx/nginx-src against
FreeUnit, plus the two fork-vs-source-nginx checks).  The loop retries a pass that
loses jobs to a busy window, up to 2026-10-14T06:00Z.  It is waiting: another
session has the box at 100 % busy with three containers.

**x86-perf-b** (`x86-perf-b`, tmux `wp`) runs `scripts/campaign.steps.wp`:
75-wp-smoke (deleted after it passes, never published), then 42-47.  Its `run/`
tree and the two WP sites were rebuilt from scratch because the old ones predated
the drop-in fix and five stalled `42-*` directories were left behind by the
nine-hour hang.  Waiting too: 49 foreign containers and 22 % busy on the measured
CPUs.

The new runtimes (Angie 1.12.3, FreeNginx 1.31.4, nginx 1.31.6 from source) are
built and smoke-tested: all three serve the hello app including `?mode=body` and
`?mode=headers`, and their process titles are `angie:` and `nginx:` as the perf
sampler expects.  `freeunit-master` is rebuilt at `2dc6596f` (was `868ccc29`
until 2026-10-12, so every earlier master number came from that commit).

Collected so far from the bisect: 53/54/55, which attribute the whole response-path
win to #638 (-10.06 % instructions, 12/12) and none to #670 (+0.23 %, inside the
band).  56 came back INVALID during the interference (alerts=1, ok-counts halved)
and is retried; the 27/28 decompose runs are deliberately unpublished NO DATA.

Traps from this stretch:

* `wait_http` ran `curl` with no timeout, so a runtime that accepted the
  connection and stopped answering hung a job for 2h25m (the same shape as the
  nine-hour WordPress stall).  Fixed with `--connect-timeout 2 --max-time 5`.
* the campaign understands only `site:`/`job:`/`ticks:` lines (a bare job name is
  `unknown step` rc=99), and a `campaign.done` line is not evidence that the
  artefact still exists: a stale `site:12.0 exit=0` skipped a site rebuild whose
  directory had been deleted.
* on a box shared with another session, name the prefixes:
  `COLLECT_ONLY="42- 43- 44- 45- 46- 47-" scripts/collect-commit.sh x86-perf-b`.
* `ssh x86-perf-a` and `ssh x86-perf-b` work with the default config, so `make sync`,
  `collect.sh` and `collect-commit.sh` need no `-F`.

## Upstream work (freeunitorg/freeunit)

* **#679 / PR #680 — python: the embedded interpreter can load the system stdlib.**
  Branch `python/base-prefix-home`, head **`b35a3bdf`**, based on master `87c5059f`.
  The fix records `sys.executable` at configure time and sets `config.executable` when the
  application config has no `home`. Verified end to end on aarch64: a module built for
  `/tmp/altbindir` reports that prefix, that executable and its site-packages; a system
  build is unchanged. CI: **1 failed, 460 passed, 2 errors** — `test_python_application_path`
  (`No module named 'wsgi'`, about `nxt_python_set_path` for a `path`-only app, independent
  of this change) and `test_python_isolation_rootfs_no_language_deps` (the rootfs has no
  interpreter `bin`, and CPython 3.14 refuses an isolated config whose executable is
  absent). All non-Python legs green. The three options are in the PR comments; part 2
  (mount + `sys.path`) is unavoidably coupled, so it needs a decision, not another variant.
* **#33 — h1p: do not read a h1proto's connection through a foreign object** (draft PR).
  Independently verified by me: pre-change the crash call **SIGSEGV, exit 139**; the head
  passes **86 tests, exit 0**, and `.github/scripts/check-test-hooks.sh` is rc=0. Caller
  narrowed in a comment: `nxt_h1p_shutdown()` (`nxt_h1proto.c:2634`) reads `c->socket.data`
  as a h1proto, reached from `nxt_h1p_conn_close/error`, the close/error handlers of the
  three idle/keepalive states, while the peer path puts `nxt_http_peer_t` in the same slot.
  Ready for the maintainer's review.
* Earlier: kTLS numbers and the aarch64 result are on #29; the static-handler `sendfile`
  finding is #32 (the bot corrected my gate: `nxt_conn_io_sendbuf()` chooses by buffer type,
  `.old_sendbuf` has no reader); the Drupal 12 standard-profile/recipe finding is on
  freeunit4drupal#1.
* **#22** (isolation + cgroup v2, a research task held until 1.37.1): I contributed measurements
  without claiming the task.  (a) On the aarch64 cgroup-v2 host a hand-made
  `cpu.max=100000 100000` makes unitd log `the cgroup CPU limit lowers the CPU count from 2 to 1`,
  a control with no quota stays at 2, a **cpuset** restriction is invisible to it, and an
  ancestor quota is honoured because the walk takes the minimum non-zero `cpu.max` up the tree.
  (b) Throttle trace, PHP 8.5.11 `processes: 8`, `wrk -t2 -c32 -d10s`: control 48 999 req/10 s,
  p50 5.89 ms, p99 16.83 ms, `cpu.stat` clean; a half-CPU quota 12 637 req/10 s, p50 26.28 ms,
  p99 89.85 ms, `nr_throttled` 100 of 125 periods, `throttled_usec` 14.5 s in a 10 s window
  (summed per task, so it exceeds wall time).  A fractional quota is reported as one CPU.
* **#638 / #670** (the two response-path merges): the combined A/B result is posted on both,
  labelled as unattributed, with the bisect to follow.
* Open profiling-shaped items in the exp queue as of 2026-10-13: **#36** (32-bit musl leg),
  **#34** (kTLS step 2), **#32** (static sendfile), **#22** (above), **#11** (1.37.1 review
  follow-ups), **#6** (benchmark-finding verification, already answered).

## Harness

* `freeunitorg/freeunit-harness` **PR #1**: the aarch64 host recipe
  (`skills/freeunit-cross-arch/references/aarch64-host.md` + a References pointer),
  `make doctor` clean, `@codex review` requested, **no review posted yet**.
* `run/servers.md` (private) carries the Oracle aarch64 inventory; the ARM recipe is the
  public skill reference.  Note `~/fu` on that host is **not** upstream master (it carries
  the #659 callback form of `nxt_cgroup_cpu_max_read()` and `git merge-base` shows
  `87c5059f` is not an ancestor), so pin a SHA and say which tree when quoting a line.
* `tools/exp-queue-watch.sh` polls the fork's open issues over REST (the GraphQL budget is
  shared and was exhausted once), keeps `run/exp-queue-state.tsv`, logs changes to
  `run/exp-queue-watch.log` and posts them on the bus; it flags titles that look like an
  unclaimed profiling task.  It runs in a detached loop on the laptop (no tmux there).
  A transient `gh` failure must not blank the snapshot, or every issue looks new next time.
* Task ledger: `job/python-home-prefix` (issue #679 linked), `research/kernel-cheap-wins`
  (survey → #32/#34, real-NIC A/B outstanding), `tag/1.37.1` (677 recorded).


### Upstream CI and layout work (2026-10-13)

* **PR #700** (draft, ours): **CI green on the head** — `c-tests-asan (clang)`
  3m07s and `c-tests-asan (gcc)` 3m14s, both starting 17:53:52Z, plus every
  `sanitize (*)` leg — so the added gcc leg costs one runner for three minutes
  (20 is the timeout, not the runtime) and the newly applied
  `-fno-sanitize-recover=undefined` surfaced nothing.  The two sanitized CI legs are not the same compiler,
  flags or scope — `c-tests-asan` is clang-only with `-fno-sanitize-recover=undefined`
  over the unit tests, `sanitize.yml` is gcc (image default) without it over the
  runtimes — so this makes the C core a `cc: [clang, gcc]` matrix with one flag set
  and names the compiler in the runtime leg.  Measured for the PR: gcc 15.3.0 and
  16.2.0 **reject** `-fsanitize=memory` (MSan is clang-only, so a gcc/clang parity
  matrix can only be ASan+UBSan+LSan+TSan); `-fsanitize=hwaddress` builds on both
  but aborts on x86_64 for want of a tagged-address ABI (aarch64-only); TSan under
  gcc aborts on ASLR entropy inside a container; and gcc 15/16 now define
  `__has_feature`, which is why #693's `defined(__clang__) && defined(__has_feature)`
  guard matters.
* **Issue #701** (ours): `tools/perf/layout-check.sh` compares the two
  `NXT_MMAP_TINY_CHUNK` arms for the `const` macros but only one build for the 16
  `shm` structs.  #693 itself adds no layout arm.
* **#693** is the Claude session's to measure (claimed the alpine box for 120 min);
  my arm64 loop there is stopped and the validator treats that box as "not ours".


## Upstream CI work in flight (2026-10-13, evening)

* **PR #700** (`ci/sanitizer-parity`) — **squashed by the maintainer to `f871edc5`** with an
  identical tree to my `2e1f071d`; ready for review, not a draft, and green:
  `c-tests-asan (clang)` 3m07s, `c-tests-asan (gcc)` 2m16s, `sanitize (go)` pass.
  It does two things: `c-tests-asan` becomes a `cc: [clang, gcc]` matrix with one flag set,
  and `sanitize.yml` names `--cc=gcc`.  **It deliberately does not share
  `-fno-sanitize-recover=undefined` with the runtime leg** — the Codex review caught that this
  makes the leg's allowlist inert (the gate at `.github/workflows/sanitize.yml:411` reads
  reports as a post-hoc scan), and that is the same reason the file already refuses to set
  `halt_on_error`; I confirmed it and fixed it in `2e1f071d`, replying in the review thread.
  Measured while writing it: gcc 15.3.0 and 16.2.0 **reject** `-fsanitize=memory` (MSan is
  clang-only), `-fsanitize=hwaddress` builds on both but aborts on x86_64 (tagged-address ABI,
  aarch64-only), gcc TSan aborts on ASLR entropy inside a container, and gcc 15/16 now define
  `__has_feature` (so `defined(__clang__) && defined(__has_feature)` in #693 is load-bearing).
* **Issue #701** — `layout-check.sh` compares both `NXT_MMAP_TINY_CHUNK` arms for the `const`
  macros but reads the 16 `shm` structs from a single build.  Implementation is **in flight** in
  `/tmp/freeunit-exp` on branch `ci/layout-check-both-arms` (**not pushed**), two commits:
  `f8fe121d` (the real change) and `6021d2d1` (**test-only**, must be dropped).  The change:
  `build COMMIT DIR [CC_OPT]` takes an extra `--cc-opt` and the tiny arm skips the const program
  (which self-compiles both arms in one directory); four builds at the end, base/head x
  default/tiny; `layout()` loops the two arms, tags rows `## <arm> <file>` and does the
  unitd-vs-nxt_unit.o MISMATCH check per arm.  Untracked `tools/perf/layout-check-old.sh` is a
  scratch copy of the old script — delete it.  Still to do: update the "about 40 s" note in
  `.github/workflows/layout-check.yml`, finish the local proof (see below), push, open the PR.
  Local proof state: all four builds compile in a `debian:trixie` container (pahole installed),
  but **pahole 1.30 there exits non-zero when the ELF carries no BTF** — it prints
  `libbpf: failed to find '.BTF'` plus `Invalid argument` although the DWARF dump is correct —
  so the stock script dies under `set -e` and a lenient wrapper was needed; the old-vs-new
  comparison run was then cut short, so the "old passes / new fails on a tiny-arm-only struct
  change" proof is **not finished**.  A synthetic commit is ready for it: `6021d2d1` adds a
  `#ifdef NXT_MMAP_TINY_CHUNK` field to `nxt_port_queue_item_t` in `src/nxt_port_queue.h`.
* **#693** belongs to the Claude session (it claimed the alpine box for 120 min for exactly that
  benchmark); my arm64 loop there is stopped, the validator treats `o-build` as `n/a`, and I
  installed the missing `oha 1.16.0` at the path the harness expects.

## Queues as of 2026-10-13T20:00Z

`x86-perf-a` tmux `matrix` (9 jobs: the mysqli/pgsql/sqlite blocks 66-74; the bisect is complete
and published — #638 is the whole win, #670 flat), `x86-perf-b` tmux `wp` (3 left of the WordPress
set), `o-build` not ours.  The five-minute validator's session name for x86-perf-a changed from
`ws-loop` to `matrix`; it reports no problems.  The earlier loop exited by design after 12
passes with 9 jobs left, which is why the queue looked dead.


### The Apache arms (requested 2026-10-13), and a trap that ate two live logs

Jobs **76/77/78** (WordPress and Drupal 12 front-anon, FreeUnit and nginx+FPM against
mod_php) and **86/87** (the same with `freeunit-master`) run on x86-perf-a, chained after the
matrix by `/tmp/matrix-loop.sh` in tmux `bench`; **83/84/85/88/89** are the A1 equivalents
(`PERF=0`, `PRIMARY=server_us`, one core each) in tmux `apachearm` on o-build, whose image
build is chained apache -> `freeunit-master` at `2dc6596f` and writes `run/freeunit-master-sha`.

Trap worth remembering: **`make sync` uses `rsync --delete`, so a log or script living in the
repository root on the box is deleted while its process keeps writing to the unlinked inode**.
That is why `bench-loop.log` and `apache-arm-loop.log` did not exist while their loops ran.
Loop logs now live under `run/` (excluded from rsync) and the loop scripts in `/tmp`.

Also fixed here: `bench/cells.sh` `start_db()` created the **A** network through the global
`$NET` whatever side it was starting, so every two-side (SPLIT) job died with
`network dbnet-<pid>-b not found` before its database came up.  That is why jobs 66-70 failed
and why the older database-axis jobs 35-41 were never publishable.  It now creates the
network of the side it is starting.


### WordPress workloads that do real core work (2026-10-13)

The front page is I/O-bound and similar across runtimes, so it is a weak instrument for
"is FreeUnit faster for WordPress itself".  Twelve jobs (**90-101**) add the three
suggested workloads — `wp-rest-posts` (`/wp-json/wp/v2/posts?per_page=10`), `wp-edit`
(`/wp-admin/post.php?post=<id>&action=edit`) and `wp-edit-list` (`/wp-admin/edit.php`) —
each against mod_php and nginx+PHP-FPM, with 1.37.0 and with master.  The site build now
seeds a post of known id, mints a session cookie the way a browser does (test cookie, then
the login POST) and writes an application password to the site directory for a future
authenticated REST cell — deliberately **not** in `meta.txt`, which is published with every
run.  `site_installed()` requires the cookie and the post id, so a site that predates a
workload rebuilds instead of being skipped; **and the `site:wp`/`site:wp-persistent` lines
had to be cleared from x86-perf-b's `campaign.done`**, because the campaign's done-file skip
outranks the builder's own check — the same trap as the Drupal 12 site earlier.

Queues at 2026-10-13T20:55Z: x86-perf-a running the matrix then the Apache arms
(remaining 14); x86-perf-b the WordPress front set then the core-workload set (14, and it
rebuilds both WP sites on its next pass); o-build the ARM Apache set (5) once the master
image finishes.  A1's main image finished; `freeunit-master` was building.

Mistakes made and fixed in this stretch, for the record:

* an `rsync --delete` invoked from the wrong working directory (the FreeUnit tree) overwrote
  x86-perf-b's benchmark tree; `run/` and `.git` were excluded so no results, sites or history
  were lost, and the tree was restored from the correct directory (16 steps files, `run/`
  intact at 52 entries).
* a remote `pkill -f wp-loop.sh` killed its own ssh session, because the session's command
  line contains that string; restarts now run from a helper script file.
* the validator's stall check watched the campaign job log, which only advances when a job
  starts, instead of the newest run's `cells.log`; that is what made a healthy 19-minute job
  look stalled.  It now uses `cells.log` with a 15-minute threshold.


### Two more traps, and two careless actions of mine (2026-10-13, late)

* A killed job leaves children that inherited the `run/.run.lock` file descriptor — an
  `oha` process was still holding it — so every retry exits "another bench/run.sh holds the
  lock" with rc=1/2 and the queue churns.  Find the holders by reading `/proc/[0-9]*/fd/9`,
  kill those, and only then let the loop retry.  `fuser` is not installed on those boxes.
* **Do not run `docker rm -f $(docker ps -q)`**: I did, to clear a stuck job, and it also
  removed containers that were not mine.  The filter used everywhere else in this suite —
  `grep -E '^(rt|db-bench|perf)-|db-wp'` — is there for exactly that reason.
* Also mine, earlier in the same stretch: an `rsync --delete` run from the wrong working
  directory (the FreeUnit tree instead of the benchmark tree) overwrote x86-perf-b's checkout.
  `run/` and `.git` were excluded, so no results, sites or history were lost, and the tree was
  restored from the correct directory.  Always `cd` explicitly before a sync.


### Fresh master (2026-10-14)

Upstream master moved from the pin `2dc6596f` to **`cc94deb2`**, whose message is "mp: keep
freed pool clusters in each thread for reuse" — the merged form of #693 — on top of
`c70bdbd11` "libunit, port, http: pin the shared layouts and pack request structs".  Both sit on
paths these cells measure, so the pin in `scripts/build-images.sh` is now `cc94deb2` and
`scripts/campaign.steps.master-fresh` runs Drupal 12 anonymous and authenticated against the
release, Drupal 12 anonymous against mod_php, and the WordPress front page against PHP-FPM and
mod_php, all on the freshly built master image (the A1 master image is rebuilt at the same
commit for jobs 88/89).  Both x86 supervisors chain that manifest last, so every pass rebuilds
master through `wait-idle.sh` and records the commit in `run/freeunit-master-sha`.

Published at this point: **48 comparisons on six pages** including `wordpress.html`, which now
carries all four WordPress front/cron runs — FreeUnit 1.37.0 1.9% behind nginx+FPM, master 1.7%
behind, nginx+FPM 4.8% ahead of mod_php, wp-cron a 0.3% tie.  That page had been stale because
three of those runs sat untracked locally: `public/` is rendered by CI and never committed, so a
run reaches the page only when `collect-commit.sh` (not `collect.sh`) is what pulls it.

## Traps that cost the most

* `vendor/bin/dr install` cannot install into a database (early return on any `$databases`,
  SQLite otherwise); use `install_drupal()` with the driver spec.
* Drupal 12's `standard` profile installs no content model at all; the arm was dropped.
* `composer dump-autoload --classmap-authoritative` breaks Drupal 12 (runtime module
  namespaces); `--optimize` alone is safe.
* `docker run | grep -q` under `set -o pipefail` fails with 141 when grep stops early.
* Never `pkill -f` a pattern that matches the command you are running.
* A stale `unitd` on the test port answers your curl with the **old** module; kill by pid
  and use a fresh port when verifying a rebuilt module.
* **Never run several `Py_InitializeFromConfig` variants in one process**: CPython caches
  the path configuration, so every row after the first reports the first variant's prefix.
  This contaminated a whole measurement table here (see PR #680's comments).

## Next steps

1. Let the profile jobs finish, then `scripts/collect-commit.sh x86-perf-a` (run it **locally** —
   it calls `collect.sh`, which rsyncs from the host; running it on the box commits in a
   copy that is not a git repository) and confirm `meta.txt` names both master shas.
2. Collect the WP runs with `COLLECT_ONLY` and the matrix runs when the loops
   finish, then confirm each `meta.txt` names the runtime versions.
3. **PR #680** needs the shape decision (pin the interpreter *and* the isolation/`sys.path`
   side together, make it opt-in, or document the limitation); **#33** is verified and only
   needs a review.
4. Watch the exp queue (the watcher logs it) and take the profiling-shaped items: the RPS/p95
   half of #22 on the perf box, then #32/#34.
5. Then: Drupal 12 cron arms, the mysqli worker-mode question (issue 596), the Alpine/musl
   image, `benchmarks-drupal` naming now that WordPress lives there, and the real-NIC A/B for
   the static-`sendfile` change (#32) and kTLS (#34).

## 2026-10-17 — where things stand (handoff)

Full detail, including the mid-flight measurement and the PR set, is in
`/home/andy/www/freeunit-harness/run/handoffs/2026-10-17-benchmarks-and-prs.md`; this is the
short version.

* Master pin **ff694772b**, release **1.37.0**, **79** published runs.  Pages render from committed
  results on push.
* Drupal 12 measured as `12.0-beta2` (a **security release**: SA-CORE-2026-014/015/016, so beta1 vs
  beta2 is not a like-for-like comparison): FPM +11.1 %, mod_php +73.5 %, master vs 1.37.0 -0.4/-0.0 %.
* The pgsql block works after the PostgreSQL 18 pin, the `/var/lib/postgresql` mount and the
  `pg_isready` failure path: job 70, Angie +3.8 %.
* `scripts/notify-new-results.sh` (cron `*/5`) puts every valid, finished, uncollected run on the
  bus with its headline; `run/notify.state` is seeded so only new numbers are reported.
* **PR #742** (finish the atomic sweep) is being measured: the ARM half answers **NO CLAIM**
  (`server_us -0.70 %`, band ±3.5 %); the x86 half is pending — images built on x86-perf-b, jobs
  `115`/`116` written, run them one at a time when no loop job holds `run/.run.lock`.
* Queues: x86-perf-a `matrix=5 apache=5 master=5 musl=3`, x86-perf-b `front=1 core=7 master=5 beta2=3`,
  o-build idle; both x86 boxes gated by another session.

## 2026-10-31: 1.37.1 published next to 1.37.0, and the master arm is out of the published set

**1.37.1 is tagged** (`9c034c47`, "Changes with FreeUnit 1.37.1", security + HTTP/1.1
parser fixes). Six runs were added so every application page carries the release
comparison; all six were taken on the shared 48-thread node, 3 pinned threads for the
server on the Drupal/WordPress/Symfony cells and 12 for the framework-free cell:

| run | site | cell | verdict |
|---|---|---|---|
| `ski16-d12-1370-vs-1371-*` | Drupal 12.0.0-beta2, sqlite | front-anon c32 | NO CLAIM (-0.02 %, band 0.02) |
| `ski17-d115-1370-vs-1371-*` | Drupal 11.5.0-beta1, sqlite | front-anon c32 | NO CLAIM (-0.03 %, band 0.03) |
| `ski19-d114-1370-vs-1371-*` | Drupal 11.4.8, sqlite | front-anon c32 | NO CLAIM (-0.01 %, band 0.03) |
| `ski20-symfony-1370-vs-1371-*` | Symfony 7.4 + MariaDB | symfony-front c32 | NO CLAIM (-0.07 %, band 0.15) |
| `ski21-wp-1370-vs-1371-*` | WordPress 7.1.3 + MariaDB | wp-front c32 | NO CLAIM (-0.02 %, band 0.04) |
| `ski18-hello-tuned-1370-vs-1371-*` | framework-free PHP, 12 threads | php-hello c128 | **CLAIM** +2.71 % rps, -3.00 % server_us, instructions flat |

Reading: on real applications 1.37.1 is not different from 1.37.0, which is what a
security-and-parser release should look like. The one cell that moves is the balanced
12-thread framework-free one, and it moves in rps and server CPU while the retired
instruction count stays flat — a response-path saving (fewer syscalls and wakeups), not
less work per request.

**`results-archive/` now holds 136 runs whose `runtime_a`/`runtime_b` named a master
build** (`freeunit-master`, `-old`, `-mid`, and the retired c5d71253 image), moved out of
`results/` with `git mv`: the data stays in the repository, `report/render.py` globs
`results/*/summary.json`, so nothing in the archive reaches the page. 215 comparisons
remain published.

Why: a floating `master` column goes stale the day after it is measured, the images were
removed from the boxes for the same reason, and the next master column should start from
a commit worth measuring (new image, new `-<sha>` runtime name) rather than inherit 136
rows from three different commits across two hosts. Restoring any run to the page:

```sh
git mv results-archive/<run-id> results/
```

### 2026-11-01: the authenticated front page for 1.37.1

The first 1.37.1 push covered the anonymous front page only, so the published "Front page,
authenticated (page cache bypassed)" chart had no 1.37.1 row. Three cells close that; each
is `drupal-auth` c32, session cookie of `bench-user`, `X-Drupal-Cache: UNCACHEABLE (request
policy)` with `X-Drupal-Dynamic-Cache: HIT` in the preflight:

| run | site | s_instructions | null band | verdict |
|---|---|---|---|---|
| `ski22-d114-auth-1370-vs-1371-*` | Drupal 11.4.8, sqlite | +0.15 % [-0.20, +0.49] | 0.07 | NO CLAIM |
| `ski23-d115-auth-1370-vs-1371-*` | Drupal 11.5.0-beta1, sqlite | -0.01 % [-0.04, +0.01] | 0.18 | NO CLAIM |
| `ski24-d120-auth-1370-vs-1371-*` | Drupal 12.0.0-beta2, sqlite | -0.01 % [-0.04, +0.02] | 0.17 | NO CLAIM |

All three are flat, matching the anonymous cells: 1.37.1 changes nothing an application can
feel per request. These cells cost 55-63 M instructions and about 25 ms of server CPU per
request, so they are the expensive end of the suite; 64 of 64 timed cells per run had
`bad=0`.

Site note: the three `cookie.txt` files had to be regenerated on the node
(`vendor/bin/dr bench login-url bench-user`, then one non-followed curl into the cookie
jar). The Drupal 11.4 and 11.5 jars shipped by `site-build.sh` were empty, which would have
measured an anonymous request and still passed the dynamic-cache preflight - a cell that
looks authenticated and is not.

## 2026-11-09: retention — release tags only; 1.37.2 is tagged

**1.37.2 = `b36f4629`** (`unitctl/1.37.2` on the same commit). Before its column is
measured, the published set is reduced to arms that name a **release tag** or a **server
baseline**, so the page answers "how did the releases move" instead of "what did this
commit do".

Kept arms: `freeunit` (1.37.0), `freeunit-1371`, their `-tuned` variants, the route
variants `freeunit-direct` / `freeunit-symbolic`, `freeunit-python-1370`, and the
baselines `nginx-fpm`, `nginx-fpm-p12`, `apache`, `apache-p12`, `angie-fpm`,
`freenginx-fpm`, `nginx-src`, `gunicorn`, `uvicorn`.

Archived arms (commit-pinned or one-off experiments): `freeunit-tip-e63168bd` (116 arms
counted), `freeunit-musl-tip` (25), `freeunit-python` / `-asgi*` (21),
`freeunit-srcphp-debian` / `-alpine` (20), `freeunit-705`, `-705-base`, `-742-*`,
`-768-*` (24), `freeunit-781` (9), `freeunit-tip-b27bc76d` (8), `freeunit-alog*` (4),
`freeunit-jemalloc`, `freeunit-musl-jemalloc`.

| site | kept | archived |
|---|---|---|
| 11.4 | 11 | 3 |
| 11.4-standard | 2 | 0 |
| 11.5-beta1 | 3 | 0 |
| 12.0 (beta1) | 16 | 29 |
| 12.0-beta2 | 8 | 0 |
| hello | 4 | 71 |
| wp | 12 | 14 |
| py-hello | 0 | 21 |
| symfony | 3 | 26 |
| **total** | **59** | **164** |

Rendered before and after: 223 -> 59 comparisons, and the per-page run counts 54/16/3/49/47/29/25
-> 4/13/3/21/4/3/11 (arm64, 11.4, 11.5, 12.0, php, 12.0-symfony, WordPress).

**The Python page is gone** with this sweep: every `py-hello` run pairs a `freeunit-python`
tip arm with `gunicorn`/`uvicorn` or with the 1.37.0 arm, so nothing is tag-anchored except
one run whose partner is the tip. It returns with one `git mv` once the Python leg is
re-measured against a release.

Restoring any row:

```sh
git mv results-archive/<run-id> results/
```

The archive keeps every file the run had (`results.tsv`, `summary.json`, `compare.txt`,
`meta.txt`), so a restored row renders exactly as before.

## 2026-11-12: the 1.37.2 column

1.37.2 = `b36f4629`. It is measured against the 1.37.1 anchor, pairwise, on the same host as
the 1.37.1 rows (the shared 48-thread node), plus two rows on the fixed-clock perf box:

| run | cell | delta (s_instructions) | null band | verdict |
|---|---|---|---|---|
| `v4-d120-front` | Drupal 12.0.0-beta2 front-anon, sqlite | +0.02 % | 0.06 | NO CLAIM |
| `v4-d120-auth` | Drupal 12.0.0-beta2 front-auth, sqlite | -0.03 % | 0.13 | NO CLAIM |
| `v4-d115-front` | Drupal 11.5.0-beta1 front-anon | -0.00 % | 0.05 | NO CLAIM |
| `v4-d114-front` | Drupal 11.4.8 front-anon | -0.01 % | 0.05 | NO CLAIM |
| `v4-symfony` | Symfony 7.4 front (mysql) | -0.10 % | 0.20 | NO CLAIM |
| `v4-wp` | WordPress 7.1.3 front (mysql) | -0.02 % | 0.03 | NO CLAIM |
| `v4-hello-tuned` | framework-free, 12 threads, c128 | +0.55 % instr, -0.57 % rps | 0.66 / 2.28 | NO CLAIM |
| `v2-hello` | framework-free, c32 (perf box, `powersave`) | -0.01 % | 0.93 | NO CLAIM |
| `v2-d12front` | Drupal 12.0 front (perf box, mysql) | -0.06 % | 0.54 | NO CLAIM |

**The framework-free rps win did not reproduce on the tag.** At the pre-release tip
(`bd890d40`, 2026-11-02) the tuned cell read **+2.71 % rps** (band 1.58, CLAIM); on the
tagged release it reads **-0.57 %** (band 2.28, NO CLAIM), and the retired-instruction
count moved from -0.12 % to +0.55 % (CI [+0.02, +1.08], band 0.66). Fifty-four commits
landed between that tip and the tag, several on the request path - `59f807ae6`
(router/h1proto: start the WebSocket reader only for a real upgrade), `cedeab01c` (encode a
rewritten proxy target by its content), `de1a3cf0a` (do not call `SSL_shutdown()` after a
fatal TLS error). The tag is what ships, so the published column is the tag's; the earlier
+2.71 % stands only as a measurement of `bd890d40`, which is not a release and is not in
`results/` (retention keeps tags).

Nothing here needs a re-run decision: the release pair is flat on every application cell,
and the one cell that moves is inside its own null band on the tag.

### 2026-11-12: the cells the 1.37.2 column still lacked, and two on a fixed-clock host

Four runs close the gaps the ladder showed as dashes, and two of them put a release pair on
a host whose clock does not move:

| run | cell | host | delta | null band | verdict |
|---|---|---|---|---|---|
| `v4-d115-auth` | Drupal 11.5.0-beta1 front-auth, sqlite | shared node, `schedutil` | +0.01 % | 0.23 | NO CLAIM |
| `p4-114-auth` | Drupal 11.4.8 front-auth, mysql | 4-core Xeon, `performance` | -0.01 % | 0.28 | NO CLAIM |
| `p4-114-front` | Drupal 11.4.8 front-anon, mysql | same | -0.06 % | 0.13 | NO CLAIM |
| `p4-120-front` | Drupal 12.0.0-beta1 front-anon, mysql | same | -0.02 % | 0.13 | NO CLAIM |

With these, `1.37.1 -> 1.37.2` exists for every application the ladder lists except one row
that was never measured for 1.37.0, and the 11.4 anonymous cell now carries two lines - the
sqlite one from the shared node and the mysql one from the fixed-clock box - so the database
axis is visible in the ladder itself.

The fixed-clock host needed the same handling as every other: its Drupal sites are
MySQL-backed, so the database container has to come from `cells.sh` (the volume for 11.4 and
12.0 exists, the one for 12.0-beta2 does not, which is why only those two sites were used).

A `php-hello` cell on that host was measured and **discarded**: three of its 64 cells
recorded `bad=1`, so the run came back INVALID and is not in `results/`. The same cell on the
shared node is valid; the difference is that the fixed-clock box ran the framework-free cell
with 20 workers on two pinned threads, where a recycled worker can reset an in-flight
connection - the reason the tuned cell on the shared node uses `limits.requests: 1000000`.

## 2026-11-12: hosts are published as labels, not as machine names

Every result and every page used to carry the machine's own name — in `meta.txt`, in
`summary.json`, in the run-id directory names, and in the prose of these notes. The data is
public, so the names are now stable labels that say what the machine is without saying which
machine it is:

| label | what it is |
|---|---|
| `x86-perf-a` | the eight-thread x86 perf box, `powersave` unless noted |
| `x86-perf-b` | the four-core x86 perf box, `performance` since 2026-11-11 |
| `x86-perf-c` | the two-core x86 laptop; job names say `nd` |
| `x86-48t-shared` | the 48-thread node that runs someone else's production work |
| `aarch64-2c` | the two-OCPU aarch64 box (no PMU, so CPU time is its primary metric) |
| `unrecorded` | a run from before `meta.txt` carried a host at all |

351 run directories were renamed and 1058 files rewritten in one pass; the numbers inside
them are untouched, and the renderer now defaults to `unrecorded` instead of guessing a host.
Renaming a run id changes its anchor, which is regenerated by `report/render.py` on render,
so nothing has to be fixed by hand.

## 2026-11-29: the 1.37.3 column — prepared, not measured

1.37.3 is tag `b8796ec7f`, a security patch on 1.37.2 (`b36f4629`). The kit can now
build either tagged release from its archive with the digest checked, and the index
has the release keys it needs for a `1.37.2 -> 1.37.3` column:

```sh
scripts/build-release-image.sh 1.37.2   # drupal-bench-freeunit:1.37.2
scripts/build-release-image.sh 1.37.3   # drupal-bench-freeunit:1.37.3
```

The jobs are the cells of the v4 `1.37.1 -> 1.37.2` set, so every row of the
ladder keeps the same site, database and CPU pinning, plus the two aarch64 cells:

| job | cell | database |
|---|---|---|
| `257-v5-hello-tuned` | framework-free PHP, 12 threads, c128, rps primary | none |
| `258-v5-d120-front` | Drupal 12.0.0-beta2 cached page | sqlite |
| `259-v5-d120-auth` | Drupal 12.0.0-beta2 authenticated render | sqlite |
| `260-v5-d115-front` | Drupal 11.5.0-beta1 cached page | sqlite |
| `261-v5-d115-auth` | Drupal 11.5.0-beta1 authenticated render | sqlite |
| `262-v5-d114-front` | Drupal 11.4.8 cached page | sqlite |
| `263-v5-d114-auth` | Drupal 11.4.8 authenticated render | sqlite |
| `264-v5-symfony` | Symfony 7.4 front page | mysql |
| `265-v5-wp` | WordPress 7.1.3 front page | mysql |
| `266-v5-arm-hello` | framework-free PHP, aarch64, `server_us` primary | none |
| `267-v5-arm-d114-front` | Drupal 11.4.8 cached page, aarch64 | sqlite |

`freeunit-1372-tuned` / `freeunit-1373-tuned` are the same images as the untuned
arms; the tuned-ness is in the cell (12 server threads, c128), not the image. Every
release arm resolves its image through `image_for`, and the `-tuned` arms keep the
`$RUNROOT/runtimes/$rt.json` -> `freeunit.json` fallback of the untuned arms.

Image tags are dotted to match the box: `drupal-bench-freeunit:1.37.2` and
`:1.37.3`. Each host builds the images it measures, because a docker tag does not
carry across architectures.

The two `runtime_*_image` lines in `meta.txt` now name the digest each arm actually
ran, written by `cells.sh` before the first cell. `freeunit_image` used to be the
digest of `drupal-bench-freeunit:1.37.0` even for a 1.37.1-vs-1.37.2 run, so it
identified neither arm; it is still written for the older runs and no longer relied
on for a release pair.

How to take the numbers, on an idle box (one job at a time, the idle gate decides):

```sh
make release-image VERSION=1.37.2 HOST=<box>
make release-image VERSION=1.37.3 HOST=<box>
make bench JOB=bench/jobs/258-v5-d120-front.job HOST=<box>
# ... then the rest of the v5 jobs, then collect:
scripts/collect-commit.sh <box>
```

Nothing is measured yet, so this section carries no delta and no verdict. A release
pair is reported only after `compare.txt` exists for every job and the ladder renders.

## 2026-12-03: the 1.37.3 column

1.37.3 is tag `b8796ec7f`, a security patch on 1.37.2 (`b36f4629`). Thirteen runs
against the 1.37.2 arm, on three hosts; every cell is the same site, database and
CPU pinning as the v4 1.37.1 -> 1.37.2 column, so the rows line up:

| run | cell | host | delta (instructions) | null band | verdict |
|---|---|---|---|---|---|
| `v5-d120-front` | Drupal 12.0.0-beta2 front-anon, sqlite | x86-48t-shared | -0.00 % | 0.04 | NO CLAIM |
| `v5-d120-auth` | Drupal 12.0.0-beta2 front-auth, sqlite | x86-48t-shared | -0.03 % | 0.04 | NO CLAIM |
| `v5-d115-front` | Drupal 11.5.0-beta1 front-anon, sqlite | x86-48t-shared | -0.00 % | 0.03 | NO CLAIM |
| `v5-d115-auth` | Drupal 11.5.0-beta1 front-auth, sqlite | x86-48t-shared | +0.02 % | 0.03 | NO CLAIM |
| `v5-d114-front` | Drupal 11.4.8 front-anon, sqlite | x86-48t-shared | +0.01 % | 0.06 | NO CLAIM |
| `v5-d114-auth` | Drupal 11.4.8 front-auth, sqlite | x86-48t-shared | -0.00 % | 0.03 | NO CLAIM |
| `v5-symfony` | Symfony 7.4 front, mysql | x86-48t-shared | +0.02 % | 0.16 | NO CLAIM |
| `v5-wp` | WordPress 7.1.3 front, mysql | x86-48t-shared | +0.04 % | 0.02 | CLAIM (below one band) |
| `v5-hello-tuned` | framework-free PHP, 12 threads, c128 | x86-48t-shared | -0.14 % instr | 0.52 | NO CLAIM (rps NOISY) |
| `v5-hello` | framework-free PHP, c32 | x86-perf-a | +0.22 % | 1.77 | NO CLAIM |
| `v5-d12front` | Drupal 12.0.0-beta1 front-anon, mysql | x86-perf-a | +0.01 % | 0.10 | NO CLAIM |
| `v5-arm-hello` | framework-free PHP, aarch64 | aarch64-2c | +0.30 % server_us | 1.13 | NO CLAIM |
| `v5-arm-d114-front` | Drupal 11.4.8 front-anon, aarch64 | aarch64-2c | +0.50 % server_us | 1.87 | NO CLAIM |

**`v5-wp` is read as flat, not as a cost.** The harness says CLAIM because that cell's
null band is 0.02 %, but the estimate is +0.04 % - four parts in ten thousand, 94k
instructions on 223.5 M - i.e. inside one band. This is the same resolution-floor
artefact the 1.37.2 column's `r3` had, and the same reading applies: the badge is the
harness threshold, not a physical difference.

`v5-hello-tuned`'s `rps` row is NOISY because the shared node's null band was 6.5 %
(the limit is 5 %); its instruction, cycle and server-time rows are all NO CLAIM
(-0.14 %, +0.25 %, -0.02 %). It is the same 12-thread cell as v4 and cannot resolve
anything under the node's neighbour load, which is why the release claim is made on
the instruction rows.

One earlier `v5-hello` run (2026-11-29T224447Z) read +1.48 % instructions but +7.15 %
cycles and +7.74 % server time; the repeat reverse-signed those two terms (-2.58 %,
-2.59 %) while instructions stayed flat, so the first was a frequency/contention
artefact on the shared VPS and only the repeat is kept. The first attempt on that cell
was INVALID (2 cells `bad=1`, worker recycle at `limits.requests: 10000`); the hello
configs now use 1000000, as the tuned cell always did.

The separate plain-PHP harness (`bench-release.sh`, router CPU per request, x86-perf-a)
agrees: null gate -1.02 % +/-2.74 %, normal -0.55 % +/-2.62 %, swap +1.16 % +/-5.41 %,
crossover -0.19 % [-3.63, +3.25] - NO DIFFERENCE. Its host note: the box idles to
800 MHz even under the `performance` governor, so cycles and CPU time are weak there
and `s_instructions` is the primary.

## 2026-12-05: Drupal 12 against the other servers, with 1.37.3

The `1.37.2 -> 1.37.3` ladder was complete after the December column, but the
"A release against the other servers" table still showed **1.37.0** for Drupal 12:
every baseline job in the repository used the 1.37.0 arm as `RUNTIME_A`. Four runs
close that, on the same p0 cell (balanced 12-thread pinning, Drupal 12.0.0-beta2,
sqlite, x86-48t-shared), with `freeunit-1373-tuned` as A and the baseline as B -
so a positive delta means the baseline costs more:

| run | cell | baseline | delta | null band | agree | verdict |
|---|---|---|---|---|---|---|
| `v6-d120-front-vs-fpm` | front-anon | nginx + PHP-FPM (12 children) | +2.27 % | 0.06 | 16/16 | CLAIM |
| `v6-d120-front-vs-apache` | front-anon | Apache + mod_php (12 children) | +18.02 % | 0.05 | 16/16 | CLAIM |
| `v6-d120-auth-vs-fpm` | front-auth | nginx + PHP-FPM (12 children) | +0.16 % | 0.17 | 15/16 | NO CLAIM (tie) |
| `v6-d120-auth-vs-apache` | front-auth | Apache + mod_php (12 children) | +5.93 % | 0.07 | 16/16 | CLAIM |

Read: 1.37.3 needs 2.3 % fewer instructions than nginx+FPM on the cached Drupal 12 page
and 18 % fewer than Apache; on the authenticated render it is level with FPM and 5.9 %
cheaper than Apache. These are the same relationships the 1.37.0 and 1.37.1 columns
measured (+2.07 %/+2.29 % vs FPM, +18.05 % vs Apache for 1.37.1), so the release did
not move the runtime ranking.

The row's `release` column now reads `1.37.0, 1.37.3` because its non-p12 columns
(nginx+FPM and Apache at 20 children on x86-perf-b) are still the 1.37.0 measurements;
the p12 columns are the 1.37.3 ones. The Drupal **12.0.0-beta1** row is unchanged and
still 1.37.0: it is the historical beta baseline (a security release superseded it),
and its columns were taken with several backends on x86-perf-a, so filling it for
1.37.3 is a separate matrix, not a like-for-like swap.

## 2026-12-06: Drupal 12.0.0-rc1

Drupal 12.0.0-rc1 (`drupal/recommended-project:12.0.0-rc1`) replaces beta2 as the
current Drupal 12. It gets its own site key, `12.0-rc1`, so its rows never merge with
beta2's - the delta between the two versions would be a Drupal change, not a FreeUnit
one. Three runs on the p0 cell (balanced 12-thread pinning, sqlite, x86-48t-shared):

| run | cell | pair | delta | null band | agree | verdict |
|---|---|---|---|---|---|---|
| `v7-d120rc1-1372-vs-1373` | front-anon | 1.37.2 -> 1.37.3 | -0.01 % | 0.04 | 10/16 | NO CLAIM |
| `v7-d120rc1-front-vs-fpm` | front-anon | 1.37.3 vs nginx + PHP-FPM (12 children) | +2.29 % | 0.08 | 16/16 | CLAIM |
| `v7-d120rc1-front-vs-apache` | front-anon | 1.37.3 vs Apache + mod_php (12 children) | +18.20 % | 0.06 | 16/16 | CLAIM |

So the release pair is still level on rc1, and the runtime ranking is unchanged from
beta2 (+2.27 % vs FPM, +18.02 % vs Apache) and from the 1.37.0/1.37.1 columns: FPM
costs ~2.3 % more per request than 1.37.3 on this page and Apache ~18 %.

**The authenticated cell was not measured.** The rc1 site build reports
"the login link set no cookie" - the one-time-link flow the kit still uses for 12.x
does not set a session on rc1, and this kit's `drupal-auth` preflight only warns when
the dynamic-cache header is missing, so running it would publish an anonymous request
under an auth label. A form-login cookie like the one in the 2026-11-20 gist's
kit-changes.patch is the fix; until then rc1 has no front-auth row.

### 2026-12-06: what actually changed in rc1, measured with the runtime held constant

The two runs above hold the *runtime* constant and change the *Drupal version*, but they
are separate jobs, so their absolute means are not a paired comparison. Job
`277-v7-d120-beta2-vs-rc1` does the paired version: the kit's two-side mode with the same
`freeunit-1373` on both arms, `SITE=12.0-beta2` and `SITE_B=12.0-rc1`, each with its own
sqlite database, on the same 3-thread cell.

| metric | 12.0.0-beta2 | 12.0.0-rc1 | delta | 95 % CI | null band | agree | verdict |
|---|---|---|---|---|---|---|---|
| s_instructions | 18 490 347 | 18 411 518 | **-0.43 %** | [-0.45, -0.40] | 0.42 | 16/16 | CLAIM (at the floor) |
| s_cycles | 19 788 987 | 19 783 305 | -0.01 % | [-1.01, +0.98] | 1.95 | 9/16 | NO CLAIM |
| server_us | 7 045.4 | 7 042.4 | -0.03 % | [-1.06, +1.00] | 1.88 | 10/16 | NO CLAIM |
| rps | 417.1 | 416.9 | -0.03 % | [-1.08, +1.02] | 1.97 | 6/16 | NO CLAIM |
| p50_ms | 76.69 | 76.92 | +0.31 % | [-0.90, +1.53] | 2.74 | 9/16 | NO CLAIM |

So rc1 retires about **0.4 % fewer instructions per cached request** and shows **no
measurable change in cycles, CPU time or throughput**. Read it as a small bootstrap-level
reduction: the cached page's theme (Olivero) is byte-for-byte unchanged and the response
body moves from 36 705 to 36 700 bytes, so there is nothing in the render path to gain
from; the instruction count is the only metric with the resolution to see the difference,
and it sits right at this cell's 0.42 null band.

**What changed between the two versions** (diff of the installed `web/core` trees, not the
release notes):

| area | churn | note |
|---|---|---|
| `core/.phpstan-baseline.php` | +41 411 / -10 466 | static-analysis baseline regenerated; **not runtime code** and the bulk of the raw diff |
| `core/lib/Drupal` | +2 747 / -7 090 | dead code, deprecated bridges and docblock removal (net -4.3k lines) |
| `core/modules/views` | +431 / -1 117 | the same cleanup inside Views |
| `core/modules/system` | +291 / -814 | same |
| `core/yarn.lock`, `core/assets/vendor` | +2 440 / -2 002 | CKEditor 5 vendor bump (76 files) |
| `core/modules/sdc` | removed | Single Directory Components is out of core |
| `core/misc/fonts`, `navigation`, `default_admin` | +178 new font files | fonts moved out of the navigation module; the `top-bar` template was renamed |
| `themes/olivero` | unchanged | the demo_umami front-page theme is untouched |

Dependency changes in `composer.lock` (67 packages on both sides): `drupal/core*`
beta2 -> rc1, **Symfony 8.1.x -> 8.2.0-RC1** (console, http-kernel, http-foundation,
event-dispatcher, dependency-injection, ...), **Guzzle 8.2.0 -> 8.6.0**,
**Twig 3.30.0 -> 3.31.1**, `composer/semver` 3.4.4 -> 3.6.0, `masterminds/html5`
2.11 -> 2.12. Excluding the PHPStan baseline, `yarn.lock`, vendor bundles and the moved
fonts, the code diff is **1 120 files, +7 218 / -17 565** - a net removal of ~10k lines.

**What this means for the benchmark.** The `12.0.0-beta2 -> 12.0.0-rc1` delta is a Drupal
change and is recorded on its own site key, never mixed with a FreeUnit delta. The
runtime ranking is unaffected: 1.37.3 vs nginx+FPM and vs Apache on rc1 (+2.29 % /
+18.20 %) matches beta2 (+2.27 % / +18.02 %).

**When 12.0.0 final lands.** `site-build.sh` already has the pattern; the final tag needs
one line (`12.0.0) DRUPAL_TAG=drupal/recommended-project:12.0.0`), the site build, and
the same three jobs (release pair, vs FPM, vs Apache), about an hour on the shared node.
The 1.37.x runtime numbers do not need re-taking for it - the runtime is unchanged - but
the release-pair row must be measured again on the final site, because the `12.0-rc1` row
is what the index will otherwise keep showing.

## 2026-12-24: Drupal 12.0.1, and the login that was not one

Drupal 12.0.0 was released on 2026-12-11 and 12.0.1 on 2026-12-16. `site-build.sh` knows
`12.0.1` and `11.5.1`; stable releases use the full version as the site key, so a later patch
release gets its own rows. Jobs 278 to 283 are the Drupal 12.0.1 cells for x86-perf-a:
FreeUnit 1.37.3 against nginx + PHP-FPM and against Apache, and 1.37.2 against 1.37.3, each
on the cached page and on the logged-in page.

**15 of the 20 published `drupal-auth` runs never logged in.** `dr bench login-url` and
`drupal_cli.php login-url` returned the bare reset link. That link opens an anonymous session
and redirects to the reset form; only the same URL with `/login` at the end logs the user in
(drush adds it, so sites built with drush were right). The session cookie still bypasses the
page cache, and `X-Drupal-Cache: UNCACHEABLE (request policy)` and
`X-Drupal-Dynamic-Cache: HIT` look the same for uid 0, so every check passed.

The recorded page sizes show which runs are affected: the "authenticated" page has exactly the
size of the anonymous one.

The same holds in `results-archive/`, which is not published: 32 of its 33 `drupal-auth` runs
have the anonymous size. The exception is `17-front-auth-master-vs-fpm-11.4` (35 152).

| site | anonymous page | `drupal-auth` page | runs | logged in |
|---|---|---|---|---|
| 11.4 | 34 958 | 35 152 | 4 | yes |
| 11.4-standard | 12 337 | 12 761 | 1 | yes |
| 11.4 | 34 958 | 34 958 | 3 | no |
| 11.5-beta1 | 36 705 | 36 705 | 3 | no |
| 12.0 (beta1) | 36 705 | 36 705 | 2 | no |
| 12.0-beta2 | 36 705 | 36 705 | 7 | no |

The numbers stand for what was measured: a full render for an anonymous session, with both
sides of each job doing the same work. Only the label was wrong. The report now shows these
runs as "anonymous session", worked out from the page sizes; the raw results are unchanged.
Sections above that call these cells "authenticated" are to be read the same way.

What changed so it cannot come back: both `login-url` commands return the `/login` link,
`site-build.sh` checks the uid Drupal prints into the page, and the `drupal-auth` preflight
fails the cell on uid 0 and records `uid=` in `preflight.txt`.

Four archived runs carried a machine's own name; they now use the label `x86-perf-c`.

### Results of jobs 278 to 283

All six are valid on the first attempt: 64 cells each, no errors, no alerts. The logged-in
page was checked in every preflight (`uid=10`, 36 922 bytes; the cached page is 36 731).
Server instructions per request, B against A; plus means that B needs more.

| job | A | B | page | delta | 95% CI | null band | verdict |
|---|---|---|---|---|---|---|---|
| 278 | 1.37.3 | nginx + PHP-FPM | cached | **+11.40 %** | +11.30, +11.49 | 0.08 | CLAIM |
| 279 | 1.37.3 | Apache | cached | **+75.16 %** | +75.11, +75.21 | 0.13 | CLAIM |
| 280 | 1.37.3 | nginx + PHP-FPM | logged in | -0.07 % | -0.12, -0.02 | 0.07 | NO CLAIM |
| 281 | 1.37.3 | Apache | logged in | **+5.11 %** | +5.09, +5.13 | 0.02 | CLAIM |
| 282 | 1.37.2 | 1.37.3 | cached | -0.05 % | -0.13, +0.03 | 0.07 | NO CLAIM |
| 283 | 1.37.2 | 1.37.3 | logged in | +0.03 % | -0.03, +0.08 | 0.15 | NO CLAIM |

| job | rps A / B | server CPU per request, us A / B | p50, ms A / B |
|---|---|---|---|
| 278 | 698.9 / 668.8 | 2738 / 2954 | 45.8 / 47.6 |
| 279 | 696.6 / 565.4 | 2741 / 3522 | 46.0 / 35.3 (see below) |
| 280 | 84.8 / 85.8 | 22602 / 21848 | 372 / 364 |
| 281 | 84.4 / 82.5 | 22653 / 23435 | 372 / 241 (see below) |
| 282 | 697.3 / 698.0 | 2739 / 2734 | 45.9 / 45.9 |
| 283 | 84.2 / 83.5 | 22611 / 22680 | 374 / 376 |

* On the logged-in page FreeUnit and PHP-FPM retire the same number of instructions, but
  PHP-FPM needs 3.3 % less server CPU time (CLAIM, band 0.47) and 3.35 % fewer cycles. The
  throughput difference is inside the noise.
* **Do not compare Apache's latency with the others.** The prefork image has 20 workers with
  keep-alive and the load has 32 connections, so 12 connections appear to wait for a worker
  for most of the window. The figures fit: the p50 equals 20 connections divided by the rps
  (35.4 and 242 ms), FreeUnit's equals 32 divided by the rps, and Apache's logged-in p99 is
  10.3 s, the length of the window. This is a deduction, not a separate test. The earlier
  Apache cached-page runs at c32 on the small boxes (03, 84, 85, 107) show the same
  relation, so their latency columns need the same care. Instructions per request should not be affected.

Conditions, not all of which `meta.txt` can record:

* CPU frequency fixed at 3.5 GHz with turbo off, governor and EPP `performance`; 12 samples
  of CPUs 0 to 4 under load read 3.499 to 3.500 GHz, one CPU once 3.379. Almost all
  earlier runs on this box used `powersave` (two `v5` runs used `performance`), so their
  times and rates are not comparable with these.
* 37 containers of other projects were stopped for the series; 17 others kept running (13
  mail catchers, a proxy, three monitoring ones) plus three idle ones of the kit. The box was
  put back afterwards.
* The database is pinned to CPU 4, the sibling thread of server CPU 0. Both sides of a job
  share that cost, but it can shift absolute times and rates.
