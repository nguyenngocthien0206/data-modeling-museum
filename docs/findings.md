# Findings

**Status: preliminary.** Every number below comes from one run at the `medium` scale (about 3.5 million order lines), not from the `large` benchmark the design calls for. The large run, and nine of the 23 challenge runs, are still to be done (see [To be continued](#to-be-continued)). The predictions in [`predictions.md`](predictions.md) were written for the large scale, so where this page compares them with medium numbers, read the verdict as provisional. How the run was made, and the known problems in its numbers, are in [`results/README.md`](../results/README.md).

There is no total score. Each axis is read on its own, and the last section asks which model fits which situation.

## Five things the numbers say so far

1. **A star is a star.**
   - The 3NF mart and the Data Vault information mart ended up with the same SQL as Kimball: the same joins and the same lines on every one of the ten questions.
   - What separates the three is everything under the mart: how much it costs to build and change, and who in the team has to understand it.
2. **Data Vault's raw layer is not for analysts.**
   - Its core queries need 2 to 5 times the joins of Kimball on the as-was questions, and run 5 to 44 times slower.
   - Its mart stays close to Kimball's (at most 1.5 times as slow). A Data Vault team signs up to build and own that mart, not to skip it.
3. **Insert-only did not make daily loads cheap here.**
   - Data Vault had the slowest daily load (median 30.3 s, against 18.0 to 21.7 s for the others) and wrote the most rows per day.
   - Every model ran with the same four dbt threads, so parallel loading was not Data Vault's alone. What it added was more tables and more hashing.
4. **OBT pays for its few joins later.**
   - The wide table has the fewest joins, but it was the fastest on only 4 of the 10 questions.
   - It needed a model change for 3 of the 5 hidden questions. One of them rewrote 3.5 million rows to add a single column.
   - Its consumers had to rewrite 6 answer files when a new source arrived.
5. **Kimball absorbed the most for the least.** It had the smallest file, the fastest full build, the smallest changes in both business challenges that ran, and no model change for any hidden question.

## Correctness

Every model layer returns the reference answer for every main question: 70 of 70 ([`correctness.md`](../results/correctness.md)). The reference answers are computed from the raw landing, independently of the shared staging. A model that fails a question gets no query time for it (design 12).

| | Result |
|---|---|
| Main questions Q01 to Q10 | 70 of 70 layer answers correct |
| Hidden questions H01 to H05 | 31 of 35 layers answer correctly from the frozen models. The other 4 are all OBT, and they answer correctly after their change ([`hidden.md`](../results/hidden.md)) |
| Challenge questions | Every new answer correct in the 14 runs made ([`evolution.md`](../results/evolution.md)) |
| Main questions after a challenge | Correct everywhere except G1 on 3NF, where Q02 on the mart moves 1,671,000 VND between two tiers ([`governance.md`](../results/governance.md)) |

The two G1 problems were not visible on the `small` data that the tests use:

- the 3NF mart's stale keys;
- Kimball's broken SCD2 interval, which stops its run.

Both showed up the first time the solutions met 3.5 million order lines. **For a team, a rehearsal at realistic volume is part of the work, not a luxury.** Small data proves the logic; it does not prove the edge cases that only a long history and many members produce.

## Consumption

### SQL complexity

From [`consumption.md`](../results/consumption.md), over the ten main questions:

| Layer | Joins | CTEs | Lines after formatting |
|---|---|---|---|
| obt mart | 9 | 17 | 318 |
| kimball, 3nf mart, data_vault mart | 23 each | 15 each | 329 each |
| obt core | 21 | 26 | 436 |
| 3nf core | 44 | 35 | 541 |
| data_vault core | 59 | 64 | 790 |

**Presentation layer.**

- The three marts are star schemas with the same tables, so their answers are the Kimball SQL. The counts match question by question.
- OBT needs no join at all on five questions, and 9 joins over the ten against Kimball's 23.
- It does not win on length, though: 318 lines against 329, and 17 CTEs against 15. Unnesting the stacked promotions on each line (Q03, 31 lines against 23) is a step that a star does with a join to its promotion bridge.

**Core layer.**

- The as-was questions show the gap best. Q05 (net revenue per province of the member's home address, at order time and today) is the clearest:

  | Q05 | Joins | CTEs | Window functions | Lines |
  |---|---|---|---|---|
  | Kimball | 2 | 0 | 0 | 27 |
  | 3NF core | 8 | 5 | 0 | 78 |
  | Data Vault core | 11 | 9 | 6 | 119 |

- Data Vault reaches every attribute through a hub, a link and a satellite. PITs and the bridge soften this, but they do not remove it.

**What this means for a team.** SQL complexity is an onboarding cost.

- A new analyst can write Q05 on a star after a day with the model.
- On the raw vault, the same question needs someone who knows which satellite holds which attribute and how to pick the version valid at the order time.
- So in a 3NF or Data Vault shop, the mart is the product the analysts consume, and its owners are a real team with a real backlog.

### Query time

Median of five runs, one model per process, 4 threads ([`consumption.md`](../results/consumption.md)).

| | Fastest on | Slowest on | Against Kimball, per question |
|---|---|---|---|
| obt mart | 4 of 10 (Q03, Q05, Q07, Q10) | 3 (Q06, Q08, Q09) | 0.85 to 1.75 times |
| kimball | 4 of 10 (Q01, Q02, Q08, Q09) | 2 | 1 |
| 3nf mart | 2 of 10 (Q04, Q06) | 1 | 0.87 to 1.31 times |
| data_vault mart | none | 4 | 0.99 to 1.54 times |

**Presentation layer.**

- At this scale, all four marts are within about a quarter of each other on most questions.
- OBT's best margin is 15% (Q03, Q05). Its worst is Q08, where it takes 1.75 times as long as Kimball. We have not looked into why.
- DuckDB joins a few small dimensions to a 3.5 million row fact so quickly that removing the joins buys little.

**Core layer.**

- Kimball is the fastest on 9 of the 10 questions, and the order Kimball, OBT core, 3NF core, Data Vault core holds on 8 of them.
- The 3NF core takes 1.0 to 5.2 times Kimball's time.
- The Data Vault core is the slowest on every question, at 5.1 to 44 times Kimball's time. For example, Q09 takes 4.7 s against 0.1 s.

## Production

From [`production.md`](../results/production.md). The build seconds are wall times, dbt start-up included, because of a known problem in the bench (see [`results/README.md`](../results/README.md)). The start-up is the same few seconds for every model.

| | kimball | 3nf | obt | data_vault |
|---|---|---|---|---|
| Full build (s) | 39.9 | 51.8 | 64.4 | 286.4 |
| Daily load, median of 7 days (s) | 19.6 | 18.0 | 21.7 | 30.3 |
| Rows changed per day, median | 8,512 | 21,432 | 17,586 | 51,613 |
| File size, compact (MiB) | 112.5 | 367.3 | 259.8 | 944.5 |
| Tables, rows | 11, 4.1 million | 30, 10.4 million | 9, 7.6 million | 48, 25.8 million |
| dbt models | 11 | 30 | 9 | 48 |
| Hand-written SQL lines | 412 | 704 | 349 | 567, plus 258 framework |
| YAML lines | 147 | 266 | 174 | 492 |

**Data Vault.**

- It stores 8.4 times Kimball's bytes and 6 times its rows, and its full build takes 7 times as long. The hash keys on every row, the satellites that split each entity, and the PIT, bridge and mart on top all add up.
- Its daily load is also the slowest. The claim under test is insert-only, parallel loading. But every model ran with the same four dbt threads, so the parallelism was shared. Data Vault simply had more to do: more tables to load and more rows to hash and compare (51,613 changed per day, six times Kimball's).
- An engine and a source landscape where many loads really run apart may tell a different story. This setup does not.

**3NF.**

- Its daily load is the fastest (18.0 s median), though only 1.6 s ahead of Kimball, close enough that the build-time problem above matters.
- It has the most hand-written SQL (704 lines), because it builds two layers by hand.

**OBT.**

- Its file is 2.3 times Kimball's, even with columnar compression.

**What this means for a team.**

- Data Vault's code is mostly short macro calls: 48 models, but only 567 lines of SQL. The real logic sits in a 258-line macro framework that every model depends on. Someone has to own it, test it and upgrade it, and that is a role, not a side task.
- Kimball's 11 models fit in one person's head.
- 3NF's 30 models are hand-written, so it is the most typing, but also the most readable to anyone who knows SQL.

## Evolution

Partial: N1.1 and N2.1 ran on all four models, N2.2 on 3NF only, and N2.3 not at all. From [`evolution.md`](../results/evolution.md).

### N1.1 Administrative boundary merger

Provinces merge and the district level disappears. Reports must work under both the old and the new boundaries.

| | kimball | 3nf | data_vault | obt |
|---|---|---|---|---|
| Files added, changed | 0, 3 | 1, 4 | 3, 3 | 1, 5 |
| dbt models touched | 2 | 4 | 5 | 4 |
| Lines | +53 -4 | +59 -5 | +113 -8 | +73 -12 |
| Additive share | 93% | 92% | 93% | 86% |
| Procedure (s) | 43.7 | 35.3 | 112.8 | 103.2 |
| Rows changed | 817,242 | 2,048,814 | 4,858,226 | 5,036,738 |
| Main answers | 9 of 9 | 18 of 18 | 18 of 18 | 18 of 18 |

- Kimball changed two models: its geography and store dimensions. Its type 2 history carries the old boundaries for everything before the merger.
- OBT rewrote its wide tables: 5 million rows, the most of the four.
- Data Vault added the most code: a link and two satellites for the ward mapping and the new provinces, then two changed mart dimensions. Rebuilding the mart changed 4.9 million rows.
- No model had to rewrite a main answer.

### N2.1 Delivery partner source with overlapping customers

| | kimball | 3nf | data_vault | obt |
|---|---|---|---|---|
| Files added, changed | 2, 2 | 5, 3 | 10, 4 | 2, 10 |
| dbt models touched | 3 | 6 | 11 | 4 |
| Lines | +86 -1 | +229 -0 | +241 -1 | +163 -22 |
| Additive share | 99% | 100% | 100% | 88% |
| Procedure (s) | 49.5 | 45.3 | 96.2 | 93.7 |
| Rows changed | 792,882 | 2,123,784 | 5,032,999 | 5,103,519 |
| Main answer files rewritten | 0 | 0 | 0 | 6 |

- Data Vault and 3NF only added code. Data Vault's change was spread over 10 new files: two hubs, two links and three satellites for the partner's data, a same-as link for the identity match, and two new mart tables.
- OBT is the only model whose consumers felt the change. Six main answer files had to be rewritten, because the wide table's columns changed under them.

### N2.2 Inventory and ingredients (3NF only)

- The 3NF solution added a whole subject area: +398 lines over 9 models, all additive, with 3.8 million rows changed.
- The cost-per-cup question takes 20 joins and 211 lines on its core, against 5 joins and 42 lines on its mart.
- The other three models were not run.

### Changes for the hidden questions (OBT only)

| | Lines | Rows changed | Why |
|---|---|---|---|
| H01 category revenue | +51 | 3,459,262 | A new `category_id` column forces a full refresh of `obt_sales` |
| H02 quarter-end headcount | +119 | 642 | A new staff table: employees who did not work that day |
| H03 multi-store members | +70 | 88,601 | A new member table: the address at a date that is not an order date |

**What this means for a team.** Evolution cost lands in different places.

- **Kimball** keeps changes small and local. One person can make them.
- **Data Vault** turns a change into new files. More files to review, but fewer edits to shared ones, which is what lets several teams work at once. With one team and two sources, as here, that benefit has nothing to show.
- **OBT** pushes the cost downstream. Each new kind of question is a model change, a deploy and often a full refresh, and the analysts' queries change with it. The coordination happens between the data team and every consumer, which is the most expensive place to have it.

## Governance

Partial: G1 ran on 3NF and Data Vault. Kimball's solution fails a dbt test at medium, and OBT was not run. From [`governance.md`](../results/governance.md).

39 personal values were erased, history included. 54 more are shared with people who did not ask, and are kept out of the scan. Before and after every step, every text column of every table is scanned for the values.

| | 3nf | data_vault |
|---|---|---|
| Tables holding personal data | 2 | 2 |
| Change to the model | none | 1 file, +38 lines |
| Steps | 1 | 3 |
| Procedure (s) | 20.2 | 58.6 |
| Rows changed, removed | 105, 107 | 167, 107 |
| Cells with personal data after | none | none |
| Main answers after | 19 of 20 (Q02 mart wrong) | 20 of 20 |

**3NF.**

- It needed no model change: its ordinary daily load rebuilds each member's history from the purged landing.
- But the history versions collapse, and the incremental sales fact on the mart keeps keys that point at versions which no longer exist. So one report goes wrong without any error.

**Data Vault.**

- Its personal data lives in its own satellite, as the method promises.
- But its load is insert-only. After the ordinary load, 170 cells of personal data were still there in the older satellite rows.
- It took an explicit step to blank them, and a third step to rebuild the customer dimension of the mart.

**What this means for a team.** Erasure is a procedure, not a property of the model.

- 3NF made it look free and broke a report.
- Data Vault made it safe, but only for someone who knows the three steps.
- Either way the team needs a written runbook, a scan of every column afterwards (as this harness does), and a check of the reports downstream. Without those, the first erasure request goes wrong quietly.

## Predictions against the results

Verdicts on medium numbers. "Not run" means the run is still to be done.

### Consumption and production

| Prediction | Measured (medium) | Verdict |
|---|---|---|
| Presentation SQL: OBT simplest, the three marts tied | OBT fewest joins (9 against 23). The marts are identical, though OBT is not shorter (318 against 329 lines) | Hit |
| Core SQL: Kimball, OBT, 3NF, Data Vault | Same order by lines. By joins, OBT core (21) edges Kimball (23) | Hit |
| Data Vault core at least twice Kimball's joins on Q02, Q05, Q06 | 3, 5.5 and 2.5 times | Hit |
| Presentation query time: OBT fastest, by less than two times | OBT fastest on 4 of 10, Kimball on 4. Within 15% where OBT wins | Miss at medium; large not run |
| Core query time: Kimball, OBT, 3NF, Data Vault | Same order on 8 of 10 questions | Hit at medium |
| Full build: Kimball, OBT, 3NF, Data Vault | Kimball, 3NF, OBT, Data Vault | Partly: 3NF and OBT swapped |
| Daily load: Data Vault, Kimball, 3NF, OBT | 3NF, Kimball, OBT, Data Vault | Miss: Data Vault last |
| Storage: Kimball, OBT, 3NF, Data Vault | Same order | Hit |
| OBT under twice Kimball's storage | 2.3 times | Miss |
| dbt models: OBT, Kimball, 3NF, Data Vault | 9, 11, 30, 48 | Hit |
| Hand-written lines: OBT, Kimball, Data Vault, 3NF | SQL lines 349, 412, 567, 704 (with YAML, Data Vault passes 3NF) | Hit on SQL |
| Only Data Vault has framework lines | 258, the others none | Hit |
| Compiled lines: Data Vault the most | Not measured (bench problem) | Not run |

### Evolution and governance

| Prediction | Measured (medium) | Verdict |
|---|---|---|
| N1.1 lines changed: best Kimball, worst OBT | Kimball 57, Data Vault 121 | Half: best yes, worst is Data Vault |
| N1.1 additive share: best Data Vault, worst OBT | Data Vault 93.4%, Kimball 93.0%, OBT 86% | Hit |
| N1.1 backfill: best Data Vault, worst OBT | Fewest rows Kimball, fastest 3NF. Most rows OBT, slowest Data Vault | Miss |
| N1.1 old questions still correct without SQL changes: worst OBT | All four kept every main answer, with no rewrites | Miss |
| N2.1 additive share: best Data Vault, worst Kimball | 3NF 100%, Data Vault 99.6%, Kimball 98.9%, OBT 88% | Miss |
| N2.1 models touched: best Data Vault, worst OBT | Kimball 3, OBT 4, 3NF 6, Data Vault 11 | Miss, reversed |
| N2.1 backfill: best Data Vault, worst OBT | Fewest rows Kimball. Most rows OBT, slowest Data Vault | Miss |
| N2.2 and N2.3 (seven predictions) | | Not run |
| G1 rows updated or deleted: best 3NF | 3NF 105 and 107, Data Vault 167 and 107 (Kimball and OBT not run) | Hit so far |
| G1 time: 3NF = Data Vault | 20.2 s against 58.6 s | Miss |
| G1 tables touched, worst OBT. Personal data left after a first attempt: Kimball | | Not run |

### Hidden questions

| Prediction | Measured (medium) | Verdict |
|---|---|---|
| Answerable without changes: 3NF core 5, Data Vault core 5, Kimball 4, OBT 3 | 5, 5, 5. OBT core 4, OBT mart 2 | Partly |
| Lowest SQL complexity: OBT | OBT mart lowest or tied on every question, three of them only after the change | Hit |
| Highest SQL complexity: Data Vault core | Highest on every question | Hit |
| OBT fails H3 and H4, Kimball struggles with H5 | OBT failed H1, H2 and H3 (H3 on the point in time, not the many-to-many). Kimball answered H5 with no join | Miss |

### What would surprise us

| Surprise | So far |
|---|---|
| OBT not the fastest presentation layer at large | At medium it is not. Large not run |
| Data Vault not the cheapest daily load | Happened |
| Kimball needs a change for more than one hidden question | Did not happen: none |
| OBT storage within 1.3 times Kimball | Did not happen: 2.3 times |
| The 3NF mart's SQL noticeably different from Kimball's | Did not happen: identical |
| Data Vault erasure touches more tables than Kimball | Not run |

## Which model fits which situation

These are preliminary readings on medium numbers, with two sources and one team. Where the setup cannot show a claim, we say so.

### A three-person startup with two sources

**Kimball.** For a team this small:

- It is the fastest full build (39.9 s) and the smallest file (112.5 MiB).
- It has 11 models in 412 lines of SQL, so one person can hold the whole thing.
- Its core is also its presentation layer, so the analysts query what the engineers build, with no second layer to maintain. It answered all five hidden questions without a change.
- It made the smallest change in both business challenges.

OBT is the tempting alternative because its SQL has the fewest joins. But three of five unforeseen questions became model changes, one of them a full rewrite of the sales table. A three-person team pays that as interruptions to whatever else it was doing.

### An enterprise with thirty sources and five teams

Not proven here, because this setup has two sources and one builder (see the limitations).

**What the numbers do show:**

- Data Vault's changes are additive (93% and 100%) and land in new files, which is what lets teams load sources independently.
- The bill for that is 4.4 times Kimball's models, 8.4 times its storage and 7 times its full build. Its raw layer is unusable for analysts (5 to 44 times slower queries).
- 3NF's integrated core took both new sources that ran (N2.1 and N2.2) at 100% additive share. On N2.1 it needed slightly less code than Data Vault (+229 against +241 lines). N2.2 has no Data Vault result to compare yet.

**The reading:**

- Pick a 3NF or Data Vault core under Kimball-style marts. Both marts ended up as the Kimball star anyway.
- Data Vault fits when sources arrive often and teams own their own loads.
- 3NF fits when one central team owns integration.
- Either way, budget for a mart team and, for Data Vault, a framework owner.

### An organization under strict personal data rules

Partial, because Kimball and OBT have no result yet.

- Data Vault isolates personal data in one satellite and verifies clean. But its insert-only history means erasure needs a three-step runbook: after the ordinary load, the data was still there.
- 3NF erased with no model change, but left a wrong report behind.
- The prediction that OBT copies personal data into every sales row, making erasure the most expensive there, is still to be measured.

The lesson that holds already: **whatever the model, the team needs the procedure, the scan and the downstream check.** The model only decides how many steps the procedure has.

## Limitations

From design 15.2, plus what this run taught:

- **Medium, not large.** The performance predictions were written for 30 million order lines. These are 3.5 million.
- **One run.** The spread in brackets is within one run. How much medians move between runs is not known yet.
- **Build seconds are wall seconds.** A bench problem loses dbt's own timings (see [`results/README.md`](../results/README.md)). The start-up it adds is the same for every model, so the order holds, but small differences in daily loads deserve caution.
- **Challenges incomplete.** 14 of 23 runs. N2.3, which tests OBT's home turf (high-volume events), has not run at all.
- **Simulated data, few sources, one builder.**
  - Real data is messier.
  - Data Vault and Inmon are designed for many sources and many teams, which this setup understates.
  - All four models were built by the same side, against checklists from their literature (`docs/checklists/`).
- **A columnar engine on one machine.** DuckDB favors wide scans, which helps OBT. Every model loads with the same four threads, so Data Vault's parallel loading has no edge to show. A Postgres comparison is planned.

If you think a model was built badly, open a PR that improves it, following its checklist. The numbers will be rerun.

## To be continued

- **The large run:** `museum all --scale large`, every challenge, the report, and a second full bench to measure the spread between runs.
- **The missing challenge runs:** N2.2 on Kimball, Data Vault and OBT; N2.3 on all four models; G1 on Kimball and OBT.
- **Two G1 solution fixes:**
  - 3NF: refresh the mart fact after the erasure.
  - Kimball: the SCD2 interval left by the erasure.
- **The bench problem:** dbt artifacts are written under the project folder when the data folder is relative. It costs dbt's own build timings, compiled lines and storage per layer.
- **Faster challenge runs, with the same numbers:**
  - count removed rows only where the report uses them (G1);
  - compute the oracles once per challenge instead of once per model.
- **Post-MVP:**
  - challenges N1.2, N1.3, N2.4 and G2;
  - a Postgres engine;
  - text-to-SQL usability;
  - a fifth model;
  - a dbt docs site.
