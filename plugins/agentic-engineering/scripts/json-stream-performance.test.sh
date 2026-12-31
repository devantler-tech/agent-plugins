#!/usr/bin/env bash
# Bound original-byte validation on ordinary large, paginated Actions responses.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if command -v timeout >/dev/null 2>&1; then
  deadline='timeout'
elif command -v gtimeout >/dev/null 2>&1; then
  deadline='gtimeout'
else
  echo 'json-stream performance test requires timeout or gtimeout' >&2
  exit 1
fi

for size in 262144 524288 4194304; do
  # Retain a long string and both trailing LFs byte for byte.
  printf '{"padding":"%*s"}\n\n' "$size" '' >"$work/input"
  budget=10
  # Multi-megabyte retention includes two iconv passes and shell pipe transfers.
  if [[ $size -gt 524288 ]]; then budget=30; fi
  # shellcheck disable=SC2016 # The child shell expands its own positional argument.
  "$deadline" "$budget" bash -c '. "$1"; json_stream_retain_raw' _ "$here/json-stream.lib.sh" \
    <"$work/input" >"$work/output" || {
    echo "raw validation exceeded its deadline or failed at $size bytes" >&2
    exit 1
  }
  cmp "$work/input" "$work/output"
done

# Exercise the full observer across large pages. A failed producer and an
# incomplete census must still leave health UNKNOWN.
mkdir "$work/bin"
cat >"$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
# The classifier's scheduled-run reads find nothing; only the head read carries the bytes.
case "$*" in *event=schedule*) printf '%s\n' '[{"total_count":0,"workflow_runs":[]}]'; exit 0 ;; esac
cat "$FORGE_BYTES"
exit "${FORGE_EXIT:-0}"
STUB
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" FORGE_BYTES="$work/pages"
head_sha=1111111111111111111111111111111111111111
# The 482 runs span five pages and total about 6.6 MB with nested metadata and API links.
# shellcheck disable=SC2016 # Dollar-prefixed names are jq variables.
jq -n --arg head_sha "$head_sha" '
  def api_urls($url; $resources):
    reduce $resources[] as $resource ({}; .[$resource + "_url"] = "\($url)/\($resource)");
  def actor:
    "https://api.github.com/users/example-bot" as $url
    | {id: 1000, login: "example-bot", type: "Bot", site_admin: false, url: $url,
       html_url: "https://github.com/example-bot", avatar_url: "https://avatars.githubusercontent.com/u/1000?v=4"}
    + api_urls($url; ["events", "followers", "following", "gists", "organizations",
                      "received_events", "repos", "starred", "subscriptions"]);
  def repository:
    "https://api.github.com/repos/devantler-tech/example" as $url
    | {id: 2000, name: "example", full_name: "devantler-tech/example", private: false,
       description: "Synthetic workflow history", default_branch: "main", owner: actor,
       html_url: "https://github.com/devantler-tech/example", url: $url}
    + api_urls($url; ["archive", "assignees", "blobs", "branches", "collaborators", "comments", "commits",
                      "compare", "contents", "contributors", "deployments", "downloads", "events", "forks",
                      "git_commits", "git_refs", "git_tags", "hooks", "issue_comment", "issue_events", "issues",
                      "keys", "labels", "languages", "merges", "milestones", "notifications", "pulls", "releases",
                      "stargazers", "statuses", "subscribers", "subscription", "tags", "teams", "trees"]);
  def run($id):
    "https://api.github.com/repos/devantler-tech/example/actions/runs/\($id)" as $url
    | {id: $id, run_attempt: 1, workflow_id: ($id % 12 + 1), event: "push",
       status: "completed", conclusion: (if $id == 1 or $id == 482 then "failure" else "success" end),
       created_at: "2026-10-04T00:00:00Z", head_sha: $head_sha, head_branch: "main",
       html_url: "https://github.com/devantler-tech/example/actions/runs/\($id)",
       path: ".github/workflows/check.yaml", url: $url, jobs_url: "\($url)/jobs", logs_url: "\($url)/logs",
       artifacts_url: "\($url)/artifacts", check_suite_url: "\($url)/check-suite",
       actor: actor, triggering_actor: actor, repository: repository, head_repository: repository,
       head_commit: {id: $head_sha, message: "Refresh example build metadata",
                     author: {name: "Example Bot", email: "bot@example.invalid"}},
       referenced_workflows: (["setup", "lint", "build", "verify"]
         | map({path: "devantler-tech/example/.github/workflows/\(.).yaml@refs/heads/main",
                sha: $head_sha, ref: "refs/heads/main"})),
       name: (if $id == 482 then "latest validation" else "check" end)};
  [range(0;482;100) as $start
   | {total_count: 482, workflow_runs: [range($start + 1; [$start + 101, 483] | min) | run(.)]}]
' >"$work/pages"
observe() {
  "$deadline" 30 bash "$here/classify-default-branch-ci-runs.sh" --repo devantler-tech/example \
    --branch main --head-sha "$head_sha" >"$work/out" 2>"$work/err"
}
observe || {
  echo 'large paginated Actions history failed or exceeded its deadline' >&2
  cat "$work/err" >&2
  exit 1
}
printf '3\tfailure\thttps://github.com/devantler-tech/example/actions/runs/482\tlatest validation\tpush\t.github/workflows/check.yaml\t2026-10-04T00:00:00Z\t482\t1\n' >"$work/expected"
cmp "$work/expected" "$work/out"
export FORGE_EXIT=17
rc=0
observe || rc=$?
[[ $rc == 2 && ! -s $work/out ]]
export FORGE_EXIT=0
jq '.[-1].workflow_runs=[]' "$work/pages" >"$work/incomplete"
export FORGE_BYTES="$work/incomplete"
rc=0
observe || rc=$?
[[ $rc == 2 && ! -s $work/out ]]

# The last run repeats its opening id after the nested metadata, using an escape
# that decodes to the same key. Ordinary JSON parsing would retain the same id.
sed 's/"latest validation"/"latest validation", "\\u0069d": 482/' "$work/pages" >"$work/ambiguous"
export FORGE_BYTES="$work/ambiguous"
rc=0
observe || rc=$?
[[ $rc == 2 && ! -s $work/out && $(<"$work/err") == *'ambiguous or incomplete raw observation'* ]]
echo 'json-stream performance: PASS (bounded large bytes and complete observer results)'
