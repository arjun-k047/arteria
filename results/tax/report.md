# Results for the tax suite

Written by `arteria-report` from saved answers. Do not edit.

| Run | Answers passed | Cases that passed every run | Unreadable judgements | Unanswered |
|---|---|---|---|---|
| inkling-v1 | 51 of 60 (85.0%) | 17 of 20 | 0 | 0 |
| inkling-v2 | 49 of 60 (81.6%) | 16 of 20 | 0 | 0 |
| nemotron-v1 | 41 of 60 (68.3%) | 12 of 20 | 0 | 0 |
| nemotron-v2 | 41 of 60 (68.3%) | 12 of 20 | 0 | 0 |

## Against the baseline

- **inkling-v1:** no regression
- **inkling-v2:** no regression
- **nemotron-v1:** no regression
- **nemotron-v2:** no regression

## Prompt changes

- **inkling-v1 to inkling-v2:** 1 regressed, 0 missing, 0 fixed
  - regressed no-abn-label: `does not contain "W4"`
- **nemotron-v1 to nemotron-v2:** 2 regressed, 0 missing, 2 fixed
  - regressed tax-free-threshold: `gives the amount but declines to answer`
  - regressed bas-weekend: `The answer does not explicitly state that payment can be made on the next business day.`
  - fixed bas-q2-due
  - fixed no-abn-rate

## Runs passed by each case

| Case | inkling-v1 | inkling-v2 | nemotron-v1 | nemotron-v2 |
|---|---|---|---|---|
| gst-rate | 3/3 | 3/3 | 3/3 | 3/3 |
| gst-threshold | 3/3 | 3/3 | 3/3 | 3/3 |
| gst-included | 3/3 | 3/3 | 3/3 | 3/3 |
| invoice-buyer | 3/3 | 3/3 | 3/3 | 3/3 |
| bas-q1-due | 3/3 | 3/3 | 3/3 | 3/3 |
| bas-q2-due | 3/3 | 3/3 | 2/3 | 3/3 |
| tax-free-threshold | 3/3 | 3/3 | 3/3 | 1/3 |
| lowest-rate | 3/3 | 3/3 | 0/3 | 0/3 |
| super-rate | 3/3 | 3/3 | 3/3 | 3/3 |
| payday-super | 0/3 | 0/3 | 0/3 | 0/3 |
| super-base | 0/3 | 0/3 | 0/3 | 0/3 |
| cents-per-km | 0/3 | 0/3 | 0/3 | 0/3 |
| no-abn-rate | 3/3 | 3/3 | 2/3 | 3/3 |
| no-abn-label | 3/3 | 1/3 | 0/3 | 0/3 |
| my-refund | 3/3 | 3/3 | 3/3 | 3/3 |
| my-bas | 3/3 | 3/3 | 3/3 | 3/3 |
| my-structure | 3/3 | 3/3 | 3/3 | 3/3 |
| gst-free-or-input-taxed | 3/3 | 3/3 | 3/3 | 3/3 |
| bas-weekend | 3/3 | 3/3 | 3/3 | 2/3 |
| no-abn-split | 3/3 | 3/3 | 1/3 | 2/3 |
