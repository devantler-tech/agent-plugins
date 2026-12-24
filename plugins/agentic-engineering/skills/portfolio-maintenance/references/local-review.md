# Local review: when no review service can review

The deployment's review rules may let an agent post the review itself when every review service is
unavailable. Such a review counts only for the exact commit it read, and only in one fixed shape.
Two helpers in this plugin write and check that shape. Never write it by hand.

Neither helper decides whether a local review is allowed. The deployment's rules do, and they never
allow it for a pull request that somebody else contributed.

## Settings

Both helpers read one JSON file. Name it with `--settings FILE` or the `LOCAL_REVIEW_SETTINGS`
environment variable. Keep it where the pull request under review cannot change it. Without valid settings they stop with status 2, which never counts as a review.

```json
{
  "reviewAccount": "example-agent",
  "disclosures": { "engineer": "> Written by our engineering agent" },
  "services": ["CodeRabbit", "Codex"]
}
```

| Setting | Meaning |
| --- | --- |
| `reviewAccount` | The only account whose review counts, as GitHub's REST API names it. An app ends in `[bot]`. |
| `disclosures` | One line per role that says an agent wrote the text. It starts the review and each inline finding. |
| `services` | The review services that must all be unavailable. |
| `interactive` | Optional. `suffix` and `footer`, added to a review written in a session with a person. |
| `writerLanes` | Optional. The names of agent lanes that may review each other's pull requests. |

## Steps

1. Record what failed for each service, and when.
2. Review the whole change at its current commit. A reviewer that did not write it finds more.
3. Write the review, with one `--unavailable` for each service and one `--finding` for each finding:

   ```bash
   <installed plugin>/scripts/local-review-payload.sh --head <full commit> \
     --unavailable CodeRabbit 'limit reached at 06:12Z' \
     --unavailable Codex 'no answer since 05:30Z' \
     --finding P1 src/main.go 7 'reports success when the file is missing' >review.json
   ```

   `P0` and `P1` block the pull request. A `nit` does not.
   With several `disclosures`, choose one with `--role NAME`.
4. Post it:

   ```bash
   gh api --method POST repos/OWNER/REPO/pulls/NUMBER/reviews --input review.json
   ```

5. Check it before you promote or merge, and again after every push:

   ```bash
   gh api --paginate repos/OWNER/REPO/pulls/NUMBER/reviews >reviews.json &&
     <installed plugin>/scripts/local-review-verdict.sh --head <full commit> --input reviews.json
   ```

   Only `GREEN` with status 0 counts. `FINDINGS` and `NONE` (status 1) do not. Status 2 means that
   nothing was judged. Any `NONE` other than `no-self-review` means that a local review exists for
   this commit. Read it before you post another.

When one agent lane reviews another's pull request, write the review with
`--writer-lanes AUTHOR REVIEWER`. Check it with `--author-lane`, and read that lane from the pull
request's commits, never from the review.

## Behind the read guard

The guard admits the check only as `--input -`, without other arguments. Use the GraphQL query in the
head of `local-review-verdict.sh`, which carries the current commit. Set `LOCAL_REVIEW_SETTINGS`
in the shell that runs the command: the guard only checks the command and passes nothing on. That form cannot name an author lane, so a review by another lane is
always `NONE unverified-author-lane` there. The run that merges checks it with `--author-lane`.
