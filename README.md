# data-modeling-museum

**One coffee chain, four data models, measured.**

"Kimball or Data Vault or One Big Table?" is usually argued from personal experience. This repository builds all four contenders on the same data, in dbt and DuckDB:

- a simulated Vietnamese coffee chain over 547 days, with memberships, promotions, store openings and closings, staff shifts, and late and corrected data;
- the same ten business questions for every model;
- the same business changes after the models were frozen.

Then it measures what each model costs.

The goal is not to crown a winner. It is to show which model fits which situation, with a number behind each claim. Choosing a model is a trade between:

- the effort to build it;
- what it costs to run every day;
- how quickly a new analyst can query it;
- how much a team has to coordinate when the business changes.

Each metric here makes one side of that trade visible.

| Model | Core layer | Presentation layer | Canon |
|---|---|---|---|
| `3nf` | Normalized, integrated, time-variant warehouse | Dimensional mart built from the core | Inmon, Corporate Information Factory |
| `kimball` | Star schema with conformed dimensions | Same | Kimball, The Data Warehouse Toolkit |
| `data_vault` | Raw vault (hubs, links, satellites) plus PIT and bridge | Information mart | Linstedt and Olschimke, Data Vault 2.0 |
| `obt` | Intermediate, history-aware building blocks | One wide table per business process | Common practice on columnar engines |

All four read the same shared staging, so any difference after staging comes from modeling alone.

## Status: paused, results preliminary

The four models, ten main questions, five hidden questions, five challenges and the whole measurement harness are built. The models are frozen.

The numbers below come from one run at the `medium` scale, about 3.5 million order lines. The benchmark at `large` (30 million) and nine of the 23 challenge runs are still to be done. See [To be continued](#to-be-continued).

## Results at a glance

Medium scale, one run. Each column is its own measure, never added up. Details, sources and caveats are in [`docs/findings.md`](docs/findings.md) and [`results/`](results/).

| | kimball | 3nf | data_vault | obt |
|---|---|---|---|---|
| **Correctness**: main answers matching the reference | 10 of 10 | 20 of 20 (core and mart) | 20 of 20 (core and mart) | 20 of 20 (core and mart) |
| **Consumption**: joins over the ten questions, core / presentation | 23 / 23 | 44 / 23 | 59 / 23 | 21 / 9 |
| **Consumption**: core query time against Kimball | 1 | 1.0 to 5.2 times | 5.1 to 44 times | 1.0 to 4.3 times |
| **Production**: full build | 39.9 s | 51.8 s | 286.4 s | 64.4 s |
| **Production**: daily load, median | 19.6 s | 18.0 s | 30.3 s | 21.7 s |
| **Production**: storage, compact | 112.5 MiB | 367.3 MiB | 944.5 MiB | 259.8 MiB |
| **Production**: dbt models | 11 | 30 | 48 | 9 |
| **Evolution**: lines changed, N1.1 boundary merger | +53 -4 | +59 -5 | +113 -8 | +73 -12 |
| **Evolution**: lines changed, N2.1 new delivery source | +86 -1 | +229 -0 | +241 -1 | +163 -22 |
| **Evolution**: hidden questions needing a model change | 0 of 5 | 0 of 5 | 0 of 5 | 3 of 5 |
| **Governance**: G1 erasure, steps and seconds | not run yet | 1 step, 20.2 s, one report wrong after | 3 steps, 58.6 s | not run yet |

What stands out so far:

- **The three marts are the same star.** The 3NF and Data Vault presentation layers ended up with Kimball's SQL, question by question. The difference is everything underneath, and who has to own it.
- **Data Vault's raw layer is not for analysts.** It is 5 to 44 times slower than Kimball and needs up to 11 joins for a question Kimball answers with 2. Its daily load was also the slowest here.
- **OBT has the fewest joins but pays later.** It was fastest on only 4 of 10 questions. It needed a model change for 3 of 5 unforeseen questions, and its consumers rewrote 6 answer files when a new source arrived.
- **Kimball absorbed the most for the least:** the smallest file, the fastest full build, the smallest changes, and no model change for any hidden question.

The findings read these numbers for three situations: a three-person startup, an enterprise with thirty sources and five teams, and an organization under strict personal data rules. They also compare every pre-registered prediction with what was measured.

## Quick start

Needs Python 3.11 or later and [uv](https://docs.astral.sh/uv/).

```sh
git clone https://github.com/nguyenngocthien0206/data-modeling-museum.git
cd data-modeling-museum
uv sync
uv run museum all --scale small
```

`museum all` generates the data, builds staging and the four models, checks every answer against the reference, runs the metrics and writes the report into `data/small/results/`. `small` is the scale for trying things out; `medium` and `large` take hours.

| Command | Does |
|---|---|
| `uv run museum generate --scale small` | Generate the landing data (`small`, `medium` or `large`) |
| `uv run museum build --model kimball` | Build staging or one model |
| `uv run museum verify` | Check every model against the reference answers |
| `uv run museum bench` | Run the metrics |
| `uv run museum challenge run n1_1_admin_merger` | Run one challenge on every model (`--all` for all of them) |
| `uv run museum challenge diff n1_1_admin_merger obt` | Show one model's change for a challenge |
| `uv run museum report` | Turn the results into markdown and charts |
| `uv run pytest` | Run the tests (about two hours, most of it the challenge tests) |

`make` targets wrap the same commands, for systems that have `make`.

## How the comparison stays fair

The rules are in [`docs/design.md`](docs/design.md), section 12. In short:

- **Canon.** Each model follows its literature and a checklist in [`docs/checklists/`](docs/checklists/). Every deviation is written down with a reason; the larger ones are in [`docs/adr/`](docs/adr/).
- **No anticipation.** The base models serve the base requirements only.
- **Pre-registered predictions.** [`docs/predictions.md`](docs/predictions.md) was written before any metric code existed and is locked by a hash in `fairness-lock.json`. CI fails if it changes.
- **Frozen models.** Once all four were built, a second lock froze the models and the main question SQL. Every later change goes through a challenge overlay and is measured as a diff.
- **Hidden questions.** Five questions were written by the owner after the freeze, to test how each model copes with something nobody prepared for.
- **Correct before fast.** A model gets no query time for a question it answers wrongly.
- **No total score.** The axes are never summed.

## Limitations

- **Preliminary numbers:** medium scale and one run.
- **Simulated data and two sources.** Real data is messier, and Data Vault and Inmon are designed for many sources and many teams, which this setup understates.
- **A columnar engine,** which favors wide scans.
- **One builder.** All four models were built by the same side, against checklists.

The full list is in the [findings](docs/findings.md#limitations).

**If you think a model was built badly, open a pull request that improves it, following its checklist.** That is the point of the museum: every model should be the best version of itself, and the numbers will be rerun.

## To be continued

- The large run, all challenges included, and a second bench to measure the spread between runs.
- The missing challenge runs: N2.2 on three models, N2.3 on all four, G1 on Kimball and OBT. Two G1 solutions need a fix first.
- A bench problem that loses dbt's own build timings when the data folder is relative.
- Faster challenge runs: count removed rows only where they are reported, and compute each challenge's oracles once.
- Post-MVP:
  - more challenges (one-to-many phones, regional prices, foreign branches, reproducing a past report);
  - a Postgres engine;
  - text-to-SQL usability;
  - a fifth model.

## Repository layout

```text
src/museum/      Python package: CLI, generator, oracle, questions, metrics, challenges, report
warehouse/       dbt project: shared staging and the four models
questions/       main and hidden questions, with reference SQL and per-model answers
challenges/      business change, extension and governance challenges, with each model's solution
docs/            design, checklists, predictions, findings, ADRs
results/         the published results and how they were made
tests/
```

## License

[MIT](LICENSE)
