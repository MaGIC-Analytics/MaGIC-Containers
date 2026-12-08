# missing_packages: requests for packages an image lacks

Module tasks never edit a Dockerfile, an `environment.yml` or an `environment.lock.txt`. Only
task 01 (which created the images) and task 11 (the freeze) edit those files. A module task that
needs an R or Python package that `magic-r-de`, `magic-r-enrich` or `magic-r-report` lacks writes
a request here instead, carries on with everything that does not need the package, and reports
it. Task 11 applies all requests in one rebuild before the images are published.

## Who writes which file

One file per task: `missing_packages/task_<NN>.txt` (for example `task_05.txt`), written only by
the task with that number. No task edits another task's file.

## Format

One request per line, **four tab-separated fields**, in this order:

| Field | Content |
|---|---|
| 1 | image name: `magic-r-de`, `magic-r-enrich` or `magic-r-report` |
| 2 | conda spec with channel, `channel::package[=version]`, for example `conda-forge::r-foo=1.2` |
| 3 | the test the missing package blocks (the module's test file and the test's name, enough for task 11 to find it), or `-` when no test is blocked |
| 4 | reason |

- The separators are real tab characters; no field contains a tab.
- Lines starting with `#` are comments. A file holds request lines and comment lines only (no
  blank lines).
- Field 3 is `-` when no test is blocked.
- A module task writes its code and its test as if the package were present and names the
  failing test in field 3. After the freeze, task 11 records that test's first snapshot.

Example line (written with real tabs; the package and the test are made up):

```text
magic-r-de	conda-forge::r-foo=1.2	modules/magic/de/plots/tests/main.nf.test: golden - three contrasts - defaults	draws the UpSet figure
```

## Check

Every writer, and task 11, checks a request file with this line. It prints nothing and exits 0
for a valid file; it prints `bad line <n>` and exits 1 for any line that is not a comment and
does not have exactly four tab-separated fields:

```bash
awk -F'\t' '!/^#/ && NF != 4 { print "bad line " NR; bad = 1 } END { exit bad }' missing_packages/task_<NN>.txt
```

## What task 11 does with the requests

Task 11 (the freeze) applies all requests in one rebuild per image before the images are
published, following the "Rebuild procedure" in each image's `README.md`
(`containers/<image>/README.md`): pinned spec added to `environment.yml`, lock extended without
re-solving the existing pins, library added to `tests/checks.sh`, rebuild, both smoke tests, then
the blocked tests are re-run and their first snapshots recorded.
